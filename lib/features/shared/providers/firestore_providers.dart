import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/firestore_service.dart';
import '../services/local_database.dart';
import '../models/link_item.dart';
import '../models/category.dart';
import '../../auth/auth_controller.dart';

/// Provider for FirestoreService
final firestoreServiceProvider = Provider<FirestoreService>((ref) => FirestoreService());

/// Provider for LocalDatabase
final localDatabaseProvider = Provider<LocalDatabase>((ref) => LocalDatabase());

/// Provider for user's links stream (merged online + offline)
final userLinksProvider = StreamProvider<List<LinkItem>>((ref) async* {
  final authState = ref.watch(authStateProvider);
  final userId = authState.value?.uid;
  
  if (userId == null) {
    yield [];
    return;
  }
  
  final firestoreService = ref.watch(firestoreServiceProvider);
  final localDb = ref.watch(localDatabaseProvider);
  
  // Listen to Firestore changes
  await for (final onlineLinks in firestoreService.getUserLinks(userId)) {
    // Get offline links
    final offlineLinksData = await localDb.getAllOfflineLinks(userId);
    final offlineLinks = offlineLinksData.map((data) => LinkItem.fromLocalDb(data)).toList();
    
    // Merge: Keep offline links that aren't synced, plus all online links
    final mergedLinks = <String, LinkItem>{};
    
    // Add online links first
    for (final link in onlineLinks) {
      mergedLinks[link.id] = link;
    }
    
    // Add/override with offline links that aren't synced
    for (final link in offlineLinks) {
      if (!link.synced) {
        mergedLinks[link.id] = link;
      }
    }
    
    // Sort by creation date (most recent first)
    final sortedLinks = mergedLinks.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    
    yield sortedLinks;
  }
});

/// Provider for user's favorite links stream (merged online + offline)
final favoriteLinksProvider = StreamProvider<List<LinkItem>>((ref) async* {
  final authState = ref.watch(authStateProvider);
  final userId = authState.value?.uid;
  
  if (userId == null) {
    yield [];
    return;
  }
  
  final firestoreService = ref.watch(firestoreServiceProvider);
  final localDb = ref.watch(localDatabaseProvider);
  
  // Listen to Firestore changes
  await for (final onlineLinks in firestoreService.getFavoriteLinks(userId)) {
    // Get offline links
    final offlineLinksData = await localDb.getAllOfflineLinks(userId);
    final offlineLinks = offlineLinksData.map((data) => LinkItem.fromLocalDb(data)).toList();
    
    // Merge: Keep offline favorite links that aren't synced, plus all online favorite links
    final mergedLinks = <String, LinkItem>{};
    
    // Add online favorite links
    for (final link in onlineLinks) {
      mergedLinks[link.id] = link;
    }
    
    // Add/override with offline favorite links that aren't synced
    for (final link in offlineLinks) {
      if (!link.synced && link.favorite) {
        mergedLinks[link.id] = link;
      }
    }
    
    // Sort by creation date (most recent first)
    final sortedLinks = mergedLinks.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    
    yield sortedLinks;
  }
});

/// Provider for user's categories stream
final userCategoriesProvider = StreamProvider<List<Category>>((ref) {
  final authState = ref.watch(authStateProvider);
  final userId = authState.value?.uid;
  
  if (userId == null) return Stream.value([]);
  
  return ref.watch(firestoreServiceProvider).getUserCategories(userId);
});

/// Provider for links by category (merged online + offline)
final linksByCategoryProvider = StreamProvider.family<List<LinkItem>, String>((ref, categoryId) async* {
  final authState = ref.watch(authStateProvider);
  final userId = authState.value?.uid;
  
  if (userId == null) {
    yield [];
    return;
  }
  
  final firestoreService = ref.watch(firestoreServiceProvider);
  final localDb = ref.watch(localDatabaseProvider);
  
  // Listen to Firestore changes
  await for (final onlineLinks in firestoreService.getLinksByCategory(userId, categoryId)) {
    // Get offline links
    final offlineLinksData = await localDb.getAllOfflineLinks(userId);
    final offlineLinks = offlineLinksData.map((data) => LinkItem.fromLocalDb(data)).toList();
    
    // Merge: Keep offline links in this category that aren't synced, plus all online links
    final mergedLinks = <String, LinkItem>{};
    
    // Add online links in this category
    for (final link in onlineLinks) {
      mergedLinks[link.id] = link;
    }
    
    // Add/override with offline links in this category that aren't synced
    for (final link in offlineLinks) {
      if (!link.synced && link.categoryId == categoryId) {
        mergedLinks[link.id] = link;
      }
    }
    
    // Sort by creation date (most recent first)
    final sortedLinks = mergedLinks.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    
    yield sortedLinks;
  }
});
