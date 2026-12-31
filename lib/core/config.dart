import 'dart:convert';
import 'dart:io';

import 'models.dart';
import 'paths.dart';

/// User settings, stored in ~/.config/yourflix/config.json (mode 0600,
/// because it holds API keys).
class AppConfig {
  String tmdbKey;

  /// The user's own OMDb key, for IMDb data.
  String omdbKey;

  /// The source the user picked. IMDb only takes effect with an OMDb key.
  MetaSource preferredSource;
  List<String> libraries;
  String musicFolder;
  final Set<String> likedSongs;
  String steamFolder;

  /// Language for details from TMDB. The interface itself is in English.
  String language;
  String subtitleLanguage;

  /// Ask GitHub once a day whether a newer version is out.
  bool checkUpdates;

  /// When GitHub was last asked, and the newest version it reported.
  DateTime? lastUpdateCheck;
  String latestVersion;

  /// A version the user chose to skip; its notice isn't shown again.
  String skippedVersion;

  AppConfig({
    this.tmdbKey = '',
    this.omdbKey = '',
    this.preferredSource = MetaSource.tmdb,
    List<String>? libraries,
    this.musicFolder = '',
    Set<String>? likedSongs,
    this.steamFolder = '',
    this.language = defaultLanguage,
    this.subtitleLanguage = 'en,eng',
    this.checkUpdates = true,
    this.lastUpdateCheck,
    this.latestVersion = '',
    this.skippedVersion = '',
  })
      : likedSongs = likedSongs ?? {},
        libraries = libraries ?? [];

  /// TMDB key compiled into the app with --dart-define=TMDB_KEY=…, the way Jellyfin
  /// ships one. Empty in builds made without it. The user's own key, if set, wins.
  static const builtInTmdbKey = String.fromEnvironment('TMDB_KEY');

  bool get hasOwnTmdbKey => tmdbKey.trim().isNotEmpty;
  static bool get hasBuiltInTmdbKey => builtInTmdbKey.isNotEmpty;

  /// The key actually used: the user's own, else the built-in one, else empty.
  String get effectiveTmdbKey => hasOwnTmdbKey ? tmdbKey.trim() : builtInTmdbKey;
  bool get hasTmdbKey => effectiveTmdbKey.isNotEmpty;
  bool get usingBuiltInTmdbKey => !hasOwnTmdbKey && hasBuiltInTmdbKey;

  bool get hasOmdbKey => omdbKey.trim().isNotEmpty;

  /// The source actually used: IMDb only when picked and an OMDb key is set, else TMDB.
  MetaSource get effectiveSource =>
      preferredSource == MetaSource.imdb && hasOmdbKey ? MetaSource.imdb : MetaSource.tmdb;

  static Future<AppConfig> load() async {
    final file = File(AppPaths.configFile);
    if (!await file.exists()) return AppConfig();
    try {
      final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return AppConfig(
        tmdbKey: json['tmdbKey'] as String? ?? '',
        omdbKey: json['omdbKey'] as String? ?? '',
        preferredSource: MetaSource.parse(json['preferredSource'] as String?),
        likedSongs: (json['likedSongs'] as List? ?? []).whereType<String>().toSet(),
        musicFolder: json['musicFolder'] as String? ?? '',
        steamFolder: json['steamFolder'] as String? ?? '',
        libraries: (json['libraries'] as List?)?.cast<String>() ?? [],
        language: json['language'] as String? ?? defaultLanguage,
        subtitleLanguage: subtitleLanguages.containsKey(json['subtitleLanguage'])
            ? json['subtitleLanguage'] as String : 'en,eng',
        checkUpdates: json['checkUpdates'] as bool? ?? true,
        lastUpdateCheck: DateTime.tryParse(json['lastUpdateCheck'] as String? ?? ''),
        latestVersion: json['latestVersion'] as String? ?? '',
        skippedVersion: json['skippedVersion'] as String? ?? '',
      );
    } catch (_) {
      return AppConfig();
    }
  }

  Future<void> _pending = Future.value();

  Future<void> save() {
    final write = _pending.then((_) => _save());
    _pending = write.catchError((Object _) {});
    return write;
  }

  Future<void> _save() async {
    final file = File(AppPaths.configFile);
    await file.parent.create(recursive: true);
    final json = const JsonEncoder.withIndent('  ').convert({
      'tmdbKey': tmdbKey,
      'omdbKey': omdbKey,
      'preferredSource': preferredSource.name,
      'libraries': libraries,
      'musicFolder': musicFolder,
      'likedSongs': likedSongs.toList(),
      'steamFolder': steamFolder,
      'language': language,
      'subtitleLanguage': subtitleLanguage,
      'checkUpdates': checkUpdates,
      if (lastUpdateCheck != null) 'lastUpdateCheck': lastUpdateCheck!.toIso8601String(),
      'latestVersion': latestVersion,
      'skippedVersion': skippedVersion,
    });
    // Write to a temp file and rename, so a crash never leaves a half-written config.
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(json, flush: true);
    // Windows has no chmod; the AppData folder is already private to the user.
    if (!Platform.isWindows) await Process.run('chmod', ['600', tmp.path]);
    await tmp.rename(file.path);
  }
}
