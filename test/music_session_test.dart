import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yourflix/core/entertainment.dart';
import 'package:yourflix/core/music_session.dart';
import 'package:yourflix/ui/music_controls.dart';

void main() {
  const a = Song('a', 'Album', 'Artist', 'First');
  const b = Song('b', 'Album', 'Artist', 'Second');
  const c = Song('c', 'Album', 'Artist', 'Third');

  test('queue edits preserve the playing item even with duplicate paths', () {
    final queue = MusicQueue()..replace([a, b, c], 1);
    queue.add(a, next: true);
    expect(queue[queue.next()!], a);
    queue.move(0, 3);
    expect(queue.index, 0);
    expect(queue.current, b);
    queue.move(0, 2);
    expect(queue.index, 2);
    queue.remove(0);
    expect(queue.index, 1);
    queue.remove(1);
    expect(queue.current, b);
    expect(queue.length, 3);
  });

  test('manual next bypasses repeat one and repeat all wraps', () {
    final queue = MusicQueue()
      ..replace([a, b], 0)
      ..repeat = MusicRepeat.one;
    expect(queue.next(automatic: true), 0);
    expect(queue.next(), 1);
    queue.replace([a, b], 1);
    queue.repeat = MusicRepeat.off;
    expect(queue.next(), isNull);
    queue.repeat = MusicRepeat.all;
    expect(queue.next(), 0);
  });

  testWidgets('timer replacement, cancellation and end-of-track mode', (tester) async {
    final session = MusicSession();
    addTearDown(session.dispose);
    session.setSleep(15);
    session.setSleep(30);
    await tester.pump(const Duration(minutes: 16));
    expect(session.sleepMinutes, 30);
    await tester.pump(const Duration(minutes: 14));
    expect(session.sleepMinutes, isNull);
    session.setSleep(15);
    session.setSleep(0);
    await tester.pump(const Duration(hours: 1));
    expect(session.sleepMinutes, 0);
    session.setSleep(null);
    expect(session.sleepMinutes, isNull);
  });

  testWidgets('queue dialog reorders upcoming tracks and stop clears controls', (tester) async {
    final session = MusicSession();
    addTearDown(session.dispose);
    session.queue.replace([a, b, c], 0);
    await tester.pumpWidget(MaterialApp(home: Scaffold(bottomNavigationBar: MusicControls(session))));
    await tester.tap(find.byTooltip('Playback queue'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Move up').last);
    await tester.pumpAndSettle();
    expect(session.queue[1], c);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Stop music'));
    await tester.pumpAndSettle();
    expect(session.queue.length, 0);
    expect(find.text('First'), findsNothing);
  });
}
