// Liste
import 'track.dart';

// Model
class UserPlaylist {
  // Kurucu
  const UserPlaylist({
    required this.id,
    required this.name,
    required this.tracks,
  });

  final String id;
  final String name;
  final List<Track> tracks;

  UserPlaylist copyWith({String? id, String? name, List<Track>? tracks}) {
    return UserPlaylist(
      id: id ?? this.id,
      name: name ?? this.name,
      tracks: tracks ?? this.tracks,
    );
  }

  // Islem
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'tracks': tracks.map((e) => e.toJson()).toList(),
  };

  factory UserPlaylist.fromJson(Map<String, dynamic> json) {
    final raw = json['tracks'] as List<dynamic>? ?? [];
    return UserPlaylist(
      id: json['id'] as String,
      name: json['name'] as String,
      tracks: raw
          .map((e) => Track.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }
}
