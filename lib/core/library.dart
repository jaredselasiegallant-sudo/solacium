import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'config.dart';
import 'filename_parser.dart';
import 'image_cache.dart';
import 'metadata_source.dart';
import 'models.dart';
import 'music_session.dart';
import 'omdb.dart';
import 'paths.dart';
import 'tmdb.dart';
import 'updates.dart';

/// Something the user can press play on: a file plus where to start.
class PlayTarget {
  final LibraryItem item;
  final String path;
  final EpisodeFile? episode;
  final WatchProgress? progress;

  const PlayTarget(this.item, this.path, {this.episode, this.progress});

  bool get isResume => progress?.started ?? false;
}

/// Titles by genre, as named by TMDB or IMDb. A title is listed under each of its
/// genres; a show counts as one title, however many episodes it has.
Map<String, List<LibraryItem>> groupByGenre(Iterable<LibraryItem> items) {
  final out = <String, List<LibraryItem>>{};
  for (final i in items) {
    for (final g in i.meta?.genres ?? const <String>[]) {
      out.putIfAbsent(g, () => []).add(i);
    }
  }
  return out;
}

enum Shelf {
  watchlist('Watchlist'),
  favorites('Favorites');

  final String label;
  const Shelf(this.label);
}

/// App state: config, the scanned library, metadata matching and watch progress.
class Library extends ChangeNotifier {
  final music = MusicSession();

  @override
  void dispose() {
    music.dispose();
    super.dispose();
  }

  Library({String? shelfPath}) : _shelfPath = shelfPath ?? p.join(AppPaths.dataDir, 'solacium-lists.json');

  final String _shelfPath;
  final _saved = {for (final shelf in Shelf.values) shelf: <String>{}};
  Future<void> _pending = Future.value();

  Future<void> loadShelves() async {
    final file = File(_shelfPath);
    if (!await file.exists()) return;
    final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    for (final shelf in Shelf.values) {
      _saved[shelf] = (data[shelf.name] as List? ?? []).whereType<String>().toSet();
    }
  }

  bool containsTitle(Shelf shelf, LibraryItem item) => _saved[shelf]!.contains(item.id);

  List<LibraryItem> titlesOn(Shelf shelf) {
    final byId = {for (final item in items) item.id: item};
    return [for (final id in _saved[shelf]!.toList().reversed) ?byId[id]];
  }

  // Serialize edits so rapid clicks cannot overwrite an earlier change.
  Future<void> toggleTitle(Shelf shelf, LibraryItem item) {
    final edit = _pending.then((_) async {
      final ids = {..._saved[shelf]!};
      if (!ids.remove(item.id)) ids.add(item.id);
      await _writeJson(_shelfPath, {
        for (final key in Shelf.values) key.name: (key == shelf ? ids : _saved[key]!).toList(),
      });
      _saved[shelf] = ids;
      notifyListeners();
    });
    _pending = edit.catchError((Object _) {});
    return edit;
  }

  final _queue = <PlayTarget>[];
  List<PlayTarget> get queue => List.unmodifiable(_queue);
  bool get hasQueue => _queue.isNotEmpty;
  bool isQueued(String path) => _queue.any((target) => target.path == path);

  void removeQueued(String path) {
    final index = _queue.indexWhere((target) => target.path == path);
    if (index < 0) return;
    _queue.removeAt(index);
    notifyListeners();
  }

  void toggleQueued(PlayTarget target) {
    if (isQueued(target.path)) return removeQueued(target.path);
    _queue.add(target);
    notifyListeners();
  }

  void moveQueued(int from, int to) {
    if (from == to || from < 0 || to < 0 || from >= _queue.length || to >= _queue.length) return;
    _queue.insert(to, _queue.removeAt(from));
    notifyListeners();
  }

  PlayTarget? nextTarget(PlayTarget current) {
    if (_queue.isNotEmpty) return _queue.first;
    if (!current.item.isShow) return null;
    final ep = nextEpisode(current.item, current.path);
    return ep == null ? null : PlayTarget(current.item, ep.path, episode: ep, progress: progress[ep.path]);
  }

  List<PlayTarget> get history {
    final entries = <PlayTarget>[];
    for (final item in items) {
      void add(String path, [EpisodeFile? episode]) {
        final record = progress[path];
        if (record != null && record.positionMs > 0) {
          entries.add(PlayTarget(item, path, episode: episode, progress: record));
        }
      }
      if (item.isShow) {
        for (final episode in item.episodes) {
          add(episode.path, episode);
        }
      } else if (item.moviePath != null) {
        add(item.moviePath!);
      }
    }
    return entries..sort((a, b) => b.progress!.updated.compareTo(a.progress!.updated));
  }

