import 'dart:io';

import 'package:path/path.dart' as p;

class Song {
  final String path;
  final String album;
  final String artist;
  final String title;
  const Song(this.path, this.album, this.artist, this.title);
}

const audioExtensions = {'.mp3', '.flac', '.wav', '.ogg', '.opus', '.m4a', '.aac', '.wma', '.aiff'};

Future<List<Song>> scanMusic(String root) async {
  final tracks = <Song>[];
  await for (final file in Directory(root).list(recursive: true, followLinks: false)) {
    if (file is! File || !audioExtensions.contains(p.extension(file.path).toLowerCase())) continue;
    final parts = p.split(p.relative(file.path, from: root));
    final name = p.basenameWithoutExtension(file.path);
    final split = name.indexOf(' - ');
    final hasArtist = split > 0 && int.tryParse(name.substring(0, split)) == null && parts.length == 1;
    tracks.add(
      Song(
        file.path,
        parts.length > 1 ? parts[parts.length - 2] : 'Singles',
        parts.length > 2
            ? parts[parts.length - 3]
            : hasArtist
            ? name.substring(0, split)
            : 'Unknown artist',
        hasArtist ? name.substring(split + 3) : name,
      ),
    );
  }
  tracks.sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
  return tracks;
}

class SteamGame {
  final String id;
  final String title;
  const SteamGame._(this.id, this.title);

  Uri get launchUri => Uri.parse('steam://rungameid/$id');

  static SteamGame? parse(String manifest) {
    String? field(String key) =>
        RegExp('"$key"\\s+"([^"]+)"', caseSensitive: false).firstMatch(manifest)?.group(1);
    final id = field('appid');
    final title = field('name')?.trim();
    if (id == null || !RegExp(r'^[1-9][0-9]{0,9}$').hasMatch(id) || title == null || title.isEmpty) return null;
    if (RegExp(r'^(Proton( |$)|Steam Linux Runtime|Steamworks Common Redistributables)').hasMatch(title)) {
      return null;
    }
    return SteamGame._(id, title);
  }
}

List<String> steamRoots() {
  final env = Platform.environment;
  final home = env['HOME'];
  return [
    if (Platform.isLinux && home != null) ...[
      p.join(home, '.steam', 'steam'),
      p.join(home, '.local', 'share', 'Steam'),
      p.join(home, '.var', 'app', 'com.valvesoftware.Steam', 'data', 'Steam'),
    ],
    if (Platform.isWindows)
      for (final key in ['ProgramFiles(x86)', 'ProgramFiles'])
        if (env[key] != null) p.join(env[key]!, 'Steam'),
  ];
}

Future<List<SteamGame>> scanSteam(Iterable<String> roots) async {
  final folders = <String>{};
  for (final root in roots) {
    final apps = p.basename(root).toLowerCase() == 'steamapps' ? root : p.join(root, 'steamapps');
    folders.add(apps);
    final config = File(p.join(apps, 'libraryfolders.vdf'));
    if (!await config.exists()) continue;
    final data = await config.readAsString();
    for (final match in RegExp(r'"path"\s+"([^"]+)"').allMatches(data)) {
      final path = match[1]!.replaceAll(r'\\', '\\');
      if (p.isAbsolute(path)) folders.add(p.join(path, 'steamapps'));
    }
  }
  final games = <String, SteamGame>{};
  for (final folder in folders) {
    final dir = Directory(folder);
    if (!await dir.exists()) continue;
    await for (final file in dir.list(followLinks: false)) {
      if (file is! File || !RegExp(r'^appmanifest_\d+\.acf$').hasMatch(p.basename(file.path))) continue;
      try {
        final game = SteamGame.parse(await file.readAsString());
        if (game != null) games[game.id] = game;
      } on FileSystemException {
        // Steam can remove a manifest during a scan.
      } on FormatException {
        continue;
      }
    }
  }
  return games.values.toList()..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
}
