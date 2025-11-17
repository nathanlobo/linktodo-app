import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'firestore_providers.dart';

/// Provider to load notepad content for a user
final notepadContentProvider = FutureProvider.family<String, String>((ref, userId) async {
  final firestoreService = ref.watch(firestoreServiceProvider);
  return await firestoreService.getNotepad(userId);
});

/// Provider to save notepad content
final saveNotepadProvider = Provider((ref) {
  return (String userId, String content) async {
    final firestoreService = ref.read(firestoreServiceProvider);
    await firestoreService.updateNotepad(userId, content);
  };
});