  AppConfig config = AppConfig();
  List<LibraryItem> items = [];
  Map<String, WatchProgress> progress = {};

  bool scanning = false;
  String status = '';
  Timer? _saveTimer;

  /// Set when TMDB or OMDb rejects the key in use, so the UI can ask for a working one.
  bool tmdbKeyRejected = false;
  bool omdbKeyRejected = false;

  Tmdb? get tmdb => config.hasTmdbKey ? Tmdb(config.effectiveTmdbKey, language: config.language) : null;
  Omdb? get omdb => config.hasOmdbKey ? Omdb(config.omdbKey) : null;

  /// The source new matches, refreshes and Fix Match use. Null when it has no key.
  MetadataSource? get source => config.effectiveSource == MetaSource.imdb ? omdb : tmdb;

  MetadataSource? _sourceFor(MetaSource s) => s == MetaSource.imdb ? omdb : tmdb;

  /// The key of the source in use was rejected.
  bool get keyRejected => config.effectiveSource == MetaSource.imdb ? omdbKeyRejected : tmdbKeyRejected;

  /// Posters and details can't be fetched: no key at all, or the one in use was rejected.
  bool get metadataUnavailable => source == null || keyRejected;

  List<LibraryItem> get movies => items.where((i) => !i.isShow).toList()..sort(_byTitle);
  List<LibraryItem> get shows => items.where((i) => i.isShow).toList()..sort(_byTitle);
  List<LibraryItem> get recentlyAdded => [...items]..sort((a, b) => b.added.compareTo(a.added));

  static int _byTitle(LibraryItem a, LibraryItem b) => a.title.toLowerCase().compareTo(b.title.toLowerCase());

