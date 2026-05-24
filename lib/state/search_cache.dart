// Onbellek
import '../models/track.dart';

// Durum
/// Arama sonuçları için basit LRU + TTL (düşük ağ yükü, eski cihaz dostu).
class SearchResultCache {
  SearchResultCache({
    this.maxEntries = 32,
    this.ttl = const Duration(minutes: 20),
  });

  final int maxEntries;
  final Duration ttl;

  final _map = <String, ({DateTime at, List<Track> tracks})>{};

  // Islem
  String _norm(String q) => q.trim().toLowerCase();

  // Liste
  List<Track>? get(String query) {
    final key = _norm(query);
    final e = _map[key];
    if (e == null) return null;
    if (DateTime.now().difference(e.at) > ttl) {
      _map.remove(key);
      return null;
    }
    return List<Track>.from(e.tracks);
  }

  // Liste
  void put(String query, List<Track> tracks) {
    final key = _norm(query);
    _map[key] = (at: DateTime.now(), tracks: List<Track>.from(tracks));
    while (_map.length > maxEntries) {
      String? oldestKey;
      DateTime? oldestAt;
      for (final e in _map.entries) {
        if (oldestAt == null || e.value.at.isBefore(oldestAt)) {
          oldestAt = e.value.at;
          oldestKey = e.key;
        }
      }
      if (oldestKey != null) _map.remove(oldestKey);
    }
  }

  // Islem
  void clear() => _map.clear();

  // Ayar
  void setTtlEntries({Duration? ttl, int? maxEntries}) {
    // runtime tuning from settings — handled by controller recreating cache
  }
}
