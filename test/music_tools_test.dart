import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yourflix/core/music_tools.dart';
import 'package:yourflix/core/music_session.dart';
import 'package:yourflix/ui/music_tools_dialog.dart';

void main() {
  test('timed lines support offsets, multiple stamps and backwards seeks', () {
    final lines = parseLyrics('[offset:+100]\n[00:01.20][01:00.001]A\n[00:03.5]B\n[00:99]invalid');
    expect(lines.map((l) => l.time.inMilliseconds), [1100, 3400, 59901]);
    expect(lyricIndex(lines, Duration.zero), -1);
    expect(lyricIndex(lines, const Duration(minutes: 1)), 2);
    expect(lyricIndex(lines, const Duration(milliseconds: 3400)), 1);
    expect(lyricIndex(lines, const Duration(seconds: 2)), 0);
  });

  test('flat settings remove filters and gain boost adds headroom', () {
    expect(equalizerFilter([0, 0, 0, 0, 0]), isEmpty);
    final filter = equalizerFilter([0, 4, -3, 0, 0]);
    expect(filter, contains('volume=-4dB'));
    expect(filter, contains('f=250:t=q:w=1:g=4'));
    expect(filter, contains('f=1000:t=q:w=1:g=-3'));
  });

  test('fade length accounts for speed and short tracks', () {
    expect(fadeWindow(4, const Duration(minutes: 2), 1.5), 6000);
    expect(fadeWindow(12, const Duration(seconds: 5), 1), 2500);
    expect(fadeWindow(0, const Duration(seconds: 5), 1), 0);
  });

  testWidgets('sound settings reset bands independently of crossfade', (tester) async {
    final session = MusicSession();
    addTearDown(session.dispose);
    session.setCrossfade(4);
    await session.setEqualizer([2, 4, 0, 0, -2]);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: MusicToolsDialog(session))));
    expect(find.text('4 dB'), findsOneWidget);
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(find.text('0 dB'), findsNWidgets(5));
    expect(find.text('4 s'), findsOneWidget);
  });
}