  Future<void> load() async {
    config = await AppConfig.load();
    try {
      await loadShelves();
    } catch (e) {
      debugPrint('Failed to load saved lists: $e');
    }
    try {
      final lib = File(AppPaths.libraryFile);
      if (await lib.exists()) {
        final list = jsonDecode(await lib.readAsString()) as List;
        items = list.map((j) => LibraryItem.fromJson(j)).toList();
      }
      final prog = File(AppPaths.progressFile);
      if (await prog.exists()) {
        final map = jsonDecode(await prog.readAsString()) as Map<String, dynamic>;
        progress = map.map((k, v) => MapEntry(k, WatchProgress.fromJson(v)));
      }
    } catch (e) {
      debugPrint('Failed to load library: $e');
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------- updates

  /// A newer version to tell the user about, or null.
  String? get availableUpdate {
    final v = config.latestVersion;
    if (Updates.currentVersion.isEmpty || v.isEmpty || v == config.skippedVersion) return null;
    return Updates.isNewer(v, Updates.currentVersion) ? v : null;
  }

  /// Ask GitHub for the latest version, at most once a day unless [force]d.
  /// Returns the latest version, or null if the check didn't happen or failed.
  Future<String?> checkForUpdates({bool force = false}) async {
    if (Updates.currentVersion.isEmpty) return null; // development build
    if (!force && !config.checkUpdates) return null;
    final last = config.lastUpdateCheck;
    if (!force && last != null && DateTime.now().difference(last) < const Duration(hours: 24)) return null;
    final latest = await Updates.latestVersion();
    if (latest == null) return null;
    config.lastUpdateCheck = DateTime.now();
    config.latestVersion = latest;
    await config.save();
    notifyListeners();
    return latest;
  }

  Future<void> skipUpdate(String version) async {
    config.skippedVersion = version;
    await config.save();
    notifyListeners();
  }

  Future<void> setCheckUpdates(bool on) async {
    config.checkUpdates = on;
    await config.save();
    notifyListeners();
    if (on) unawaited(checkForUpdates());
  }

  // ---------------------------------------------------------------- settings

  Future<void> setTmdbKey(String key) async {
    config.tmdbKey = key.trim();
    tmdbKeyRejected = false;
    await config.save();
    notifyListeners();
    // Items scanned without a key never got a chance to match.
    for (final i in items) {
      if (i.meta == null) i.matchAttempted = false;
    }
    unawaited(matchAll());
  }

  /// Save the user's OMDb key. Removing it while IMDb is the source switches back to TMDB.
  Future<void> setOmdbKey(String key) async {
    final wasImdb = config.effectiveSource == MetaSource.imdb;
    config.omdbKey = key.trim();
    omdbKeyRejected = false;
    if (!config.hasOmdbKey) config.preferredSource = MetaSource.tmdb;
    await config.save();
    notifyListeners();
    if (wasImdb && config.effectiveSource != MetaSource.imdb) unawaited(refreshMetadata());
  }

  /// Switch between TMDB and IMDb. Already-matched titles are converted to the new
  /// source by their IMDb id, which keeps Fix Match choices.
  Future<void> setPreferredSource(MetaSource s) async {
    if (config.preferredSource == s) return;
    config.preferredSource = s;
    await config.save();
    notifyListeners();
    unawaited(refreshMetadata());
  }

  /// Change the language of details from TMDB. Titles already in the library are
  /// fetched again in the new one, by id, so Fix Match choices are kept.
  Future<void> setLanguage(String language) async {
    if (config.language == language) return;
    config.language = language;
    await config.save();
    notifyListeners();
    // If details are being fetched right now, that run notices the change by itself.
    unawaited(matchAll());
  }

  Future<void> addLibrary(String dir) async {
    if (config.libraries.contains(dir)) return;
    config.libraries.add(dir);
    await config.save();
    notifyListeners();
    await scan();
  }

  Future<void> removeLibrary(String dir) async {
    config.libraries.remove(dir);
    await config.save();
    await scan();
  }

  // ---------------------------------------------------------------- scanning

  Future<void> scan() async {
    if (scanning) return;
    scanning = true;
    _setStatus('Scanning folders…');

    final existing = {for (final i in items) i.id: i};
    final found = <String, LibraryItem>{};

    for (final root in config.libraries) {
      await for (final file in _videoFiles(root)) {
        final parsed = parseVideoPath(file.path);
        if (parsed.isEpisode) {
          final id = 'show:${normalizeTitle(parsed.title)}';
          final show = found.putIfAbsent(id, () {
            final old = existing[id];
            return LibraryItem(
              id: id, kind: MediaKind.show, parsedTitle: parsed.title, parsedYear: parsed.year,
              added: old?.added, meta: old?.meta, matchAttempted: old?.matchAttempted ?? false,
            );
          });
          if (!show.episodes.any((e) => e.season == parsed.season && e.episode == parsed.episode)) {
            show.episodes.add(EpisodeFile(file.path, parsed.season!, parsed.episode!));
          }
        } else {
          final id = 'movie:${file.path}';
          final old = existing[id];
          found[id] = LibraryItem(
            id: id, kind: MediaKind.movie, parsedTitle: parsed.title, parsedYear: parsed.year,
            moviePath: file.path, added: old?.added, meta: old?.meta, matchAttempted: old?.matchAttempted ?? false,
          );
        }
      }
    }

    for (final show in found.values.where((i) => i.isShow)) {
      show.sortEpisodes();
    }
    items = found.values.toList();
    if (hasQueue) {
      final paths = {for (final item in items) for (final path in item.allPaths) path};
      _queue.removeWhere((target) => !paths.contains(target.path));
    }
    scanning = false;
    _setStatus('');
    await _saveLibrary();
    await matchAll();
  }

  Stream<File> _videoFiles(String root) async* {
    final dir = Directory(root);
    if (!await dir.exists()) return;
    try {
      await for (final entity in dir.list(recursive: true, followLinks: false)) {
        if (entity is! File) continue;
        final rel = p.relative(entity.path, from: root);
        if (p.split(rel).any((part) => part.startsWith('.'))) continue;
        if (!videoExtensions.contains(p.extension(entity.path).toLowerCase())) continue;
        final name = p.basename(entity.path).toLowerCase();
        if (name.contains('sample') && (await entity.length()) < 300 * 1024 * 1024) continue;
        yield entity;
      }
    } on FileSystemException catch (e) {
      debugPrint('Skipping unreadable folder: $e');
    }
  }

  // ---------------------------------------------------------------- metadata

  bool _matching = false;

  /// Fetch details for anything that doesn't have them yet, from the current source,
  /// and again for titles whose details are in another language than the chosen one.
  /// That also finishes a language change that was cut short.
  Future<void> matchAll() async {
    if (_matching) return;
    _matching = true;
    try {
      String language;
      do {
        language = config.language;
        final api = source;
        if (api == null || !await _matchNew(api)) return;
        if (api.source == MetaSource.tmdb) {
          final outdated = items.where((i) => i.meta?.source == MetaSource.tmdb && i.meta!.language != language);
          if (!await _refetch(api, outdated.toList())) return;
        }
      } while (language != config.language);
    } finally {
      _matching = false;
    }
  }

  /// The language was changed after [api] was created.
  bool _languageChanged(MetadataSource api) => api is Tmdb && api.language != config.language;

  /// Returns false if an error makes further requests pointless.
  Future<bool> _matchNew(MetadataSource api) async {
    final todo = items.where((i) => i.meta == null && !i.matchAttempted).toList();
    for (var n = 0; n < todo.length; n++) {
      if (_languageChanged(api)) return true;
      final item = todo[n];
      _setStatus('Fetching details ${n + 1}/${todo.length}: ${item.parsedTitle}');
      try {
        final meta =
            await api.matchByName(item.parsedTitle, item.kind, year: item.parsedYear, seasons: item.seasons);
        if (meta != null) item.meta = meta;
        item.matchAttempted = true;
      } on MetadataException catch (e) {
        // A bad key, no connection or a used-up limit fails every request: stop instead
        // of trying each title. Items not reached are picked up on the next run.
        if (_stopOn(e, api.source)) {
          await _saveLibrary();
          return false;
        }
        _setStatus(e.message);
      } catch (e) {
        debugPrint('Match failed for ${item.parsedTitle}: $e');
      }
      if (item.meta != null) _prefetchImages(item.meta!);
      if (n % 5 == 4) await _saveLibrary();
      notifyListeners();
    }
    // Shows already matched may have new seasons on disk.
    for (final show in items.where((i) => i.isShow && i.meta?.source == api.source)) {
      final missing = show.seasons.where((s) => !show.meta!.episodes.keys.any((k) => k.startsWith('$s:')));
      if (missing.isEmpty) continue;
      try {
        show.meta = show.meta!.withEpisodes({...show.meta!.episodes, ...await api.seasons(show.meta!, missing)});
      } on MetadataException catch (e) {
        if (_stopOn(e, api.source)) break;
      }
    }
    _setStatus('');
    await _saveLibrary();
    // Libraries matched before images were pre-downloaded, or interrupted downloads.
    // Files already on disk are skipped, so this is cheap.
    for (final i in items) {
      if (i.meta != null) _prefetchImages(i.meta!);
    }
    return true;
  }

  /// Handles errors that make every further request pointless. Returns true to stop.
  bool _stopOn(MetadataException e, MetaSource from) {
    if (e.rejected) {
      if (from == MetaSource.imdb) {
        omdbKeyRejected = true;
      } else {
        tmdbKeyRejected = true;
      }
      _setStatus('');
      return true;
    }
    if (e.offline || e.limitReached) {
      _setStatus(e.message);
      // The status chip shows a spinner; don't leave it spinning on an error.
      Timer(const Duration(seconds: 10), () {
        if (status == e.message) _setStatus('');
      });
      return true;
    }
    return false;
  }

  /// Download the images the screens show for this title, so they work offline:
  /// posters, the backdrop and every episode thumbnail.
  void _prefetchImages(Metadata m) {
    DiskImageCache.prefetch([
      if (m.posterPath != null) ...[
        Tmdb.image(m.posterPath!, Tmdb.posterSize),
        Tmdb.image(m.posterPath!, Tmdb.posterLargeSize),
      ],
      if (m.backdropPath != null) Tmdb.image(m.backdropPath!, Tmdb.backdropSize),
      for (final e in m.episodes.values)
        if (e.stillPath != null) Tmdb.image(e.stillPath!, Tmdb.stillSize),
    ]);
  }

  /// User picked a different title in "Fix match".
  Future<void> rematch(LibraryItem item, SearchResult result) async {
    final api = _sourceFor(result.source);
    if (api == null) return;
    item.meta = await api.details(result.id, item.kind, seasons: item.seasons);
    item.matchAttempted = true;
    _prefetchImages(item.meta!);
    notifyListeners();
    await _saveLibrary();
  }

  /// Re-fetch details for every title from the current source. Each title keeps its
  /// current details until the new ones have arrived, so a refresh while offline (or
  /// with the service blocked) loses nothing.
  ///
  /// Titles are looked up by id, not by name, so Fix Match choices survive. After a
  /// switch between TMDB and IMDb, titles are carried over by their IMDb id.
  Future<void> refreshMetadata() async {
    final api = source;
    if (api == null || _matching) return;
    _matching = true;
    try {
      if (!await _refetch(api, items.where((i) => i.meta != null).toList())) return;
    } finally {
      _matching = false;
    }
    // Give titles that never matched another try.
    for (final i in items) {
      if (i.meta == null) i.matchAttempted = false;
    }
    await matchAll();
  }

  /// Fetch details again for titles that have them. Returns false if an error makes
  /// further requests pointless.
  Future<bool> _refetch(MetadataSource api, List<LibraryItem> todo) async {
    if (todo.isEmpty) return true;
    for (var n = 0; n < todo.length; n++) {
      if (_languageChanged(api)) break;
      final item = todo[n];
      final old = item.meta!;
      final sameSource = old.source == api.source;
      _setStatus('Refreshing details ${n + 1}/${todo.length}: ${item.title}');
      try {
        final id = sameSource
            ? api.idOf(old)
            : (old.imdbId == null ? null : await api.idForImdb(old.imdbId!, item.kind));
        final fresh = id != null
            ? await api.details(id, item.kind,
                seasons: item.seasons, keepEpisodes: sameSource ? old.episodes : const {})
            : await api.matchByName(item.parsedTitle, item.kind, year: item.parsedYear, seasons: item.seasons);
        if (fresh != null) {
          item.meta = fresh;
          _prefetchImages(fresh);
        }
      } on MetadataException catch (e) {
        if (_stopOn(e, api.source)) {
          await _saveLibrary();
          return false;
        }
        debugPrint('Refresh failed for ${item.title}: ${e.message}');
      } catch (e) {
        debugPrint('Refresh failed for ${item.title}: $e');
      }
      if (n % 5 == 4) await _saveLibrary();
      notifyListeners();
    }
    _setStatus('');
    await _saveLibrary();
    return true;
  }

  // ---------------------------------------------------------------- progress

  void updateProgress(String path, Duration position, Duration duration) {
    if (duration.inMilliseconds <= 0) return;
    progress[path] = WatchProgress(position.inMilliseconds, duration.inMilliseconds, DateTime.now());
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 2), _saveProgress);
  }

