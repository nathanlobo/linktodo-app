import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import '../shared/models/link_item.dart';
import '../shared/providers/firestore_providers.dart';
import '../auth/auth_controller.dart';
import 'add_edit_link_sheet.dart';

class LinkCard extends ConsumerWidget {
  final LinkItem link;

  const LinkCard({super.key, required this.link});

  Future<void> _openLink(BuildContext context) async {
    try {
      final uri = Uri.parse(link.url);
      // Try to launch with platform default first
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.platformDefault,
      );
      
      if (!launched && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open: ${link.url}')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error opening link: $e')),
        );
      }
    }
  }

  Future<void> _toggleFavorite(BuildContext context, WidgetRef ref) async {
    final userId = ref.read(authStateProvider).value?.uid;
    if (userId == null) return;

    try {
      await ref.read(firestoreServiceProvider).toggleFavorite(
            userId,
            link.id,
            !link.favorite,
          );
      
      // Refresh providers to update UI
      ref.invalidate(userLinksProvider);
      ref.invalidate(favoriteLinksProvider);
      if (link.categoryId != null) {
        ref.invalidate(linksByCategoryProvider(link.categoryId!));
      }
    } catch (e) {
      if (context.mounted) {
        final isOfflineError = e.toString().contains('offline') || 
                               e.toString().contains('internet') ||
                               e.toString().contains('Network');
        
        // Refresh even on offline to show local changes
        if (isOfflineError) {
          ref.invalidate(userLinksProvider);
          ref.invalidate(favoriteLinksProvider);
          if (link.categoryId != null) {
            ref.invalidate(linksByCategoryProvider(link.categoryId!));
          }
        }
        
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isOfflineError 
                ? 'Favorite updated offline. Will sync when online.'
                : 'Error: $e'),
            backgroundColor: isOfflineError ? Colors.orange : Colors.red,
            duration: Duration(seconds: isOfflineError ? 3 : 2),
          ),
        );
      }
    }
  }

  Future<void> _deleteLink(BuildContext context, WidgetRef ref) async {
    final userId = ref.read(authStateProvider).value?.uid;
    if (userId == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Link'),
        content: const Text('Are you sure you want to delete this link?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await ref.read(firestoreServiceProvider).deleteLink(userId, link.id);
        
        // Refresh providers to update UI
        ref.invalidate(userLinksProvider);
        ref.invalidate(favoriteLinksProvider);
        if (link.categoryId != null) {
          ref.invalidate(linksByCategoryProvider(link.categoryId!));
        }
        
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Link deleted'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } catch (e) {
        if (context.mounted) {
          final isOfflineError = e.toString().contains('offline') || 
                                 e.toString().contains('internet') ||
                                 e.toString().contains('locally') ||
                                 e.toString().contains('Network');
          
          // Refresh even on offline to show local changes
          if (isOfflineError) {
            ref.invalidate(userLinksProvider);
            ref.invalidate(favoriteLinksProvider);
            if (link.categoryId != null) {
              ref.invalidate(linksByCategoryProvider(link.categoryId!));
            }
          }
          
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(isOfflineError 
                  ? e.toString()
                  : 'Error deleting link: $e'),
              backgroundColor: isOfflineError ? Colors.orange : Colors.red,
              duration: Duration(seconds: isOfflineError ? 3 : 2),
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Slidable(
        endActionPane: ActionPane(
          motion: const ScrollMotion(),
          children: [
            SlidableAction(
              onPressed: (context) {
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (context) => AddEditLinkSheet(linkToEdit: link),
                );
              },
              backgroundColor: Colors.blue,
              foregroundColor: Colors.white,
              icon: Icons.edit,
              label: 'Edit',
            ),
            SlidableAction(
              onPressed: (context) => _deleteLink(context, ref),
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              icon: Icons.delete,
              label: 'Delete',
            ),
          ],
        ),
        child: Card(
          child: InkWell(
            onTap: () => _openLink(context),
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Image preview (if available)
                  if (link.imageUrl != null && link.imageUrl!.isNotEmpty) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: CachedNetworkImage(
                        imageUrl: link.imageUrl!,
                        height: 150,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        placeholder: (context, url) => Container(
                          height: 150,
                          color: Colors.grey[200],
                          child: const Center(
                            child: CircularProgressIndicator(),
                          ),
                        ),
                        errorWidget: (context, url, error) => Container(
                          height: 150,
                          color: Colors.grey[200],
                          child: const Icon(Icons.broken_image, size: 50),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // Title
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          link.title,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      // Offline indicator
                      Consumer(
                        builder: (context, ref, child) {
                          // Show offline icon only if link is not synced
                          if (!link.synced) {
                            return Padding(
                              padding: const EdgeInsets.only(right: 4),
                              child: Tooltip(
                                message: 'Not synced - saved offline',
                                child: Icon(
                                  Icons.cloud_off,
                                  size: 18,
                                  color: Colors.orange[700],
                                ),
                              ),
                            );
                          }
                          return const SizedBox.shrink();
                        },
                      ),
                      IconButton(
                        icon: Icon(
                          link.favorite ? Icons.favorite : Icons.favorite_border,
                          color: link.favorite ? Colors.red : null,
                        ),
                        onPressed: () => _toggleFavorite(context, ref),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),

                  // Domain
                  Row(
                    children: [
                      Icon(
                        Icons.language,
                        size: 14,
                        color: Colors.grey[600],
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          link.domain,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: Colors.grey[600],
                              ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Description
                  if (link.description.isNotEmpty) ...[
                    Text(
                      link.description,
                      style: Theme.of(context).textTheme.bodyMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                  ],

                  // Footer (category + timestamp + actions)
                  Row(
                    children: [
                      // Category chip
                      if (link.categoryId != null)
                        Flexible(
                          child: Consumer(
                            builder: (context, ref, child) {
                              final categoriesAsync = ref.watch(userCategoriesProvider);
                              return categoriesAsync.when(
                                data: (categories) {
                                  final category = categories.firstWhere(
                                    (cat) => cat.id == link.categoryId,
                                    orElse: () => categories.first,
                                  );
                                  return Chip(
                                    label: Text(
                                      category.name,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    padding: EdgeInsets.zero,
                                    visualDensity: VisualDensity.compact,
                                    avatar: Icon(
                                      Icons.category,
                                      size: 16,
                                      color: Theme.of(context).colorScheme.primary,
                                    ),
                                  );
                                },
                                loading: () => const Chip(
                                  label: Text('Category'),
                                padding: EdgeInsets.zero,
                                visualDensity: VisualDensity.compact,
                              ),
                              error: (error, _) => const Chip(
                                label: Text('Category'),
                                padding: EdgeInsets.zero,
                                visualDensity: VisualDensity.compact,
                              ),
                              );
                            },
                          ),
                        ),
                      const SizedBox(width: 8),
                      // Timestamp
                      Expanded(
                        child: Text(
                          _formatDate(link.createdAt),
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: Colors.grey[600],
                              ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  
                  // Edit and Delete buttons
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit, size: 20),
                        onPressed: () {
                          showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            backgroundColor: Colors.transparent,
                            builder: (context) => AddEditLinkSheet(linkToEdit: link),
                          );
                        },
                        tooltip: 'Edit link',
                        visualDensity: VisualDensity.compact,
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete, size: 20),
                        onPressed: () => _deleteLink(context, ref),
                        tooltip: 'Delete link',
                        color: Colors.red[700],
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final difference = now.difference(date);

    if (difference.inDays == 0) {
      return 'Today';
    } else if (difference.inDays == 1) {
      return 'Yesterday';
    } else if (difference.inDays < 7) {
      return '${difference.inDays} days ago';
    } else {
      return '${date.day}/${date.month}/${date.year}';
    }
  }
}
