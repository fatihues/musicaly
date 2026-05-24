import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../models/track.dart';
import '../state/musicaly_controller.dart';
import '../theme/app_theme.dart';
import 'channel_page.dart';
import 'playlist_detail_page.dart';

class LibraryPage extends StatelessWidget {
  const LibraryPage({super.key, required this.controller});

  final MusicalyController controller;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 14, 18, 12),
              child: Text(
                'Kitaplığın',
                style: TextStyle(
                  fontSize: 30,
                  height: 1,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0,
                ),
              ),
            ),
            const TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              padding: EdgeInsets.symmetric(horizontal: 8),
              tabs: [
                Tab(text: 'Favoriler'),
                Tab(text: 'Listeler'),
                Tab(text: 'Geçmiş'),
                Tab(text: 'İndirilenler'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _FavoritesTab(controller: controller),
                  _PlaylistsTab(controller: controller),
                  _HistoryTab(controller: controller),
                  _DownloadsBody(controller: controller),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DownloadsBody extends StatefulWidget {
  const _DownloadsBody({required this.controller});

  final MusicalyController controller;

  @override
  State<_DownloadsBody> createState() => _DownloadsBodyState();
}

class _DownloadsBodyState extends State<_DownloadsBody> {
  var _loading = true;
  var _items = <OfflineTrack>[];
  OfflineStorageSummary? _summary;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await widget.controller.listLocalDownloads();
      final offline = await widget.controller.listOfflineTracks();
      final summary = await widget.controller.offlineStorageSummary();
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _items = offline.isNotEmpty
            ? offline
            : list
                  .map(
                    (e) => OfflineTrack(
                      track: Track(
                        id: 'local_${e.path.hashCode}',
                        title: e.path.split(Platform.pathSeparator).last,
                        author: 'Cihaz',
                      ),
                      path: e.path,
                      savedAt: e.statSync().modified,
                      bytes: e.statSync().size,
                    ),
                  )
                  .toList();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _items = [];
        _summary = null;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.accent),
      );
    }
    if (_items.isEmpty) {
      return _EmptyLibraryState(
        icon: Icons.download_done_rounded,
        title: 'Henüz indirilen şarkı yok.',
      );
    }
    return RefreshIndicator(
      color: AppColors.accent,
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 120),
        itemCount: _items.length + 1,
        itemBuilder: (context, i) {
          if (i == 0) {
            return _OfflineStorageCard(
              controller: widget.controller,
              summary: _summary,
              empty: false,
              onChanged: _load,
            );
          }
          final item = _items[i - 1];
          return _LibraryTile(
            leading: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.network(
                item.track.thumbnailUrl(lowRes: true),
                width: 44,
                height: 44,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => const SizedBox(
                  width: 44,
                  height: 44,
                  child: ColoredBox(
                    color: AppColors.surfacePressed,
                    child: Icon(Icons.download_done_rounded, size: 20),
                  ),
                ),
              ),
            ),
            title: item.track.title,
            subtitle: item.track.author,
            trailing: IconButton(
              tooltip: 'Sil',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () async {
                await widget.controller.deleteOfflineTrack(item.track);
                await _load();
              },
            ),
            onTap: () async {
              try {
                await widget.controller.playOfflineTrack(item);
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text('Oynatılamadı: $e')));
                }
              }
            },
          );
        },
      ),
    );
  }
}

class _OfflineStorageCard extends StatelessWidget {
  const _OfflineStorageCard({
    required this.controller,
    required this.summary,
    required this.empty,
    required this.onChanged,
  });

  final MusicalyController controller;
  final OfflineStorageSummary? summary;
  final bool empty;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.surfaceElevated.withValues(alpha: 0.78),
          borderRadius: AppRadii.card,
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.storage_rounded),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      empty
                          ? 'Offline müzik yok'
                          : '${s?.trackCount ?? 0} şarkı • ${s?.displaySize ?? '0 B'}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  if (!empty)
                    TextButton(
                      onPressed: () async {
                        await controller.clearOfflineLibrary();
                        await onChanged();
                      },
                      child: const Text('Temizle'),
                    ),
                ],
              ),
              if (controller.downloadQueue.isNotEmpty ||
                  controller.downloadQueueRunning ||
                  controller.downloadQueueMessage != null) ...[
                const SizedBox(height: 10),
                Text(
                  controller.downloadQueueMessage ??
                      '${controller.downloadQueue.length} şarkı indirilecek',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _FavoritesTab extends StatelessWidget {
  const _FavoritesTab({required this.controller});

  final MusicalyController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final items = controller.favorites();
        if (items.isEmpty) {
          return const _EmptyLibraryState(
            icon: Icons.favorite_rounded,
            title: 'Kalp ikonuyla şarkıları buraya ekle.',
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 120),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final t = items[index];
            return _TrackRow(
              track: t,
              onPlay: () async {
                try {
                  controller.replaceQueueAndPlay(items, startIndex: index);
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text('Çalınamadı: $e')));
                  }
                }
              },
              onChannel: t.channelId == null
                  ? null
                  : () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ChannelPage(
                            controller: controller,
                            channelId: t.channelId!,
                            title: t.author,
                          ),
                        ),
                      );
                    },
            );
          },
        );
      },
    );
  }
}

