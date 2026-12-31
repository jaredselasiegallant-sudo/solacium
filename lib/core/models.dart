enum MediaKind { movie, show }

const defaultLanguage = 'en-US';

/// Languages offered for movie and TV details, by TMDB code. English fills in whatever
/// a title doesn't have in the chosen one.
const metadataLanguages = {
  defaultLanguage: 'English',
  'zh-CN': '简体中文 (Chinese, Simplified)',
  'fr-FR': 'Français (French)',
  'de-DE': 'Deutsch (German)',
  'it-IT': 'Italiano (Italian)',
  'ja-JP': '日本語 (Japanese)',
  'es-ES': 'Español (Spanish)',
};

/// Two- and three-letter tags used by external and embedded subtitle tracks.
const subtitleLanguages = {
  'en,eng': 'English',
  'zh,zho,chi': 'Chinese',
  'fr,fra,fre': 'French',
  'de,deu,ger': 'German',
  'it,ita': 'Italian',
  'ja,jpn': 'Japanese',
  'es,spa': 'Spanish',
  'ko,kor': 'Korean',
  'pt,por': 'Portuguese',
  'ar,ara': 'Arabic',
  'hi,hin': 'Hindi',
};

/// Where a title's details come from. TMDB is the default; IMDb data comes through
/// OMDb, with the user's own key.
enum MetaSource {
  tmdb('TMDB'),
  imdb('IMDb');

  final String label;
  const MetaSource(this.label);

  static MetaSource parse(String? s) => s == 'imdb' ? imdb : tmdb;
}

class CastMember {
  final String name;
  final String character;
  final String? profilePath;

  const CastMember(this.name, this.character, this.profilePath);

  Map<String, dynamic> toJson() => {'name': name, 'character': character, 'profilePath': profilePath};
  factory CastMember.fromJson(Map<String, dynamic> j) =>
      CastMember(j['name'] ?? '', j['character'] ?? '', j['profilePath']);
}

class EpisodeMeta {
  final String name;
  final String overview;
  final String? stillPath;
  final int? runtime;

  const EpisodeMeta({required this.name, this.overview = '', this.stillPath, this.runtime});

  Map<String, dynamic> toJson() => {'name': name, 'overview': overview, 'stillPath': stillPath, 'runtime': runtime};
  factory EpisodeMeta.fromJson(Map<String, dynamic> j) =>
      EpisodeMeta(name: j['name'] ?? '', overview: j['overview'] ?? '', stillPath: j['stillPath'], runtime: j['runtime']);
}

/// Details fetched from TMDB or IMDb.
class Metadata {
  final MetaSource source;

  /// The language these details were asked for in, like "fr-FR".
  final String language;

  /// Set for details from TMDB. IMDb-sourced details only have [imdbId].
  final int? tmdbId;
  final String title;
  final String overview;
  final String tagline;
  final String? posterPath;
  final String? backdropPath;
  final double rating;
  final int voteCount;
  final String? releaseDate;
  final int? runtime;
  final List<String> genres;
  final String? certification;
  final List<CastMember> cast;
  final String? director;
  final String? imdbId;
  final String? trailerKey;
  final int? seasonCount;

  /// "season:episode" -> episode details, for shows.
  final Map<String, EpisodeMeta> episodes;

  const Metadata({
    this.source = MetaSource.tmdb,
    this.language = defaultLanguage,
    this.tmdbId,
    required this.title,
    this.overview = '',
    this.tagline = '',
    this.posterPath,
    this.backdropPath,
    this.rating = 0,
    this.voteCount = 0,
    this.releaseDate,
    this.runtime,
    this.genres = const [],
    this.certification,
    this.cast = const [],
    this.director,
    this.imdbId,
    this.trailerKey,
    this.seasonCount,
    this.episodes = const {},
  });

  int? get year => (releaseDate != null && releaseDate!.length >= 4) ? int.tryParse(releaseDate!.substring(0, 4)) : null;

  Metadata withEpisodes(Map<String, EpisodeMeta> eps) => Metadata(
        source: source, language: language, tmdbId: tmdbId, title: title, overview: overview, tagline: tagline, posterPath: posterPath,
        backdropPath: backdropPath, rating: rating, voteCount: voteCount, releaseDate: releaseDate,
        runtime: runtime, genres: genres, certification: certification, cast: cast, director: director,
        imdbId: imdbId, trailerKey: trailerKey, seasonCount: seasonCount, episodes: eps,
      );

  Map<String, dynamic> toJson() => {
        'source': source.name, 'language': language, 'tmdbId': tmdbId, 'title': title, 'overview': overview, 'tagline': tagline,
        'posterPath': posterPath, 'backdropPath': backdropPath, 'rating': rating, 'voteCount': voteCount,
        'releaseDate': releaseDate, 'runtime': runtime, 'genres': genres, 'certification': certification,
        'cast': cast.map((c) => c.toJson()).toList(), 'director': director, 'imdbId': imdbId,
        'trailerKey': trailerKey, 'seasonCount': seasonCount,
        'episodes': episodes.map((k, v) => MapEntry(k, v.toJson())),
      };

