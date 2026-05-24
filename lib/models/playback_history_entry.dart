// Gecmis
import 'track.dart';

// Model
/// Tam çalma geçmişi satırı.
class PlaybackHistoryEntry {
  // Kurucu
  const PlaybackHistoryEntry({
    required this.playedAt,
    required this.track,
    this.listenedMs,
  });

  final DateTime playedAt;
  final Track track;

  /// Oynatılan süre (tamamlanınca veya geçişte doldurulur).
  final int? listenedMs;

  // Islem
  Map<String, dynamic> toJson() => {
    'playedAtMs': playedAt.millisecondsSinceEpoch,
    'track': track.toJson(),
    'listenedMs': listenedMs,
  };

  factory PlaybackHistoryEntry.fromJson(Map<String, dynamic> json) {
    return PlaybackHistoryEntry(
      playedAt: DateTime.fromMillisecondsSinceEpoch(json['playedAtMs'] as int),
      track: Track.fromJson(Map<String, dynamic>.from(json['track'] as Map)),
      listenedMs: json['listenedMs'] as int?,
    );
  }
}
