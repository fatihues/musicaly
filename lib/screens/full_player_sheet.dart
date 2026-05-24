import 'dart:ui';

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:just_audio/just_audio.dart';

import '../models/track.dart';
import '../state/musicaly_controller.dart';
import '../theme/app_theme.dart';
import 'channel_page.dart';
import 'queue_sheet.dart';

/// Tam ekran oynatıcı: kapak, süre çizgisi, ana kontroller ve hızlı aksiyonlar.
class FullPlayerSheet extends StatefulWidget {
  const FullPlayerSheet({super.key, required this.controller});

  final MusicalyController controller;

  @override
  State<FullPlayerSheet> createState() => _FullPlayerSheetState();
}

class _FullPlayerSheetState extends State<FullPlayerSheet> {
  bool _descExpanded = false;

  MusicalyController get c => widget.controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final track = c.currentTrack;
        if (track == null) {
          return const SizedBox.shrink();
        }
        return _buildPlayer(context, track);
      },
    );
  }

  Widget _buildPlayer(BuildContext context, Track track) {
    final top = MediaQuery.paddingOf(context).top;
    final h = MediaQuery.sizeOf(context).height;
    return SizedBox(
      height: h,
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.96,
        minChildSize: 0.42,
        maxChildSize: 0.99,
        builder: (context, scrollController) {
          return ClipRRect(
            borderRadius: AppRadii.sheet,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fill(
                  child: Image.network(
                    key: ValueKey('player-bg-${track.source}-${track.id}'),
                    track.thumbnailUrl(),
                    fit: BoxFit.cover,
                    cacheWidth: 720,
                    errorBuilder: (context, error, stackTrace) =>
                        const ColoredBox(color: Colors.black),
                  ),
                ),
                Positioned.fill(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            AppColors.background.withValues(alpha: 0.52),
                            Colors.black.withValues(alpha: 0.88),
                            Colors.black,
                          ],
                          stops: const [0, 0.48, 1],
                        ),
                      ),
                    ),
                  ),
                ),
                ListView(
                  controller: scrollController,
                  padding: EdgeInsets.fromLTRB(20, top + 8, 20, 32),
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    _PlayerHeader(
                      controller: c,
                      track: track,
                      onClose: () => Navigator.of(context).pop(),
                      onQueue: () => showQueueSheet(context, c),
                    ),
                    const SizedBox(height: 22),
                    _PlayerArtwork(track: track),
                    const SizedBox(height: 24),
                    _TrackIdentity(
                      controller: c,
                      track: track,
                      onArtistTap: track.channelId == null
                          ? null
                          : () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => ChannelPage(
                                    controller: c,
                                    channelId: track.channelId!,
                                    title: track.author,
                                  ),
                                ),
                              );
                            },
                    ),
                    const SizedBox(height: 18),
                    _SeekBar(controller: c),
                    const SizedBox(height: 12),
                    _PlayerControls(controller: c),
                    if (track.description != null &&
                        track.description!.trim().isNotEmpty) ...[
                      const SizedBox(height: 16),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Açıklama'),
                        trailing: Icon(
                          _descExpanded
                              ? Icons.expand_less_rounded
                              : Icons.expand_more_rounded,
                        ),
                        onTap: () =>
                            setState(() => _descExpanded = !_descExpanded),
                      ),
                      if (_descExpanded)
                        SelectableText(
                          track.description!,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.75),
                            height: 1.35,
                          ),
                        ),
                    ],
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _PlayerHeader extends StatelessWidget {
  const _PlayerHeader({
    required this.controller,
    required this.track,
    required this.onClose,
    required this.onQueue,
  });

  final MusicalyController controller;
  final Track track;
  final VoidCallback onClose;
  final VoidCallback onQueue;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          tooltip: 'Kapat',
          onPressed: onClose,
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 32),
        ),
        Expanded(
          child: Column(
            children: [
              Text(
                'Çalıyor',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.7),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                controller.queue.isEmpty
                    ? 'Musicaly'
                    : '${controller.queueIndex + 1}/${controller.queue.length}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Kuyruk',
          onPressed: onQueue,
          icon: const Icon(Icons.queue_music_rounded),
        ),
      ],
    );
  }
}

class _PlayerArtwork extends StatelessWidget {
  const _PlayerArtwork({required this.track});

