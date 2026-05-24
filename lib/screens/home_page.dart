import 'dart:async';

import 'package:flutter/material.dart';

import '../models/track.dart';
import '../state/musicaly_controller.dart';
import '../theme/app_theme.dart';
import 'settings_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.controller,
    required this.searchController,
    required this.onSearchSubmit,
  });

  final MusicalyController controller;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchSubmit;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(widget.controller.ensureHomeFeedsLoaded());
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final hasPersonalFeed =
            c.recentlyPlayed().isNotEmpty ||
            c.forYouLoading ||
            c.forYou.isNotEmpty;
        final hasMix = c.mixLoading || c.mix.isNotEmpty;

        return CustomScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            SliverToBoxAdapter(
              child: _MusicalyHeader(
                controller: c,
                searchController: widget.searchController,
                onSearchSubmit: widget.onSearchSubmit,
              ),
            ),
            const SliverToBoxAdapter(
              child: _SectionTitle(
                title: 'Bugün',
                subtitle: 'Temiz, hızlı ve reklamsız dinleme.',
              ),
            ),
            SliverToBoxAdapter(child: _TrendStrip(controller: c)),
            SliverToBoxAdapter(child: _QuickPicks(controller: c)),
            if (hasPersonalFeed) ...[
              const SliverToBoxAdapter(
                child: _SectionTitle(
                  title: 'Senin için',
                  subtitle: 'Son dinlediklerine göre seçildi.',
                ),
              ),
              SliverToBoxAdapter(child: _ForYouStrip(controller: c)),
            ],
            if (hasMix) ...[
              const SliverToBoxAdapter(
                child: _SectionTitle(
                  title: 'Mix',
                  subtitle: 'Ritmini bozmadan devam et.',
                ),
              ),
              SliverToBoxAdapter(child: _MixStrip(controller: c)),
            ],
            if (c.recentlyPlayed().isNotEmpty) ...[
              const SliverToBoxAdapter(
                child: _SectionTitle(title: 'Yeniden dinle'),
              ),
              SliverToBoxAdapter(child: _RecentStrip(controller: c)),
            ],
            const SliverToBoxAdapter(
              child: _SectionTitle(
                title: 'Keşfet',
                subtitle: 'Yeni şarkılar ve akışlar.',
              ),
            ),
            SliverToBoxAdapter(child: _PopularStrip(controller: c)),
            if (c.searchHistory().isNotEmpty) ...[
              const SliverToBoxAdapter(
                child: _SectionTitle(title: 'Son arananlar'),
              ),
              SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
                  final q = c.searchHistory()[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: ListTile(
                      leading: Icon(
                        Icons.history_rounded,
                        color: AppColors.textSecondary.withValues(alpha: 0.85),
                      ),
                      title: Text(
                        q,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.textSecondary.withValues(alpha: 0.5),
                      ),
                      onTap: () => widget.onSearchSubmit(q),
                    ),
                  );
                }, childCount: c.searchHistory().length),
              ),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 100)),
          ],
        );
      },
    );
  }
}

class _MusicalyHeader extends StatelessWidget {
  const _MusicalyHeader({
    required this.controller,
    required this.searchController,
    required this.onSearchSubmit,
  });

