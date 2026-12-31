import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'metadata_source.dart';
import 'models.dart';

/// Small TMDB v3 client. Accepts either a v3 API key or a v4 read access token.
class Tmdb implements MetadataSource {
  // Both hosts are official. Some ISPs (several in India, for example) block or reset
  // api.themoviedb.org, so we fall back to the other and stick with whichever works.
  static const _hosts = ['api.themoviedb.org', 'api.tmdb.org'];
  static int _hostIndex = 0;
  static const imageBase = 'https://image.tmdb.org/t/p';

  // Image sizes the UI shows. Pre-downloading uses the same ones, so the cached
  // files are the ones the screens ask for.
  static const posterSize = 'w342';
  static const posterLargeSize = 'w500';
  static const backdropSize = 'w1280';
  static const stillSize = 'w300';

  final String key;
  final String language;
  final http.Client _client = http.Client();

  Tmdb(String key, {this.language = defaultLanguage}) : key = key.trim();

  /// "fr" and "FR" for "fr-FR".
  String get _lang => language.split('-').first;
  String get _region => language.contains('-') ? language.split('-').last : '';
  bool get _isEnglish => _lang == 'en';

  /// Extra parameters for a details request: every translation, to fill gaps from the
  /// English one without a second request, and trailers in English too.
  Map<String, String> _detailParams(String append) => {
        'append_to_response': _isEnglish ? append : '$append,translations',
        if (!_isEnglish) 'include_video_language': '$_lang,en',
      };

  /// TMDB gives a title its original name when it has no translated one. True if that
  /// name is in neither the chosen language nor English.
  bool _isForeign(Map j, String title, String originalTitle) {
    // TMDB lists Cantonese separately, as "cn".
    final original = j['original_language'] == 'cn' ? 'zh' : j['original_language'];
    return title == originalTitle && original != _lang && original != 'en';
  }

  /// One field of a translation, or empty if there is none.
  static String _translated(Map j, String field, String lang, String region) {
    for (final t in (j['translations']?['translations'] as List?) ?? const []) {
      if (t['iso_639_1'] == lang && t['iso_3166_1'] == region) return t['data']?[field] ?? '';
    }
    return '';
  }

  /// The title in the chosen language, else in English, else the original one.
  /// [field] is "title" for movies and "name" for shows.
  String _title(Map j, String field) {
    final title = j[field] as String? ?? '';
    if (_isEnglish || !_isForeign(j, title, j['original_$field'] ?? '')) return title;
    // The same as the original on purpose, like "Roma".
    if (_translated(j, field, _lang, _region).isNotEmpty) return title;
    final english = _translated(j, field, 'en', 'US');
    return english.isEmpty ? title : english;
  }

  /// A text field such as the overview, in English if the chosen language has none.
  String _text(Map j, String field) {
    final text = j[field] as String? ?? '';
    return text.isEmpty && !_isEnglish ? _translated(j, field, 'en', 'US') : text;
  }

  static List<String> _genres(Map j) =>
      ((j['genres'] as List?) ?? []).map((g) => g['name'] as String? ?? '').where((g) => g.isNotEmpty).toList();

  /// v4 tokens are JWTs; v3 keys are 32 hex characters.
  bool get _isToken => key.startsWith('eyJ');

  /// Image URL for a TMDB path. IMDb-sourced posters are already full URLs.
  static String image(String path, String size) => path.startsWith('http') ? path : '$imageBase/$size$path';

  Future<Map<String, dynamic>> _get(String path, [Map<String, String> params = const {}]) async {
    final query = {'language': language, ...params, if (!_isToken) 'api_key': key};
    http.Response? res;
    for (var attempt = 0; attempt < _hosts.length && res == null; attempt++) {
      final host = _hosts[_hostIndex];
      final uri = Uri.https(host, '/3$path', query);
      try {
        res = await _client.get(uri, headers: {
          'Accept': 'application/json',
          if (_isToken) 'Authorization': 'Bearer $key',
        }).timeout(const Duration(seconds: 15));
      } catch (e) {
        // Network errors include the request URL, and with a v3 key that contains the key.
        // Log only the host and the error type, never the URL.
        debugPrint('TMDB request to $host failed: ${e.runtimeType}');
        _hostIndex = (_hostIndex + 1) % _hosts.length;
      }
    }
    if (res == null) {
      throw MetadataException(
          "Couldn't connect to TMDB. Check your internet connection. Some internet providers block TMDB; "
          'switching DNS (to 1.1.1.1, for example) or using a VPN usually fixes it.',
          offline: true);
    }
    if (res.statusCode == 401) throw MetadataException('TMDB rejected the API key.', rejected: true);
    if (res.statusCode == 429) {
      await Future.delayed(const Duration(seconds: 2));
      return _get(path, params);
    }
    if (res.statusCode != 200) throw MetadataException('TMDB error ${res.statusCode}');
    return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
  }

  @override
  MetaSource get source => MetaSource.tmdb;

