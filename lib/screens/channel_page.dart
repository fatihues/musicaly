import 'dart:async';

import 'package:flutter/material.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import '../models/track.dart';
import '../state/musicaly_controller.dart';
import '../theme/app_theme.dart';

String _fmtDur(Duration? d) {
  if (d == null) return '';
  final m = d.inMinutes;
  final s = d.inSeconds.remainder(60);
  return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}

/// Kanal yüklemeleri listesi (popüler sıra).
class ChannelPage extends StatefulWidget {
  const ChannelPage({
    super.key,
    required this.controller,
    required this.channelId,
    required this.title,
  });

  final MusicalyController controller;
  final String channelId;
  final String title;

  @override
  State<ChannelPage> createState() => _ChannelPageState();
}

class _ChannelPageState extends State<ChannelPage> {
  Channel? _channel;
  List<Track> _videos = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final ch = await widget.controller.getChannel(widget.channelId);
      final vids = await widget.controller.getChannelPopularVideos(
        widget.channelId,
      );
      if (!mounted) return;
      setState(() {
        _channel = ch;
        _videos = vids;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_channel?.title ?? widget.title)),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.accent),
            )
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_error!, textAlign: TextAlign.center),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 120),
              itemCount: _videos.length,
              itemBuilder: (context, i) {
                final t = _videos[i];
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
                        width: 88,
                        height: 50,
                        fit: BoxFit.cover,
                        cacheWidth: 180,
                        errorBuilder: (_, _, _) => Container(
                          width: 88,
                          height: 50,
                          color: Colors.white10,
                        ),
                      ),
                    ),
                    title: Text(
                      t.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      _fmtDur(t.duration),
                      style: const TextStyle(fontSize: 12),
                    ),
                    onTap: () async {
                      try {
                        widget.controller.replaceQueueAndPlay(
                          _videos,
                          startIndex: i,
                        );
                        if (context.mounted) Navigator.of(context).pop();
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