  final Track track;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: AppRadii.card,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.38),
              blurRadius: 16,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: ClipRRect(
            borderRadius: AppRadii.card,
            child: AspectRatio(
              aspectRatio: 1,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.network(
                    key: ValueKey('player-art-${track.source}-${track.id}'),
                    track.thumbnailUrl(),
                    fit: BoxFit.cover,
                    cacheWidth: 720,
                    errorBuilder: (context, error, stackTrace) => Container(
                      color: Colors.white10,
                      alignment: Alignment.center,
                      child: const Icon(Icons.music_note_rounded, size: 64),
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.1),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TrackIdentity extends StatelessWidget {
  const _TrackIdentity({
    required this.controller,
    required this.track,
    required this.onArtistTap,
  });

  final MusicalyController controller;
  final Track track;
  final VoidCallback? onArtistTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                track.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                  height: 1.12,
                ),
              ),
              const SizedBox(height: 7),
              InkWell(
                onTap: onArtistTap,
                child: Text(
                  track.author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(
                      alpha: onArtistTap == null ? 0.62 : 0.84,
                    ),
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    decoration: onArtistTap != null
                        ? TextDecoration.underline
                        : TextDecoration.none,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        IconButton(
          tooltip: 'Favori',
          onPressed: () => controller.toggleFavorite(track),
          icon: Icon(
            controller.isFavorite(track)
                ? Icons.favorite_rounded
                : Icons.favorite_border_rounded,
            color: controller.isFavorite(track)
                ? AppColors.accent
                : Colors.white,
          ),
        ),
      ],
    );
  }
}

class _PlayerControls extends StatelessWidget {
  const _PlayerControls({required this.controller});

  final MusicalyController controller;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(
          tooltip: 'Karıştır',
          color: controller.shuffle ? AppColors.accent : Colors.white70,
          onPressed: () => controller.setShuffle(!controller.shuffle),
          icon: const Icon(Icons.shuffle_rounded, size: 26),
        ),
        IconButton(
          tooltip: 'Önceki',
          iconSize: 36,
          onPressed: controller.skipToPrevious,
          icon: const Icon(Icons.skip_previous_rounded),
        ),
        StreamBuilder<PlayerState>(
          stream: controller.playerStateStream,
          builder: (context, snap) {
            final playing = snap.data?.playing ?? false;
            return FilledButton(
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.all(18),
                minimumSize: const Size(66, 66),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: const CircleBorder(),
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.black,
                shadowColor: AppColors.accent,
                elevation: 0,
              ),
              onPressed: controller.togglePlayPause,
              child: Icon(
                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                size: 38,
                color: Colors.black,
              ),
            );
          },
        ),
        IconButton(
          tooltip: 'Sonraki',
          iconSize: 36,
          onPressed: controller.skipToNext,
          icon: const Icon(Icons.skip_next_rounded),
        ),
        IconButton(
          tooltip: 'Tekrar',
          color: controller.repeatMode == RepeatMode.off
              ? Colors.white70
              : AppColors.accent,
          onPressed: () {
            final next = switch (controller.repeatMode) {
              RepeatMode.off => RepeatMode.all,
              RepeatMode.all => RepeatMode.one,
              RepeatMode.one => RepeatMode.off,
            };
            controller.setRepeatMode(next);
          },
          icon: Icon(
            controller.repeatMode == RepeatMode.one
                ? Icons.repeat_one_rounded
                : Icons.repeat_rounded,
            size: 26,
          ),
        ),
      ],
    );
  }
}

class _SeekBar extends StatelessWidget {
  const _SeekBar({required this.controller});

  final MusicalyController controller;

  @override
  Widget build(BuildContext context) {
    final player = controller.player;
    return StreamBuilder<Duration>(
      stream: player.positionStream,
      initialData: Duration.zero,
      builder: (context, posSnap) {
        final pos = posSnap.data ?? Duration.zero;
        return StreamBuilder<Duration?>(
          stream: player.durationStream,
          initialData: player.duration,
          builder: (context, durSnap) {
            final dur = durSnap.data ?? Duration.zero;
            final totalMs = dur.inMilliseconds;
            final max = totalMs > 0 ? totalMs.toDouble() : 1.0;
            final value = pos.inMilliseconds
                .clamp(0, totalMs > 0 ? totalMs : 0)
                .toDouble();
            return Column(
              children: [
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3.5,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 5.5,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 14,
                    ),
                  ),
                  child: Slider(
                    value: value.clamp(0, max),
                    max: max,
                    activeColor: AppColors.accent,
                    inactiveColor: Colors.white24,
                    thumbColor: Colors.white,
                    onChanged: totalMs > 0
                        ? (v) {
                            player.seek(Duration(milliseconds: v.round()));
                          }
                        : null,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _fmt(pos),
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.72),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        _fmt(dur),
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.72),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  static String _fmt(Duration d) {
    if (d.isNegative) return '00:00';
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60);
    final mm = m.toString().padLeft(2, '0');
    final ss = s.toString().padLeft(2, '0');
    if (h > 0) {
      return '$h:$mm:$ss';
    }
    return '$mm:$ss';
  }
}
