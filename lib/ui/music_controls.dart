import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';

import '../core/music_session.dart';
import 'theme.dart';
import 'music_tools_dialog.dart';

String musicTime(Duration value) {
  final seconds = value.inSeconds.clamp(0, 99999999);
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}

class MusicControls extends StatelessWidget {
  final MusicSession session;
  final VoidCallback? onExpand;
  const MusicControls(this.session, {super.key, this.onExpand});

  void _queue(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Playback queue'),
        content: SizedBox(
          width: 560,
          height: 400,
          child: ListenableBuilder(
            listenable: session,
            builder: (_, _) {
              final queue = session.queue;
              return ListView.builder(
                itemCount: queue.length,
                itemBuilder: (_, i) {
                  final song = queue[i];
                  final active = i == queue.index;
                  return ListTile(
                    selected: active,
                    leading: Icon(active ? Icons.equalizer : Icons.music_note),
                    title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
                    onTap: () => session.jump(i),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Move up',
                          onPressed: i == 0 ? null : () => session.move(i, i - 1),
                          icon: const Icon(Icons.arrow_upward),
                        ),
                        IconButton(
                          tooltip: 'Move down',
                          onPressed: i == queue.length - 1 ? null : () => session.move(i, i + 1),
                          icon: const Icon(Icons.arrow_downward),
                        ),
                        IconButton(
                          tooltip: 'Remove from queue',
                          onPressed: active ? null : () => session.remove(i),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))],
      ),
    );
  }

  void _stats(BuildContext context, Player player) {
    final state = player.state;
    final audio = state.audioParams;
    final lines = [
      if (audio.format != null) 'Sample format  ${audio.format}',
      if (audio.sampleRate != null) 'Sample rate  ${audio.sampleRate} Hz',
      if (audio.channels != null) 'Channels  ${audio.channels}',
      if (state.audioBitrate != null) 'Bitrate  ${(state.audioBitrate! / 1000).round()} kbps',
    ];
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Audio details'),
        content: SelectableText([...lines, session.queue.current!.path].join('\n')),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (_, _) {
      final queue = session.queue;
      final song = queue.current;
      if (song == null) return const SizedBox.shrink();
      final player = session.player;
      final next = queue.next();
      final compact = onExpand != null;
      final sleep = session.sleepMinutes;
      return Material(
        color: YF.surface,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: onExpand ?? () => _queue(context),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              Text(
                                session.error ?? song.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: YF.textDim),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Previous',
                      onPressed: queue.index > 0 ? () => session.jump(queue.index - 1) : null,
                      icon: const Icon(Icons.skip_previous),
                    ),
                    StreamBuilder<bool>(
                      stream: player?.stream.playing,
                      builder: (_, _) => IconButton(
                        tooltip: 'Play/Pause',
                        onPressed: session.toggle,
                        icon: Icon(player?.state.playing == true ? Icons.pause : Icons.play_arrow),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Next',
                      onPressed: next == null ? null : () => session.jump(next),
                      icon: const Icon(Icons.skip_next),
                    ),
                    if (!compact) ...[
                      IconButton(
                        tooltip: 'Repeat · ${queue.repeat.name}',
                        onPressed: session.cycleRepeat,
                        icon: Icon(
                          queue.repeat == MusicRepeat.one ? Icons.repeat_one : Icons.repeat,
                          color: queue.repeat == MusicRepeat.off ? YF.textDim : YF.accent,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Playback queue',
                        onPressed: () => _queue(context),
                        icon: const Icon(Icons.queue_music),
                      ),
                      PopupMenuButton<double>(
                        tooltip: 'Playback speed',
                        initialValue: session.rate,
                        onSelected: session.setRate,
                        itemBuilder: (_) => [
                          for (final rate in [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0])
                            PopupMenuItem(value: rate, child: Text('$rate×')),
                        ],
                        child: Padding(padding: const EdgeInsets.all(10), child: Text('${session.rate}×')),
                      ),
                      PopupMenuButton<int>(
                        tooltip: sleep == null
                            ? 'Sleep timer'
                            : sleep == 0
                            ? 'Stop after this track'
                            : 'Sleep timer · $sleep min',
                        icon: Icon(Icons.bedtime_outlined, color: sleep == null ? YF.textDim : YF.accent),
                        onSelected: (value) => session.setSleep(value < 0 ? null : value),
                        itemBuilder: (_) => [
                          for (final minutes in [15, 30, 45, 60])
                            CheckedPopupMenuItem(
                              value: minutes,
                              checked: sleep == minutes,
                              child: Text('$minutes minutes'),
                            ),
                          CheckedPopupMenuItem(
                            value: 0,
                            checked: sleep == 0,
                            child: const Text('Stop after this track'),
                          ),
                          if (sleep != null) const PopupMenuItem(value: -1, child: Text('Cancel timer')),
                        ],
                      ),
                      PopupMenuButton<String>(
                        tooltip: 'Lyrics and sound settings',
                        icon: const Icon(Icons.more_vert),
                        onSelected: (choice) {
                          if (choice == 'info' && player != null) {
                            _stats(context, player);
                          } else {
                            showDialog<void>(
                              context: context,
                              builder: (_) =>
                                  choice == 'lyrics' ? LyricsDialog(session) : MusicToolsDialog(session),
                            );
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'lyrics', child: Text('Lyrics')),
                          PopupMenuItem(value: 'sound', child: Text('Equalizer and crossfade')),
                          PopupMenuItem(value: 'info', child: Text('Audio details')),
                        ],
                      ),
                    ],
                    IconButton(tooltip: 'Stop music', onPressed: session.stop, icon: const Icon(Icons.close)),
                  ],
                ),
                if (!compact && player != null)
                  StreamBuilder<Duration>(
                    stream: player.stream.position,
                    builder: (_, _) {
                      final duration = player.state.duration;
                      final position = player.state.position;
                      final total = duration.inMilliseconds;
                      return Row(
                        children: [
                          Text(musicTime(position)),
                          Expanded(
                            child: Slider(
                              value: total > 0 ? (position.inMilliseconds / total).clamp(0.0, 1.0) : 0,
                              onChanged: total > 0
                                  ? (v) => session.seek(Duration(milliseconds: (total * v).round()))
                                  : null,
                            ),
                          ),
                          Text(musicTime(duration)),
                        ],
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
