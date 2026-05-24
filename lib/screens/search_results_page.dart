import 'dart:async';

import 'package:flutter/material.dart';

import '../models/search_filters.dart';
import '../models/track.dart';
import '../state/musicaly_controller.dart';
import '../theme/app_theme.dart';
import 'channel_page.dart';

class SearchResultsPage extends StatefulWidget {
  const SearchResultsPage({
    super.key,
    required this.controller,
    required this.initialQuery,
    this.embedded = false,
    this.onBack,
  });

  final MusicalyController controller;
  final String initialQuery;
  final bool embedded;
  final VoidCallback? onBack;

  @override
  State<SearchResultsPage> createState() => _SearchResultsPageState();
}

class _SearchResultsPageState extends State<SearchResultsPage> {
  late final TextEditingController _q;
  List<Track>? _results;
  bool _loading = true;
  String? _error;
  SearchFilters _filters = const SearchFilters();
  int _searchGeneration = 0;

  @override
  void initState() {
    super.initState();
    _q = TextEditingController(text: widget.initialQuery);
    _q.addListener(_onQueryChanged);
    unawaited(_runSearch(widget.initialQuery, recordHistory: true));
  }

  @override
  void didUpdateWidget(covariant SearchResultsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialQuery != oldWidget.initialQuery) {
      _q.text = widget.initialQuery;
      _q.selection = TextSelection.collapsed(offset: _q.text.length);
      unawaited(_runSearch(widget.initialQuery, recordHistory: true));
    }
  }

  @override
  void dispose() {
    _q.removeListener(_onQueryChanged);
    _q.dispose();
    super.dispose();
  }

  void _onQueryChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _runSearch(String query, {bool recordHistory = false}) async {
    final clean = query.trim();
    if (clean.isEmpty) return;
    final generation = ++_searchGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.controller.searchTracks(
        clean,
        filters: _filters,
        recordHistory: recordHistory,
        includeSoundCloud: false,
      );
      if (!mounted || generation != _searchGeneration) return;
      setState(() {
        _results = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || generation != _searchGeneration) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _showTrackMenu(BuildContext context, Track t, int index) {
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
                unawaited(_playFromResults(index));
              },
            ),
            ListTile(
              leading: const Icon(Icons.playlist_add_rounded),
              title: const Text('Sıraya ekle'),
              onTap: () {
                Navigator.pop(ctx);
                unawaited(widget.controller.addToQueueEnd(t));
              },
            ),
            ListTile(
              leading: const Icon(Icons.add_to_queue_rounded),
              title: const Text('Sıradaki olarak ekle'),
              onTap: () {
                Navigator.pop(ctx);
                unawaited(widget.controller.addToQueueNext(t));
              },
            ),
            ListTile(
              leading: const Icon(Icons.playlist_add_check_rounded),
              title: const Text('Çalma listesine...'),
              onTap: () {
                Navigator.pop(ctx);
                _pickPlaylist(context, t);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _pickPlaylist(BuildContext context, Track t) {
    final lists = widget.controller.userPlaylists();
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: lists.isEmpty
            ? const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Önce Kitaplık > Listeler bölümünden liste oluştur.',
                ),
              )
            : ListView(
                shrinkWrap: true,
                children: [
                  for (final p in lists)
                    ListTile(
                      title: Text(p.name),
                      onTap: () async {
                        await widget.controller.addTrackToPlaylist(p.id, t);
                        if (context.mounted) Navigator.pop(ctx);
                      },
                    ),
                ],
              ),
      ),
    );
  }

  Future<void> _playFromResults(int index) async {
    try {
      final list = _results ?? [];
      if (index < 0 || index >= list.length) return;
      widget.controller.replaceQueueAndPlayShuffledAfter(
        list,
        startIndex: index,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Çalınamadı: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = Column(
      children: [
        if (widget.embedded)
          Padding(
            padding: EdgeInsets.fromLTRB(
              8,
              MediaQuery.paddingOf(context).top + 4,
              16,
              0,
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Geri',
                  onPressed: widget.onBack,
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                const Expanded(
                  child: Text(
                    'Arama',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          child: TextField(
            controller: _q,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Şarkı ara...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_q.text.trim().isNotEmpty)
                    IconButton(
                      tooltip: 'Temizle',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => setState(_q.clear),
                    ),
                  IconButton(
                    tooltip: 'Ara',
                    icon: const Icon(Icons.arrow_forward_rounded),
                    onPressed: () =>
                        unawaited(_runSearch(_q.text, recordHistory: true)),
                  ),
                  const SizedBox(width: 6),
                ],
              ),
            ),
            onSubmitted: (q) => unawaited(_runSearch(q, recordHistory: true)),
          ),
        ),
        _FilterBar(
          filters: _filters,
          onChanged: (next) {
            setState(() => _filters = next);
            unawaited(_runSearch(_q.text));
          },
        ),
        Expanded(child: _buildBody(context)),
      ],
    );

    if (widget.embedded) {
      return content;
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Arama')),
      body: content,
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading && _results == null) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.accent),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _error!,
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white.withValues(alpha: 0.6)),
          ),
        ),
      );
    }
    final list = _results ?? [];
    if (list.isEmpty) {
      return const Center(child: Text('Sonuç bulunamadı.'));
    }
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        return Stack(
          children: [
            ListView.separated(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 24),
              itemCount: list.length,
              separatorBuilder: (context, index) =>
                  Divider(height: 1, indent: 76, color: AppColors.border),
              itemBuilder: (context, i) {
                final t = list[i];
                final fav = widget.controller.isFavorite(t);
                final isPlaying = widget.controller.currentTrack == t;
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  tileColor: isPlaying
                      ? AppColors.accent.withValues(alpha: 0.08)
                      : Colors.transparent,
                  shape: RoundedRectangleBorder(borderRadius: AppRadii.card),
                  leading: Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.network(
                          t.thumbnailUrl(lowRes: true),
                          width: 54,
                          height: 54,
                          fit: BoxFit.cover,
                          cacheWidth: 108,
                          errorBuilder: (context, error, stackTrace) =>
                              Container(
                                width: 54,
                                height: 54,
                                color: Colors.white10,
                              ),
                        ),
                      ),
                      if (isPlaying)
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.5),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.graphic_eq_rounded,
                              color: AppColors.accent,
                              size: 22,
                            ),
                          ),
                        ),
                    ],
                  ),
                  title: Text(
                    t.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isPlaying ? AppColors.accent : Colors.white,
                      fontWeight: isPlaying ? FontWeight.w800 : FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: InkWell(
                    onTap: t.channelId == null
                        ? null
                        : () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => ChannelPage(
                                  controller: widget.controller,
                                  channelId: t.channelId!,
                                  title: t.author,
                                ),
                              ),
                            );
                          },
                    child: Text(
                      isPlaying ? 'Çalıyor • ${t.author}' : t.author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isPlaying || t.channelId != null
                            ? AppColors.accent
                            : Colors.white.withValues(alpha: 0.5),
                        fontSize: 12,
                        decoration: t.channelId != null && !isPlaying
                            ? TextDecoration.underline
                            : null,
                      ),
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: widget.controller.isDownloaded(t)
                            ? 'Cihazda'
                            : 'İndir',
                        icon: Icon(
                          widget.controller.isDownloaded(t)
                              ? Icons.download_done_rounded
                              : Icons.download_rounded,
                        ),
                        onPressed: () async {
                          try {
                            await widget.controller.downloadTrack(t);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Şarkı cihaza indirildi'),
                                ),
                              );
                            }
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('İndirme başarısız: $e'),
                                ),
                              );
                            }
                          }
                        },
                      ),
                      IconButton(
                        tooltip: 'Favori',
                        icon: Icon(
                          fav
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          color: fav ? AppColors.accent : null,
                        ),
                        onPressed: () => widget.controller.toggleFavorite(t),
                      ),
                    ],
                  ),
                  onTap: () => unawaited(_playFromResults(i)),
                  onLongPress: () => _showTrackMenu(context, t, i),
                );
              },
            ),
            if (_loading)
              const Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: LinearProgressIndicator(minHeight: 2),
              ),
          ],
        );
      },
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({required this.filters, required this.onChanged});

  final SearchFilters filters;
  final ValueChanged<SearchFilters> onChanged;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: Row(
        children: [
          FilterChip(
            label: const Text('Canlı dışla'),
            selected: filters.excludeLive,
            onSelected: (v) => onChanged(filters.copyWith(excludeLive: v)),
          ),
          const SizedBox(width: 8),
          FilterChip(
            label: const Text('Müzik'),
            selected: filters.musicOnly,
            onSelected: (v) => onChanged(filters.copyWith(musicOnly: v)),
          ),
          const SizedBox(width: 8),
          FilterChip(
            label: const Text('>= 2 dk'),
            selected: filters.minDuration != null,
            onSelected: (v) => onChanged(
              filters.copyWith(
                minDuration: v ? const Duration(minutes: 2) : null,
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilterChip(
            label: const Text('<= 20 dk'),
            selected: filters.maxDuration != null,
            onSelected: (v) => onChanged(
              filters.copyWith(
                maxDuration: v ? const Duration(minutes: 20) : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
