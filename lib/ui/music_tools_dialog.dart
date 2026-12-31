import 'package:flutter/material.dart';

import '../core/music_session.dart';
import '../core/music_tools.dart';
import 'theme.dart';

class MusicToolsDialog extends StatelessWidget {
  final MusicSession session;
  const MusicToolsDialog(this.session, {super.key});

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Sound settings'),
    content: SizedBox(
      width: 430,
      child: ListenableBuilder(
        listenable: session,
        builder: (_, _) => SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Expanded(child: Text('Equalizer')),
                  TextButton(
                    onPressed: () => session.setEqualizer(List.filled(equalizerBands.length, 0)),
                    child: const Text('Reset'),
                  ),
                ],
              ),
              for (var i = 0; i < equalizerBands.length; i++)
                Row(
                  children: [
                    SizedBox(width: 72, child: Text('${equalizerBands[i]} Hz')),
                    Expanded(
                      child: Slider(
                        min: -12,
                        max: 12,
                        divisions: 24,
                        value: session.gains[i].toDouble(),
                        onChanged: (value) => session.setEqualizer([...session.gains]..[i] = value.round()),
                      ),
                    ),
                    SizedBox(width: 56, child: Text('${session.gains[i]} dB')),
                  ],
                ),
              const Divider(),
              Row(
                children: [
                  const Expanded(child: Text('Crossfade')),
                  Text(session.fadeSeconds == 0 ? 'Off' : '${session.fadeSeconds} s'),
                ],
              ),
              Slider(
                min: 0,
                max: 12,
                divisions: 12,
                value: session.fadeSeconds.toDouble(),
                onChanged: (v) => session.setCrossfade(v.round()),
              ),
              const Text(
                'Applies to automatic transitions for this session.',
                style: TextStyle(color: YF.textDim),
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))],
  );
}

class LyricsDialog extends StatelessWidget {
  final MusicSession session;
  const LyricsDialog(this.session, {super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (_, _) {
      final song = session.queue.current;
      return AlertDialog(
        title: Text(song?.title ?? 'Lyrics'),
        content: SizedBox(
          width: 480,
          height: 360,
          child: song == null
              ? const SizedBox.shrink()
              : _Lyrics(key: ValueKey(song.path), path: song.path, session: session),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
      );
    },
  );
}

class _Lyrics extends StatefulWidget {
  final String path;
  final MusicSession session;
  const _Lyrics({super.key, required this.path, required this.session});

  @override
  State<_Lyrics> createState() => _LyricsState();
}

class _LyricsState extends State<_Lyrics> {
  late final lines = loadLyrics(widget.path);
  final scroll = ScrollController();
  int last = -1;

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<LyricLine>>(
    future: lines,
    builder: (_, snapshot) {
      if (snapshot.hasError) return const Center(child: Text('Could not read the lyrics file.'));
      if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
      final rows = snapshot.data!;
      if (rows.isEmpty) {
        return const Center(
          child: Text(
            'Place a timed .lrc file beside the track with the same name, then reopen Lyrics.',
            style: TextStyle(color: YF.textDim),
          ),
        );
      }
      final player = widget.session.player;
      return StreamBuilder<Duration>(
        stream: player?.stream.position,
        builder: (_, _) {
          final active = lyricIndex(rows, player?.state.position ?? Duration.zero);
          if (active != last) {
            last = active;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted || !scroll.hasClients) return;
              final target = (last * 64.0 - scroll.position.viewportDimension / 2 + 32).clamp(
                0.0,
                scroll.position.maxScrollExtent,
              );
              scroll.animateTo(target, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
            });
          }
          return ListView.builder(
            controller: scroll,
            itemExtent: 64,
            itemCount: rows.length,
            itemBuilder: (_, index) => InkWell(
              onTap: () => widget.session.seek(rows[index].time),
              child: Center(
                child: Text(
                  rows[index].text,
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    color: active == index ? YF.accent : YF.textDim,
                    fontWeight: active == index ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ),
            ),
          );
        },
      );
    },
  );
}
