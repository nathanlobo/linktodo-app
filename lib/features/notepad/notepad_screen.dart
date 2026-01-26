import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../auth/auth_controller.dart';
import '../shared/providers/notepad_provider.dart';

class NotepadScreen extends ConsumerStatefulWidget {
  const NotepadScreen({super.key});

  @override
  ConsumerState<NotepadScreen> createState() => _NotepadScreenState();
}

class _NotepadScreenState extends ConsumerState<NotepadScreen> {
  final _controller = TextEditingController();
  bool _hasUnsavedChanges = false;
  bool _isInitialized = false;

  @override
  void initState() {
    super.initState();
    _loadNotepad();
  }

  Future<void> _loadNotepad() async {
    final userId = ref.read(authStateProvider).value?.uid;
    if (userId == null) return;

    try {
      final content = await ref.read(notepadContentProvider(userId).future);
      if (mounted && !_isInitialized) {
        _controller.text = content;
        setState(() {
          _isInitialized = true;
        });
      }
    } catch (e) {
      // Handle error silently or show message
      debugPrint('Error loading notepad: $e');
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _saveNotepad() async {
    final userId = ref.read(authStateProvider).value?.uid;
    if (userId == null) return;

    try {
      final saveNotepad = ref.read(saveNotepadProvider);
      await saveNotepad(userId, _controller.text);
      
      // Invalidate the provider so it refreshes on next load
      ref.invalidate(notepadContentProvider(userId));
      
      setState(() {
        _hasUnsavedChanges = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Notepad saved!'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(authStateProvider).value?.uid;
    
    if (userId == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Link Notepad')),
        body: const Center(child: Text('Please log in to use notepad')),
      );
    }

    final notepadAsync = ref.watch(notepadContentProvider(userId));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Link Notepad'),
        actions: [
          if (_hasUnsavedChanges)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Center(
                child: Text(
                  'Unsaved',
                  style: TextStyle(
                    color: Colors.orange[700],
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          IconButton(
            icon: const Icon(Icons.save),
            onPressed: _saveNotepad,
            tooltip: 'Save notepad',
          ),
        ],
      ),
      body: notepadAsync.when(
        data: (content) {
          // Load content if not initialized
          if (!_isInitialized && content.isNotEmpty) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && !_isInitialized) {
                _controller.text = content;
                setState(() {
                  _isInitialized = true;
                });
              }
            });
          }
          
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Quick notes and links',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  'Use this space to jot down quick links and notes. They are saved locally and synced to the cloud when online.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Colors.grey[600],
                  ),
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: TextField(
                    controller: _controller,
                    maxLines: null,
                    expands: true,
                    textAlignVertical: TextAlignVertical.top,
                    decoration: const InputDecoration(
                      hintText: 'Enter your notes and links here...',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (value) {
                      if (!_hasUnsavedChanges) {
                        setState(() {
                          _hasUnsavedChanges = true;
                        });
                      }
                    },
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: _saveNotepad,
                  icon: const Icon(Icons.save),
                  label: const Text('Save Notepad'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.all(16),
                  ),
                ),
              ],
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, size: 48, color: Colors.red),
                const SizedBox(height: 16),
                Text(
                  'Error loading notepad',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  error.toString(),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey[600]),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () {
                    ref.invalidate(notepadContentProvider(userId));
                  },
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
