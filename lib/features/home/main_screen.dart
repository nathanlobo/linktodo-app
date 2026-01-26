import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:async';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import '../favorites/favorites_screen.dart';
import '../categories/categories_screen.dart';
import '../notepad/notepad_screen.dart';
import '../profile/profile_screen.dart';
import '../shared/services/connectivity_service.dart';
import '../shared/providers/firestore_providers.dart';
import '../auth/auth_controller.dart';
import 'home_screen.dart';
import 'add_edit_link_sheet.dart';

class MainScreen extends ConsumerStatefulWidget {
  const MainScreen({super.key});

  @override
  ConsumerState<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends ConsumerState<MainScreen> {
  int _currentIndex = 0;
  StreamSubscription? _intentDataStreamSubscription;
  StreamSubscription? _connectivitySubscription;
  bool _wasOffline = false;

  final List<Widget> _screens = const [
    HomeScreen(),
    FavoritesScreen(),
    CategoriesScreen(),
    ProfileScreen(),
  ];

  @override
  void initState() {
    super.initState();
    
    // Listen to shared content while app is running  
    _intentDataStreamSubscription = ReceiveSharingIntent.instance.getMediaStream().listen(
      (List<SharedMediaFile> value) {
        if (value.isNotEmpty) {
          _handleSharedText(value.first.path);
        }
      },
      onError: (err) {
        debugPrint('Error receiving shared content: $err');
      },
    );

    // Get initial shared content (when app is opened via share)
    ReceiveSharingIntent.instance.getInitialMedia().then((List<SharedMediaFile> value) {
      if (value.isNotEmpty) {
        _handleSharedText(value.first.path);
        ReceiveSharingIntent.instance.reset();
      }
    });
    
    // Listen to connectivity changes for auto-sync
    _listenToConnectivity();
  }

  void _listenToConnectivity() {
    // Use addPostFrameCallback to access ref after build
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _connectivitySubscription = ref.read(connectivityServiceProvider)
          .connectivityStream.listen((result) async {
        final isOnline = ref.read(connectivityServiceProvider).isConnected(result);
        
        // Auto-sync when coming back online
        if (isOnline && _wasOffline) {
          final userId = ref.read(authStateProvider).value?.uid;
          if (userId != null) {
            try {
              final firestoreService = ref.read(firestoreServiceProvider);
              final syncedCount = await firestoreService.syncOfflineLinks(userId);
              
              // Refresh the links list to update UI
              if (mounted && syncedCount > 0) {
                ref.invalidate(userLinksProvider);
              }
              
              if (mounted && syncedCount > 0) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Back online! Synced $syncedCount offline links.'),
                    backgroundColor: Colors.green,
                    duration: const Duration(seconds: 3),
                  ),
                );
              }
            } catch (e) {
              debugPrint('Auto-sync failed: $e');
            }
          }
        }
        
        _wasOffline = !isOnline;
      });
    });
  }

  @override
  void dispose() {
    _intentDataStreamSubscription?.cancel();
    _connectivitySubscription?.cancel();
    super.dispose();
  }

  void _handleSharedText(String text) {
    // Wait for frame to complete before showing bottom sheet
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (context) => AddEditLinkSheet(initialUrl: text.trim()),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isOnline = ref.watch(connectivityStatusProvider).value ?? false;
    
    return Scaffold(
      appBar: AppBar(
        title: const Text('LinkHub'),
        actions: [
          // Connectivity indicator
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Center(
              child: Tooltip(
                message: isOnline ? 'Online' : 'Offline',
                child: Icon(
                  isOnline ? Icons.cloud_done : Icons.cloud_off,
                  color: isOnline ? Colors.green : Colors.grey,
                  size: 20,
                ),
              ),
            ),
          ),
          // Sync button
          if (!isOnline)
            IconButton(
              icon: const Icon(Icons.sync, color: Colors.orange),
              tooltip: 'Sync offline changes',
              onPressed: () async {
                final userId = ref.read(authStateProvider).value?.uid;
                if (userId == null) return;
                
                try {
                  final firestoreService = ref.read(firestoreServiceProvider);
                  final syncedCount = await firestoreService.syncOfflineLinks(userId);
                  
                  // Refresh the links list to update UI
                  ref.invalidate(userLinksProvider);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(syncedCount > 0 
                        ? 'Synced $syncedCount offline links!' 
                        : 'No offline changes to sync'),
                      backgroundColor: syncedCount > 0 ? Colors.green : Colors.grey,
                    ),
                  );
                } catch (e) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Sync failed: Check connection'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              },
            ),
          // Notepad button
          IconButton(
            icon: const Icon(Icons.note_outlined),
            tooltip: 'Link Notepad',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const NotepadScreen(),
                ),
              );
            },
          ),
        ],
      ),
      body: IndexedStack(
        index: _currentIndex,
        children: _screens,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (index) {
          setState(() {
            _currentIndex = index;
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.favorite_outline),
            selectedIcon: Icon(Icons.favorite),
            label: 'Favorites',
          ),
          NavigationDestination(
            icon: Icon(Icons.category_outlined),
            selectedIcon: Icon(Icons.category),
            label: 'Categories',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