class _PlaylistsTab extends StatelessWidget {
  const _PlaylistsTab({required this.controller});

  final MusicalyController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final lists = controller.userPlaylists();
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
              child: FilledButton.icon(
                onPressed: () async {
                  final name = await _askName(
                    context,
                    title: 'Yeni çalma listesi',
                    hint: 'Liste adı',
                  );
                  if (name != null && name.trim().isNotEmpty) {
                    await controller.createPlaylist(name.trim());
                  }
                },
                icon: const Icon(Icons.add_rounded),
                label: const Text('Liste oluştur'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
              ),
            ),
            Expanded(
              child: lists.isEmpty
                  ? const _EmptyLibraryState(
                      icon: Icons.queue_music_rounded,
                      title: 'Çalma listesi yok.',
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 120),
                      itemCount: lists.length,
                      itemBuilder: (context, i) {
                        final p = lists[i];
                        return _LibraryTile(
                          leading: const Icon(Icons.queue_music_rounded),
                          title: p.name,
                          subtitle: '${p.tracks.length} parça',
                          trailing: IconButton(
                            tooltip: 'Sil',
                            icon: const Icon(Icons.delete_outline_rounded),
                            onPressed: () => controller.deletePlaylist(p.id),
                          ),
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => PlaylistDetailPage(
                                  controller: controller,
                                  playlist: p,
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _HistoryTab extends StatelessWidget {
  const _HistoryTab({required this.controller});

  final MusicalyController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final h = controller.playbackHistory();
        if (h.isEmpty) {
          return const _EmptyLibraryState(
            icon: Icons.history_rounded,
            title: 'Çalma geçmişi burada görünür.',
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 120),
          itemCount: h.length,
          itemBuilder: (context, i) {
            final e = h[i];
            final d = e.playedAt;
            final sub = e.listenedMs != null
                ? 'Dinlenen: ${Duration(milliseconds: e.listenedMs!).inMinutes} dk ${Duration(milliseconds: e.listenedMs!).inSeconds % 60} sn'
                : '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')} ${d.hour}:${d.minute.toString().padLeft(2, '0')}';
            return _TrackRow(
              track: e.track,
              subtitleOverride: sub,
              onPlay: () async {
                try {
                  final tracks = h.map((entry) => entry.track).toList();
                  controller.replaceQueueAndPlay(tracks, startIndex: i);
                } catch (err) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text('Çalınamadı: $err')));
                  }
                }
              },
            );
          },
        );
      },
    );
  }
}

class _EmptyLibraryState extends StatelessWidget {
  const _EmptyLibraryState({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.accent.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AppColors.accent.withValues(alpha: 0.22),
                ),
              ),
              child: SizedBox(
                width: 88,
                height: 88,
                child: Icon(icon, color: AppColors.accent, size: 42),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.72),
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LibraryTile extends StatelessWidget {
  const _LibraryTile({
    required this.leading,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.trailing,
  });

  final Widget leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          tileColor: AppColors.surfaceElevated.withValues(alpha: 0.74),
          shape: RoundedRectangleBorder(
            borderRadius: AppRadii.card,
            side: BorderSide(color: Colors.white.withValues(alpha: 0.07)),
          ),
          leading: leading,
          title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
          subtitle: subtitle == null ? null : Text(subtitle!),
          trailing: trailing,
          onTap: onTap,
        ),
      ),
    );
  }
}

class _TrackRow extends StatelessWidget {
  const _TrackRow({
    required this.track,
    required this.onPlay,
    this.onChannel,
    this.subtitleOverride,
  });

  final Track track;
  final VoidCallback onPlay;
  final VoidCallback? onChannel;
  final String? subtitleOverride;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          tileColor: AppColors.surfaceElevated.withValues(alpha: 0.74),
          shape: RoundedRectangleBorder(
            borderRadius: AppRadii.card,
            side: BorderSide(color: Colors.white.withValues(alpha: 0.07)),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 5,
          ),
          leading: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.network(
              track.thumbnailUrl(lowRes: true),
              width: 56,
              height: 56,
              fit: BoxFit.cover,
              cacheWidth: 112,
              errorBuilder: (context, error, stackTrace) => Container(
                width: 56,
                height: 56,
                color: Colors.white10,
                child: const Icon(Icons.music_note_rounded),
              ),
            ),
          ),
          title: Text(
            track.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          ),
          subtitle: InkWell(
            onTap: onChannel,
            child: Text(
              subtitleOverride ?? track.author,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: onChannel != null
                    ? AppColors.accent
                    : Colors.white.withValues(alpha: 0.56),
                fontSize: 12,
                decoration: onChannel != null ? TextDecoration.underline : null,
              ),
            ),
          ),
          onTap: onPlay,
        ),
      ),
    );
  }
}

Future<String?> _askName(
  BuildContext context, {
  required String title,
  required String hint,
}) async {
  final c = TextEditingController();
  try {
    return await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          decoration: InputDecoration(hintText: hint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text),
            child: const Text('Tamam'),
          ),
        ],
      ),
    );
  } finally {
    c.dispose();
  }
}
