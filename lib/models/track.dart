// Sarki
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

// Kaynak
enum TrackSource { youtube, soundCloud }

// Model
/// Uygulama genelinde kullanilan sade sarki modeli.
class Track {
  // Kurucu
  const Track({
    required this.id,
    required this.title,
    required this.author,
    this.duration,
    this.channelId,
    this.description,
    this.isLive = false,
    this.source = TrackSource.youtube,
    this.artworkUrl,
    this.streamUrl,
    this.webpageUrl,
  });

  final String id;
  final String title;
  final String author;
  final Duration? duration;
  final String? channelId;
  final String? description;
  final bool isLive;
  final TrackSource source;
  final String? artworkUrl;
  final String? streamUrl;
  final String? webpageUrl;

  /// [lowRes]: dusuk bellek / yavas cihazlar icin kucuk kapak.
  String thumbnailUrl({bool lowRes = false}) {
    if (artworkUrl != null && artworkUrl!.isNotEmpty) {
      return lowRes
          ? artworkUrl!.replaceAll('large.jpg', 't120x120.jpg')
          : artworkUrl!;
    }
    if (lowRes) {
      return 'https://img.youtube.com/vi/$id/default.jpg';
    }
    return 'https://img.youtube.com/vi/$id/hqdefault.jpg';
  }

  factory Track.fromVideo(Video video) {
    return Track(
      id: video.id.value,
      title: video.title,
      author: video.author,
      duration: video.duration,
      channelId: video.channelId.value,
      description: video.description,
      isLive: video.isLive,
    );
  }

  // Islem
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'author': author,
    'durationMs': duration?.inMilliseconds,
    if (channelId != null) 'channelId': channelId,
    if (description != null && description!.isNotEmpty)
      'description': description,
    'isLive': isLive,
    'source': source.name,
    if (artworkUrl != null && artworkUrl!.isNotEmpty) 'artworkUrl': artworkUrl,
    if (streamUrl != null && streamUrl!.isNotEmpty) 'streamUrl': streamUrl,
    if (webpageUrl != null && webpageUrl!.isNotEmpty) 'webpageUrl': webpageUrl,
  };

  factory Track.fromJson(Map<String, dynamic> json) {
    final ms = json['durationMs'] as int?;
    final sourceName = json['source'] as String? ?? TrackSource.youtube.name;
    return Track(
      id: json['id'] as String,
      title: json['title'] as String,
      author: json['author'] as String,
      duration: ms != null ? Duration(milliseconds: ms) : null,
      channelId: json['channelId'] as String?,
      description: json['description'] as String?,
      isLive: json['isLive'] as bool? ?? false,
      source: TrackSource.values.firstWhere(
        (source) => source.name == sourceName,
        orElse: () => TrackSource.youtube,
      ),
      artworkUrl: json['artworkUrl'] as String?,
      streamUrl: json['streamUrl'] as String?,
      webpageUrl: json['webpageUrl'] as String?,
    );
  }

  @override
  // Islem
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Track &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          source == other.source;

  @override
  // Islem
  int get hashCode => Object.hash(id, source);
}
