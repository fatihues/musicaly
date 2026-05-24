import 'package:flutter/material.dart';

import '../models/user_playlist.dart';
import '../state/musicaly_controller.dart';
import '../theme/app_theme.dart';

class PlaylistDetailPage extends StatelessWidget {
  const PlaylistDetailPage({
    super.key,
    required this.controller,
    required this.playlist,
  });

  final MusicalyController controller;
  final UserPlaylist playlist;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(playlist.name),
        actions: [
          IconButton(
            tooltip: 'Tümünü çal',
            onPressed: () async {
              if (playlist.tracks.isEmpty) return;
              try {
                controller.replaceQueueAndPlay(playlist.tracks);
                if (context.mounted) Navigator.of(context).pop();
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text('Çalınamadı: $e')));
                }
              }
            },
            icon: const Icon(Icons.play_arrow_rounded),
          ),
        ],
      ),
      body: playlist.tracks.isEmpty
          ? const Center(child: Text('Liste boş'))
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 120),
              itemCount: playlist.tracks.length,
              itemBuilder: (context, i) {
                final t = playlist.tracks[i];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    tileColor: AppColors.surfaceElevated.withValues(
                      alpha: 0.74,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: AppRadii.card,
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.07),
                      ),
                    ),
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.network(
                        t.thumbnailUrl(lowRes: true),
                        width: 56,
                        height: 56,
                        fit: BoxFit.cover,
                        cacheWidth: 112,
                      ),
                    ),
                    title: Text(
                      t.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      t.author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: IconButton(
                      tooltip: 'Kaldır',
                      icon: const Icon(Icons.remove_circle_outline_rounded),
                      onPressed: () =>
                          controller.removeTrackFromPlaylist(playlist.id, t.id),
                    ),
                    onTap: () async {
                      try {
                        controller.replaceQueueAndPlay(
                          playlist.tracks,
                          startIndex: i,
                        );
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Çalınamadı: $e')),
                          );
                        }
                      }
                    },
                  ),
                );
              },
            ),
    );
  }
}
