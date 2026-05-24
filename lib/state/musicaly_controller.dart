// Kontrol
import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Color, HSVColor;
import 'package:flutter/scheduler.dart';
import 'package:flutter_downloader/flutter_downloader.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import '../models/playback_history_entry.dart';
import '../models/search_filters.dart';
import '../models/track.dart';
import '../models/user_playlist.dart';
import '../services/audio_api_service.dart';
import 'search_cache.dart';

const _kSearchHistoryKey = 'search_history';
const _kFavoritesKey = 'favorites';
const _kRecentlyPlayedKey = 'recently_played';
const _kPopularJsonKey = 'popular_cache_json';
const _kPopularTsKey = 'popular_cache_ts';
const _kTrendJsonKey = 'trend_cache_json';
const _kTrendTsKey = 'trend_cache_ts';
const _kPlaybackHistoryKey = 'playback_history_v1';
const _kQueueJsonKey = 'queue_tracks_v1';
const _kQueueIndexKey = 'queue_index_v1';
const _kRepeatModeKey = 'repeat_mode_v1';
const _kShuffleKey = 'shuffle_v1';
const _kPlaylistsKey = 'user_playlists_v1';
const _kSettingsKey = 'app_settings_v1';
const _kRadioActiveKey = 'radio_active_v1';
const _kOfflineTracksKey = 'offline_tracks_v1';
const _kOfflineQueueKey = 'offline_download_queue_v1';
const _kPreferenceSignalsKey = 'preference_signals_v1';

const _popularCacheTtl = Duration(hours: 6);
const _trendCacheTtl = Duration(hours: 4);
const _audioCacheMaxFiles = 40;
const _audioCacheMaxBytes = 350 * 1024 * 1024;
const _candidateFailureTtl = Duration(minutes: 10);
const _candidateFailureMax = 96;
const _playbackAttemptLimit = 12;

/// Mobil Chrome / YouTube ile uyumlu UA (googlevideo + Innertube).
const _kYoutubeUserAgent =
    'Mozilla/5.0 (Linux; Android 13; SM-G991B) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Mobile Safari/537.36';

const Map<String, String> _kYoutubeStreamHeaders = {
  'Referer': 'https://www.youtube.com/',
  'Origin': 'https://www.youtube.com',
  'Accept': '*/*',
  'Accept-Language': 'en-US,en;q=0.9,tr;q=0.8',
  'Connection': 'keep-alive',
};

// Durum
final class _MusicalyYoutubeHttpClient extends YoutubeHttpClient {
  _MusicalyYoutubeHttpClient() : super();

  @override
  // Islem
  Map<String, String> get headers => {
    for (final e in YoutubeHttpClient.defaultHeaders.entries)
      if (e.key.toLowerCase() != 'user-agent' &&
          e.key.toLowerCase() != 'accept-language')
        e.key: e.value,
    'user-agent': _kYoutubeUserAgent,
    'accept-language': 'en-US,en;q=0.9,tr;q=0.8',
  };
}

// Tip
typedef _PlaybackCandidate = ({Uri url, String label});
// Tip
typedef _ManifestAttempt = ({
  List<YoutubeApiClient>? clients,
  bool requireWatchPage,
});

// Durum
final class _CachedManifest {
  _CachedManifest(this.manifest, this.fetchedAt);
  final StreamManifest manifest;
  final DateTime fetchedAt;
}

// Durum
final class _CachedPlaybackCandidates {
  _CachedPlaybackCandidates(this.candidates, this.fetchedAt);
  final List<_PlaybackCandidate> candidates;
  final DateTime fetchedAt;
}

// Secenek
enum RepeatMode { off, all, one }

// Secenek
enum StreamQualityPreference { high, medium, low }

// Secenek
enum OfflineQualityPreference { high, medium, low }

// Indirme
enum OfflineDownloadState { queued, downloading, done, failed }

// Indirme
final class OfflineDownloadJob {
  const OfflineDownloadJob({
    required this.track,
    required this.queuedAt,
    required this.state,
    this.error,
  });

  final Track track;
  final DateTime queuedAt;
  final OfflineDownloadState state;
  final String? error;

  OfflineDownloadJob copyWith({
    Track? track,
    DateTime? queuedAt,
    OfflineDownloadState? state,
    String? error,
  }) {
    return OfflineDownloadJob(
      track: track ?? this.track,
      queuedAt: queuedAt ?? this.queuedAt,
      state: state ?? this.state,
      error: error,
    );
  }

  Map<String, dynamic> toJson() => {
    'track': track.toJson(),
    'queuedAt': queuedAt.millisecondsSinceEpoch,
    'state': state.name,
    'error': error,
  };

  factory OfflineDownloadJob.fromJson(Map<String, dynamic> json) {
    return OfflineDownloadJob(
      track: Track.fromJson(Map<String, dynamic>.from(json['track'] as Map)),
      queuedAt: DateTime.fromMillisecondsSinceEpoch(
        (json['queuedAt'] as num?)?.toInt() ?? 0,
      ),
      state: OfflineDownloadState.values.firstWhere(
        (s) => s.name == json['state'],
        orElse: () => OfflineDownloadState.queued,
      ),
      error: json['error'] as String?,
    );
  }
}

// Indirme
final class OfflineStorageSummary {
  const OfflineStorageSummary({
    required this.trackCount,
    required this.bytes,
  });

  final int trackCount;
  final int bytes;

  String get displaySize {
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
    }
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '$bytes B';
  }
}

// Indirme
final class OfflineTrack {
  const OfflineTrack({
    required this.track,
    required this.path,
    required this.savedAt,
    required this.bytes,
  });

  final Track track;
  final String path;
  final DateTime savedAt;
  final int bytes;

  Map<String, dynamic> toJson() => {
    'track': track.toJson(),
    'path': path,
    'savedAt': savedAt.millisecondsSinceEpoch,
    'bytes': bytes,
  };

  factory OfflineTrack.fromJson(Map<String, dynamic> json) {
    return OfflineTrack(
      track: Track.fromJson(json['track'] as Map<String, dynamic>),
      path: json['path'] as String,
      savedAt: DateTime.fromMillisecondsSinceEpoch(json['savedAt'] as int),
      bytes: (json['bytes'] as num?)?.toInt() ?? 0,
    );
  }
}

// Durum
/// Uygulama durumu: arama, kuyruk, oynatıcı, Hive.
class MusicalyController extends ChangeNotifier {
  MusicalyController()
    : _player = AudioPlayer(
        userAgent: _kYoutubeUserAgent,
        useProxyForRequestHeaders: true,
        audioLoadConfiguration: const AudioLoadConfiguration(
          androidLoadControl: AndroidLoadControl(
            minBufferDuration: Duration(seconds: 2),
            maxBufferDuration: Duration(seconds: 12),
            bufferForPlaybackDuration: Duration(milliseconds: 150),
            bufferForPlaybackAfterRebufferDuration: Duration(seconds: 1),
          ),
        ),
      ),
      _yt = YoutubeExplode(httpClient: _MusicalyYoutubeHttpClient()) {
    _playerStateSub = _player.playerStateStream.listen(
      (_) => _scheduleNotifyListeners(),
    );
    _completedSub = _player.processingStateStream.listen(_onProcessingState);
    _positionSub = _player.positionStream.listen(_onPositionTick);
    _currentIndexSub = _player.currentIndexStream.listen(
      _onPlayerCurrentIndexChanged,
    );
    _searchCache = SearchResultCache();
  }

  final YoutubeExplode _yt;
  final AudioApiService _audioApiService = AudioApiService();
  final Dio _downloadDio = Dio();
  StreamSubscription<PlayerState>? _playerStateSub;
  StreamSubscription<ProcessingState>? _completedSub;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<int?>? _currentIndexSub;
  StreamSubscription<dynamic>? _connectivitySub;
  bool _disposed = false;
  bool _homeFeedsStarted = false;
  bool _notifyQueued = false;
  Timer? _prewarmTimer;
  String? _soundCloudClientId;
  DateTime? _soundCloudClientIdFetchedAt;

  late final Box<dynamic> _box;
  late SearchResultCache _searchCache;
  final AudioPlayer _player;

  Track? _current;
  List<Track> _popular = [];
  bool _popularLoading = false;
  String? _lastError;

  List<Track> _forYou = [];
  bool _forYouLoading = false;

  List<Track> _mix = [];
  bool _mixLoading = false;

  List<Track> _trending = [];
  bool _trendingLoading = false;

  int _playGeneration = 0;

  List<Track> _queue = [];
  int _queueIndex = 0;
  RepeatMode _repeatMode = RepeatMode.off;
  bool _shuffle = false;
  bool _radioActive = false;

  DateTime? _sleepUntil;
  Timer? _sleepTicker;

  int _crossfadeMs = 0;

  double _playbackSpeed = 1.0;

  double _textScale = 1.0;
  StreamQualityPreference _streamQuality = StreamQualityPreference.low;
  OfflineQualityPreference _offlineQuality = OfflineQualityPreference.medium;
  int _searchCacheTtlMin = 20;
  int _searchCacheMaxEntries = 32;
  bool _wifiAutoDownload = false;
  bool _paletteFromThumb = true;
  Color? _dynamicSeedColor;
  List<OfflineDownloadJob> _downloadQueue = [];
  bool _downloadQueueRunning = false;
  Track? _activeDownloadTrack;
  String? _downloadQueueMessage;
  Map<String, int> _preferenceSignals = {};

  // Arama
  int get searchCacheTtlMinutes => _searchCacheTtlMin;
  // Arama
  int get searchCacheMaxEntriesPublic => _searchCacheMaxEntries;

  final Set<String> _wifiDlQueued = {};

  static const _manifestCacheTtl = Duration(minutes: 2);
  static const _manifestCacheMax = 48;
  static const _candidateCacheTtl = Duration(minutes: 2);
  static const _candidateCacheMax = 48;
  final LinkedHashMap<String, _CachedManifest> _manifestLru = LinkedHashMap();
  final Map<String, Future<StreamManifest>> _manifestInflight = {};
  final LinkedHashMap<String, _CachedPlaybackCandidates> _candidateLru =
      LinkedHashMap();
  final Map<String, Future<List<_PlaybackCandidate>>> _candidateInflight = {};
  final LinkedHashMap<String, DateTime> _candidateFailures = LinkedHashMap();
  final Set<String> _prewarmRunning = {};
  int _prewarmInFlight = 0;
  int _sourceWindowStartQueueIndex = 0;
  int _sourceWindowLength = 1;
  List<int> _sourceWindowQueueIndices = const [];

  // Islem
  Track? get currentTrack => _current;
  // Oynatma
  List<Track> get queue => List.unmodifiable(_queue);
  // Oynatma
  int get queueIndex => _queueIndex;
  RepeatMode get repeatMode => _repeatMode;
  // Islem
  bool get shuffle => _shuffle;
  // Islem
  bool get radioActive => _radioActive;

  // Liste
  List<Track> get popular => List.unmodifiable(_popular);
  // Yukleme
  bool get popularLoading => _popularLoading;
  String? get lastError => _lastError;

  // Islem
  void clearLastError() {
    _lastError = null;
    _scheduleNotifyListeners();
  }

  // Liste
  List<Track> get forYou => List.unmodifiable(_forYou);
  // Yukleme
  bool get forYouLoading => _forYouLoading;
  // Liste
  List<Track> get mix => List.unmodifiable(_mix);
  // Yukleme
  bool get mixLoading => _mixLoading;
  // Liste
  List<Track> get trending => List.unmodifiable(_trending);
  // Yukleme
  bool get trendingLoading => _trendingLoading;

  DateTime? get sleepUntil => _sleepUntil;
  // Oynatma
  double get playbackSpeed => _playbackSpeed;
  // Islem
  double get textScale => _textScale;
  StreamQualityPreference get streamQuality => _streamQuality;
  // Indirme
  OfflineQualityPreference get offlineQuality => _offlineQuality;
  // Islem
  int get crossfadeMs => _crossfadeMs;
  // Indirme
  bool get wifiAutoDownload => _wifiAutoDownload;
  // Indirme
  bool get downloadQueueRunning => _downloadQueueRunning;
  // Indirme
  Track? get activeDownloadTrack => _activeDownloadTrack;
  // Indirme
  String? get downloadQueueMessage => _downloadQueueMessage;
  // Indirme
  List<OfflineDownloadJob> get downloadQueue =>
      List.unmodifiable(_downloadQueue);
  // Islem
  bool get paletteFromThumb => _paletteFromThumb;
  Color? get dynamicSeedColor => _dynamicSeedColor;
  // Indirme
  bool isDownloaded(Track track) => _offlineEntryFor(track) != null;

  // Oynatma
  AudioPlayer get player => _player;
  // Oynatma
  Stream<PlayerState> get playerStateStream => _player.playerStateStream;
  // Islem
  Stream<ProcessingState> get processingStateStream =>
      _player.processingStateStream;