  final MusicalyController controller;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchSubmit;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Padding(
      padding: EdgeInsets.fromLTRB(18, top + 14, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Musicaly.',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 31,
                    height: 1,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.4,
                  ),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: AppRadii.control,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.09),
                  ),
                ),
                child: IconButton(
                  tooltip: 'Ayarlar',
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => SettingsPage(controller: controller),
                      ),
                    );
                  },
                  icon: const Icon(Icons.tune_rounded),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          const Text(
            'Keşfet',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: searchController,
            textInputAction: TextInputAction.search,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            decoration: InputDecoration(
              hintText: 'Şarkı, sanatçı veya podcast ara',
              prefixIcon: Icon(
                Icons.search_rounded,
                color: AppColors.textSecondary.withValues(alpha: 0.9),
              ),
              suffixIcon: IconButton(
                tooltip: 'Ara',
                icon: const Icon(Icons.arrow_forward_rounded),
                onPressed: () => onSearchSubmit(searchController.text),
              ),
              contentPadding: const EdgeInsets.symmetric(
                vertical: 15,
                horizontal: 12,
              ),
            ),
            onSubmitted: onSearchSubmit,
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w900,
              letterSpacing: 0,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 3),
            Text(
              subtitle!,
              style: TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary.withValues(alpha: 0.82),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _QuickPicks extends StatelessWidget {
  const _QuickPicks({required this.controller});

  final MusicalyController controller;

  @override
  Widget build(BuildContext context) {
    final tracks = _quickTracks(controller);
    if (tracks.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionTitle(
          title: 'Öne çıkanlar',
          subtitle: 'Tek dokunuşla çalmaya başla.',
        ),
        SizedBox(
          height: 204,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            scrollDirection: Axis.horizontal,
            itemCount: (tracks.length / 4).ceil(),
            separatorBuilder: (context, index) => const SizedBox(width: 10),
            itemBuilder: (context, columnIndex) {
              final start = columnIndex * 4;
              final columnTracks = tracks.skip(start).take(4).toList();
              return SizedBox(
                width: 316,
                child: Column(
                  children: [
                    for (var i = 0; i < columnTracks.length; i++) ...[
                      Expanded(
                        child: _QuickPickTile(
                          controller: controller,
                          track: columnTracks[i],
                          tracks: tracks,
                          index: start + i,
                        ),
                      ),
                      if (i != columnTracks.length - 1)
                        const SizedBox(height: 8),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  List<Track> _quickTracks(MusicalyController c) {
    final seen = <Track>{};
    final out = <Track>[];

    void addAll(Iterable<Track> tracks) {
      for (final track in tracks) {
        if (seen.add(track)) out.add(track);
        if (out.length >= 16) return;
      }
    }

    addAll(c.trending);
    addAll(c.recentlyPlayed());
    addAll(c.popular);
    return out;
  }
}

class _QuickPickTile extends StatelessWidget {
  const _QuickPickTile({
    required this.controller,
    required this.track,
    required this.tracks,
    required this.index,
  });

  final MusicalyController controller;
  final Track track;
  final List<Track> tracks;
  final int index;

  @override
  Widget build(BuildContext context) {
    final current = controller.currentTrack;
    final isPlaying = current == track;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: AppRadii.card,
        onTap: () =>
            unawaited(_playFromList(context, controller, tracks, index)),
        onLongPress: () => _showTrackMenu(
          context,
          controller,
          track,
          onPlayNow: () =>
              unawaited(_playFromList(context, controller, tracks, index)),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: isPlaying
                ? AppColors.accent.withValues(alpha: 0.14)
                : AppColors.surfaceElevated.withValues(alpha: 0.8),
            borderRadius: AppRadii.card,
            border: Border.all(
              color: isPlaying
                  ? AppColors.accent
                  : Colors.white.withValues(alpha: 0.08),
            ),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: const BorderRadius.horizontal(
                  left: Radius.circular(14),
                ),
                child: Image.network(
                  track.thumbnailUrl(lowRes: true),
                  width: 50,
                  height: double.infinity,
                  fit: BoxFit.cover,
                  cacheWidth: 100,
                  errorBuilder: (context, error, stackTrace) => const SizedBox(
                    width: 50,
                    child: ColoredBox(
                      color: AppColors.surfacePressed,
                      child: Icon(Icons.music_note_rounded, size: 18),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  track.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isPlaying ? AppColors.accent : Colors.white,
                    fontSize: 13,
                    height: 1.18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                isPlaying ? Icons.graphic_eq_rounded : Icons.play_arrow_rounded,
                color: isPlaying
                    ? AppColors.accent
                    : AppColors.textSecondary.withValues(alpha: 0.72),
                size: 22,
              ),
              const SizedBox(width: 10),
            ],
          ),
        ),
      ),
    );
  }
}

class _ForYouStrip extends StatelessWidget {
  const _ForYouStrip({required this.controller});

  final MusicalyController controller;

  @override
  Widget build(BuildContext context) {
    if (controller.forYouLoading) {
      return const _RailLoader();
    }
    if (controller.forYou.isEmpty) {
      final recent = controller.recentlyPlayed();
      if (recent.isEmpty) return const SizedBox(height: 8);
      return _TrackRail(
        controller: controller,
        tracks: recent.take(10).toList(),
      );
    }
    return _TrackRail(controller: controller, tracks: controller.forYou);
  }
}

class _MixStrip extends StatelessWidget {
  const _MixStrip({required this.controller});

  final MusicalyController controller;

  @override
  Widget build(BuildContext context) {
    if (controller.mixLoading && controller.mix.isEmpty) {
      return const _RailLoader();
    }
    if (controller.mix.isEmpty) {
      return const SizedBox(height: 4);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _PlayListButton(
          label: 'Mixi çal',
          onPressed: () async {
            try {
              controller.replaceQueueAndPlay(controller.mix);
            } catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text('Çalınamadı: $e')));
              }
            }
          },
        ),
        _TrackRail(controller: controller, tracks: controller.mix),
      ],
    );
  }
}

class _TrendStrip extends StatelessWidget {
  const _TrendStrip({required this.controller});

  final MusicalyController controller;

  @override
  Widget build(BuildContext context) {
    if (controller.trendingLoading && controller.trending.isEmpty) {
      return const _RailLoader();
    }
    if (controller.trending.isEmpty) {
      return const SizedBox(height: 8);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _PlayListButton(
          label: 'Trend listesini çal',
          onPressed: () async {
            try {
              controller.replaceQueueAndPlay(controller.trending);
            } catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text('Çalınamadı: $e')));
              }
            }
          },
        ),
        _TrackRail(controller: controller, tracks: controller.trending),
      ],
    );
  }
}