  /// Throws [MetadataException] if the key doesn't work.
  @override
  Future<void> validate() async {
    final json = await _get('/authentication');
    if (json['success'] != true) throw MetadataException('TMDB rejected the API key.', rejected: true);
  }

  @override
  Future<List<SearchResult>> search(String query, MediaKind kind, {int? year}) async {
    final hits = await _searchJson(query, kind, year: year);
    final (title, original) = kind == MediaKind.movie ? ('title', 'original_title') : ('name', 'original_name');
    bool incomplete(Map r) =>
        (r['overview'] ?? '').isEmpty || _isForeign(r, r[title] ?? '', r[original] ?? '');
    // Search results don't come with translations, so fill gaps from the same search in English.
    if (!_isEnglish && hits.any(incomplete)) {
      try {
        final english = {
          for (final r in await _searchJson(query, kind, year: year, language: defaultLanguage)) r['id']: r,
        };
        for (final r in hits.where(incomplete)) {
          final e = english[r['id']];
          if (e == null) continue;
          if ((r['overview'] ?? '').isEmpty) r['overview'] = e['overview'];
          if (_isForeign(r, r[title] ?? '', r[original] ?? '')) r[title] = e[title];
        }
      } on MetadataException catch (e) {
        debugPrint('English search failed: ${e.message}');
      }
    }
    return _results(hits, kind);
  }

  Future<List<SearchResult>> popular(MediaKind kind) async {
    final data = await _get(kind == MediaKind.movie ? '/movie/popular' : '/tv/popular');
    return _results((data['results'] as List).cast<Map<String, dynamic>>(), kind);
  }

  void close() => _client.close();

  Future<List<Map<String, dynamic>>> _searchJson(String query, MediaKind kind, {int? year, String? language}) async {
    final isMovie = kind == MediaKind.movie;
    final json = await _get(isMovie ? '/search/movie' : '/search/tv', {
      'language': ?language,
      'query': query,
      'include_adult': 'false',
      if (year != null) (isMovie ? 'year' : 'first_air_date_year'): '$year',
    });
    return (json['results'] as List).cast<Map<String, dynamic>>();
  }

  static List<SearchResult> _results(List<Map<String, dynamic>> hits, MediaKind kind) {
    final isMovie = kind == MediaKind.movie;
    return hits.map((r) {
      return SearchResult(
        MetaSource.tmdb,
        '${r['id']}',
        kind,
        (isMovie ? r['title'] : r['name']) ?? '',
        isMovie ? r['release_date'] : r['first_air_date'],
        r['poster_path'],
        r['overview'] ?? '',
      );
    }).toList();
  }

  /// Best guess for a parsed title. Retries without the year if nothing matches.
  Future<SearchResult?> bestMatch(String title, MediaKind kind, {int? year}) async {
    var hits = await _searchJson(title, kind, year: year);
    if (hits.isEmpty && year != null) hits = await _searchJson(title, kind);
    return hits.isEmpty ? null : _results([hits.first], kind).first;
  }

  @override
  Future<Metadata?> matchByName(String title, MediaKind kind, {int? year, Iterable<int> seasons = const []}) async {
    final hit = await bestMatch(title, kind, year: year);
    return hit == null ? null : details(hit.id, kind, seasons: seasons);
  }

  @override
  Future<Metadata> details(String id, MediaKind kind,
      {Iterable<int> seasons = const [], Map<String, EpisodeMeta> keepEpisodes = const {}}) async {
    final tmdbId = int.parse(id);
    if (kind == MediaKind.movie) return movie(tmdbId);
    final meta = (await show(tmdbId)).withEpisodes(keepEpisodes);
    return meta.withEpisodes({...meta.episodes, ...await this.seasons(meta, seasons)});
  }

  @override
  Future<Map<String, EpisodeMeta>> seasons(Metadata show, Iterable<int> seasons) async {
    final out = <String, EpisodeMeta>{};
    if (show.tmdbId == null) return out;
    for (final s in seasons) {
      try {
        out.addAll(await season(show.tmdbId!, s));
      } on MetadataException catch (e) {
        if (e.offline || e.rejected) rethrow;
      } catch (_) {}
    }
    return out;
  }

  @override
  String? idOf(Metadata m) => m.source == MetaSource.tmdb ? m.tmdbId?.toString() : null;

  @override
  Future<String?> idForImdb(String imdbId, MediaKind kind) async {
    final j = await _get('/find/$imdbId', {'external_source': 'imdb_id'});
    final hits = (j[kind == MediaKind.movie ? 'movie_results' : 'tv_results'] as List?) ?? const [];
    return hits.isEmpty ? null : '${hits.first['id']}';
  }