  // Liste
  void _scheduleNotifyListeners() {
    if (_disposed || _notifyQueued) return;
    _notifyQueued = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _notifyQueued = false;
      if (!_disposed) notifyListeners();
    });
  }

  // Kayit
  Future<void> initHive() async {
    await Hive.initFlutter();
    _box = await Hive.openBox<dynamic>('musicaly');
    _hydrateQueueFromBox();
    _hydrateDownloadQueueFromBox();
    _hydratePreferenceSignalsFromBox();
    _loadSettingsFromBox();
    _searchCache = SearchResultCache(
      maxEntries: _searchCacheMaxEntries,
      ttl: Duration(minutes: _searchCacheTtlMin),
    );
    _radioActive = _box.get(_kRadioActiveKey) as bool? ?? false;
  }

  // Islem
  void startBackgroundServices() {
    if (_downloadQueue.isNotEmpty) {
      unawaited(_pumpDownloadQueue());
    }
    _connectivitySub ??= Connectivity().onConnectivityChanged.listen((
      dynamic results,
    ) {
      final list = results is List<ConnectivityResult>
          ? results
          : <ConnectivityResult>[results as ConnectivityResult];
      final wifi =
          list.contains(ConnectivityResult.wifi) ||
          list.contains(ConnectivityResult.ethernet);
      if (wifi && _wifiAutoDownload) {
        unawaited(_wifiAutoDownloadTick());
      }
    });
  }

  // Kayit
  void _loadSettingsFromBox() {
    try {
      final raw = _box.get(_kSettingsKey) as String?;
      if (raw == null || raw.isEmpty) return;
      final m = jsonDecode(raw) as Map<String, dynamic>;
      _textScale = (m['textScale'] as num?)?.toDouble() ?? 1.0;
      _textScale = _textScale.clamp(0.85, 1.35);
      _searchCacheTtlMin = (m['searchCacheTtlMin'] as num?)?.toInt() ?? 20;
      _searchCacheMaxEntries =
          (m['searchCacheMaxEntries'] as num?)?.toInt() ?? 32;
      final q = m['streamQuality'] as String?;
      _streamQuality = switch (q) {
        'high' => StreamQualityPreference.high,
        'medium' => StreamQualityPreference.medium,
        'low' => StreamQualityPreference.low,
        _ => StreamQualityPreference.low,
      };
      final oq = m['offlineQuality'] as String?;
      _offlineQuality = switch (oq) {
        'high' => OfflineQualityPreference.high,
        'medium' => OfflineQualityPreference.medium,
        'low' => OfflineQualityPreference.low,
        _ => OfflineQualityPreference.medium,
      };
      _crossfadeMs = (m['crossfadeMs'] as num?)?.toInt() ?? 0;
      _crossfadeMs = _crossfadeMs.clamp(0, 2000);
      _wifiAutoDownload = m['wifiAutoDownload'] as bool? ?? false;
      _paletteFromThumb = m['paletteFromThumb'] as bool? ?? true;
      _playbackSpeed = (m['playbackSpeed'] as num?)?.toDouble() ?? 1.0;
      _playbackSpeed = _playbackSpeed.clamp(0.75, 1.5);
    } catch (_) {}
  }

  // Kayit
  Future<void> saveSettings() async {
    final m = <String, dynamic>{
      'textScale': _textScale,
      'searchCacheTtlMin': _searchCacheTtlMin,
      'searchCacheMaxEntries': _searchCacheMaxEntries,
      'streamQuality': switch (_streamQuality) {
        StreamQualityPreference.high => 'high',
        StreamQualityPreference.medium => 'medium',
        StreamQualityPreference.low => 'low',
      },
      'offlineQuality': switch (_offlineQuality) {
        OfflineQualityPreference.high => 'high',
        OfflineQualityPreference.medium => 'medium',
        OfflineQualityPreference.low => 'low',
      },
      'crossfadeMs': _crossfadeMs,
      'wifiAutoDownload': _wifiAutoDownload,
      'paletteFromThumb': _paletteFromThumb,
      'playbackSpeed': _playbackSpeed,
    };
    await _box.put(_kSettingsKey, jsonEncode(m));
    _searchCache = SearchResultCache(
      maxEntries: _searchCacheMaxEntries,
      ttl: Duration(minutes: _searchCacheTtlMin),
    );
    _scheduleNotifyListeners();
  }

  // Ayar
  Future<void> setTextScale(double v) async {
    _textScale = v.clamp(0.85, 1.35);
    await saveSettings();
  }

  // Ayar
  Future<void> setStreamQuality(StreamQualityPreference q) async {
    _streamQuality = q;
    _candidateLru.clear();
    _candidateInflight.clear();
    await saveSettings();
  }

  // Indirme
  Future<void> setOfflineQuality(OfflineQualityPreference q) async {
    _offlineQuality = q;
    await saveSettings();
  }

  // Ayar
  Future<void> setCrossfadeMs(int ms) async {
    _crossfadeMs = ms.clamp(0, 2000);
    await saveSettings();
  }

  // Indirme
  Future<void> setWifiAutoDownload(bool v) async {
    _wifiAutoDownload = v;
    await saveSettings();
    if (v) {
      unawaited(_wifiAutoDownloadTick());
    }
  }

  // Ayar
  Future<void> setPaletteFromThumb(bool v) async {
    _paletteFromThumb = v;
    await saveSettings();
  }

  // Arama
  Future<void> setSearchCachePolicy({int? ttlMin, int? maxEntries}) async {
    if (ttlMin != null) _searchCacheTtlMin = ttlMin.clamp(5, 120);
    if (maxEntries != null) _searchCacheMaxEntries = maxEntries.clamp(8, 128);
    await saveSettings();
  }

  // Ayar
  void setDynamicSeedColor(Color? c) {
    _dynamicSeedColor = c;
    _scheduleNotifyListeners();
  }

  // Islem
  Future<void> updateDynamicColorFromTrack(Track? t) async {
    if (!_paletteFromThumb || t == null) {
      setDynamicSeedColor(null);
      return;
    }
    final h = t.id.hashCode.abs() % 360;
    setDynamicSeedColor(
      HSVColor.fromAHSV(1, h.toDouble(), 0.55, 0.95).toColor(),
    );
  }

  // Oynatma
  Future<void> configureAudioSession() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
    await _syncPlayerLoopMode();
  }

  // Oynatma
  void _hydrateQueueFromBox() {
    try {
      final raw = _box.get(_kQueueJsonKey) as String?;
      final idx = _box.get(_kQueueIndexKey) as int? ?? 0;
      final rm = _box.get(_kRepeatModeKey) as String?;
      _shuffle = _box.get(_kShuffleKey) as bool? ?? false;
      if (rm == 'all') {
        _repeatMode = RepeatMode.all;
      } else if (rm == 'one') {
        _repeatMode = RepeatMode.one;
      } else {
        _repeatMode = RepeatMode.off;
      }
      if (raw == null || raw.isEmpty) {
        _queue = [];
        _queueIndex = 0;
        return;
      }
      final list = jsonDecode(raw) as List<dynamic>;
      _queue = list
          .map((e) => Track.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      _queueIndex = idx.clamp(0, math.max(0, _queue.length - 1));
    } catch (_) {
      _queue = [];
      _queueIndex = 0;
    }
  }

  // Oynatma
  Future<void> _persistQueue() async {
    try {
      await _box.put(
        _kQueueJsonKey,
        jsonEncode(_queue.map((e) => e.toJson()).toList()),
      );
      await _box.put(_kQueueIndexKey, _queueIndex);
      await _box.put(_kRepeatModeKey, switch (_repeatMode) {
        RepeatMode.off => 'off',
        RepeatMode.all => 'all',
        RepeatMode.one => 'one',
      });
      await _box.put(_kShuffleKey, _shuffle);
      await _box.put(_kRadioActiveKey, _radioActive);
    } catch (_) {}
  }

  // Indirme
  void _hydrateDownloadQueueFromBox() {
    try {
      final raw = _box.get(_kOfflineQueueKey) as String?;
      if (raw == null || raw.isEmpty) return;
      final list = jsonDecode(raw) as List<dynamic>;
      _downloadQueue = list
          .whereType<Map>()
          .map((e) => OfflineDownloadJob.fromJson(Map<String, dynamic>.from(e)))
          .where((job) => !isDownloaded(job.track))
          .map((job) => job.copyWith(state: OfflineDownloadState.queued))
          .toList();
    } catch (_) {
      _downloadQueue = [];
    }
  }

  // Indirme
  Future<void> _persistDownloadQueue() async {
    try {
      await _box.put(
        _kOfflineQueueKey,
        jsonEncode(_downloadQueue.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  // Oneri
  void _hydratePreferenceSignalsFromBox() {
    try {
      final raw = _box.get(_kPreferenceSignalsKey) as String?;
      if (raw == null || raw.isEmpty) return;
      final map = jsonDecode(raw) as Map<String, dynamic>;
      _preferenceSignals = map.map(
        (key, value) => MapEntry(key, (value as num?)?.toInt() ?? 0),
      );
    } catch (_) {
      _preferenceSignals = {};
    }
  }

  // Oneri
  Future<void> _persistPreferenceSignals() async {
    await _box.put(_kPreferenceSignalsKey, jsonEncode(_preferenceSignals));
  }

  // Yukleme
  Future<void> ensureHomeFeedsLoaded() async {
    if (_homeFeedsStarted) return;
    _homeFeedsStarted = true;
    _hydratePopularFromCache();
    _hydrateTrendFromCache();
    if (_popular.isNotEmpty) {
      _scheduleNotifyListeners();
      unawaited(_refreshPopularFromNetwork(silent: true));
    } else {
      await _refreshPopularFromNetwork(silent: false);
    }
    unawaited(loadRecommendations());
    unawaited(loadMixFromRecent());
    unawaited(_refreshTrending(silent: _trending.isNotEmpty));
    unawaited(_preloadPopularSearches());
  }

  // Arama
  Future<void> _preloadPopularSearches() async {
    for (final query in const [
      'türkçe pop',
      'bugün trend müzik',
      'sakin akustik',
      'enerjik pop',
    ]) {
      if (_searchCache.get(query) != null) continue;
      try {
        final tracks = await _searchYoutubeTracks(query, limit: 18);
        _searchCache.put(query, tracks);
      } catch (_) {}
      await Future<void>.delayed(const Duration(milliseconds: 350));
    }
  }

  // Kayit
  void _hydratePopularFromCache() {
    try {
      final ts = _box.get(_kPopularTsKey) as int?;
      final raw = _box.get(_kPopularJsonKey) as String?;
      if (ts == null || raw == null) return;
      final age = DateTime.now().difference(
        DateTime.fromMillisecondsSinceEpoch(ts),
      );
      if (age > _popularCacheTtl) return;
      final list = jsonDecode(raw) as List<dynamic>;
      _popular = list
          .map((e) => Track.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {}
  }

  // Kayit
  void _hydrateTrendFromCache() {
    try {
      final ts = _box.get(_kTrendTsKey) as int?;
      final raw = _box.get(_kTrendJsonKey) as String?;
      if (ts == null || raw == null) return;
      final age = DateTime.now().difference(
        DateTime.fromMillisecondsSinceEpoch(ts),
      );
      if (age > _trendCacheTtl) return;
      final list = jsonDecode(raw) as List<dynamic>;
      _trending = list
          .map((e) => Track.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {}
  }

  // Kayit
  Future<void> _savePopularCache() async {
    try {
      await _box.put(_kPopularTsKey, DateTime.now().millisecondsSinceEpoch);
      await _box.put(
        _kPopularJsonKey,
        jsonEncode(_popular.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  // Kayit
  Future<void> _saveTrendCache() async {
    try {
      await _box.put(_kTrendTsKey, DateTime.now().millisecondsSinceEpoch);
      await _box.put(
        _kTrendJsonKey,
        jsonEncode(_trending.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  // Yukleme
  Future<void> _refreshPopularFromNetwork({required bool silent}) async {
    if (!silent) {
      _popularLoading = true;
      _lastError = null;
      _scheduleNotifyListeners();
    }
    try {
      _popular = await _searchYoutubeTracks('popüler müzik 2026', limit: 14);
      await _savePopularCache();
    } catch (e) {
      if (!silent) {
        _lastError = kIsWeb
            ? 'İçerik şu an yüklenemedi. API bağlantısını kontrol edip sayfayı yenile.'
            : e.toString();
        if (_popular.isEmpty) _popular = [];
      }
    } finally {
      if (!silent) {
        _popularLoading = false;
      }
      _scheduleNotifyListeners();
    }
  }

  // Yukleme
  Future<void> _refreshTrending({required bool silent}) async {
    if (!silent) {
      _trendingLoading = true;
      _scheduleNotifyListeners();
    }
    try {
      _trending = await _searchYoutubeTracks('bugün trend müzik', limit: 14);
      await _saveTrendCache();
    } catch (_) {
      if (!silent && _trending.isEmpty) _trending = [];
    } finally {
      if (!silent) _trendingLoading = false;
      _scheduleNotifyListeners();
    }
  }

  // Arama
  List<String> searchHistory() {
    final raw = _box.get(_kSearchHistoryKey) as String?;
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list.cast<String>();
  }

  // Arama
  void addSearchHistory(String query) {
    final q = query.trim();
    if (q.isEmpty) return;
    var list = searchHistory();
    list = list.where((e) => e.toLowerCase() != q.toLowerCase()).toList();
    list.insert(0, q);
    if (list.length > 24) {
      list = list.sublist(0, 24);
    }
    _box.put(_kSearchHistoryKey, jsonEncode(list));
    _scheduleNotifyListeners();
  }

  // Liste
  List<Track> favorites() {
    final raw = _box.get(_kFavoritesKey) as String?;
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => Track.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  // Oynatma
  List<Track> recentlyPlayed() {
    final raw = _box.get(_kRecentlyPlayedKey) as String?;
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => Track.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  // Oynatma
  List<PlaybackHistoryEntry> playbackHistory() {
    final raw = _box.get(_kPlaybackHistoryKey) as String?;
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map(
          (e) => PlaybackHistoryEntry.fromJson(
            // Islem
            Map<String, dynamic>.from(e as Map),
          ),
        )
        .toList();
  }

  // Oynatma
  Future<void> _appendPlaybackHistory(PlaybackHistoryEntry e) async {
    var list = playbackHistory();
    list.insert(0, e);
    if (list.length > 200) {
      list = list.sublist(0, 200);
    }
    await _box.put(
      _kPlaybackHistoryKey,
      jsonEncode(list.map((x) => x.toJson()).toList()),
    );
    _scheduleNotifyListeners();
  }

  // Liste
  Future<void> updateLastHistoryListened(int ms) async {
    final t = _current;
    if (t == null) return;
    final list = playbackHistory();
    final i = list.indexWhere(
      (e) => e.track.id == t.id && e.listenedMs == null,
    );
    if (i < 0) return;
    list[i] = PlaybackHistoryEntry(
      playedAt: list[i].playedAt,
      track: list[i].track,
      listenedMs: ms,
    );
    await _box.put(
      _kPlaybackHistoryKey,
      jsonEncode(list.map((x) => x.toJson()).toList()),
    );
    _scheduleNotifyListeners();
  }

  // Oynatma
  void _persistRecentlyPlayed(Track t) {
    var list = recentlyPlayed();
    list = list.where((x) => x.id != t.id).toList();
    list.insert(0, t);
    if (list.length > 36) {
      list = list.sublist(0, 36);
    }
    _box.put(
      _kRecentlyPlayedKey,
      jsonEncode(list.map((e) => e.toJson()).toList()),
    );
  }

  // Favori
  bool isFavorite(Track t) => favorites().any((f) => f.id == t.id);

  // Favori
  Future<void> toggleFavorite(Track t) async {
    var list = favorites();
    final adding = !list.any((f) => f.id == t.id);
    if (!adding) {
      list = list.where((f) => f.id != t.id).toList();
    } else {
      list = [t, ...list];
    }
    _box.put(_kFavoritesKey, jsonEncode(list.map((e) => e.toJson()).toList()));
    if (adding) {
      unawaited(markStyleLiked(t));
      if (_wifiAutoDownload) {
        unawaited(enqueueDownload(t));
      }
    }
    unawaited(loadRecommendations());
    _scheduleNotifyListeners();
  }

  // Oneri
  Future<void> markStyleLiked(Track t) async {
    _bumpPreference('artist:${_signalKey(t.author)}', 3);
    for (final token in _trackSignalTokens(t).take(5)) {
      _bumpPreference('token:$token', 1);
    }
    await _persistPreferenceSignals();
    unawaited(loadRecommendations());
    _scheduleNotifyListeners();
  }

  // Oneri
  Future<void> markStyleDisliked(Track t) async {
    _bumpPreference('artist:${_signalKey(t.author)}', -4);
    for (final token in _trackSignalTokens(t).take(5)) {
      _bumpPreference('token:$token', -2);
    }
    await _persistPreferenceSignals();
    _forYou = _forYou.where((x) => !_looksLikeSameTrack(x, t)).toList();
    _mix = _mix.where((x) => !_looksLikeSameTrack(x, t)).toList();
    _queue = _queue.where((x) => !_looksLikeSameTrack(x, t)).toList();
    if (_queue.isEmpty) {
      _queueIndex = 0;
    } else {
      _queueIndex = _queueIndex.clamp(0, _queue.length - 1);
    }
    await _persistQueue();
    _scheduleNotifyListeners();
  }

  // Oneri
  void _bumpPreference(String key, int delta) {
    final next = ((_preferenceSignals[key] ?? 0) + delta).clamp(-24, 24);
    if (next == 0) {
      _preferenceSignals.remove(key);
    } else {
      _preferenceSignals[key] = next;
    }
  }

  // Oneri
  int _preferenceScore(Track t) {
    var score = _preferenceSignals['artist:${_signalKey(t.author)}'] ?? 0;
    for (final token in _trackSignalTokens(t)) {
      score += _preferenceSignals['token:$token'] ?? 0;
    }
    return score;
  }

  // Oynatma
  List<UserPlaylist> userPlaylists() {
    final raw = _box.get(_kPlaylistsKey) as String?;
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => UserPlaylist.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  // Oynatma
  Future<void> _savePlaylists(List<UserPlaylist> list) async {
    await _box.put(
      _kPlaylistsKey,
      jsonEncode(list.map((e) => e.toJson()).toList()),
    );
    _scheduleNotifyListeners();
  }

  // Oynatma
  Future<void> createPlaylist(String name) async {
    final id = 'p_${DateTime.now().millisecondsSinceEpoch}';
    final list = [
      ...userPlaylists(),
      UserPlaylist(id: id, name: name, tracks: []),
    ];
    await _savePlaylists(list);
  }

  // Oynatma
  Future<UserPlaylist> createPlaylistFromTrack(Track seed) async {
    final results = await _searchYoutubeTracks(
      '${seed.author} ${seed.title} benzer şarkılar',
      limit: 24,
    );
    final tracks = <Track>[seed];
    for (final track in results) {
      if (tracks.any((x) => x.id == track.id || _looksLikeSameTrack(x, track))) {
        continue;
      }
      tracks.add(track);
      if (tracks.length >= 18) break;
    }
    final id = 'p_${DateTime.now().millisecondsSinceEpoch}';
    final playlist = UserPlaylist(
      id: id,
      name: '${seed.author} Mix',
      tracks: tracks,
    );
    await _savePlaylists([...userPlaylists(), playlist]);
    return playlist;
  }

  // Oynatma
  Future<void> renamePlaylist(String id, String name) async {
    final list = userPlaylists()
        .map((p) => p.id == id ? p.copyWith(name: name) : p)
        .toList();
    await _savePlaylists(list);
  }

  // Oynatma
  Future<void> deletePlaylist(String id) async {
    final list = userPlaylists().where((p) => p.id != id).toList();
    await _savePlaylists(list);
  }

  // Oynatma
  Future<void> addTrackToPlaylist(String playlistId, Track t) async {
    final list = userPlaylists().map((p) {
      if (p.id != playlistId) return p;
      if (p.tracks.any((x) => x.id == t.id)) return p;
      return p.copyWith(tracks: [...p.tracks, t]);
    }).toList();
    await _savePlaylists(list);
  }

  // Oynatma
  Future<void> removeTrackFromPlaylist(
    String playlistId,
    String trackId,
  ) async {
    final list = userPlaylists().map((p) {
      if (p.id != playlistId) return p;
      return p.copyWith(
        tracks: p.tracks.where((x) => x.id != trackId).toList(),
      );
    }).toList();
    await _savePlaylists(list);
  }

  // Yukleme
  Future<void> loadRecommendations() async {
    final recent = recentlyPlayed();
    final favs = favorites();
    final seeds = <Track>[...favs.take(4), ...recent.take(6)];
    final seed = seeds.isEmpty ? null : seeds.first;
    if (seeds.isEmpty || seed == null) {
      _forYou = [];
      _scheduleNotifyListeners();
      return;
    }
    _forYouLoading = true;
    _scheduleNotifyListeners();
    try {
      final q = '${seed.author} müzik';
      final res = await _searchYoutubeTracks(q, limit: 18);
      final seen = <String>{};
      final out = <Track>[];
      for (final v in res) {
        if (v.id == seed.id) continue;
        if (seen.add(v.id)) out.add(v);
        if (out.length >= 16) break;
      }
      _forYou = out;
    } catch (_) {
      _forYou = [];
    } finally {
      _forYouLoading = false;
      _scheduleNotifyListeners();
    }
  }

  // Gecmis
  Future<void> loadMixFromRecent() async {
    final recent = recentlyPlayed();
    if (recent.isEmpty) {
      _mix = [];
      return;
    }
    final seed = recent.first;
    _mixLoading = true;
    _scheduleNotifyListeners();
    try {
      final q = '${seed.author} mix official audio';
      final res = await _searchYoutubeTracks(q, limit: 24);
      final pool = res.where((t) => t.id != seed.id).toList();
      pool.shuffle(math.Random(seed.id.hashCode));
      _mix = pool.take(20).toList();
    } catch (_) {
      _mix = [];
    } finally {
      _mixLoading = false;
      _scheduleNotifyListeners();
    }
  }

  // Ayar
  Future<void> setRadioActive(bool v) async {
    _radioActive = v;
    await _box.put(_kRadioActiveKey, v);
    _scheduleNotifyListeners();
  }

  // Arama
  // ignore: unused_element
  Future<void> _appendRadioSuggestions() async {
    final t = _current;
    if (t == null) return;
    final q = '${t.author} ${t.title} müzik';
    try {
      final res = await _searchYoutubeTracks(q, limit: 12);
      final seen = {..._queue.map((e) => e.id)};
      var added = 0;
      for (final v in res) {
        if (seen.add(v.id)) {
          _queue.add(v);
          if (++added >= 8) break;
        }
      }
      await _persistQueue();
      _scheduleNotifyListeners();
    } catch (_) {}
  }

  // Arama
  Future<bool> _appendAutoplaySuggestions({Track? seed}) async {
    final t = seed ?? _current;
    if (t == null) return false;
    final queries = <String>[
      '${t.author} müzik mix',
      '${t.author} sevilen şarkılar',
      '${t.author} benzer şarkılar',
      '${t.title} benzer şarkılar',
    ];
    for (final fav in favorites().take(3)) {
      queries.add('${fav.author} ${t.author} mix');
    }
    final seen = {..._queue.map((e) => e.id)};
    final pool = <Track>[];

    for (final q in queries) {
      try {
        final res = await _searchYoutubeTracks(q, limit: 14);
        for (final v in res) {
          if (!seen.add(v.id)) continue;
          if (_looksLikeSameTrack(t, v)) continue;
          if (_isLowQualityRecommendation(v)) continue;
          pool.add(v);
        }
        if (pool.length >= 8) break;
      } catch (_) {}
    }

    if (pool.isEmpty) return false;
    pool.sort((a, b) => _preferenceScore(b).compareTo(_preferenceScore(a)));
    final preferred = pool.take(16).toList()
      ..shuffle(
      math.Random(DateTime.now().microsecondsSinceEpoch ^ t.id.hashCode),
    );
    _queue.addAll(preferred.take(8));
    _prewarmQueueWindow();
    await _persistQueue();
    _scheduleNotifyListeners();
    return true;
  }

  // Arama
  Future<bool> _appendFallbackAutoplaySuggestions(Track? completed) async {
    final seeds = <Track>[?completed, ..._queue.reversed, ...recentlyPlayed()];
    final seenSeeds = <String>{};
    for (final seed in seeds) {
      if (!seenSeeds.add('${seed.source.name}:${seed.id}')) continue;
      final added = await _appendAutoplaySuggestions(seed: seed);
      if (added) return true;
    }
    return false;
  }

  int? _nextDistinctQueueIndex(Track? seed, {bool wrap = false}) {
    if (_queue.isEmpty) return null;
    final candidates = <int>[];
    for (var i = _queueIndex + 1; i < _queue.length; i++) {
      if (seed == null || !_looksLikeSameTrack(seed, _queue[i])) {
        candidates.add(i);
      }
    }
    if (wrap) {
      for (var i = 0; i < _queueIndex; i++) {
        if (seed == null || !_looksLikeSameTrack(seed, _queue[i])) {
          candidates.add(i);
        }
      }
    }
    if (candidates.isEmpty) return null;
    return candidates.first;
  }

  // Islem
  static bool _looksLikeSameTrack(Track a, Track b) {
    if (a.id == b.id) return true;
    final aTokens = _trackSignatureTokens(a.title);
    final bTokens = _trackSignatureTokens(b.title);
    if (aTokens.isEmpty || bTokens.isEmpty) return false;
    final shared = aTokens.intersection(bTokens).length;
    final shorter = math.min(aTokens.length, bTokens.length);
    return shared >= 2 && shared / shorter >= 0.75;
  }

  static Set<String> _trackSignatureTokens(String raw) {
    var s = raw.toLowerCase();
    const replacements = {
      'ç': 'c',
      'ğ': 'g',
      'ı': 'i',
      'ö': 'o',
      'ş': 's',
      'ü': 'u',
    };
    for (final e in replacements.entries) {
      s = s.replaceAll(e.key, e.value);
    }
    s = s.replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), ' ');
    s = s.replaceAll(RegExp(r'[^a-z0-9]+'), ' ');
    const ignored = {
      'official',
      'video',
      'audio',
      'lyrics',
      'lyric',
      'klip',
      'clip',
      'hd',
      '4k',
      'live',
      'canli',
      'cover',
      'remix',
      'remastered',
      'slowed',
      'sped',
      'up',
      'karaoke',
      'akustik',
    };
    return s
        .split(RegExp(r'\s+'))
        .where((token) => token.length > 2 && !ignored.contains(token))
        .toSet();
  }

  // Oneri
  static String _signalKey(String raw) {
    return _trackSignatureTokens(raw).join('_');
  }

  // Oneri
  static List<String> _trackSignalTokens(Track track) {
    final tokens = <String>{};
    tokens.addAll(_trackSignatureTokens(track.title));
    tokens.addAll(_trackSignatureTokens(track.author));
    return tokens.take(12).toList();
  }

  // Arama
  Future<List<Track>> searchTracks(
    String query, {
    SearchFilters filters = const SearchFilters(),
    bool useCache = true,
    bool recordHistory = true,
    bool includeSoundCloud = true,
  }) async {
    if (recordHistory) {
      addSearchHistory(query);
    }
    if (useCache) {
      final hit = _searchCache.get(query);
      if (hit != null) {
        final filtered = _applyFilters(hit, filters);
        return filtered;
      }
    }
    final youtube = await _searchYoutubeTracks(query, limit: 30);
    if (!includeSoundCloud) {
      _searchCache.put(query, youtube);
      return _applyFilters(youtube, filters);
    }
    final soundCloud = await _searchSoundCloudTracks(query);
    final raw = _mergeSearchSources(youtube, soundCloud);
    _searchCache.put(query, raw);
    final filtered = _applyFilters(raw, filters);
    return filtered;
  }

  // Arama
  Future<List<Track>> _searchYoutubeTracks(
    String query, {
    int limit = 20,
  }) async {
    if (_audioApiService.hasConfiguredBackend) {
      try {
        final tracks = await _audioApiService.searchTracks(query, limit: limit);
        final cleaned = _cleanTrackResults(tracks).take(limit).toList();
        if (cleaned.isNotEmpty || kIsWeb) return cleaned;
      } catch (e) {
        if (kIsWeb) rethrow;
      }
    }
    if (kIsWeb) return const [];
    final results = await _yt.search
        .search(query)
        .timeout(const Duration(seconds: 14));
    return _cleanTrackResults(results.map(Track.fromVideo)).take(limit).toList();
  }

  // Arama
  List<Track> _cleanTrackResults(Iterable<Track> tracks) {
    final out = <Track>[];
    for (final track in tracks) {
      if (_isLowQualityRecommendation(track)) continue;
      if (out.any((existing) => _looksLikeSameTrack(existing, track))) {
        continue;
      }
      out.add(track);
    }
    return out;
  }

  // Arama
  bool _isLowQualityRecommendation(Track track) {
    final text = '${track.title} ${track.author}'.toLowerCase();
    const blocked = [
      'reaction',
      'karaoke',
      'instrumental',
      '8d',
      'nightcore',
      'sped up',
      'slowed',
      'cover',
      'teaser',
      'shorts',
    ];
    if (track.isLive) return true;
    if (blocked.any(text.contains)) return true;
    final d = track.duration;
    if (d != null && (d < const Duration(minutes: 1) || d > const Duration(minutes: 20))) {
      return true;
    }
    return false;
  }

  // Arama
  List<Track> _mergeSearchSources(List<Track> youtube, List<Track> soundCloud) {
    final out = <Track>[];
    final seen = <String>{};
    final max = math.max(youtube.length, soundCloud.length);
    for (var i = 0; i < max; i++) {
      if (i < youtube.length &&
          seen.add('${youtube[i].source}:${youtube[i].id}')) {
        out.add(youtube[i]);
      }
      if (i < soundCloud.length &&
          seen.add('${soundCloud[i].source}:${soundCloud[i].id}')) {
        out.add(soundCloud[i]);
      }
      if (out.length >= 40) break;
    }
    return out;
  }

  // Arama
  Future<List<Track>> _searchSoundCloudTracks(String query) async {
    try {
      final clientId = await _loadSoundCloudClientId();
      if (clientId == null || clientId.isEmpty) return const [];
      final uri = Uri.https('api-v2.soundcloud.com', '/search/tracks', {
        'q': query,
        'client_id': clientId,
        'limit': '18',
        'offset': '0',
        'linked_partitioning': '1',
        'app_locale': 'en',
      });
      final body = await _readUri(
        uri,
        headers: const {
          'Accept': 'application/json',
          'Origin': 'https://soundcloud.com',
          'Referer': 'https://soundcloud.com/',
        },
      ).timeout(const Duration(seconds: 8));
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final collection = decoded['collection'] as List<dynamic>? ?? const [];
      final tracks = <Track>[];
      for (final raw in collection) {
        final item = Map<String, dynamic>.from(raw as Map);
        final streamApi = _soundCloudStreamApiUrl(item);
        if (streamApi == null) continue;
        final user = item['user'] is Map
            ? Map<String, dynamic>.from(item['user'] as Map)
            : const <String, dynamic>{};
        final id = item['id']?.toString();
        if (id == null || id.isEmpty) continue;
        tracks.add(
          Track(
            id: id,
            title: item['title'] as String? ?? 'SoundCloud',
            author: user['username'] as String? ?? 'SoundCloud',
            duration: item['duration'] is num
                ? Duration(milliseconds: (item['duration'] as num).toInt())
                : null,
            description: item['description'] as String?,
            source: TrackSource.soundCloud,
            artworkUrl: item['artwork_url'] as String?,
            streamUrl: streamApi,
            webpageUrl: item['permalink_url'] as String?,
          ),
        );
        if (tracks.length >= 12) break;
      }
      return tracks;
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('SoundCloud arama basarisiz: $e\n$st');
      }
      return const [];
    }
  }

  // Arama
  List<Track> _applyFilters(List<Track> raw, SearchFilters f) {
    if (!f.hasAny) return raw.take(30).toList();
    return raw
        .where((t) {
          if (f.excludeLive && t.isLive) return false;
          if (f.minDuration != null) {
            final d = t.duration;
            if (d == null || d < f.minDuration!) return false;
          }
          if (f.maxDuration != null) {
            final d = t.duration;
            if (d == null || d > f.maxDuration!) return false;
          }
          if (f.musicOnly) {
            final s = '${t.title} ${t.author}'.toLowerCase();
            final hint =
                s.contains('audio') ||
                s.contains('lyric') ||
                s.contains('topic') ||
                s.contains('official') ||
                (t.duration != null &&
                    t.duration! >= const Duration(minutes: 2));
            if (!hint) return false;
          }
          if (f.videoOnly) {
            final s = t.title.toLowerCase();
            if (s.contains('audio only') || s.contains('lyric only')) {
              return false;
            }
          }
          return true;
        })
        .take(30)
        .toList();
  }

  // Islem
  Future<Channel> getChannel(dynamic channelId) => _yt.channels.get(channelId);

  // Liste
  Future<List<Track>> getChannelPopularVideos(String channelIdValue) async {
    final out = <Track>[];
    await for (final v in _yt.channels.getUploads(channelIdValue).take(25)) {
      out.add(Track.fromVideo(v));
    }
    return out;
  }

  // Islem
  Future<Video> getVideo(String id) => _yt.videos.get(id);

  // Ag
  Future<String> _readUri(
    Uri uri, {
    Map<String, String> headers = const {},
  }) async {
    final client = HttpClient()..userAgent = _kYoutubeUserAgent;
    try {
      final request = await client.getUrl(uri);
      for (final entry in headers.entries) {
        request.headers.set(entry.key, entry.value);
      }
      final response = await request.close();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('HTTP ${response.statusCode}', uri: uri);
      }
      return await utf8.decodeStream(response);
    } finally {
      client.close(force: true);
    }
  }

  // SoundCloud
  Future<String?> _loadSoundCloudClientId() async {
    final cached = _soundCloudClientId;
    final fetchedAt = _soundCloudClientIdFetchedAt;
    if (cached != null &&
        fetchedAt != null &&
        DateTime.now().difference(fetchedAt) < const Duration(hours: 12)) {
      return cached;
    }

    final home = await _readUri(
      Uri.parse('https://soundcloud.com'),
      headers: const {'Accept': 'text/html'},
    ).timeout(const Duration(seconds: 8));
    final scriptMatches = RegExp(
      r"""https://a-v2\.sndcdn\.com/assets/[^"']+\.js""",
    ).allMatches(home).map((m) => m.group(0)!).toList();

    for (final script in scriptMatches.reversed.take(12)) {
      try {
        final body = await _readUri(
          Uri.parse(script),
          headers: const {
            'Accept': '*/*',
            'Referer': 'https://soundcloud.com/',
          },
        ).timeout(const Duration(seconds: 8));
        final match = RegExp(
          r"""client_id["':=,\s]+["']?([A-Za-z0-9]{32})""",
        ).firstMatch(body);
        if (match == null) continue;
        _soundCloudClientId = match.group(1);
        _soundCloudClientIdFetchedAt = DateTime.now();
        return _soundCloudClientId;
      } catch (_) {}
    }
    return null;
  }

  // SoundCloud
  String? _soundCloudStreamApiUrl(Map<String, dynamic> item) {
    final media = item['media'];
    if (media is! Map) return null;
    final transcodings = media['transcodings'];
    if (transcodings is! List) return null;

    String? fallback;
    for (final raw in transcodings) {
      if (raw is! Map) continue;
      final url = raw['url'] as String?;
      if (url == null || url.isEmpty) continue;
      fallback ??= url;
      final format = raw['format'];
      if (format is! Map) continue;
      final protocol = format['protocol'] as String?;
      final mime = format['mime_type'] as String? ?? '';
      if (protocol == 'progressive' && mime.contains('audio')) {
        return url;
      }
    }
    return fallback;
  }

  // Islem
  void _addCandidate(
    List<_PlaybackCandidate> out,
    Set<String> seen,
    StreamInfo stream,
    String label,
  ) {
    final key = stream.url.toString();
    if (!seen.add(key)) return;
    out.add((url: stream.url, label: label));
  }

  // Liste
  List<T> _qualityOrdered<T extends StreamInfo>(Iterable<T> streams) {
    final list = streams.toList()
      ..sort((a, b) => b.bitrate.compareTo(a.bitrate));
    switch (_streamQuality) {
      case StreamQualityPreference.high:
        return list;
      case StreamQualityPreference.medium:
        if (list.length < 3) return list;
        final start = list.length ~/ 3;
        return [...list.sublist(start), ...list.sublist(0, start)];
      case StreamQualityPreference.low:
        return list.reversed.toList();
    }
  }

  // Oynatma
  List<_PlaybackCandidate> _playbackCandidates(StreamManifest manifest) {
    final out = <_PlaybackCandidate>[];
    final seen = <String>{};

    final hlsAudio = _qualityOrdered(
      manifest.streams.whereType<HlsAudioStreamInfo>(),
    );
    for (final s in hlsAudio) {
      _addCandidate(out, seen, s, 'HLS ${s.qualityLabel}');
    }

    final audioOnly = _qualityOrdered(
      manifest.audioOnly.where((s) => s.container.name != 'm3u8'),
    );
    for (final s in audioOnly) {
      _addCandidate(out, seen, s, 'audioOnly ${s.qualityLabel}');
    }

    final otherAudio = _qualityOrdered(
      manifest.audio.where(
        (s) =>
            s.container.name != 'm3u8' &&
            s is! HlsAudioStreamInfo &&
            s is! HlsMuxedStreamInfo,
      ),
    );
    for (final s in otherAudio) {
      _addCandidate(out, seen, s, 'audio ${s.qualityLabel}');
    }

    final muxed = _qualityOrdered(
      manifest.muxed.where((s) => s.container.name != 'm3u8'),
    );
    for (final s in muxed) {
      _addCandidate(out, seen, s, 'muxed ${s.qualityLabel}');
    }

    return out;
  }

  StreamInfo _pickDownloadStream(StreamManifest manifest) {
    final progressive = manifest.audioOnly
        .where((s) => s.container.name != 'm3u8')
        .toList();
    if (progressive.isNotEmpty) {
      return _pickByOfflineQuality(progressive);
    }
    final muxed = manifest.muxed
        .where((s) => s.container.name != 'm3u8')
        .toList();
    if (muxed.isNotEmpty) {
      return _pickByOfflineQuality(muxed);
    }
    final fromAll = manifest.audio
        .where(
          (s) =>
              s.container.name != 'm3u8' &&
              s is! HlsAudioStreamInfo &&
              s is! HlsMuxedStreamInfo,
        )
        .toList();
    if (fromAll.isEmpty) {
      throw StateError(
        'Bu video yalnızca parçalı (HLS) akış sunuyor; doğrudan dosya indirilemiyor.',
      );
    }
    return _pickByOfflineQuality(fromAll);
  }

  // Indirme
  T _pickByOfflineQuality<T extends StreamInfo>(List<T> streams) {
    streams.sort((a, b) => b.bitrate.compareTo(a.bitrate));
    return switch (_offlineQuality) {
      OfflineQualityPreference.high => streams.first,
      OfflineQualityPreference.medium => streams[streams.length ~/ 2],
      OfflineQualityPreference.low => streams.last,
    };
  }

  // Yukleme
  Future<StreamManifest> _loadManifest(String videoId) async {
    final hit = _manifestLru.remove(videoId);
    if (hit != null &&
        DateTime.now().difference(hit.fetchedAt) < _manifestCacheTtl) {
      _manifestLru[videoId] = hit;
      return hit.manifest;
    }

    final inflight = _manifestInflight[videoId];
    if (inflight != null) {
      return inflight;
    }

    final request = _loadManifestFromNetwork(videoId);
    _manifestInflight[videoId] = request;
    final manifest = await request.whenComplete(() {
      _manifestInflight.remove(videoId);
    });
    _manifestLru[videoId] = _CachedManifest(manifest, DateTime.now());
    while (_manifestLru.length > _manifestCacheMax) {
      _manifestLru.remove(_manifestLru.keys.first);
    }
    return manifest;
  }

  // Oynatma
  List<_PlaybackCandidate>? _cachedPlaybackCandidates(String videoId) {
    final hit = _candidateLru.remove(videoId);
    if (hit == null) return null;
    if (DateTime.now().difference(hit.fetchedAt) >= _candidateCacheTtl ||
        hit.candidates.isEmpty) {
      return null;
    }
    _candidateLru[videoId] = hit;
    return hit.candidates;
  }

  // Oynatma
  Future<List<_PlaybackCandidate>> _loadPlaybackCandidates(String videoId) {
    final cached = _cachedPlaybackCandidates(videoId);
    if (cached != null) {
      return Future.value(cached);
    }

    final inflight = _candidateInflight[videoId];
    if (inflight != null) {
      return inflight;
    }

    final request = _loadManifest(videoId).then((manifest) {
      final candidates = _playbackCandidates(manifest);
      if (candidates.isEmpty) {
        throw StateError('Oynatılabilir akış bulunamadı.');
      }
      _candidateLru[videoId] = _CachedPlaybackCandidates(
        candidates,
        DateTime.now(),
      );
      while (_candidateLru.length > _candidateCacheMax) {
        _candidateLru.remove(_candidateLru.keys.first);
      }
      return candidates;
    });

    _candidateInflight[videoId] = request;
    return request.whenComplete(() {
      _candidateInflight.remove(videoId);
    });
  }

  // Oynatma
  Future<List<_PlaybackCandidate>> _loadPlaybackCandidatesForTrack(
    Track track,
  ) {
    return switch (track.source) {
      TrackSource.youtube => _loadBackendPlaybackCandidates(track),
      TrackSource.soundCloud => _loadSoundCloudPlaybackCandidates(track),
    };
  }

  // Oynatma
  Future<List<_PlaybackCandidate>> _loadBackendPlaybackCandidates(
    Track track,
  ) async {
    try {
      final url = await _fetchBackendPlaybackUrl(track.id);
      return [(url: Uri.parse(url), label: 'backend direct')];
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('Backend akis alinamadi, alternatif deneniyor: $e\n$st');
      }
      if (_audioApiService.hasConfiguredBackend) {
        try {
          if (kDebugMode) {
            debugPrint('Backend akisi basarisiz, direkt akis deneniyor.');
          }
          final direct = await _loadDirectFallbackPlaybackCandidates(track);
          if (direct.isNotEmpty) return direct;
        } catch (directError, directStack) {
          if (kDebugMode) {
            debugPrint(
              'Direkt YouTube akisi alinamadi: $directError\n$directStack',
            );
          }
        }
        final alternative = await _loadAlternativeBackendPlaybackCandidate(
          track,
        );
        if (alternative != null) {
          return [alternative];
        }
        throw StateError('Backend akisi alinamadi.');
      }
      return _loadPlaybackCandidates(track.id);
    }
  }

  // Oynatma
  Future<String> _fetchBackendPlaybackUrl(String videoId) {
    return _audioApiService
        .fetchDirectAudioUrl(videoId)
        .timeout(const Duration(seconds: 34));
  }

  // Oynatma
  Future<List<_PlaybackCandidate>> _loadDirectFallbackPlaybackCandidates(
    Track track,
  ) async {
    final candidates = await _loadPlaybackCandidates(
      track.id,
    ).timeout(const Duration(seconds: 12));
    final muxed = candidates
        .where((candidate) => candidate.label.startsWith('muxed '))
        .take(4);
    final audio = candidates
        .where((candidate) => !candidate.label.startsWith('muxed '))
        .take(4);
    return [...muxed, ...audio]
        .map(
          (candidate) =>
              (url: candidate.url, label: 'direct fallback ${candidate.label}'),
        )
        .toList();
  }

  // Oynatma
  bool _hasDirectFallbackCandidates(List<_PlaybackCandidate> candidates) {
    return candidates.any(
      (candidate) => candidate.label.startsWith('direct fallback '),
    );
  }

  // Oynatma
  bool _hasBackendPlaybackCandidates(List<_PlaybackCandidate> candidates) {
    return candidates.any(
      (candidate) => candidate.label.startsWith('backend '),
    );
  }

  // Oynatma
  Future<_PlaybackCandidate?> _loadAlternativeBackendPlaybackCandidate(
    Track track,
  ) async {
    if (!_audioApiService.hasConfiguredBackend) return null;
    try {
      final query = '${track.title} ${track.author}'.trim();
      final results = await _yt.search
          .search(query)
          .timeout(const Duration(seconds: 10));
      final seen = <String>{track.id};
      for (final candidate in results.map(Track.fromVideo)) {
        if (!seen.add(candidate.id)) continue;
        try {
          final url = await _fetchBackendPlaybackUrl(candidate.id);
          return (url: Uri.parse(url), label: 'backend alternative');
        } catch (e, st) {
          if (kDebugMode) {
            debugPrint('Alternatif backend akis basarisiz: $e\n$st');
          }
        }
        if (seen.length >= 3) break;
      }
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('Alternatif backend aramasi basarisiz: $e\n$st');
      }
    }
    return null;
  }

  // SoundCloud
  Future<List<_PlaybackCandidate>> _loadSoundCloudPlaybackCandidates(
    Track track,
  ) async {
    final apiUrl = track.streamUrl;
    if (apiUrl == null || apiUrl.isEmpty) {
      throw StateError('SoundCloud akış adresi yok.');
    }
    final clientId = await _loadSoundCloudClientId();
    if (clientId == null || clientId.isEmpty) {
      throw StateError('SoundCloud client id alınamadı.');
    }
    final api = Uri.parse(apiUrl);
    final resolvedApi = api.replace(
      queryParameters: {...api.queryParameters, 'client_id': clientId},
    );
    final body = await _readUri(
      resolvedApi,
      headers: const {
        'Accept': 'application/json',
        'Origin': 'https://soundcloud.com',
        'Referer': 'https://soundcloud.com/',
      },
    ).timeout(const Duration(seconds: 8));
    final decoded = jsonDecode(body) as Map<String, dynamic>;
    final url = decoded['url'] as String?;
    if (url == null || url.isEmpty) {
      throw StateError('SoundCloud akış URL döndürmedi.');
    }
    return [(url: Uri.parse(url), label: 'soundcloud')];
  }

  // Oynatma
  String _candidateFailureKey(
    String videoId,
    _PlaybackCandidate candidate,
    Map<String, String>? headers,
  ) {
    return '$videoId|${headers == null ? 'plain' : 'headers'}|${candidate.url}';
  }

  // Oynatma
  bool _candidateRecentlyFailed(
    String videoId,
    _PlaybackCandidate candidate,
    Map<String, String>? headers,
  ) {
    final key = _candidateFailureKey(videoId, candidate, headers);
    final failedAt = _candidateFailures.remove(key);
    if (failedAt == null) return false;
    if (DateTime.now().difference(failedAt) >= _candidateFailureTtl) {
      return false;
    }
    _candidateFailures[key] = failedAt;
    return true;
  }

  // Oynatma
  void _markCandidateFailed(
    String videoId,
    _PlaybackCandidate candidate,
    Map<String, String>? headers,
  ) {
    _candidateFailures[_candidateFailureKey(videoId, candidate, headers)] =
        DateTime.now();
    while (_candidateFailures.length > _candidateFailureMax) {
      _candidateFailures.remove(_candidateFailures.keys.first);
    }
  }

  // Oynatma
  List<_PlaybackCandidate> _attemptableCandidates(
    String videoId,
    List<_PlaybackCandidate> candidates,
    Map<String, String>? headers,
  ) {
    final out = <_PlaybackCandidate>[];
    for (final candidate in candidates) {
      if (_candidateRecentlyFailed(videoId, candidate, headers)) continue;
      out.add(candidate);
      if (out.length >= _playbackAttemptLimit) break;
    }
    if (out.isNotEmpty) return out;
    return candidates.take(_playbackAttemptLimit).toList();
  }

  // Yukleme
  void _prewarmTracks(Iterable<Track> tracks, {int limit = 3}) {
    final seen = <String>{};
    for (final track in tracks) {
      if (!seen.add(track.id)) continue;
      unawaited(_prewarmTrack(track));
      if (seen.length >= limit) return;
    }
  }

  // Yukleme
  Future<void> _prewarmTrack(Track track) async {
    if (_prewarmInFlight >= 2 || !_prewarmRunning.add(track.id)) return;
    _prewarmInFlight++;
    try {
      if (track.source == TrackSource.youtube) {
        await _audioApiService.prewarmDirectAudioUrl(track.id);
        return;
      }
      await _loadPlaybackCandidatesForTrack(
        track,
      ).timeout(const Duration(seconds: 8));
    } catch (_) {
    } finally {
      _prewarmInFlight--;
      _prewarmRunning.remove(track.id);
    }
  }

  // Oynatma
  void _prewarmQueueWindow({bool includeCurrent = false}) {
    if (_queue.isEmpty) return;
    _prewarmTimer?.cancel();
    _prewarmTimer = Timer(const Duration(seconds: 2), () {
      if (_disposed ||
          _queue.isEmpty ||
          _player.processingState == ProcessingState.loading) {
        return;
      }
      final start = includeCurrent ? _queueIndex : _queueIndex + 1;
      if (start < 0 || start >= _queue.length) return;
      _prewarmTracks(_queue.skip(start).take(1), limit: 1);
    });
  }

  // Islem
  Future<StreamManifest> _firstSuccessfulManifest(
    List<_ManifestAttempt> attempts,
    String videoId,
  ) {
    final completer = Completer<StreamManifest>();
    var remaining = attempts.length;
    Object? lastError;

    for (final attempt in attempts) {
      // Islem
      Future<StreamManifest>(() {
            if (attempt.clients == null) {
              return _yt.videos.streams
                  .getManifest(
                    videoId,
                    requireWatchPage: attempt.requireWatchPage,
                  )
                  .timeout(const Duration(seconds: 6));
            }
            return _yt.videos.streams
                .getManifest(
                  videoId,
                  ytClients: attempt.clients,
                  requireWatchPage: attempt.requireWatchPage,
                )
                .timeout(const Duration(seconds: 6));
          })
          .then((manifest) {
            if (!completer.isCompleted) completer.complete(manifest);
          })
          .catchError((Object e, StackTrace st) {
            lastError = e;
            remaining--;
            if (kDebugMode) {
              debugPrint('Manifest denemesi basarisiz ($attempt): $e\n$st');
            }
            if (remaining == 0 && !completer.isCompleted) {
              completer.completeError(
                lastError ?? StateError('Manifest alınamadı'),
              );
            }
          });
    }

    return completer.future;
  }

  // Yukleme
  Future<StreamManifest> _loadManifestFromNetwork(String videoId) async {
    try {
      return await _firstSuccessfulManifest([
        (clients: [YoutubeApiClient.androidMusic], requireWatchPage: false),
        (clients: [YoutubeApiClient.androidSdkless], requireWatchPage: false),
        (clients: [YoutubeApiClient.ios], requireWatchPage: false),
        (clients: [YoutubeApiClient.mweb], requireWatchPage: false),
        (clients: [YoutubeApiClient.tv], requireWatchPage: false),
        (clients: [YoutubeApiClient.androidSdkless], requireWatchPage: true),
        (clients: [YoutubeApiClient.ios], requireWatchPage: true),
        (clients: [YoutubeApiClient.tv], requireWatchPage: true),
      ], videoId);
    } catch (_) {}

    final attempts = <List<YoutubeApiClient>?>[
      [YoutubeApiClient.tv],
      null,
    ];
    Object? last;
    for (final clients in attempts) {
      try {
        if (clients == null) {
          return await _yt.videos.streams
              .getManifest(videoId)
              .timeout(const Duration(seconds: 9));
        }
        return await _yt.videos.streams
            .getManifest(videoId, ytClients: clients)
            .timeout(const Duration(seconds: 9));
      } catch (e, st) {
        last = e;
        if (kDebugMode) {
          debugPrint('Manifest denemesi başarısız ($clients): $e\n$st');
        }
      }
    }
    throw last ?? StateError('Manifest alınamadı');
  }

  // Islem
  MediaItem _mediaItemFor(Track track) {
    return MediaItem(
      id: track.id,
      title: track.title,
      artist: track.author,
      album: 'Musicaly',
      artUri: Uri.parse(track.thumbnailUrl()),
      duration: track.duration,
      displayTitle: track.title,
      displaySubtitle: track.author,
      displayDescription: 'Musicaly',
    );
  }

  // Oynatma
  Future<AudioSource> _audioSourceFor(
    Track track,
    _PlaybackCandidate candidate,
    Map<String, String>? headers,
  ) async {
    final tag = _mediaItemFor(track);
    final safeHeaders = _isBackendStreamUrl(candidate.url)
        ? kIsWeb
              ? const {'Accept': '*/*'}
              : const {'Accept': '*/*', 'Range': 'bytes=0-'}
        : headers == null
        ? null
        : _isGoogleVideoUrl(candidate.url)
        ? headers
        : track.source == TrackSource.youtube
        ? null
        : headers;
    if (kIsWeb || !_supportsPlaybackCache(track, candidate.url)) {
      return AudioSource.uri(candidate.url, headers: safeHeaders, tag: tag);
    }

    try {
      await _trimPlaybackCache();
      final cacheFile = await _playbackCacheFile(track, candidate);
      // Oynatma
      // ignore: experimental_member_use
      final cached = LockCachingAudioSource(
        candidate.url,
        headers: safeHeaders,
        cacheFile: cacheFile,
        tag: tag,
      );
      return await cached.resolve();
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('Cache kaynak hazırlanamadı: $e\n$st');
      }
      return AudioSource.uri(candidate.url, headers: safeHeaders, tag: tag);
    }
  }

  // Oynatma
  Future<({List<AudioSource> sources, int initialIndex})> _playbackWindowFor(
    AudioSource currentSource,
    Map<String, String> headersFull,
  ) async {
    final sources = <AudioSource>[];
    final indices = <int>[];

    if (_queue.length > 1) {
      final previousIndex = _queueIndex > 0
          ? _queueIndex - 1
          : _queue.length - 1;
      final previous = await _audioSourceForQueuePreview(
        _queue[previousIndex],
        headersFull,
      );
      if (previous != null) {
        indices.add(previousIndex);
        sources.add(previous);
      }
    }

    final initialIndex = sources.length;
    indices.add(_queueIndex);
    sources.add(currentSource);

    if (_queue.length > 1) {
      final nextIndex = _queueIndex < _queue.length - 1 ? _queueIndex + 1 : 0;
      final next = await _audioSourceForQueuePreview(
        _queue[nextIndex],
        headersFull,
      );
      if (next != null) {
        indices.add(nextIndex);
        sources.add(next);
      }
    }

    _sourceWindowStartQueueIndex = indices.first;
    _sourceWindowLength = sources.length;
    _sourceWindowQueueIndices = indices;
    return (sources: sources, initialIndex: initialIndex);
  }

  // Oynatma
  Future<AudioSource?> _audioSourceForQueuePreview(
    Track track,
    Map<String, String> headersFull,
  ) async {
    final offline = _offlineEntryFor(track);
    if (offline != null && File(offline.path).existsSync()) {
      return AudioSource.file(offline.path, tag: _mediaItemFor(track));
    }
    try {
      final candidates = _cachedPlaybackCandidates(track.id);
      if (candidates == null || candidates.isEmpty) return null;
      for (final headers in <Map<String, String>?>[null, headersFull]) {
        final attempts = _attemptableCandidates(track.id, candidates, headers);
        if (attempts.isEmpty) continue;
        return _audioSourceFor(track, attempts.first, headers);
      }
    } catch (_) {}
    return null;
  }

  // Oynatma
  bool _supportsPlaybackCache(Track track, Uri uri) {
    if (track.source == TrackSource.youtube || _isGoogleVideoUrl(uri)) {
      return false;
    }
    final scheme = uri.scheme.toLowerCase();
    return scheme == 'http' || scheme == 'https';
  }

  // Oynatma
  bool _isGoogleVideoUrl(Uri uri) {
    final host = uri.host.toLowerCase();
    return host.contains('googlevideo.com') || host.contains('youtube.com');
  }

  // Oynatma
  bool _isBackendStreamUrl(Uri uri) {
    final segments = uri.pathSegments;
    return segments.isNotEmpty &&
        segments.first == 'stream' &&
        !_isGoogleVideoUrl(uri);
  }

  // Kayit
  Future<Directory> _playbackCacheDir() async {
    final base = await getTemporaryDirectory();
    final dir = Directory(
      '${base.path}${Platform.pathSeparator}playback_cache',
    );
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  // Kayit
  Future<File> _playbackCacheFile(
    Track track,
    _PlaybackCandidate candidate,
  ) async {
    final dir = await _playbackCacheDir();
    final ext = _cacheExtension(candidate.url);
    final safeId = _safeFileBase(track.id);
    final quality = _safeFileBase(candidate.label).replaceAll(' ', '_');
    return File('${dir.path}${Platform.pathSeparator}${safeId}_$quality$ext');
  }

  // Kayit
  String _cacheExtension(Uri uri) {
    final path = uri.path.toLowerCase();
    final dot = path.lastIndexOf('.');
    if (dot >= 0 && dot < path.length - 1) {
      final raw = path.substring(dot);
      if (raw.length <= 6 && RegExp(r'^\.[a-z0-9]+$').hasMatch(raw)) {
        return raw;
      }
    }
    return '.audio';
  }

  // Temizlik
  Future<void> _trimPlaybackCache() async {
    try {
      final dir = await _playbackCacheDir();
      final files =
          dir
              .listSync()
              .whereType<File>()
              .where(
                (f) => !f.path.endsWith('.part') && !f.path.endsWith('.mime'),
              )
              .toList()
            ..sort(
              (a, b) => a.statSync().modified.compareTo(b.statSync().modified),
            );

      var total = 0;
      for (final file in files) {
        total += file.lengthSync();
      }

      while (files.length > _audioCacheMaxFiles ||
          total > _audioCacheMaxBytes) {
        final file = files.removeAt(0);
        final length = file.existsSync() ? file.lengthSync() : 0;
        try {
          file.deleteSync();
          final part = File('${file.path}.part');
          if (part.existsSync()) part.deleteSync();
          final mime = File('${file.path}.mime');
          if (mime.existsSync()) mime.deleteSync();
        } catch (_) {}
        total -= length;
      }
    } catch (_) {}
  }

  /// Anında UI güncellenir; ağ/Hive arka planda tamamlanır.
  void _onPlayerCurrentIndexChanged(int? sourceIndex) {
    if (sourceIndex == null || _queue.isEmpty) return;
    if (sourceIndex < 0 || sourceIndex >= _sourceWindowLength) return;

    final globalIndex = sourceIndex < _sourceWindowQueueIndices.length
        ? _sourceWindowQueueIndices[sourceIndex]
        : _sourceWindowStartQueueIndex + sourceIndex;
    if (globalIndex < 0 || globalIndex >= _queue.length) return;
    if (globalIndex == _queueIndex) return;

    _queueIndex = globalIndex;
    final track = _queue[_queueIndex];
    _current = track;
    _lastError = null;
    unawaited(updateDynamicColorFromTrack(track));
    unawaited(_persistQueue());
    _scheduleNotifyListeners();
    _prewarmQueueWindow();
    unawaited(_onPlaySuccess(track));
  }

  // Oynatma
  void playTrack(Track track) {
    _queue = [track];
    _queueIndex = 0;
    _prepareImmediateSwitch(track);
    unawaited(_persistQueue());
    _prewarmQueueWindow(includeCurrent: true);
    unawaited(_playTrackInternal(track));
  }

  // Oynatma
  void replaceQueueAndPlay(List<Track> tracks, {int startIndex = 0}) {
    if (tracks.isEmpty) return;
    _queue = List<Track>.from(tracks);
    _queueIndex = startIndex.clamp(0, _queue.length - 1);
    _prepareImmediateSwitch(_queue[_queueIndex]);
    unawaited(_persistQueue());
    _prewarmQueueWindow(includeCurrent: true);
    unawaited(_playTrackInternal(_queue[_queueIndex]));
  }

  // Oynatma
  void replaceQueueAndPlayShuffledAfter(
    List<Track> tracks, {
    int startIndex = 0,
  }) {
    if (tracks.isEmpty) return;
    final safeIndex = startIndex.clamp(0, tracks.length - 1);
    final first = tracks[safeIndex];
    final seen = <String>{first.id};
    final rest = <Track>[];

    for (var i = 0; i < tracks.length; i++) {
      if (i == safeIndex) continue;
      final t = tracks[i];
      if (!seen.add(t.id)) continue;
      if (_looksLikeSameTrack(first, t)) continue;
      rest.add(t);
    }

    rest.shuffle(
      math.Random(DateTime.now().microsecondsSinceEpoch ^ first.id.hashCode),
    );
    _queue = [first, ...rest];
    _queueIndex = 0;
    _prepareImmediateSwitch(first);
    unawaited(_persistQueue());
    _prewarmQueueWindow(includeCurrent: true);
    unawaited(_playTrackInternal(first));
  }

  // Oynatma
  void playQueueFrom(int index) {
    if (index < 0 || index >= _queue.length) return;
    _queueIndex = index;
    _prepareImmediateSwitch(_queue[_queueIndex]);
    unawaited(_persistQueue());
    _prewarmQueueWindow(includeCurrent: true);
    unawaited(_playTrackInternal(_queue[_queueIndex]));
  }

  // Oynatma
  Future<void> addToQueueEnd(Track t) async {
    _queue.add(t);
    _prewarmQueueWindow();
    unawaited(_persistQueue());
    _scheduleNotifyListeners();
  }

  // Oynatma
  Future<void> addToQueueNext(Track t) async {
    final insert = math.min(_queue.length, _queueIndex + 1);
    _queue.insert(insert, t);
    _prewarmQueueWindow();
    unawaited(_persistQueue());
    _scheduleNotifyListeners();
  }

  // Oynatma
  Future<void> removeFromQueueAt(int i) async {
    if (i < 0 || i >= _queue.length) return;
    final wasPlaying = i == _queueIndex;
    _queue.removeAt(i);
    if (_queue.isEmpty) {
      _queueIndex = 0;
      _current = null;
      try {
        await _player.stop();
      } catch (_) {}
    } else {
      if (i < _queueIndex) {
        _queueIndex--;
      } else if (wasPlaying) {
        if (_queueIndex >= _queue.length) {
          _queueIndex = _queue.length - 1;
        }
        unawaited(_persistQueue());
        _loadAndPlayCurrent();
        return;
      }
    }
    await _persistQueue();
    _scheduleNotifyListeners();
  }

  // Oynatma
  Future<void> reorderQueue(int oldIndex, int newIndex) async {
    if (oldIndex < 0 ||
        oldIndex >= _queue.length ||
        newIndex < 0 ||
        newIndex >= _queue.length) {
      return;
    }
    var ni = newIndex;
    if (ni > oldIndex) ni--;
    final t = _queue.removeAt(oldIndex);
    _queue.insert(ni, t);
    if (_queueIndex == oldIndex) {
      _queueIndex = ni;
    } else {
      if (oldIndex < _queueIndex && ni >= _queueIndex) {
        _queueIndex--;
      } else if (oldIndex > _queueIndex && ni <= _queueIndex) {
        _queueIndex++;
      }
    }
    await _persistQueue();
    _scheduleNotifyListeners();
  }

  // Ayar
  Future<void> setRepeatMode(RepeatMode m) async {
    _repeatMode = m;
    await _syncPlayerLoopMode();
    await _persistQueue();
    _scheduleNotifyListeners();
  }

  // Oynatma
  Future<void> _syncPlayerLoopMode() async {
    await _player.setLoopMode(switch (_repeatMode) {
      RepeatMode.one => LoopMode.one,
      RepeatMode.off || RepeatMode.all => LoopMode.all,
    });
  }

  // Ayar
  Future<void> setShuffle(bool v) async {
    _shuffle = v;
    if (v && _queue.length > 2) {
      final head = _queue.sublist(0, _queueIndex + 1);
      final tail = _queue.sublist(_queueIndex + 1)..shuffle(math.Random());
      _queue = [...head, ...tail];
    }
    await _persistQueue();
    _scheduleNotifyListeners();
  }

  // Oynatma
  Future<void> skipToNext() async {
    if (_queue.isEmpty) return;
    final seed = _current;
    var next = _nextDistinctQueueIndex(
      _current,
      wrap: _repeatMode == RepeatMode.all,
    );
    if (next == null) {
      final gen = ++_playGeneration;
      try {
        await _player.stop();
      } catch (_) {}
      final added =
          await _appendAutoplaySuggestions(seed: seed) ||
          await _appendFallbackAutoplaySuggestions(seed);
      if (gen != _playGeneration) return;
      if (!added && _queue.isNotEmpty) {
        _queueIndex = 0;
        await _persistQueue();
        _loadAndPlayCurrent();
        return;
      }
      next = _nextDistinctQueueIndex(seed);
      if (next == null) return;
    }
    _queueIndex = next;
    await _persistQueue();
    _loadAndPlayCurrent();
  }

  // Oynatma
  Future<void> skipToPrevious() async {
    if (_queue.isEmpty) return;
    if (_queueIndex > 0) {
      _queueIndex--;
      await _persistQueue();
      _loadAndPlayCurrent();
    } else if (_repeatMode == RepeatMode.all && _queue.length > 1) {
      _queueIndex = _queue.length - 1;
      await _persistQueue();
      _loadAndPlayCurrent();
    }
  }

  // Oynatma
  void _loadAndPlayCurrent() {
    if (_queue.isEmpty || _queueIndex < 0 || _queueIndex >= _queue.length) {
      return;
    }
    final track = _queue[_queueIndex];
    _prepareImmediateSwitch(track);
    unawaited(_persistQueue());
    _prewarmQueueWindow(includeCurrent: true);
    unawaited(_playTrackInternal(track));
  }

  // Oynatma
  void _prepareImmediateSwitch(Track track) {
    ++_playGeneration;
    _lastError = null;
    _current = track;
    _sourceWindowStartQueueIndex = _queueIndex;
    _sourceWindowLength = 1;
    _sourceWindowQueueIndices = [_queueIndex];
    unawaited(_player.stop());
    unawaited(updateDynamicColorFromTrack(track));
    _scheduleNotifyListeners();
  }

  // Oynatma
  Future<void> _playTrackInternal(Track track) async {
    final gen = ++_playGeneration;
    final headersFull = <String, String>{
      ..._kYoutubeStreamHeaders,
      'User-Agent': _kYoutubeUserAgent,
    };

    try {
      if (_player.playing || _player.audioSource != null) {
        try {
          await _player.stop();
        } catch (_) {}
      }
      if (gen != _playGeneration) return;

      if (await _tryPlayOffline(track, gen)) {
        await _onPlaySuccess(track);
        return;
      }

      var candidates = await _loadPlaybackCandidatesForTrack(track);
      if (gen != _playGeneration) return;

      if (candidates.isEmpty) {
        throw StateError('Oynatılabilir akış bulunamadı.');
      }
      Object? lastErr;

      // Oynatma
      Future<bool> tryPlay(
        List<_PlaybackCandidate> playbackCandidates,
        Map<String, String>? headers,
      ) async {
        final attempts = _attemptableCandidates(
          track.id,
          playbackCandidates,
          headers,
        );
        for (final c in attempts) {
          if (gen != _playGeneration) return false;
          try {
            await _player.setSpeed(_playbackSpeed);
            final source = await _audioSourceFor(track, c, headers);
            final window = await _playbackWindowFor(source, headersFull);
            if (gen != _playGeneration) return false;
            if (window.sources.length > 1) {
              await _player.setAudioSources(
                window.sources,
                initialIndex: window.initialIndex,
                initialPosition: Duration.zero,
              );
            } else {
              await _player.setAudioSource(source);
            }
            if (gen != _playGeneration) return false;
            await _player.setVolume(_crossfadeMs > 0 ? 0 : 1);
            await _player.play();
            unawaited(_fadeVolumeIn(gen));
            if (kDebugMode) {
              debugPrint(
                'Musicaly: çalıyor - ${c.label} (headers=${headers != null})',
              );
            }
            return true;
          } catch (e, st) {
            lastErr = e;
            _candidateLru.remove(track.id);
            _markCandidateFailed(track.id, c, headers);
            if (kDebugMode) {
              debugPrint('Akış başarısız (${c.label}): $e\n$st');
            }
          }
        }
        return false;
      }

      List<Map<String, String>?> headerAttemptsFor(
        List<_PlaybackCandidate> playbackCandidates,
      ) {
        final hasGoogleVideo = playbackCandidates.any(
          (candidate) => _isGoogleVideoUrl(candidate.url),
        );
        if (track.source == TrackSource.youtube && !hasGoogleVideo) {
          return <Map<String, String>?>[null];
        }
        return <Map<String, String>?>[null, headersFull];
      }

      for (final headers in headerAttemptsFor(candidates)) {
        if (await tryPlay(candidates, headers)) {
          await _onPlaySuccess(track);
          return;
        }
        if (gen != _playGeneration) return;
      }

      if (_hasBackendPlaybackCandidates(candidates) &&
          _audioApiService.hasConfiguredBackend) {
        try {
          final directCandidates = await _loadDirectFallbackPlaybackCandidates(
            track,
          );
          if (gen != _playGeneration) return;
          for (final headers in headerAttemptsFor(directCandidates)) {
            if (await tryPlay(directCandidates, headers)) {
              await _onPlaySuccess(track);
              return;
            }
            if (gen != _playGeneration) return;
          }
          candidates = directCandidates;
        } catch (directError, directStack) {
          if (kDebugMode) {
            debugPrint(
              'Backend stream basarisiz, direkt akis alinamadi: '
              '$directError\n$directStack',
            );
          }
        }
      }

      if (_hasDirectFallbackCandidates(candidates) &&
          _audioApiService.hasConfiguredBackend) {
        final alternative = await _loadAlternativeBackendPlaybackCandidate(
          track,
        );
        if (gen != _playGeneration) return;
        if (alternative != null) {
          final alternativeCandidates = [alternative];
          for (final headers in headerAttemptsFor(alternativeCandidates)) {
            if (await tryPlay(alternativeCandidates, headers)) {
              await _onPlaySuccess(track);
              return;
            }
            if (gen != _playGeneration) return;
          }
        }
      }

      _manifestLru.remove(track.id);
      _candidateLru.remove(track.id);
      candidates = await _loadPlaybackCandidatesForTrack(track);
      if (gen != _playGeneration) return;

      for (final headers in headerAttemptsFor(candidates)) {
        if (await tryPlay(candidates, headers)) {
          await _onPlaySuccess(track);
          return;
        }
        if (gen != _playGeneration) return;
      }

      throw lastErr ?? StateError('Hiçbir akış oynatılamadı');
    } catch (e, st) {
      if (gen != _playGeneration) return;
      _manifestLru.remove(track.id);
      _candidateLru.remove(track.id);
      if (kDebugMode) {
        debugPrint('playTrack: $e\n$st');
      }
      if (await _tryNextAfterPlaybackFailure(track)) {
        return;
      }
      _lastError = 'Çalınamadı: $e';
      _scheduleNotifyListeners();
    }
  }

  // Oynatma
  Future<bool> _tryNextAfterPlaybackFailure(Track failed) async {
    final currentMatches =
        _current?.id == failed.id &&
        _queue.isNotEmpty &&
        _queueIndex >= 0 &&
        _queueIndex < _queue.length &&
        _queue[_queueIndex].id == failed.id;
    if (!currentMatches || _queueIndex >= _queue.length - 1) {
      return false;
    }

    _lastError = 'Bu parça açılamadı; sıradaki deneniyor.';
    _queueIndex++;
    await _persistQueue();
    _scheduleNotifyListeners();
    _loadAndPlayCurrent();
    return true;
  }

  // Oynatma
  Future<void> _onPlaySuccess(Track track) async {
    _persistRecentlyPlayed(track);
    _prewarmQueueWindow();
    await _appendPlaybackHistory(
      PlaybackHistoryEntry(
        playedAt: DateTime.now(),
        track: track,
        listenedMs: null,
      ),
    );
  }

  // Indirme
  Future<bool> _tryPlayOffline(Track track, int generation) async {
    final offline = _offlineEntryFor(track);
    if (offline == null) return false;
    final file = File(offline.path);
    if (!file.existsSync()) {
      await _removeOfflineTrack(track);
      return false;
    }
    try {
      await _player.setSpeed(_playbackSpeed);
      _sourceWindowStartQueueIndex = _queueIndex;
      _sourceWindowLength = 1;
      _sourceWindowQueueIndices = [_queueIndex];
      await _player.setAudioSource(
        AudioSource.file(offline.path, tag: _mediaItemFor(track)),
      );
      if (generation != _playGeneration) return true;
      await _player.setVolume(_crossfadeMs > 0 ? 0 : 1);
      await _player.play();
      unawaited(_fadeVolumeIn(generation));
      return true;
    } catch (_) {
      return false;
    }
  }

  // Islem
  void _onProcessingState(ProcessingState s) {
    if (s == ProcessingState.completed) {
      unawaited(_handlePlaybackCompleted());
    }
  }

  // Oynatma
  Future<void> _handlePlaybackCompleted() async {
    final completed = _current;
    final dur = _player.duration;
    final pos = _player.position;
    if (dur != null) {
      final ms = math.min(dur.inMilliseconds, pos.inMilliseconds);
      await updateLastHistoryListened(ms);
    }
    if (_repeatMode == RepeatMode.one) {
      try {
        await _player.setVolume(1);
        await _player.seek(Duration.zero);
        await _player.play();
      } catch (_) {}
      return;
    }
    if (_radioActive) {
      await _appendAutoplaySuggestions(seed: completed);
    }

    final nextIndex = _nextDistinctQueueIndex(completed);
    if (nextIndex != null) {
      _queueIndex = nextIndex;
      await _persistQueue();
      _loadAndPlayCurrent();
      return;
    }

    final added = await _appendAutoplaySuggestions(seed: completed);
    if (added) {
      final autoplayIndex = _nextDistinctQueueIndex(completed);
      if (autoplayIndex != null) {
        _queueIndex = autoplayIndex;
        await _persistQueue();
        _loadAndPlayCurrent();
        return;
      }
    }

    final fallbackAdded = await _appendFallbackAutoplaySuggestions(completed);
    if (fallbackAdded) {
      final fallbackIndex = _nextDistinctQueueIndex(completed);
      if (fallbackIndex != null) {
        _queueIndex = fallbackIndex;
        await _persistQueue();
        _loadAndPlayCurrent();
        return;
      }
    }

    if (_repeatMode == RepeatMode.all && _queue.isNotEmpty) {
      final loopIndex = _nextDistinctQueueIndex(completed, wrap: true);
      if (loopIndex == null) return;
      _queueIndex = loopIndex;
      await _persistQueue();
      _loadAndPlayCurrent();
      return;
    }

    if (_queue.isNotEmpty) {
      final loopIndex = _nextDistinctQueueIndex(completed, wrap: true) ?? 0;
      _queueIndex = loopIndex.clamp(0, _queue.length - 1);
      await _persistQueue();
      _loadAndPlayCurrent();
    }
  }

  // Islem
  void _onPositionTick(Duration pos) {
    if (_sleepUntil != null && DateTime.now().isAfter(_sleepUntil!)) {
      _sleepUntil = null;
      _sleepTicker?.cancel();
      unawaited(_player.pause());
      _scheduleNotifyListeners();
    }
    if (_crossfadeMs > 0 && _player.playing) {
      final dur = _player.duration;
      if (dur != null && dur.inMilliseconds > 0) {
        final remainMs = (dur - pos).inMilliseconds;
        if (remainMs > 0 && remainMs <= _crossfadeMs) {
          final v = remainMs / _crossfadeMs;
          unawaited(_player.setVolume(v.clamp(0.0, 1.0)));
        }
      }
    }
  }

  // Oynatma
  Future<void> _fadeVolumeIn(int generation) async {
    if (_crossfadeMs <= 0) return;
    const steps = 8;
    final stepMs = math.max(40, _crossfadeMs ~/ steps);
    for (var i = 1; i <= steps; i++) {
      await Future<void>.delayed(Duration(milliseconds: stepMs));
      if (generation != _playGeneration || _disposed) return;
      if (!_player.playing) return;
      await _player.setVolume((i / steps).clamp(0.0, 1.0));
    }
  }

  // Ayar
  void setSleepTimerMinutes(int? minutes) {
    _sleepTicker?.cancel();
    if (minutes == null || minutes <= 0) {
      _sleepUntil = null;
      _scheduleNotifyListeners();
      return;
    }
    _sleepUntil = DateTime.now().add(Duration(minutes: minutes));
    _sleepTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      _onPositionTick(_player.position);
    });
    _scheduleNotifyListeners();
  }

  // Oynatma
  Future<void> setPlaybackSpeed(double speed) async {
    _playbackSpeed = speed.clamp(0.75, 1.5);
    try {
      await _player.setSpeed(_playbackSpeed);
    } catch (_) {}
    await saveSettings();
  }

  // Oynatma
  Future<void> pause() => _player.pause();
  // Oynatma
  Future<void> resume() => _resumeOrLoadCurrent();
  // Oynatma
  Future<void> seek(Duration d) => _player.seek(d);

  // Oynatma
  Future<void> togglePlayPause() async {
    if (_player.playing && !_needsPlaybackSource()) {
      await _player.pause();
    } else {
      await _resumeOrLoadCurrent();
    }
  }

  // Oynatma
  bool _needsPlaybackSource() {
    if (_lastError != null && _currentQueueTrack() != null) return true;
    return _player.audioSource == null ||
        _player.processingState == ProcessingState.idle;
  }

  // Oynatma
  Track? _currentQueueTrack() {
    if (_queue.isNotEmpty && _queueIndex >= 0 && _queueIndex < _queue.length) {
      return _queue[_queueIndex];
    }
    return _current;
  }

  // Oynatma
  Future<void> _resumeOrLoadCurrent() async {
    final track = _currentQueueTrack();
    if (_needsPlaybackSource() && track != null) {
      if (_queue.isEmpty) {
        _queue = [track];
        _queueIndex = 0;
        unawaited(_persistQueue());
      }
      _prepareImmediateSwitch(track);
      await _playTrackInternal(track);
      return;
    }
    if (_player.processingState == ProcessingState.completed) {
      await _player.seek(Duration.zero);
    }
    await _player.play();
  }

  // Indirme
  Future<bool> requestDownloadPermissions() async {
    if (Platform.isAndroid) {
      final notif = await Permission.notification.request();
      if (notif.isPermanentlyDenied) return false;
    }
    return true;
  }

  // Indirme
  Future<void> enqueueDownload(Track track) async {
    if (isDownloaded(track)) {
      _downloadQueueMessage = 'Bu şarkı zaten cihazda.';
      _scheduleNotifyListeners();
      return;
    }
    final active = _activeDownloadTrack;
    if (active != null && active.id == track.id && active.source == track.source) {
      return;
    }
    if (_downloadQueue.any(
      (job) => job.track.id == track.id && job.track.source == track.source,
    )) {
      return;
    }
    _downloadQueue.add(
      OfflineDownloadJob(
        track: track,
        queuedAt: DateTime.now(),
        state: OfflineDownloadState.queued,
      ),
    );
    _downloadQueueMessage = 'İndirme kuyruğuna eklendi.';
    await _persistDownloadQueue();
    _scheduleNotifyListeners();
    unawaited(_pumpDownloadQueue());
  }

  // Indirme
  Future<void> enqueueDownloads(Iterable<Track> tracks) async {
    for (final track in tracks) {
      await enqueueDownload(track);
    }
  }

  // Indirme
  Future<void> removeDownloadJobAt(int index) async {
    if (index < 0 || index >= _downloadQueue.length) return;
    _downloadQueue.removeAt(index);
    await _persistDownloadQueue();
    _scheduleNotifyListeners();
  }

  // Indirme
  Future<void> clearDownloadQueue() async {
    _downloadQueue.clear();
    await _persistDownloadQueue();
    _scheduleNotifyListeners();
  }

  // Indirme
  Future<void> _pumpDownloadQueue() async {
    if (_downloadQueueRunning) return;
    _downloadQueueRunning = true;
    _scheduleNotifyListeners();
    try {
      while (_downloadQueue.isNotEmpty) {
        final job = _downloadQueue.removeAt(0);
        if (isDownloaded(job.track)) {
          await _persistDownloadQueue();
          continue;
        }
        _activeDownloadTrack = job.track;
        _downloadQueueMessage = 'İndiriliyor: ${job.track.title}';
        await _persistDownloadQueue();
        _scheduleNotifyListeners();
        try {
          await _downloadTrackToOfflineLibrary(job.track);
          _downloadQueueMessage = 'İndirildi: ${job.track.title}';
        } catch (e) {
          _downloadQueueMessage = 'İndirme başarısız: ${job.track.title}';
          _downloadQueue.add(
            job.copyWith(state: OfflineDownloadState.failed, error: '$e'),
          );
          await _persistDownloadQueue();
          break;
        } finally {
          _activeDownloadTrack = null;
          _scheduleNotifyListeners();
        }
      }
    } finally {
      _downloadQueueRunning = false;
      await _persistDownloadQueue();
      _scheduleNotifyListeners();
    }
  }

  // Indirme
  Future<void> _downloadTrackToOfflineLibrary(Track track) async {
    final existing = _offlineEntryFor(track);
    if (existing != null && File(existing.path).existsSync()) return;

    final manifest = await _loadManifest(track.id);
    final audio = _pickDownloadStream(manifest);

    final dir = await getApplicationDocumentsDirectory();
    final safe = _safeFileBase('${track.id}_${track.title}');
    final ext = audio.container.name;
    final file = File('${dir.path}${Platform.pathSeparator}$safe.$ext');
    final part = File('${file.path}.part');

    final dlHeaders = <String, String>{
      ..._kYoutubeStreamHeaders,
      'User-Agent': _kYoutubeUserAgent,
    };

    if (part.existsSync()) {
      await part.delete();
    }
    await _downloadDio.downloadUri(
      audio.url,
      part.path,
      options: Options(headers: dlHeaders, responseType: ResponseType.bytes),
    );
    if (file.existsSync()) {
      await file.delete();
    }
    await part.rename(file.path);
    await _upsertOfflineTrack(
      OfflineTrack(
        track: track,
        path: file.path,
        savedAt: DateTime.now(),
        bytes: await file.length(),
      ),
    );
  }

  // Indirme
  Future<void> downloadTrack(Track track) async {
    final useOfflineLibrary = DateTime.now().microsecondsSinceEpoch >= 0;
    if (useOfflineLibrary) {
      await _downloadTrackToOfflineLibrary(track);
      return;
    }
    if (!FlutterDownloader.initialized) {
      throw StateError('FlutterDownloader başlatılmadı');
    }
    final ok = await requestDownloadPermissions();
    if (!ok) {
      throw Exception('Bildirim izni gerekli (indirme bildirimi için).');
    }

    final manifest = await _loadManifest(track.id);
    final audio = _pickDownloadStream(manifest);

    final dir = await getApplicationDocumentsDirectory();
    final safe = _safeFileBase('${track.id}_${track.title}');
    final ext = audio.container.name;

    final dlHeaders = <String, String>{
      ..._kYoutubeStreamHeaders,
      'User-Agent': _kYoutubeUserAgent,
    };

    await FlutterDownloader.enqueue(
      url: audio.url.toString(),
      savedDir: dir.path,
      fileName: '$safe.$ext',
      headers: dlHeaders,
      showNotification: true,
      openFileFromNotification: true,
      saveInPublicStorage: true,
    );
  }

  // Indirme
  Future<List<FileSystemEntity>> listLocalDownloads() async {
    final offline = await listOfflineTracks();
    if (offline.isNotEmpty) {
      return offline.map((e) => File(e.path)).toList();
    }
    final dir = await getApplicationDocumentsDirectory();
    final files =
        dir.listSync().whereType<File>().where((f) {
          final n = f.path.toLowerCase();
          return n.endsWith('.m4a') ||
              n.endsWith('.webm') ||
              n.endsWith('.opus') ||
              n.endsWith('.mp3');
        }).toList()..sort(
          (a, b) => b.statSync().modified.compareTo(a.statSync().modified),
        );
    return files;
  }

  // Indirme
  Future<List<OfflineTrack>> listOfflineTracks() async {
    final entries = _loadOfflineTracks();
    var changed = false;
    final existing = <OfflineTrack>[];
    for (final entry in entries) {
      final file = File(entry.path);
      if (file.existsSync()) {
        existing.add(
          OfflineTrack(
            track: entry.track,
            path: entry.path,
            savedAt: entry.savedAt,
            bytes: file.lengthSync(),
          ),
        );
      } else {
        changed = true;
      }
    }
    if (changed) {
      await _saveOfflineTracks(existing);
    }
    existing.sort((a, b) => b.savedAt.compareTo(a.savedAt));
    return existing;
  }

  // Indirme
  Future<OfflineStorageSummary> offlineStorageSummary() async {
    final tracks = await listOfflineTracks();
    return OfflineStorageSummary(
      trackCount: tracks.length,
      bytes: tracks.fold<int>(0, (sum, item) => sum + item.bytes),
    );
  }

  // Indirme
  Future<void> deleteOfflineTrack(Track track) async {
    final entry = _offlineEntryFor(track);
    if (entry != null) {
      final file = File(entry.path);
      if (file.existsSync()) {
        try {
          await file.delete();
        } catch (_) {}
      }
    }
    await _removeOfflineTrack(track);
  }

  // Indirme
  Future<void> clearOfflineLibrary() async {
    final tracks = await listOfflineTracks();
    for (final entry in tracks) {
      final file = File(entry.path);
      if (file.existsSync()) {
        try {
          await file.delete();
        } catch (_) {}
      }
    }
    await _saveOfflineTracks(const []);
  }

  // Oynatma
  Future<void> playOfflineTrack(OfflineTrack entry) async {
    final file = File(entry.path);
    if (!file.existsSync()) {
      await _removeOfflineTrack(entry.track);
      throw StateError('Dosya cihazda bulunamadi.');
    }
    _queue = [entry.track];
    _queueIndex = 0;
    _prepareImmediateSwitch(entry.track);
    await _persistQueue();
    await _playTrackInternal(entry.track);
  }

  // Oynatma
  Future<void> playLocalFile(String path) async {
    final gen = ++_playGeneration;
    _lastError = null;
    final file = File(path);
    final name = file.uri.pathSegments.isNotEmpty
        ? file.uri.pathSegments.last
        : path;
    final pseudo = Track(
      id: 'local_${path.hashCode}',
      title: name.replaceAll(RegExp(r'\.[^.]+$'), ''),
      author: 'Cihaz',
      duration: null,
    );
    _current = pseudo;
    _queue = [pseudo];
    _queueIndex = 0;
    await _persistQueue();
    _scheduleNotifyListeners();
    try {
      await _player.stop();
      await _player.setAudioSource(
        AudioSource.file(path, tag: _mediaItemFor(pseudo)),
      );
      if (gen != _playGeneration) return;
      await _player.setSpeed(_playbackSpeed);
      await _player.play();
    } catch (e) {
      _lastError = e.toString();
      _scheduleNotifyListeners();
      rethrow;
    }
  }

  // Indirme
  List<OfflineTrack> _loadOfflineTracks() {
    try {
      final raw = _box.get(_kOfflineTracksKey) as String?;
      if (raw == null || raw.isEmpty) return const [];
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(OfflineTrack.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  // Indirme
  Future<void> _saveOfflineTracks(List<OfflineTrack> tracks) async {
    await _box.put(
      _kOfflineTracksKey,
      jsonEncode(tracks.map((e) => e.toJson()).toList()),
    );
    _scheduleNotifyListeners();
  }

  // Indirme
  OfflineTrack? _offlineEntryFor(Track track) {
    for (final entry in _loadOfflineTracks()) {
      if (entry.track.id == track.id && entry.track.source == track.source) {
        return entry;
      }
    }
    return null;
  }

  // Indirme
  Future<void> _upsertOfflineTrack(OfflineTrack entry) async {
    final list = _loadOfflineTracks()
        .where(
          (x) =>
              x.track.id != entry.track.id ||
              x.track.source != entry.track.source,
        )
        .toList();
    list.insert(0, entry);
    await _saveOfflineTracks(list);
  }

  // Indirme
  Future<void> _removeOfflineTrack(Track track) async {
    final list = _loadOfflineTracks()
        .where((x) => x.track.id != track.id || x.track.source != track.source)
        .toList();
    await _saveOfflineTracks(list);
  }

  // Indirme
  Future<void> _wifiAutoDownloadTick() async {
    if (!_wifiAutoDownload) return;
    for (final t in favorites()) {
      if (_wifiDlQueued.contains(t.id)) continue;
      _wifiDlQueued.add(t.id);
      try {
        await enqueueDownload(t);
      } catch (_) {}
      await Future<void>.delayed(const Duration(seconds: 2));
    }
  }

  // Indirme
  static String _safeFileBase(String raw) {
    final cleaned = raw
        .replaceAll(RegExp(r'[<>:"/\\|?*]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty) return 'musicaly_track';
    return cleaned.length > 80 ? cleaned.substring(0, 80) : cleaned;
  }

  @override
  // Temizlik
  void dispose() {
    _disposed = true;
    _sleepTicker?.cancel();
    _playerStateSub?.cancel();
    _completedSub?.cancel();
    _positionSub?.cancel();
    _currentIndexSub?.cancel();
    _connectivitySub?.cancel();
    _player.dispose();
    _yt.close();
    super.dispose();
  }
}
