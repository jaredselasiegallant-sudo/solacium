import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/entertainment.dart';
import 'theme.dart';
import 'music_controls.dart';

class EntertainmentPage extends StatefulWidget {
  final bool music;
  const EntertainmentPage({super.key, required this.music});

  @override
  State<EntertainmentPage> createState() => _EntertainmentPageState();
}

class _EntertainmentPageState extends State<EntertainmentPage> {
  String query = '';
  String group = 'Tracks';
  String? selection;
  late Future<List<Object>> results;

  @override
  void initState() {
    super.initState();
    results = _scan();
  }

  Future<List<Object>> _scan() {
    final config = LibraryScope.read(context).config;
    if (widget.music) {
      return config.musicFolder.isEmpty ? Future.value(<Song>[]) : scanMusic(config.musicFolder);
    }
    return scanSteam([...steamRoots(), if (config.steamFolder.isNotEmpty) config.steamFolder]);
  }

  void _message(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _folder() async {
    final path = await getDirectoryPath();
    if (path == null || !mounted) return;
    final config = LibraryScope.read(context).config;
    if (widget.music) {
      config.musicFolder = path;
    } else {
      config.steamFolder = path;
    }
    try {
      await config.save();
    } catch (_) {
      _message('Could not save the folder for next time.');
    }
    if (mounted) {
      setState(() {
        selection = null;
        results = _scan();
      });
    }
  }

  Future<void> _like(Song song) async {
    final config = LibraryScope.read(context).config;
    setState(() {
      if (!config.likedSongs.remove(song.path)) config.likedSongs.add(song.path);
    });
    try {
      await config.save();
    } catch (_) {
      _message('Could not save liked songs for next time.');
    }
  }

  Widget _music(List<Song> all) {
    final lib = LibraryScope.read(context);
    final session = lib.music;
    final liked = lib.config.likedSongs;
    String category(Song song) => group == 'Artists' ? song.artist : '${song.album} · ${song.artist}';
    final songs = all
        .where(
          (s) =>
              '${s.title} ${s.artist} ${s.album}'.toLowerCase().contains(query) &&
              (group != 'Liked songs' || liked.contains(s.path)) &&
              (selection == null || category(s) == selection),
        )
        .toList();
    if (songs.isEmpty && group == 'Liked songs' && query.isEmpty) {
      return const Center(child: Text('Select the heart beside a track to save it here.'));
    }
    if (songs.isEmpty) return const Center(child: Text('No matching tracks.'));
    if ((group == 'Albums' || group == 'Artists') && selection == null) {
      final groups = songs.map(category).toSet().toList()..sort();
      return ListView.builder(
        itemCount: groups.length,
        itemBuilder: (_, i) => ListTile(
          leading: Icon(group == 'Artists' ? Icons.person_outline : Icons.album),
          title: Text(groups[i]),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => setState(() => selection = groups[i]),
        ),
      );
    }
    return ListView.builder(
      itemCount: songs.length + 1,
      itemBuilder: (_, i) {
        if (i == 0) {
          return Wrap(
            spacing: 12,
            children: [
              FilledButton.icon(
                onPressed: () => session.play(songs, 0),
                icon: const Icon(Icons.play_arrow),
                label: const Text('Play all'),
              ),
              OutlinedButton.icon(
                onPressed: () => session.play([...songs]..shuffle(), 0),
                icon: const Icon(Icons.shuffle),
                label: const Text('Shuffle'),
              ),
            ],
          );
        }
        final song = songs[i - 1];
        return ListTile(
          leading: IconButton(
            tooltip: liked.contains(song.path) ? 'Unlike song' : 'Like song',
            onPressed: () => _like(song),
            icon: liked.contains(song.path)
                ? const Icon(Icons.favorite, color: YF.accent)
                : const Icon(Icons.favorite_border),
          ),
          trailing: PopupMenuButton<String>(
            tooltip: 'Track options',
            onSelected: (choice) async {
              if (choice != 'youtube') {
                session.enqueue(song, next: choice == 'next');
                return;
              }
              final terms = [if (song.artist != 'Unknown artist') song.artist, song.title].join(' ');
              try {
                if (await launchUrl(
                  Uri.https('music.youtube.com', '/search', {'q': terms}),
                  mode: LaunchMode.externalApplication,
                )) {
                  return;
                }
              } catch (_) {
                // A browser may not be installed.
              }
              _message('Could not open YouTube Music.');
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'next', child: Text('Play next')),
              PopupMenuItem(value: 'append', child: Text('Add to queue')),
              PopupMenuItem(value: 'youtube', child: Text('Search on YouTube Music ↗')),
            ],
          ),
          title: Text(song.title),
          subtitle: Text('${song.artist} · ${song.album}'),
          onTap: () => session.play(songs, i - 1),
        );
      },
    );
  }

  Widget _games(List<SteamGame> all) {
    final games = all.where((g) => g.title.toLowerCase().contains(query)).toList();
    if (games.isEmpty) return const Center(child: Text('No matching games.'));
    return ListView.builder(
      itemCount: games.length,
      itemBuilder: (_, i) => ListTile(
        leading: const Icon(Icons.sports_esports_outlined),
        title: Text(games[i].title),
        trailing: FilledButton.icon(
          icon: const Icon(Icons.play_arrow),
          label: const Text('Launch'),
          onPressed: () async {
            try {
              if (await launchUrl(games[i].launchUri, mode: LaunchMode.externalApplication)) return;
            } catch (_) {
              // Steam may not be registered as a URL handler.
            }
            _message('Could not launch this game. Check your Steam installation.');
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final music = widget.music;
    return Scaffold(
      appBar: AppBar(
        title: Text(music ? 'Music' : 'Games'),
        backgroundColor: YF.background,
        actions: [
          IconButton(
            tooltip: 'Rescan',
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(() {
              selection = null;
              results = _scan();
            }),
          ),
        ],
      ),
      bottomNavigationBar: music ? MusicControls(LibraryScope.read(context).music) : null,
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: YF.gutter, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: music ? 'Tracks, albums, artists' : 'Search Steam games',
                    ),
                    onChanged: (text) => setState(() => query = text.trim().toLowerCase()),
                  ),
                ),
                const SizedBox(width: 16),
                OutlinedButton.icon(
                  onPressed: _folder,
                  icon: const Icon(Icons.folder_open),
                  label: Text(music ? 'Choose music folder' : 'Choose Steam library'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (music)
              Wrap(
                spacing: 8,
                children: [
                  for (final name in ['Tracks', 'Albums', 'Artists', 'Liked songs'])
                    ChoiceChip(
                      label: Text(name),
                      selected: group == name,
                      showCheckmark: false,
                      selectedColor: YF.accent,
                      onSelected: (_) => setState(() {
                        group = name;
                        selection = null;
                      }),
                    ),
                  if (selection != null)
                    InputChip(label: Text(selection!), onDeleted: () => setState(() => selection = null)),
                ],
              ),
            const SizedBox(height: 12),
            Expanded(
              child: FutureBuilder<List<Object>>(
                future: results,
                builder: (_, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return const Center(child: Text('Could not read this folder. Choose another or rescan.'));
                  }
                  final data = snapshot.data!;
                  if (data.isEmpty) {
                    return Center(
                      child: Text(
                        music
                            ? 'Choose a folder with music. Use Artist/Album/Track for grouping.'
                            : 'No installed games found. Choose a Steam library containing steamapps.',
                      ),
                    );
                  }
                  return music ? _music(data.cast<Song>()) : _games(data.cast<SteamGame>());
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