class _PlayListButton extends StatelessWidget {
  const _PlayListButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: const Icon(Icons.play_circle_outline_rounded),
        label: Text(label),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.accent,
          side: BorderSide(color: AppColors.accent.withValues(alpha: 0.66)),
          shape: RoundedRectangleBorder(borderRadius: AppRadii.control),
          textStyle: const TextStyle(fontWeight: FontWeight.w900),
        ),
      ),
    );
  }
}

class _RecentStrip extends StatelessWidget {
  const _RecentStrip({required this.controller});

  final MusicalyController controller;

  @override
  Widget build(BuildContext context) {
    final list = controller.recentlyPlayed().take(12).toList();
    return _TrackRail(controller: controller, tracks: list);
  }
}

class _PopularStrip extends StatelessWidget {
  const _PopularStrip({required this.controller});

  final MusicalyController controller;

  @override
  Widget build(BuildContext context) {
    if (controller.popularLoading && controller.popular.isEmpty) {
      return const _RailLoader();
    }
    if (controller.popular.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Text(
          controller.lastError ?? 'İçerik yüklenemedi.',
          style: TextStyle(
            color: AppColors.textSecondary.withValues(alpha: 0.9),
          ),
        ),
      );
    }
    return _TrackRail(controller: controller, tracks: controller.popular);
  }
}

class _RailLoader extends StatelessWidget {
  const _RailLoader();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 220,
      child: Center(
        child: CircularProgressIndicator(
          color: AppColors.accent,
          strokeWidth: 2,
        ),
      ),
    );
  }
}

class _TrackRail extends StatelessWidget {
  const _TrackRail({required this.controller, required this.tracks});

  final MusicalyController controller;
  final List<Track> tracks;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 202,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        scrollDirection: Axis.horizontal,
        itemCount: tracks.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final t = tracks[i];
          return _TrackCard(
            controller: controller,
            track: t,
            onTap: () => _playFromList(context, controller, tracks, i),
          );
        },
      ),
    );
  }
}

Future<void> _play(BuildContext context, MusicalyController c, Track t) async {
  try {
    c.playTrack(t);
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Çalınamadı: $e')));
    }
  }
}

Future<void> _playFromList(
  BuildContext context,
  MusicalyController c,
  List<Track> tracks,
  int index,
) async {
  try {
    c.replaceQueueAndPlay(tracks, startIndex: index);
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Çalınamadı: $e')));
    }
  }
}

void _showTrackMenu(
  BuildContext context,
  MusicalyController c,
  Track t, {
  VoidCallback? onPlayNow,
}) {
  showModalBottomSheet<void>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.play_arrow_rounded),
            title: const Text('Şimdi çal'),
            onTap: () {
              Navigator.pop(ctx);
              if (onPlayNow != null) {
                onPlayNow();
              } else {
                unawaited(_play(context, c, t));
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.playlist_add_rounded),
            title: const Text('Sıraya ekle'),
            onTap: () {
              Navigator.pop(ctx);
              unawaited(c.addToQueueEnd(t));
            },
          ),
          ListTile(
            leading: const Icon(Icons.add_to_queue_rounded),
            title: const Text('Sıradaki olarak ekle'),
            onTap: () {
              Navigator.pop(ctx);
              unawaited(c.addToQueueNext(t));
            },
          ),
        ],
      ),
    ),
  );
}

class _TrackCard extends StatelessWidget {
  const _TrackCard({
    required this.controller,
    required this.track,
    required this.onTap,
  });

  final MusicalyController controller;
  final Track track;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const w = 136.0;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cw = (w * dpr).round();
    final isPlaying = controller.currentTrack == track;
    return Material(
      color: Colors.transparent,
      child: SizedBox(
        width: w,
        child: InkWell(
          borderRadius: AppRadii.card,
          onTap: onTap,
          onLongPress: () =>
              _showTrackMenu(context, controller, track, onPlayNow: onTap),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: AppRadii.card,
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.network(
                          track.thumbnailUrl(lowRes: true),
                          fit: BoxFit.cover,
                          cacheWidth: cw,
                          errorBuilder: (context, error, stackTrace) =>
                              ColoredBox(
                                color: AppColors.surfaceElevated,
                                child: Icon(
                                  Icons.music_note_rounded,
                                  color: AppColors.textSecondary.withValues(
                                    alpha: 0.5,
                                  ),
                                ),
                              ),
                        ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.58),
                              ],
                            ),
                          ),
                        ),
                        Positioned(
                          right: 8,
                          bottom: 8,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: isPlaying
                                  ? Colors.black.withValues(alpha: 0.82)
                                  : AppColors.accent,
                              shape: BoxShape.circle,
                            ),
                            child: SizedBox(
                              width: 32,
                              height: 32,
                              child: Icon(
                                isPlaying
                                    ? Icons.graphic_eq_rounded
                                    : Icons.play_arrow_rounded,
                                color: isPlaying
                                    ? AppColors.accent
                                    : Colors.black,
                                size: 24,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  track.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isPlaying ? AppColors.accent : Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                    height: 1.18,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  track.author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary.withValues(alpha: 0.95),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