  void setWatched(String path, bool watched) {
    if (watched) {
      final d = progress[path]?.durationMs ?? 1;
      progress[path] = WatchProgress(d, d, DateTime.now());
    } else {
      progress.remove(path);
    }
    notifyListeners();
    _saveProgress();
  }

  EpisodeFile? nextEpisode(LibraryItem show, String path) {
    final i = show.episodes.indexWhere((e) => e.path == path);
    return (i >= 0 && i + 1 < show.episodes.length) ? show.episodes[i + 1] : null;
  }

  /// What "Play" should do for an item: resume, play the next episode, or start from the top.
  PlayTarget? playTarget(LibraryItem item) {
    if (!item.isShow) {
      return item.moviePath == null ? null : PlayTarget(item, item.moviePath!, progress: progress[item.moviePath]);
    }
    if (item.episodes.isEmpty) return null;
    final watched = item.episodes.where((e) => progress[e.path] != null).toList()
      ..sort((a, b) => progress[b.path]!.updated.compareTo(progress[a.path]!.updated));
    if (watched.isEmpty) return PlayTarget(item, item.episodes.first.path, episode: item.episodes.first);
    final last = watched.first;
    final lp = progress[last.path]!;
    if (!lp.finished) return PlayTarget(item, last.path, episode: last, progress: lp);
    final next = nextEpisode(item, last.path) ?? item.episodes.first;
    return PlayTarget(item, next.path, episode: next);
  }

