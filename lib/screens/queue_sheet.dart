import 'dart:async';

import 'package:flutter/material.dart';

import '../state/musicaly_controller.dart';
import '../theme/app_theme.dart';

Future<void> showQueueSheet(BuildContext context, MusicalyController c) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.58,
        minChildSize: 0.35,
        maxChildSize: 0.92,
        builder: (context, scroll) {
          return ClipRRect(
            borderRadius: AppRadii.sheet,
            child: ColoredBox(
              color: AppColors.surface.withValues(alpha: 0.98),
              child: ListenableBuilder(
                listenable: c,
                builder: (context, _) {
                  final q = c.queue;
                  if (q.isEmpty) {
                    return const Center(
                      child: Text(
                        'Kuyruk boş',
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                    );
                  }
                  return Column(
                    children: [
                      const SizedBox(height: 10),
                      Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.white24,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
                        child: Row(
                          children: [
                            const Text(
                              'Sıradaki',
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 20,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              '${q.length} parça',
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ReorderableListView.builder(
                          scrollController: scroll,
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                          itemCount: q.length,
                          proxyDecorator: (child, index, animation) {
                            return Material(
                              color: AppColors.surfacePressed,
                              borderRadius: AppRadii.card,
                              child: child,
                            );
                          },
                          onReorder: (a, b) => unawaited(c.reorderQueue(a, b)),
                          itemBuilder: (context, i) {
                            final t = q[i];
                            final cur = i == c.queueIndex;
                            return Padding(
                              key: ValueKey('${t.id}_$i'),
                              padding: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                tileColor: cur
                                    ? AppColors.accent.withValues(alpha: 0.12)
                                    : AppColors.surfaceElevated.withValues(
                                        alpha: 0.78,
                                      ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: AppRadii.card,
                                  side: BorderSide(
                                    color: cur
                                        ? AppColors.accent
                                        : Colors.white.withValues(alpha: 0.07),
                                  ),
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 4,
                                ),
                                leading: ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: Image.network(
                                    t.thumbnailUrl(lowRes: true),
                                    width: 48,
                                    height: 48,
                                    fit: BoxFit.cover,
                                    cacheWidth: 96,
                                    errorBuilder:
                                        (context, error, stackTrace) =>
                                            const ColoredBox(
                                              color: AppColors.surfacePressed,
                                              child: SizedBox(
                                                width: 48,
                                                height: 48,
                                                child: Icon(
                                                  Icons.music_note_rounded,
                                                ),
                                              ),
                                            ),
                                  ),
                                ),
                                title: Text(
                                  t.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: cur
                                        ? FontWeight.w900
                                        : FontWeight.w700,
                                    color: cur ? AppColors.accent : null,
                                  ),
                                ),
                                subtitle: Text(
                                  t.author,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: IconButton(
                                  tooltip: 'Kaldır',
                                  icon: const Icon(Icons.close_rounded),
                                  onPressed: () => c.removeFromQueueAt(i),
                                ),
                                onTap: () async {
                                  c.playQueueFrom(i);
                                  if (context.mounted) Navigator.pop(context);
                                },
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          );
        },
      );
    },
  );
}
