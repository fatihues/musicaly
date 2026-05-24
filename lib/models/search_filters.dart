// Filtre
// Model
class SearchFilters {
  // Kurucu
  const SearchFilters({
    this.musicOnly = false,
    this.videoOnly = false,
    this.excludeLive = false,
    this.minDuration,
    this.maxDuration,
  });

  final bool musicOnly;
  final bool videoOnly;
  final bool excludeLive;
  final Duration? minDuration;
  final Duration? maxDuration;

  SearchFilters copyWith({
    bool? musicOnly,
    bool? videoOnly,
    bool? excludeLive,
    Duration? minDuration,
    Duration? maxDuration,
  }) {
    return SearchFilters(
      musicOnly: musicOnly ?? this.musicOnly,
      videoOnly: videoOnly ?? this.videoOnly,
      excludeLive: excludeLive ?? this.excludeLive,
      minDuration: minDuration ?? this.minDuration,
      maxDuration: maxDuration ?? this.maxDuration,
    );
  }

  // Islem
  bool get hasAny =>
      musicOnly ||
      videoOnly ||
      excludeLive ||
      minDuration != null ||
      maxDuration != null;
}
