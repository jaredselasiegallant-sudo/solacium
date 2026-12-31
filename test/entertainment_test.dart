import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:yourflix/core/entertainment.dart';
import 'package:yourflix/core/library.dart';
import 'package:yourflix/core/models.dart';
import 'package:yourflix/core/tmdb.dart';
import 'package:yourflix/ui/home_page.dart';
import 'package:yourflix/ui/theme.dart';

void main() {
  test('music uses folder structure, skips video and recognizes singles', () async {
    final dir = await Directory.systemTemp.createTemp('music-test');
    addTearDown(() => dir.delete(recursive: true));
    for (final name in ['Artist/Album/01.FLAC', 'Performer - Single.mp3', 'video.mkv', 'poster.jpg']) {
      await File(p.join(dir.path, name)).create(recursive: true);
    }
    final songs = await scanMusic(dir.path);
    expect(songs.length, 2);
    expect(songs.first.artist, 'Artist');
    expect(songs.first.album, 'Album');
    expect(songs.last.artist, 'Performer');
    expect(songs.last.title, 'Single');
  });

  test('Steam follows extra libraries and validates numeric launch IDs', () async {
    final dir = await Directory.systemTemp.createTemp('games-test');
    addTearDown(() => dir.delete(recursive: true));
    final primary = await Directory(p.join(dir.path, 'steamapps')).create();
    final extra = p.join(dir.path, 'extra');
    final apps = await Directory(p.join(extra, 'steamapps')).create(recursive: true);
    await File(p.join(primary.path, 'libraryfolders.vdf')).writeAsString('"path" "$extra"');
    await File(p.join(apps.path, 'appmanifest_42.acf')).writeAsString('"appid" "42" "name" "Demo"');
    await File(p.join(apps.path, 'appmanifest_50.acf')).writeAsString('"appid" "50" "name" "Steam Linux Runtime"');
    expect(SteamGame.parse('"appid" "42/other" "name" "Demo"'), isNull);
    final games = await scanSteam([dir.path, extra]);
    expect(games.single.title, 'Demo');
    expect(games.single.launchUri.toString(), 'steam://rungameid/42');
  });

  test('popular titles use the selected TMDB category and language', () async {
    await http.runWithClient(
      () async {
        final api = Tmdb('test', language: 'fr-FR');
        try {
          final hits = await api.popular(MediaKind.show);
          expect(hits.single.title, 'Example');
          expect(hits.single.year, '2025');
        } finally {
          api.close();
        }
      },
      () => MockClient((request) async {
        expect(request.url.path, '/3/tv/popular');
        expect(request.url.queryParameters['language'], 'fr-FR');
        return http.Response(
          jsonEncode({
            'results': [
              {'id': 123, 'name': 'Example', 'first_air_date': '2025-01-01'},
            ],
          }),
          200,
        );
      }),
    );
  });

  testWidgets('search fits alongside the queue and app menu', (tester) async {
    final lib = Library();
    final movie = LibraryItem(id: 'movie:a', kind: MediaKind.movie, parsedTitle: 'A', moviePath: 'a');
    lib.toggleQueued(PlayTarget(movie, 'a'));
    await tester.pumpWidget(
      LibraryScope(
        library: lib,
        child: MaterialApp(theme: YF.theme(), home: const HomePage()),
      ),
    );
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home opens music and provides a key-free Discover setup screen', (tester) async {
    final lib = Library();
    await tester.pumpWidget(
      LibraryScope(
        library: lib,
        child: MaterialApp(theme: YF.theme(), home: const HomePage()),
      ),
    );
    await tester.tap(find.byTooltip('Music, Games and Discover'));
    await tester.pumpAndSettle();
    expect(find.text('Games'), findsOneWidget);
    await tester.tap(find.text('Music'));
    await tester.pumpAndSettle();
    expect(find.text('Choose music folder'), findsOneWidget);
    expect(find.text('Albums'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Music, Games and Discover'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discover'));
    await tester.pumpAndSettle();
    expect(find.text('Set up TMDB in Settings'), findsOneWidget);
  });
}