  factory Metadata.fromJson(Map<String, dynamic> j) => Metadata(
        source: MetaSource.parse(j['source']),
        language: j['language'] ?? defaultLanguage,
        tmdbId: j['tmdbId'],
        title: j['title'] ?? '',
        overview: j['overview'] ?? '',
        tagline: j['tagline'] ?? '',
        posterPath: j['posterPath'],
        backdropPath: j['backdropPath'],
        rating: (j['rating'] as num?)?.toDouble() ?? 0,
        voteCount: j['voteCount'] ?? 0,
        releaseDate: j['releaseDate'],
        runtime: j['runtime'],
        genres: (j['genres'] as List?)?.cast<String>() ?? const [],
        certification: j['certification'],
        cast: (j['cast'] as List?)?.map((c) => CastMember.fromJson(c)).toList() ?? const [],
        director: j['director'],
        imdbId: j['imdbId'],
        trailerKey: j['trailerKey'],
        seasonCount: j['seasonCount'],
        episodes: (j['episodes'] as Map<String, dynamic>?)?.map((k, v) => MapEntry(k, EpisodeMeta.fromJson(v))) ?? const {},
      );
}

class EpisodeFile {
  final String path;
  final int season;
  final int episode;

  const EpisodeFile(this.path, this.season, this.episode);

  String get key => '$season:$episode';
  String get code => 'S${season.toString().padLeft(2, '0')}E${episode.toString().padLeft(2, '0')}';

  Map<String, dynamic> toJson() => {'path': path, 'season': season, 'episode': episode};
  factory EpisodeFile.fromJson(Map<String, dynamic> j) => EpisodeFile(j['path'], j['season'], j['episode']);
}

/// A movie, or a show with its episode files.
class LibraryItem {
  final String id;
  final MediaKind kind;
  String parsedTitle;
  int? parsedYear;
  String? moviePath;
  List<EpisodeFile> episodes;
  DateTime added;
  Metadata? meta;

  /// True once we've tried TMDB, so unmatched items aren't searched on every scan.
  bool matchAttempted;

  LibraryItem({
    required this.id,
    required this.kind,
    required this.parsedTitle,
    this.parsedYear,
    this.moviePath,
    List<EpisodeFile>? episodes,
    DateTime? added,
    this.meta,
    this.matchAttempted = false,
  })  : episodes = episodes ?? [],
        added = added ?? DateTime.now();

  String get title => meta?.title ?? parsedTitle;
  int? get year => meta?.year ?? parsedYear;
  bool get isShow => kind == MediaKind.show;

  List<String> get allPaths => isShow ? episodes.map((e) => e.path).toList() : [?moviePath];

  List<int> get seasons => (episodes.map((e) => e.season).toSet().toList())..sort();

  void sortEpisodes() => episodes.sort((a, b) => a.season != b.season ? a.season - b.season : a.episode - b.episode);

  Map<String, dynamic> toJson() => {
        'id': id, 'kind': kind.name, 'parsedTitle': parsedTitle, 'parsedYear': parsedYear,
        'moviePath': moviePath, 'episodes': episodes.map((e) => e.toJson()).toList(),
        'added': added.toIso8601String(), 'meta': meta?.toJson(), 'matchAttempted': matchAttempted,
      };

  factory LibraryItem.fromJson(Map<String, dynamic> j) => LibraryItem(
        id: j['id'],
        kind: MediaKind.values.byName(j['kind']),
        parsedTitle: j['parsedTitle'] ?? '',
        parsedYear: j['parsedYear'],
        moviePath: j['moviePath'],
        episodes: (j['episodes'] as List?)?.map((e) => EpisodeFile.fromJson(e)).toList(),
        added: DateTime.tryParse(j['added'] ?? '') ?? DateTime.now(),
        meta: j['meta'] == null ? null : Metadata.fromJson(j['meta']),
        matchAttempted: j['matchAttempted'] ?? false,
      );
}

/// How far into a file the user got.
class WatchProgress {
  final int positionMs;
  final int durationMs;
  final DateTime updated;

  const WatchProgress(this.positionMs, this.durationMs, this.updated);

  double get fraction => durationMs <= 0 ? 0 : (positionMs / durationMs).clamp(0.0, 1.0);
  bool get finished => fraction >= 0.92;
  bool get started => positionMs > 30000 && !finished;

  Map<String, dynamic> toJson() => {'p': positionMs, 'd': durationMs, 'u': updated.toIso8601String()};
  factory WatchProgress.fromJson(Map<String, dynamic> j) =>
      WatchProgress(j['p'] ?? 0, j['d'] ?? 0, DateTime.tryParse(j['u'] ?? '') ?? DateTime.now());
}
