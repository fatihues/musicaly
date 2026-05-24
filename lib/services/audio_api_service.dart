import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../models/track.dart';

// Servis
class AudioApiService {
  AudioApiService({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 4),
              receiveTimeout: const Duration(seconds: 20),
              sendTimeout: const Duration(seconds: 4),
              responseType: ResponseType.json,
              headers: {
                'Accept': 'application/json',
                if (!kIsWeb) 'User-Agent': 'Musicaly/1.0',
              },
            ),
          );

  final Dio _dio;

  // Backend
  static const String _backendBase = String.fromEnvironment(
    'MUSICALY_AUDIO_API_BASE',
  );

  bool get hasConfiguredBackend => _backendBase.isNotEmpty;

  static const Duration _backendResolveTimeout = Duration(seconds: 22);
  static const Duration _backendStreamProbeTimeout = Duration(seconds: 10);

  // Sunucu
  static const List<String> _instances = [
    'https://pipedapi.kavin.rocks',
    'https://pipedapi.phoenix-inter.net',
    'https://api.piped.yt',
    'https://pipedapi.adminforge.de',
    'https://pipedapi.syncpundit.io',
    'https://pipedapi-libre.kavin.rocks',
  ];

  // Ses
  Future<List<Track>> searchTracks(String query, {int limit = 20}) async {
    if (_backendBase.isEmpty) {
      throw StateError('Backend arama adresi ayarli degil.');
    }
    final response = await _dio.get<Map<String, dynamic>>(
      '${_backendBase.replaceAll(RegExp(r"/+$"), '')}/search',
      queryParameters: {'q': query, 'limit': limit},
      options: Options(receiveTimeout: const Duration(seconds: 16)),
    );
    final raw = response.data?['tracks'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => Track.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  // Ses
  Future<String> fetchDirectAudioUrl(String videoId) async {
    Object? lastError;

    if (_backendBase.isNotEmpty) {
      if (kIsWeb) {
        return '${_backendBase.replaceAll(RegExp(r"/+$"), '')}/stream/$videoId';
      }
      final data = await _resolveWithBackend(videoId);
      final url = data['url']?.toString();
      if (url != null && url.isNotEmpty) {
        await _probeBackendStream(url);
        return url;
      }
      throw StateError('Backend stream URL dondurmedi.');
    }

    for (final instance in _instances) {
      try {
        final response = await _dio.get<Map<String, dynamic>>(
          '$instance/streams/$videoId',
        );
        final streams = _audioStreamsFrom(response.data);
        final best = _pickBestAudioStream(streams);
        final url = best?['url']?.toString();

        if (url != null && url.isNotEmpty) {
          return url;
        }

        lastError = StateError('$instance ses URL dondurmedi.');
      } catch (e) {
        lastError = e;
      }
    }

    throw StateError('Direkt ses linki alinamadi: $lastError');
  }

  // Hazirlik
  Future<void> prewarmDirectAudioUrl(String videoId) async {
    if (_backendBase.isEmpty) return;
    if (kIsWeb) return;
    final data = await _resolveWithBackend(videoId);
    final url = data['url']?.toString();
    if (url != null && url.isNotEmpty) {
      await _probeBackendStream(url);
    }
  }

  // Backend
  Future<Map<String, dynamic>> _resolveWithBackend(String videoId) async {
    final response = await _dio
        .get<Map<String, dynamic>>(
          '${_backendBase.replaceAll(RegExp(r"/+$"), '')}/resolve/$videoId',
          options: Options(
            receiveTimeout: const Duration(seconds: 20),
            sendTimeout: const Duration(seconds: 8),
          ),
        )
        .timeout(_backendResolveTimeout);
    return response.data ?? const <String, dynamic>{};
  }

  // Backend stream
  Future<void> _probeBackendStream(String url) async {
    final response = await _dio
        .get<ResponseBody>(
          url,
          options: Options(
            responseType: ResponseType.stream,
            headers: const {'Accept': '*/*', 'Range': 'bytes=0-0'},
            receiveTimeout: _backendStreamProbeTimeout,
            sendTimeout: const Duration(seconds: 5),
            validateStatus: (status) => status == 200 || status == 206,
          ),
        )
        .timeout(_backendStreamProbeTimeout);
    final body = response.data;
    if (body == null) return;
    try {
      await body.stream.first.timeout(const Duration(seconds: 6));
    } on StateError {
      // Some proxies can return headers with an empty body for tiny ranges.
    }
  }

  // Cevap
  List<Map<String, dynamic>> _audioStreamsFrom(Map<String, dynamic>? data) {
    final raw = data?['audioStreams'];
    if (raw is! List) return const [];

    return raw
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .where((item) => item['url']?.toString().isNotEmpty ?? false)
        .toList();
  }

  // Secim
  Map<String, dynamic>? _pickBestAudioStream(
    List<Map<String, dynamic>> streams,
  ) {
    final playable = streams.where(_isOptimizedAudioStream).toList();
    if (playable.isEmpty) return null;

    playable.sort((a, b) => _streamScore(b).compareTo(_streamScore(a)));
    return playable.first;
  }

  // Filtre
  bool _isOptimizedAudioStream(Map<String, dynamic> stream) {
    final format = stream['format']?.toString().toLowerCase() ?? '';
    final codec = stream['codec']?.toString().toLowerCase() ?? '';
    final mimeType = stream['mimeType']?.toString().toLowerCase() ?? '';

    return format.contains('m4a') ||
        format.contains('mp4') ||
        codec.contains('opus') ||
        mimeType.contains('audio/mp4') ||
        mimeType.contains('audio/webm');
  }

  // Puan
  int _streamScore(Map<String, dynamic> stream) {
    final format = stream['format']?.toString().toLowerCase() ?? '';
    final codec = stream['codec']?.toString().toLowerCase() ?? '';
    final bitrate = _asInt(stream['bitrate']);
    final contentLength = _asInt(stream['contentLength']);

    var score = bitrate;
    if (codec.contains('opus')) score += 40;
    if (format.contains('m4a') || format.contains('mp4')) score += 25;
    if (contentLength > 0) score += 5;
    return score;
  }

  // Donusum
  int _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }
}
