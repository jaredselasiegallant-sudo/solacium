import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yourflix/core/library.dart';
import 'package:yourflix/core/models.dart';
import 'package:yourflix/ui/history_page.dart';
import 'package:yourflix/ui/home_page.dart';
import 'package:yourflix/ui/theme.dart';
import 'package:yourflix/ui/details_page.dart';
import 'package:yourflix/ui/queue_page.dart';

void main() {
  final movie = LibraryItem(id: 'movie:a', kind: MediaKind.movie, parsedTitle: 'Arrival', moviePath: 'a');
  final show = LibraryItem(
    id: 'show:b',
    kind: MediaKind.show,
    parsedTitle: 'Series',
    episodes: const [EpisodeFile('b', 1, 1), EpisodeFile('c', 1, 2)],
  );

  test('rapid edits persist independently across reloads and rescans', () async {
    final dir = await Directory.systemTemp.createTemp('solacium-test');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/lists.json';
    final lib = Library(shelfPath: path)..items = [movie, show];
    await Future.wait([
      lib.toggleTitle(Shelf.watchlist, movie),
      lib.toggleTitle(Shelf.watchlist, show),
      lib.toggleTitle(Shelf.favorites, movie),
      lib.toggleTitle(Shelf.favorites, show),
      lib.toggleTitle(Shelf.favorites, show),
    ]);
    final restored = Library(shelfPath: path)..items = [show];
    await restored.loadShelves();
    expect(restored.titlesOn(Shelf.favorites), isEmpty);
    restored.items.add(LibraryItem.fromJson(movie.toJson()));
    expect(restored.titlesOn(Shelf.favorites).single.id, movie.id);
    expect(restored.titlesOn(Shelf.watchlist).map((i) => i.id), [show.id, movie.id]);
  });

  test('queued movies take priority over the next episode', () {
    final lib = Library();
    final episode = PlayTarget(show, 'b', episode: show.episodes.first);
    expect(lib.nextTarget(episode)?.path, 'c');
    lib.toggleQueued(PlayTarget(movie, 'a'));
    expect(lib.nextTarget(episode)?.path, 'a');
    lib.removeQueued('a');
    expect(lib.nextTarget(episode)?.path, 'c');
    expect(lib.nextTarget(PlayTarget(movie, 'a')), isNull);
  });

  testWidgets('details add and remove a movie from the queue', (tester) async {
    final lib = Library()..items = [movie];
    await tester.pumpWidget(LibraryScope(library: lib, child: MaterialApp(home: DetailsPage(item: movie))));
    await tester.tap(find.text('Add to queue'));
    await tester.pumpAndSettle();
    expect(lib.queue.single.path, 'a');
    await tester.tap(find.text('Remove from queue'));
    await tester.pumpAndSettle();
    expect(lib.queue, isEmpty);
  });

  testWidgets('queue controls reorder and remove individual episodes', (tester) async {
    final lib = Library();
    for (final ep in show.episodes) {
      lib.toggleQueued(PlayTarget(show, ep.path, episode: ep));
    }
    await tester.pumpWidget(LibraryScope(library: lib, child: const MaterialApp(home: QueuePage())));
    await tester.tap(find.byTooltip('Move down').first);
    await tester.pumpAndSettle();
    expect(lib.queue.map((t) => t.path), ['c', 'b']);
    await tester.tap(find.byTooltip('Remove from queue').first);
    await tester.pumpAndSettle();
    expect(lib.queue.single.path, 'b');
  });

  testWidgets('saved rows and history are reachable from Home', (tester) async {
    final dir = Directory.systemTemp.createTempSync('solacium-home');
    addTearDown(() => dir.deleteSync(recursive: true));
    final lib = Library(shelfPath: '${dir.path}/lists.json')..items = [movie];
    lib.config.libraries.add('movies');
    lib.config.tmdbKey = 'test';
    await tester.runAsync(() => lib.toggleTitle(Shelf.watchlist, movie));
    await tester.pumpWidget(LibraryScope(library: lib, child: MaterialApp(theme: YF.theme(), home: const HomePage())));
    expect(find.text('Watchlist'), findsOneWidget);
    expect(find.text('Favorites'), findsNothing);
    await tester.tap(find.byTooltip('Viewing history'));
    await tester.pumpAndSettle();
    expect(find.byType(HistoryPage), findsOneWidget);
    expect(find.textContaining('mark watched'), findsOneWidget);
  });

  testWidgets('history shows the exact episode and completed movies in recency order', (tester) async {
    final lib = Library()..items = [movie, show];
    lib.progress = {
      'a': WatchProgress(100, 100, DateTime(2026)),
      'b': WatchProgress(50, 100, DateTime(2026, 2)),
      'c': WatchProgress(0, 100, DateTime(2026, 3)),
      'removed': WatchProgress(20, 100, DateTime(2026, 4)),
    };
    expect(lib.history.map((t) => t.path), ['b', 'a']);
    await tester.pumpWidget(LibraryScope(library: lib, child: const MaterialApp(home: HistoryPage())));
    expect(find.text('1 watched · 1 in progress'), findsOneWidget);
    expect(find.text('Series · ${show.episodes.first.code}'), findsOneWidget);
    expect(find.textContaining('50%'), findsOneWidget);
  });
}
