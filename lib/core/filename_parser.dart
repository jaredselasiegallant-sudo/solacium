import 'package:path/path.dart' as p;

const videoExtensions = {
  '.mkv', '.mp4', '.m4v', '.avi', '.mov', '.wmv', '.webm', '.mpg', '.mpeg', '.ts', '.m2ts', '.flv', '.ogv',
};

/// What we could work out about a video from its file name and folders.
class ParsedName {
  final String title;
  final int? year;
  final int? season;
  final int? episode;

  const ParsedName(this.title, {this.year, this.season, this.episode});

  bool get isEpisode => episode != null;

  @override
  String toString() => 'ParsedName($title, year: $year, S$season E$episode)';
}

// Release-group junk that marks the end of the real title.
final _junk = RegExp(
  r'\b(2160p|1080p|1080i|720p|576p|480p|4k|uhd|hdr|hdr10|dv|bluray|blu-ray|brrip|bdrip|dvdrip|dvd|webrip|web-dl|webdl|web|hdtv|'
  r'x264|x265|h264|h265|hevc|avc|xvid|divx|aac|ac3|dts|ddp?5\.1|atmos|remux|proper|repack|extended|unrated|'
  r"director'?s cut|imax|multi|dual|subs?|yify|yts|rarbg)\b",
  caseSensitive: false,
);
final _episode = RegExp(r'\b[Ss](\d{1,2})[ ._-]?[Ee](\d{1,3})\b|\b(\d{1,2})x(\d{2,3})\b');
final _anime = RegExp(r'^(.+?)\s+[-–]\s+(\d{2,3})(?:v\d+)?$', caseSensitive: false);
final _year = RegExp(r'[\(\[]?\b(19[2-9]\d|20[0-4]\d)\b[\)\]]?');
final _seasonFolder = RegExp(r'^(season|series|s)[ ._-]?\d+$', caseSensitive: false);

String _clean(String s) => s
    .replaceAll(RegExp(r'[._]'), ' ')
    .replaceAll(RegExp(r'\[[^\]]*\]'), ' ')
    .replaceAll(RegExp(r'\s+-\s*$'), '')
    .replaceAll(RegExp(r'[\(\[\{]\s*[\)\]\}]'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Parse a video path into a title, year and (for TV) season/episode.
ParsedName parseVideoPath(String path) {
  final base = _clean(p.basenameWithoutExtension(path).replaceAll('_', ' '));

  final ep = _episode.firstMatch(base);
  if (ep != null) {
    final season = int.parse(ep.group(1) ?? ep.group(3)!);
    final episode = int.parse(ep.group(2) ?? ep.group(4)!);
    var show = _stripYearAndJunk(base.substring(0, ep.start)).$1;
    if (show.isEmpty) {
      show = _showFromFolders(path);
      // In a shared TV folder the title may follow the episode number.
      final folder = p.basename(p.dirname(path));
      if (show.isEmpty || const {'tv', 'tv shows', 'shows', 'series', 'anime', 'videos', 'downloads'}
          .contains(folder.toLowerCase())) {
        final suffix = base.substring(ep.end).replaceFirst(RegExp(r'^[\s–-]+'), '');
        final title = _stripYearAndJunk(suffix).$1;
        if (title.isNotEmpty && !_junk.hasMatch(title)) show = title;
      }
    }
    final year = _year.firstMatch(base.substring(0, ep.start))?.group(1);
    return ParsedName(show, year: year == null ? null : int.parse(year), season: season, episode: episode);
  }

  // Require a release tag to avoid turning numbered movies into episodes.
  final anime = _anime.firstMatch(base);
  if (anime != null && p.basename(path).startsWith('[')) {
    return ParsedName(anime.group(1)!, season: 1, episode: int.parse(anime.group(2)!));
  }

  final (title, year) = _stripYearAndJunk(base);
  return ParsedName(title.isEmpty ? base : title, year: year);
}

(String, int?) _stripYearAndJunk(String s) {
  var text = s;
  int? year;
  // Use the last year-looking number, so titles like "2001 A Space Odyssey (1968)" work.
  final years = _year.allMatches(text).toList();
  if (years.isNotEmpty) {
    final m = years.length > 1 || years.first.start > 0 ? years.last : null;
    if (m != null) {
      year = int.parse(m.group(1)!);
      text = text.substring(0, m.start);
    }
  }
  final junk = _junk.firstMatch(text);
  if (junk != null && junk.start > 0) text = text.substring(0, junk.start);
  return (_clean(text.replaceAll(RegExp(r'[-–]+\s*$'), '')), year);
}

String _showFromFolders(String path) {
  var dir = p.dirname(path);
  if (_seasonFolder.hasMatch(p.basename(dir))) dir = p.dirname(dir);
  return _stripYearAndJunk(_clean(p.basename(dir))).$1;
}

/// Lowercased title used to group episodes of the same show.
String normalizeTitle(String title) {
  final lower = title.toLowerCase();
  final legacy = lower.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
  // Keep existing IDs, but don't group every non-Latin title under "show:".
  return legacy.isEmpty ? lower : legacy;
}
