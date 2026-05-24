import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import '../services/audio_api_service.dart';

// Oynatici
class MusicalyPlayerController {
  MusicalyPlayerController({AudioPlayer? player, AudioApiService? apiService})
    : _player = player ?? AudioPlayer(),
      _apiService = apiService ?? AudioApiService();

  final AudioPlayer _player;
  final AudioApiService _apiService;

  // Durum
  Stream<PlayerState> get playerStateStream => _player.playerStateStream;

  // Sure
  Stream<Duration> get positionStream => _player.positionStream;

  // Sure
  Stream<Duration?> get durationStream => _player.durationStream;

  // Oynatma
  Future<void> startPlayback({
    required String videoId,
    required String songTitle,
    required String artistName,
    required String coverImageUrl,
  }) async {
    await _player.stop();

    final audioUrl = await _apiService.fetchDirectAudioUrl(videoId);
    final source = await _buildCachingSource(
      videoId: videoId,
      audioUrl: Uri.parse(audioUrl),
      songTitle: songTitle,
      artistName: artistName,
      coverImageUrl: coverImageUrl,
    );

    await _player.setAudioSource(source, preload: true);
    await _player.play();
  }

  // Kaynak
  Future<AudioSource> _buildCachingSource({
    required String videoId,
    required Uri audioUrl,
    required String songTitle,
    required String artistName,
    required String coverImageUrl,
  }) async {
    final cacheFile = await _cacheFileFor(videoId);
    final mediaItem = MediaItem(
      id: videoId,
      title: songTitle,
      artist: artistName,
      artUri: Uri.tryParse(coverImageUrl),
    );

    // Oynatma
    // ignore: experimental_member_use
    return LockCachingAudioSource(
      audioUrl,
      cacheFile: cacheFile,
      tag: mediaItem,
    );
  }

  // Durdur
  Future<void> togglePlayPause() async {
    if (_player.playing) {
      await _player.pause();
    } else {
      await _player.play();
    }
  }

  // Konum
  Future<void> seekTo(Duration position) => _player.seek(position);

  // Kayit
  Future<File> _cacheFileFor(String videoId) async {
    final baseDir = await getTemporaryDirectory();
    final cacheDir = Directory('${baseDir.path}${Platform.pathSeparator}audio');
    if (!await cacheDir.exists()) {
      await cacheDir.create(recursive: true);
    }

    return File(
      '${cacheDir.path}${Platform.pathSeparator}${_safeFileName(videoId)}.audio',
    );
  }

  // Isim
  String _safeFileName(String value) {
    final safe = value.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
    return safe.isEmpty ? 'musicaly_track' : safe;
  }

  // Temizlik
  Future<void> dispose() => _player.dispose();
}