  /// Items with something half-watched (or a next episode waiting), most recent first.
  List<PlayTarget> get continueWatching {
    final out = <(DateTime, PlayTarget)>[];
    final cutoff = DateTime.now().subtract(const Duration(days: 90));
    for (final item in items) {
      final times = item.allPaths.map((p) => progress[p]).whereType<WatchProgress>().where((w) => w.updated.isAfter(cutoff));
      if (times.isEmpty) continue;
      final latest = times.map((w) => w.updated).reduce((a, b) => a.isAfter(b) ? a : b);
      final target = playTarget(item);
      if (target == null) continue;
      final finishedMovie = !item.isShow && (target.progress?.finished ?? false);
      final finishedShow = item.isShow && item.episodes.every((e) => progress[e.path]?.finished ?? false);
      if (finishedMovie || finishedShow) continue;
      out.add((latest, target));
    }
    out.sort((a, b) => b.$1.compareTo(a.$1));
    return out.map((e) => e.$2).toList();
  }

  // ---------------------------------------------------------------- persistence

  void _setStatus(String s) {
    status = s;
    notifyListeners();
  }

  Future<void> _saveLibrary() => _writeJson(AppPaths.libraryFile, items.map((i) => i.toJson()).toList());

  Future<void> _saveProgress() => _writeJson(AppPaths.progressFile, progress.map((k, v) => MapEntry(k, v.toJson())));

  Future<void> _writeJson(String path, Object data) async {
    final file = File(path);
    await file.parent.create(recursive: true);
    final tmp = File('$path.tmp');
    await tmp.writeAsString(jsonEncode(data), flush: true);
    await tmp.rename(path);
  }

  Future<void> flush() async {
    _saveTimer?.cancel();
    await _saveProgress();
    notifyListeners();
  }
}
