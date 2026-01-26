import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' hide Category;
import 'dart:io';
import '../models/link_item.dart';
import '../models/category.dart';
import 'local_database.dart';
import 'connectivity_service.dart';

/// Service for Firestore database operations
class FirestoreService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final LocalDatabase _localDb = LocalDatabase();
  final ConnectivityService _connectivity = ConnectivityService();

  // ====== Links ======

  /// Get user's links collection reference
  CollectionReference _userLinksCollection(String userId) {
    return _firestore.collection('users').doc(userId).collection('links');
  }

  /// Stream of user's links (ordered by most recent)
  Stream<List<LinkItem>> getUserLinks(String userId) {
    return _userLinksCollection(userId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => LinkItem.fromFirestore(doc))
            .toList());
  }

  /// Stream of user's favorite links
  Stream<List<LinkItem>> getFavoriteLinks(String userId) {
    // Avoid requiring a composite index by removing server-side orderBy.
    // We sort client-side by createdAt descending after fetching favorites.
    return _userLinksCollection(userId)
        .where('favorite', isEqualTo: true)
        .snapshots()
        .map((snapshot) {
          final items = snapshot.docs
              .map((doc) => LinkItem.fromFirestore(doc))
              .toList();
          items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return items;
        });
  }

  /// Stream of links by category
  Stream<List<LinkItem>> getLinksByCategory(String userId, String categoryId) {
    // Avoid requiring a composite index by removing server-side orderBy.
    // We sort client-side by createdAt descending after filtering by category.
    return _userLinksCollection(userId)
        .where('categoryId', isEqualTo: categoryId)
        .snapshots()
        .map((snapshot) {
          final items = snapshot.docs
              .map((doc) => LinkItem.fromFirestore(doc))
              .toList();
          items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return items;
        });
  }

  /// Add a new link
  Future<void> addLink(String userId, LinkItem link) async {
    try {
      final hasConnection = await _connectivity.hasConnection();
      
      if (!hasConnection) {
        // Save offline
        await _localDb.saveOfflineLink(userId, link, synced: false);
        throw 'No internet connection. Link saved offline and will sync when online.';
      }
      
      // Save to Firestore
      await _userLinksCollection(userId).add(link.toFirestore());
    } on SocketException {
      // Network error - save offline
      await _localDb.saveOfflineLink(userId, link, synced: false);
      throw 'Network error. Link saved offline and will sync when online.';
    } catch (e) {
      if (e.toString().contains('offline')) {
        rethrow;
      }
      // For other errors, still save offline as backup
      await _localDb.saveOfflineLink(userId, link, synced: false);
      throw 'Error saving link: $e. Saved offline as backup.';
    }
  }

  /// Update an existing link
  Future<void> updateLink(String userId, LinkItem link) async {
    try {
      final hasConnection = await _connectivity.hasConnection();
      
      if (!hasConnection) {
        // Update offline
        await _localDb.saveOfflineLink(userId, link, synced: false);
        throw 'No internet connection. Link updated offline and will sync when online.';
      }
      
      // Update in Firestore
      await _userLinksCollection(userId).doc(link.id).update(link.toFirestore());
    } on SocketException {
      // Network error - save offline
      await _localDb.saveOfflineLink(userId, link, synced: false);
      throw 'Network error. Link updated offline and will sync when online.';
    } catch (e) {
      if (e.toString().contains('offline')) {
        rethrow;
      }
      await _localDb.saveOfflineLink(userId, link, synced: false);
      throw 'Error updating link: $e. Saved offline as backup.';
    }
  }

  /// Delete a link
  Future<void> deleteLink(String userId, String linkId) async {
    try {
      final hasConnection = await _connectivity.hasConnection();
      
      if (!hasConnection) {
        // Delete from local db
        await _localDb.deleteOfflineLink(linkId);
        throw 'No internet connection. Link deleted locally and will sync when online.';
      }
      
      // Delete from Firestore
      await _userLinksCollection(userId).doc(linkId).delete();
      // Also delete from local if exists
      await _localDb.deleteOfflineLink(linkId);
    } on SocketException {
      await _localDb.deleteOfflineLink(linkId);
      throw 'Network error. Link deleted locally and will sync when online.';
    } catch (e) {
      if (e.toString().contains('offline') || e.toString().contains('locally')) {
        rethrow;
      }
      throw 'Error deleting link: $e';
    }
  }

  /// Toggle favorite status
  Future<void> toggleFavorite(String userId, String linkId, bool favorite) async {
    try {
      final hasConnection = await _connectivity.hasConnection();
      
      if (!hasConnection) {
        // Update locally
        await _localDb.updateOfflineLink(linkId, {'favorite': favorite ? 1 : 0, 'synced': 0});
        throw 'No internet connection. Favorite status updated offline.';
      }
      
      await _userLinksCollection(userId).doc(linkId).update({'favorite': favorite});
    } on SocketException {
      await _localDb.updateOfflineLink(linkId, {'favorite': favorite ? 1 : 0, 'synced': 0});
      throw 'Network error. Favorite status updated offline.';
    } catch (e) {
      if (e.toString().contains('offline')) {
        rethrow;
      }
      throw 'Error updating favorite: $e';
    }
  }

  /// Sync offline links to Firestore
  Future<int> syncOfflineLinks(String userId) async {
    try {
      final hasConnection = await _connectivity.hasConnection();
      if (!hasConnection) {
        return 0;
      }

      final unsyncedLinks = await _localDb.getUnsyncedLinks(userId);
      int syncedCount = 0;

      for (final linkMap in unsyncedLinks) {
        try {
          final link = LinkItem(
            id: linkMap['id'] as String,
            url: linkMap['url'] as String,
            title: linkMap['title'] as String,
            description: linkMap['description'] as String? ?? '',
            imageUrl: linkMap['imageUrl'] as String?,
            domain: linkMap['domain'] as String? ?? '',
            categoryId: linkMap['categoryId'] as String?,
            favorite: (linkMap['favorite'] as int) == 1,
            createdAt: DateTime.fromMillisecondsSinceEpoch(linkMap['createdAt'] as int),
            updatedAt: DateTime.fromMillisecondsSinceEpoch(linkMap['updatedAt'] as int),
          );

          // Check if link exists in Firestore
          final docRef = _userLinksCollection(userId).doc(link.id);
          final docSnapshot = await docRef.get();

          if (docSnapshot.exists) {
            // Update existing link
            await docRef.update(link.toFirestore());
          } else {
            // Add new link
            await docRef.set(link.toFirestore());
          }

          // Mark as synced in local db
          await _localDb.markLinkAsSynced(link.id);
          syncedCount++;
        } catch (e) {
          // Continue syncing other links even if one fails
          debugPrint('Error syncing link ${linkMap['id']}: $e');
        }
      }

      return syncedCount;
    } catch (e) {
      debugPrint('Error during sync: $e');
      return 0;
    }
  }

  // ====== Categories ======

  /// Get user's categories collection reference
  CollectionReference _userCategoriesCollection(String userId) {
    return _firestore.collection('users').doc(userId).collection('categories');
  }

  /// Stream of user's categories
  Stream<List<Category>> getUserCategories(String userId) {
    return _userCategoriesCollection(userId)
        .orderBy('name')
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => Category.fromFirestore(doc))
            .toList());
  }

  /// Add a new category
  Future<String> addCategory(String userId, String name) async {
    try {
      final hasConnection = await _connectivity.hasConnection();
      
      if (!hasConnection) {
        throw 'No internet connection. Please try again when online.';
      }
      
      final docRef = await _userCategoriesCollection(userId).add({
        'name': name,
        'createdAt': Timestamp.now(),
      });
      return docRef.id;
    } on SocketException {
      throw 'Network error. Please check your connection.';
    } catch (e) {
      if (e.toString().contains('internet') || e.toString().contains('Network')) {
        rethrow;
      }
      throw 'Error adding category: $e';
    }
  }

  /// Update category name
  Future<void> updateCategory(String userId, String categoryId, String name) async {
    try {
      final hasConnection = await _connectivity.hasConnection();
      
      if (!hasConnection) {
        throw 'No internet connection. Please try again when online.';
      }
      
      await _userCategoriesCollection(userId).doc(categoryId).update({'name': name});
    } on SocketException {
      throw 'Network error. Please check your connection.';
    } catch (e) {
      if (e.toString().contains('internet') || e.toString().contains('Network')) {
        rethrow;
      }
      throw 'Error updating category: $e';
    }
  }

  /// Delete a category
  Future<void> deleteCategory(String userId, String categoryId) async {
    try {
      final hasConnection = await _connectivity.hasConnection();
      
      if (!hasConnection) {
        throw 'No internet connection. Please try again when online.';
      }
      
      // Remove category from links first
      final linksSnapshot = await _userLinksCollection(userId)
          .where('categoryId', isEqualTo: categoryId)
          .get();
      
      for (var doc in linksSnapshot.docs) {
        await doc.reference.update({'categoryId': null});
      }
      
      // Delete category
      await _userCategoriesCollection(userId).doc(categoryId).delete();
    } on SocketException {
      throw 'Network error. Please check your connection.';
    } catch (e) {
      if (e.toString().contains('internet') || e.toString().contains('Network')) {
        rethrow;
      }
      throw 'Error deleting category: $e';
    }
  }

  // ====== Notepad ======

  /// Get notepad content
  Future<String> getNotepad(String userId) async {
    try {
      final hasConnection = await _connectivity.hasConnection();
      
      if (!hasConnection) {
        // Try to get from local database
        final localContent = await _localDb.getNotepad(userId);
        return localContent ?? '';
      }
      
      final doc = await _firestore.collection('users').doc(userId).get();
      final content = doc.data()?['notepad'] ?? '';
      
      // Save to local db for offline access
      await _localDb.saveNotepad(userId, content);
      
      return content;
    } on SocketException {
      // Fall back to local database
      final localContent = await _localDb.getNotepad(userId);
      return localContent ?? '';
    } catch (e) {
      // Try local db as fallback
      final localContent = await _localDb.getNotepad(userId);
      return localContent ?? '';
    }
  }

  /// Update notepad content
  Future<void> updateNotepad(String userId, String content) async {
    // Always save locally first
    await _localDb.saveNotepad(userId, content);
    
    try {
      final hasConnection = await _connectivity.hasConnection();
      
      if (!hasConnection) {
        // Saved locally, will be available offline
        return;
      }
      
      // Sync to Firestore
      await _firestore.collection('users').doc(userId).set(
        {'notepad': content},
        SetOptions(merge: true),
      );
    } on SocketException {
      // Already saved locally, no error needed
      return;
    } catch (e) {
      // Already saved locally, just log the error
      debugPrint('Error syncing notepad to cloud: $e');
    }
  }

  /// Stream of notepad content
  Stream<String> getNotepadStream(String userId) {
    return _firestore
        .collection('users')
        .doc(userId)
        .snapshots()
        .map((doc) => doc.data()?['notepad'] ?? '');
  }

  // ====== User Profile ======

  /// Get user profile
  Future<Map<String, dynamic>> getUserProfile(String userId) async {
    final doc = await _firestore.collection('users').doc(userId).get();
    if (!doc.exists) {
      return {
        'name': '',
        'username': '',
        'bio': '',
        'profileImageUrl': null,
        'createdAt': Timestamp.now(),
        'updatedAt': Timestamp.now(),
      };
    }
    return doc.data() ?? {};
  }

  /// Update user profile
  Future<void> updateUserProfile(String userId, {
    String? name,
    String? username,
    String? bio,
    String? profileImageUrl,
  }) async {
    final updates = <String, dynamic>{
      'updatedAt': Timestamp.now(),
    };
    
    if (name != null) updates['name'] = name;
    if (username != null) updates['username'] = username;
    if (bio != null) updates['bio'] = bio;
    if (profileImageUrl != null) updates['profileImageUrl'] = profileImageUrl;
    
    await _firestore.collection('users').doc(userId).set(
      updates,
      SetOptions(merge: true),
    );
  }

  /// Stream of user profile
  Stream<Map<String, dynamic>> getUserProfileStream(String userId) {
    return _firestore
        .collection('users')
        .doc(userId)
        .snapshots()
        .map((doc) {
          if (!doc.exists) {
            return {
              'name': '',
              'username': '',
              'bio': '',
              'profileImageUrl': null,
              'createdAt': Timestamp.now(),
              'updatedAt': Timestamp.now(),
            };
          }
          return doc.data() ?? {};
        });
  }
}