  Future<Metadata> movie(int id) async {
    final j = await _get('/movie/$id', _detailParams('credits,release_dates,videos'));
    final crew = (j['credits']?['crew'] as List?) ?? [];
    final director = crew.cast<Map>().where((c) => c['job'] == 'Director').map((c) => c['name'] as String).firstOrNull;
    String? cert;
    for (final r in (j['release_dates']?['results'] as List? ?? [])) {
      if (r['iso_3166_1'] == 'US') {
        cert = (r['release_dates'] as List).map((d) => d['certification'] as String? ?? '').firstWhere((c) => c.isNotEmpty, orElse: () => '');
      }
    }
    return Metadata(
      tmdbId: id,
      language: language,
      title: _title(j, 'title'),
      overview: _text(j, 'overview'),
      tagline: _text(j, 'tagline'),
      posterPath: j['poster_path'],
      backdropPath: j['backdrop_path'],
      rating: (j['vote_average'] as num?)?.toDouble() ?? 0,
      voteCount: j['vote_count'] ?? 0,
      releaseDate: j['release_date'],
      runtime: j['runtime'],
      genres: _genres(j),
      certification: (cert?.isEmpty ?? true) ? null : cert,
      cast: _cast(j['credits']?['cast']),
      director: director,
      imdbId: j['imdb_id'],
      trailerKey: _trailer(j['videos']),
    );
  }

  Future<Metadata> show(int id) async {
    final j = await _get('/tv/$id', _detailParams('aggregate_credits,content_ratings,videos,external_ids'));
    String? cert;
    for (final r in (j['content_ratings']?['results'] as List? ?? [])) {
      if (r['iso_3166_1'] == 'US') cert = r['rating'];
    }
    final castJson = (j['aggregate_credits']?['cast'] as List?)?.map((c) {
      final roles = (c['roles'] as List?) ?? [];
      return {...c, 'character': roles.isNotEmpty ? roles.first['character'] : ''};
    }).toList();
    final runtimes = (j['episode_run_time'] as List?)?.cast<int>() ?? [];
    return Metadata(
      tmdbId: id,
      language: language,
      title: _title(j, 'name'),
      overview: _text(j, 'overview'),
      tagline: _text(j, 'tagline'),
      posterPath: j['poster_path'],
      backdropPath: j['backdrop_path'],
      rating: (j['vote_average'] as num?)?.toDouble() ?? 0,
      voteCount: j['vote_count'] ?? 0,
      releaseDate: j['first_air_date'],
      runtime: runtimes.isEmpty ? null : runtimes.first,
      genres: _genres(j),
      certification: (cert?.isEmpty ?? true) ? null : cert,
      cast: _cast(castJson),
      director: ((j['created_by'] as List?) ?? []).map((c) => c['name'] as String).join(', '),
      imdbId: j['external_ids']?['imdb_id'],
      trailerKey: _trailer(j['videos']),
      seasonCount: j['number_of_seasons'],
    );
  }

  Future<Map<String, EpisodeMeta>> season(int showId, int season) async {
    final episodes = await _seasonJson(showId, season);
    var english = const <dynamic, Map>{};
    if (!_isEnglish && episodes.any((e) => _isPlaceholder(e) || (e['overview'] ?? '').isEmpty)) {
      try {
        english = {
          for (final e in await _seasonJson(showId, season, language: defaultLanguage)) e['episode_number']: e,
        };
      } on MetadataException catch (e) {
        if (e.offline || e.rejected) rethrow;
      }
    }
    final out = <String, EpisodeMeta>{};
    for (final e in episodes) {
      final en = english[e['episode_number']];
      final overview = e['overview'] as String? ?? '';
      out['$season:${e['episode_number']}'] = EpisodeMeta(
        name: (en != null && _isPlaceholder(e) && !_isPlaceholder(en) ? en['name'] : e['name']) ?? '',
        overview: overview.isEmpty ? (en?['overview'] as String? ?? '') : overview,
        stillPath: e['still_path'],
        runtime: e['runtime'],
      );
    }
    return out;
  }

  Future<List<Map>> _seasonJson(int showId, int season, {String? language}) async {
    final j = await _get('/tv/$showId/season/$season', {'language': ?language});
    return ((j['episodes'] as List?) ?? const []).cast<Map>();
  }

  /// TMDB names an untranslated episode "Épisode 3", "Folge 3", "第3話" and so on.
  static bool _isPlaceholder(Map e) {
    final name = (e['name'] as String? ?? '').trim();
    final n = e['episode_number'];
    return name.isEmpty ||
        RegExp('^(?:(?:[ée]pisode|episodio|folge) $n|第 ?$n ?[話话集])\$', caseSensitive: false).hasMatch(name);
  }

  List<CastMember> _cast(dynamic list) => ((list as List?) ?? [])
      .take(15)
      .map((c) => CastMember(c['name'] ?? '', c['character'] ?? '', c['profile_path']))
      .toList();

  String? _trailer(dynamic videos) {
    final list = ((videos?['results'] as List?) ?? []).cast<Map>();
    final yt = list.where((v) => v['site'] == 'YouTube');
    final trailers = yt.where((v) => v['type'] == 'Trailer');
    final t = trailers.where((v) => v['iso_639_1'] == _lang).firstOrNull ?? trailers.firstOrNull ?? yt.firstOrNull;
    return t?['key'] as String?;
  }
}
