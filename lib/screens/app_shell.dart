import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../services/app_update_service.dart';
import '../state/musicaly_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/app_update_dialog.dart';
import 'full_player_sheet.dart';
import 'home_page.dart';
import 'library_page.dart';
import 'queue_sheet.dart';
import 'search_page.dart';
import 'search_results_page.dart';

/// Ana iskelet: sekmeler, alt gezinme, mini oynatıcı ve tam ekran oynatıcı.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.controller});

  final MusicalyController controller;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _tab = 0;
  String? _activeSearchQuery;
  final _homeSearchController = TextEditingController();
  final _tabSearchController = TextEditingController();
  final _updateService = AppUpdateService();
  bool _checkingForUpdate = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_checkForUpdate());
    });
  }

  @override
  void dispose() {
    _homeSearchController.dispose();
    _tabSearchController.dispose();
    super.dispose();
  }

  Future<void> _checkForUpdate() async {
    if (_checkingForUpdate || !_updateService.isConfigured) {
      return;
    }
    _checkingForUpdate = true;
    try {
      final update = await _updateService.checkForUpdate();
      if (!mounted || update == null) return;
      await showAppUpdateDialog(
        context,
        update: update,
        service: _updateService,
      );
    } catch (_) {
      // Otomatik kontrolde kullanıcıyı rahatsız etmiyoruz.
    } finally {
      _checkingForUpdate = false;
    }
  }

  void _openSearchResults(String q) {
    final query = q.trim();
    if (query.isEmpty) return;
    _tabSearchController.text = query;
    _tabSearchController.selection = TextSelection.collapsed(
      offset: query.length,
    );
    setState(() {
      _tab = 1;
      _activeSearchQuery = query;
    });
  }

  void _closeSearchResults() {
    setState(() => _activeSearchQuery = null);
  }

  Future<void> _openFullPlayer() async {
    final t = widget.controller.currentTrack;
    if (t == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => FullPlayerSheet(controller: widget.controller),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final hasTrack = c.currentTrack != null;
    final navH = 64.0 + bottomInset;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final miniH = hasTrack
        ? (76.0 + 16.0 * (textScale - 1.0).clamp(0.0, 0.6))
        : 0.0;
    final chrome = navH + miniH + 10;

    return Scaffold(
      extendBody: true,
      body: ColoredBox(
        color: AppColors.background,
        child: Stack(
          children: [
            Padding(
              padding: EdgeInsets.only(bottom: chrome),
              child: IndexedStack(
                index: _tab,
                children: [
                  HomePage(
                    controller: c,
                    searchController: _homeSearchController,
                    onSearchSubmit: _openSearchResults,
                  ),
                  _activeSearchQuery == null
                      ? SearchPage(
                          controller: c,
                          searchController: _tabSearchController,
                          onSearchSubmit: _openSearchResults,
                        )
                      : SearchResultsPage(
                          key: ValueKey(_activeSearchQuery),
                          controller: c,
                          initialQuery: _activeSearchQuery!,
                          embedded: true,
                          onBack: _closeSearchResults,
                        ),
                  LibraryPage(controller: c),
                ],
              ),
            ),
            if (hasTrack)
              Positioned(
                left: 0,
                right: 0,
                bottom: navH,
                height: miniH,
                child: _MiniPlayer(
                  controller: c,
                  onExpand: _openFullPlayer,
                  onQueue: () => showQueueSheet(context, c),
                ),
              ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _BottomNav(
                index: _tab,
                onChanged: (i) => setState(() => _tab = i),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({required this.index, required this.onChanged});

  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.navBar.withValues(alpha: 0.92),
            border: Border(
              top: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.32),
                blurRadius: 14,
                offset: const Offset(0, -6),
              ),
            ],
          ),
          child: Padding(
            padding: EdgeInsets.only(bottom: bottom),
            child: SizedBox(
              height: 64,
              child: Row(
                children: [
                  Expanded(
                    child: _NavItem(
                      icon: Icons.home_filled,
                      label: 'Ana sayfa',
                      selected: index == 0,
                      onTap: () => onChanged(0),
                    ),
                  ),
                  Expanded(
                    child: _NavItem(
                      icon: Icons.search_rounded,
                      label: 'Arama',
                      selected: index == 1,
                      onTap: () => onChanged(1),
                    ),
                  ),
                  Expanded(
                    child: _NavItem(
                      icon: Icons.library_music_rounded,
                      label: 'Kitaplık',
                      selected: index == 2,
                      onTap: () => onChanged(2),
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

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.accent : AppColors.textSecondary;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: selected ? 24 : 0,
              height: 3,
              margin: const EdgeInsets.only(bottom: 6),
              decoration: BoxDecoration(
                color: AppColors.accent,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            Icon(icon, color: color, size: 25),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniPlayer extends StatelessWidget {
  const _MiniPlayer({
    required this.controller,
    required this.onExpand,
    required this.onQueue,
  });

  final MusicalyController controller;
  final VoidCallback onExpand;
  final VoidCallback onQueue;

  @override
  Widget build(BuildContext context) {
    final track = controller.currentTrack!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 7),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: AppRadii.card,
          onTap: onExpand,
          onLongPress: onQueue,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.surfaceElevated.withValues(alpha: 0.96),
              borderRadius: AppRadii.card,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.08),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.28),
                  blurRadius: 12,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _MiniProgress(controller: controller),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 6, 6),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Image.network(
                          key: ValueKey('mini-art-${track.source}-${track.id}'),
                          track.thumbnailUrl(lowRes: true),
                          width: 50,
                          height: 50,
                          fit: BoxFit.cover,
                          cacheWidth: 104,
                          errorBuilder: (context, error, stackTrace) =>
                              const ColoredBox(
                                color: AppColors.surfacePressed,
                                child: SizedBox(
                                  width: 50,
                                  height: 50,
                                  child: Icon(Icons.music_note_rounded),
                                ),
                              ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              track.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              track.author,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Favori',
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(
                          minWidth: 36,
                          minHeight: 40,
                        ),
                        padding: EdgeInsets.zero,
                        color: controller.isFavorite(track)
                            ? AppColors.accent
                            : Colors.white70,
                        onPressed: () => controller.toggleFavorite(track),
                        icon: Icon(
                          controller.isFavorite(track)
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          size: 23,
                        ),
                      ),
                      StreamBuilder<PlayerState>(
                        stream: controller.playerStateStream,
                        builder: (context, snap) {
                          final playing = snap.data?.playing ?? false;
                          return IconButton.filled(
                            tooltip: playing ? 'Duraklat' : 'Çal',
                            constraints: const BoxConstraints(
                              minWidth: 40,
                              minHeight: 40,
                            ),
                            padding: EdgeInsets.zero,
                            style: IconButton.styleFrom(
                              backgroundColor: AppColors.accent,
                              foregroundColor: Colors.black,
                              elevation: 0,
                            ),
                            onPressed: controller.togglePlayPause,
                            icon: Icon(
                              playing
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 25,
                            ),
                          );
                        },
                      ),
                      IconButton(
                        tooltip: 'Kuyruk',
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(
                          minWidth: 34,
                          minHeight: 40,
                        ),
                        padding: EdgeInsets.zero,
                        color: Colors.white70,
                        onPressed: onQueue,
                        icon: const Icon(Icons.queue_music_rounded, size: 22),
                      ),
                    ],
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

class _MiniProgress extends StatelessWidget {
  const _MiniProgress({required this.controller});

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
            final dur = durSnap.data;
            final total = dur?.inMilliseconds ?? 0;
            final value = total > 0
                ? (pos.inMilliseconds / total).clamp(0.0, 1.0)
                : null;
            return ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(8),
              ),
              child: LinearProgressIndicator(
                minHeight: 3,
                value: value,
                backgroundColor: Colors.white.withValues(alpha: 0.08),
                color: AppColors.accent,
              ),
            );
          },
        );
      },
    );
  }
}
