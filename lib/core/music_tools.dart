import 'dart:io';

import 'package:path/path.dart' as p;

class LyricLine {
  final Duration time;
  final String text;
  const LyricLine(this.time, this.text);
}

List<LyricLine> parseLyrics(String input) {
  final stamp = RegExp(r'\[(\d{1,4}):([0-5]\d)(?:[.:](\d{1,3}))?\]');
  final offset =
      int.tryParse(RegExp(r'\[offset:([+-]?\d+)\]', caseSensitive: false).firstMatch(input)?[1] ?? '') ?? 0;
  final lines = <LyricLine>[];
  for (final row in input.split('\n')) {
    final matches = stamp.allMatches(row);
    final text = row.replaceAll(stamp, '').trim();
    for (final m in matches) {
      final ms =
          int.parse(m[1]!) * 60000 + int.parse(m[2]!) * 1000 + int.parse((m[3] ?? '').padRight(3, '0')) - offset;
      lines.add(LyricLine(Duration(milliseconds: ms < 0 ? 0 : ms), text));
    }
  }
  return lines..sort((a, b) => a.time.compareTo(b.time));
}

Future<List<LyricLine>> loadLyrics(String path) async {
  final file = File(p.setExtension(path, '.lrc'));
  if (!await file.exists()) return [];
  if (await file.length() > 2 * 1024 * 1024) throw const FormatException('Lyrics file too large');
  return parseLyrics(await file.readAsString());
}

int lyricIndex(List<LyricLine> lines, Duration position) {
  var low = 0;
  var high = lines.length;
  while (low < high) {
    final mid = (low + high) ~/ 2;
    if (lines[mid].time <= position) {
      low = mid + 1;
    } else {
      high = mid;
    }
  }
  return low - 1;
}

const equalizerBands = [60, 250, 1000, 4000, 12000];

String equalizerFilter(List<int> gains) {
  final filters = <String>[];
  final peak = gains.fold<int>(0, (a, b) => a > b ? a : b);
  if (peak > 0) filters.add('volume=-${peak}dB');
  for (var i = 0; i < equalizerBands.length; i++) {
    if (gains[i] != 0) filters.add('equalizer=f=${equalizerBands[i]}:t=q:w=1:g=${gains[i]}');
  }
  return filters.isEmpty ? '' : 'lavfi=[${filters.join(',')}]';
}

// Cap overlap at half the song to avoid continuous transitions on short tracks.
int fadeWindow(int seconds, Duration duration, double speed) {
  return (seconds * 1000 * speed).round().clamp(0, duration.inMilliseconds ~/ 2);
}
