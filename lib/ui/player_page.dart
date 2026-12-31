import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:path/path.dart' as p;

import '../core/library.dart';
import 'theme.dart';

const _fullscreenChannel = MethodChannel('com.alexmercerind/media_kit_video');

class PlayerPage extends StatefulWidget {
  final PlayTarget target;
  final bool fromStart;
  const PlayerPage({super.key, required this.target, this.fromStart = false});

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  // libass renders subtitles inside mpv, so ASS/SSA styling is kept.
  final player = Player(configuration: const PlayerConfiguration(libass: true, title: 'Solacium'));
  late final controller = VideoController(player);
  late Library _lib;

  late PlayTarget _current = widget.target;
  final _subs = <StreamSubscription>[];
  Timer? _hideTimer;
  Timer? _saveTimer;
  bool _controlsVisible = true;
  bool _fullscreen = false;
  double? _dragValue;
  int? _upNextSeconds;
  Timer? _upNextTimer;
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _lib = LibraryScope.read(context);
    _subs.add(player.stream.completed.listen((done) {
      if (done) _onCompleted();
    }));
    _subs.add(player.stream.playing.listen((_) => _poke()));
    _saveTimer = Timer.periodic(const Duration(seconds: 5), (_) => _saveProgress());
    _open(_current, fromStart: widget.fromStart);
    _poke();
  }

  Future<void> _open(PlayTarget target, {bool fromStart = false}) async {
    _saveProgress();
    setState(() {
      _current = target;
      _upNextSeconds = null;
    });
    _upNextTimer?.cancel();
    // Pick up subtitle files next to the video, even when their names differ a bit (movie.en.srt etc.).
    final native = player.platform;
    if (native is NativePlayer) {
      await native.setProperty('sub-auto', 'fuzzy');
      await native.setProperty('slang', _lib.config.subtitleLanguage);
    }
    final resume = !fromStart && (target.progress?.started ?? false);
    await player.open(Media(target.path, start: resume ? Duration(milliseconds: target.progress!.positionMs) : null));
  }

  void _saveProgress() {
    final s = player.state;
    if (s.duration > Duration.zero) _lib.updateProgress(_current.path, s.position, s.duration);
  }

  void _onCompleted() {
    final s = player.state;
    if (s.duration > Duration.zero) _lib.updateProgress(_current.path, s.duration, s.duration);
    final next = _nextTarget();
    if (next == null) {
      _close();
      return;
    }
    setState(() => _upNextSeconds = 10);
    _upNextTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      if (_upNextSeconds! <= 1) {
        t.cancel();
        _advance();
      } else {
        setState(() => _upNextSeconds = _upNextSeconds! - 1);
      }
    });
  }

  PlayTarget? _nextTarget() => _lib.nextTarget(_current);

  void _advance() {
    final next = _nextTarget();
    if (next == null) {
      _close();
      return;
    }
    _lib.removeQueued(next.path);
    _open(next);
  }

  Future<void> _close() async {
    if (_fullscreen) await _toggleFullscreen();
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  void dispose() {
    _saveProgress();
    _lib.flush();
    for (final s in _subs) {
      s.cancel();
    }
    _hideTimer?.cancel();
    _saveTimer?.cancel();
    _upNextTimer?.cancel();
    if (_fullscreen) _fullscreenChannel.invokeMethod('Utils.ExitNativeFullscreen');
    player.dispose();
    _focus.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------ controls

  /// Show the controls, and hide them again after a few seconds of no mouse movement.
  void _poke() {
    if (!mounted) return;
    if (!_controlsVisible) setState(() => _controlsVisible = true);
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && player.state.playing && _dragValue == null) setState(() => _controlsVisible = false);
    });
  }

  Future<void> _toggleFullscreen() async {
    _fullscreen = !_fullscreen;
    await _fullscreenChannel.invokeMethod(_fullscreen ? 'Utils.EnterNativeFullscreen' : 'Utils.ExitNativeFullscreen');
    if (mounted) setState(() {});
  }

  void _seekBy(int seconds) {
    final s = player.state;
    var to = s.position + Duration(seconds: seconds);
    if (to < Duration.zero) to = Duration.zero;
    if (to > s.duration) to = s.duration;
    player.seek(to);
    _poke();
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.keyK) {
      player.playOrPause();
    } else if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.keyJ) {
      _seekBy(k == LogicalKeyboardKey.keyJ ? -30 : -10);
    } else if (k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.keyL) {
      _seekBy(k == LogicalKeyboardKey.keyL ? 30 : 10);
    } else if (k == LogicalKeyboardKey.arrowUp) {
      player.setVolume((player.state.volume + 5).clamp(0, 100));
    } else if (k == LogicalKeyboardKey.arrowDown) {
      player.setVolume((player.state.volume - 5).clamp(0, 100));
    } else if (k == LogicalKeyboardKey.keyM) {
      player.setVolume(player.state.volume > 0 ? 0 : 100);
    } else if (k == LogicalKeyboardKey.keyF || k == LogicalKeyboardKey.f11) {
      _toggleFullscreen();
    } else if (k == LogicalKeyboardKey.keyN) {
      if (_nextTarget() != null) _advance();
    } else if (k == LogicalKeyboardKey.escape) {
      _fullscreen ? _toggleFullscreen() : _close();
    } else {
      return KeyEventResult.ignored;
    }
    _poke();
    return KeyEventResult.handled;
  }

  // ------------------------------------------------------------ build

  String get _title => _current.item.title;

  String? get _subtitle {
    final ep = _current.episode;
    if (ep == null) return null;
    final name = _current.item.meta?.episodes[ep.key]?.name;
    return (name == null || name.isEmpty) ? ep.code : '${ep.code} · $name';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: MouseRegion(
          cursor: _controlsVisible ? SystemMouseCursors.basic : SystemMouseCursors.none,
          onHover: (_) => _poke(),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              player.playOrPause();
              _focus.requestFocus();
            },
            onDoubleTap: _toggleFullscreen,
            child: Stack(fit: StackFit.expand, children: [
              Video(
                controller: controller,
                controls: NoVideoControls,
                subtitleViewConfiguration: const SubtitleViewConfiguration(visible: false),
              ),
              StreamBuilder<bool>(
                stream: player.stream.buffering,
                builder: (_, s) => (s.data ?? false)
                    ? const Center(child: CircularProgressIndicator(color: Colors.white))
                    : const SizedBox.shrink(),
              ),
              IgnorePointer(
                ignoring: !_controlsVisible,
                child: AnimatedOpacity(
                  opacity: _controlsVisible ? 1 : 0,
                  duration: const Duration(milliseconds: 250),
                  child: _overlay(),
                ),
              ),
              if (_upNextSeconds != null) _upNext(),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _overlay() {
    return Stack(fit: StackFit.expand, children: [
      const IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xAA000000), Colors.transparent, Colors.transparent, Color(0xDD000000)],
              stops: [0, 0.2, 0.65, 1],
            ),
          ),
        ),
      ),
      Positioned(
        left: 16,
        top: 16,
        right: 16,
        child: Row(children: [
          IconButton(
            tooltip: 'Back (Esc)',
            iconSize: 30,
            onPressed: _close,
            icon: const Icon(Icons.arrow_back),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
              if (_subtitle != null) Text(_subtitle!, style: const TextStyle(color: YF.textDim)),
            ]),
          ),
        ]),
      ),
      Positioned(left: 24, right: 24, bottom: 16, child: _bottomBar()),
    ]);
  }

  Widget _bottomBar() {
    return Column(mainAxisSize: MainAxisSize.min, children: [
      StreamBuilder<Duration>(
        stream: player.stream.position,
        builder: (_, _) {
          final s = player.state;
          final total = s.duration.inMilliseconds.toDouble();
          final pos = _dragValue ?? s.position.inMilliseconds.toDouble().clamp(0, total > 0 ? total : 1).toDouble();
          return Row(children: [
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                ),
                child: Slider(
                  value: pos,
                  max: total > 0 ? total : 1,
                  onChangeStart: (v) => setState(() => _dragValue = v),
                  onChanged: (v) => setState(() => _dragValue = v),
                  onChangeEnd: (v) {
                    player.seek(Duration(milliseconds: v.round()));
                    setState(() => _dragValue = null);
                    _poke();
                  },
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text('-${_fmt(Duration(milliseconds: (total - pos).round()))}',
                style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()])),
          ]);
        },
      ),
      Row(children: [
        StreamBuilder<bool>(
          stream: player.stream.playing,
          builder: (_, _) => IconButton(
            tooltip: 'Play/Pause (Space)',
            iconSize: 42,
            onPressed: player.playOrPause,
            icon: Icon(player.state.playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
          ),
        ),
        IconButton(tooltip: 'Back 10s (←)', iconSize: 32, onPressed: () => _seekBy(-10), icon: const Icon(Icons.replay_10)),
        IconButton(
            tooltip: 'Forward 10s (→)', iconSize: 32, onPressed: () => _seekBy(10), icon: const Icon(Icons.forward_10)),
        _volume(),
        const Spacer(),
        if (_nextTarget() != null)
          TextButton.icon(
            onPressed: _advance,
            icon: const Icon(Icons.skip_next_rounded, color: Colors.white),
            label: Text(_lib.hasQueue ? 'Next in queue' : 'Next Episode', style: const TextStyle(color: Colors.white)),
          ),
        _audioMenu(),
        _subtitleMenu(),
        IconButton(
          tooltip: 'Fullscreen (F)',
          iconSize: 30,
          onPressed: _toggleFullscreen,
          icon: Icon(_fullscreen ? Icons.fullscreen_exit : Icons.fullscreen),
        ),
      ]),
    ]);
  }

  Widget _volume() {
    return StreamBuilder<double>(
      stream: player.stream.volume,
      builder: (_, _) {
        final v = player.state.volume;
        return Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(
            tooltip: 'Mute (M)',
            onPressed: () => player.setVolume(v > 0 ? 0 : 100),
            icon: Icon(v == 0 ? Icons.volume_off : (v < 50 ? Icons.volume_down : Icons.volume_up)),
          ),
          SizedBox(width: 110, child: Slider(value: v.clamp(0, 100), max: 100, onChanged: player.setVolume)),
        ]);
      },
    );
  }

  String _trackLabel(String? title, String? language, String id) {
    final parts = [if (title != null && title.isNotEmpty) title, if (language != null && language.isNotEmpty) language];
    if (parts.isEmpty) return 'Track $id';
    // External subtitle tracks are titled with their full path.
    return parts.map((s) => s.contains(RegExp(r'[/\\]')) ? p.basename(s) : s).join(' · ');
  }

  Widget _subtitleMenu() {
    return StreamBuilder<Tracks>(
      stream: player.stream.tracks,
      builder: (_, _) {
        final tracks = player.state.tracks.subtitle.where((t) => t.id != 'auto' && t.id != 'no').toList();
        final current = player.state.track.subtitle;
        return PopupMenuButton<Object>(
          tooltip: 'Subtitles',
          icon: const Icon(Icons.subtitles_outlined, size: 28),
          color: YF.surface,
          onOpened: () => _hideTimer?.cancel(),
          onSelected: (v) async {
            if (v == 'file') {
              await _loadSubtitleFile();
            } else if (v is SubtitleTrack) {
              await player.setSubtitleTrack(v);
            }
            _focus.requestFocus();
            _poke();
          },
          itemBuilder: (_) => [
            const PopupMenuItem(enabled: false, child: Text('Subtitles', style: TextStyle(fontWeight: FontWeight.w700))),
            CheckedPopupMenuItem(value: SubtitleTrack.no(), checked: current.id == 'no', child: const Text('Off')),
            for (final t in tracks)
              CheckedPopupMenuItem(
                value: t,
                checked: current == t,
                child: Text(_trackLabel(t.title, t.language, t.id)),
              ),
            const PopupMenuDivider(),
            const PopupMenuItem(
              value: 'file',
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.file_open_outlined),
                title: Text('Load from file…'),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _audioMenu() {
    return StreamBuilder<Tracks>(
      stream: player.stream.tracks,
      builder: (_, _) {
        final tracks = player.state.tracks.audio.where((t) => t.id != 'auto' && t.id != 'no').toList();
        if (tracks.length < 2) return const SizedBox.shrink();
        final current = player.state.track.audio;
        return PopupMenuButton<AudioTrack>(
          tooltip: 'Audio',
          icon: const Icon(Icons.multitrack_audio, size: 28),
          color: YF.surface,
          onOpened: () => _hideTimer?.cancel(),
          onSelected: (t) {
            player.setAudioTrack(t);
            _focus.requestFocus();
            _poke();
          },
          itemBuilder: (_) => [
            for (final t in tracks)
              CheckedPopupMenuItem(value: t, checked: current == t, child: Text(_trackLabel(t.title, t.language, t.id))),
          ],
        );
      },
    );
  }

  Future<void> _loadSubtitleFile() async {
    final file = await openFile(
      initialDirectory: p.dirname(_current.path),
      acceptedTypeGroups: const [
        XTypeGroup(label: 'Subtitles', extensions: ['srt', 'ass', 'ssa', 'vtt', 'sub']),
      ],
    );
    if (file == null) return;
    await player.setSubtitleTrack(SubtitleTrack.uri(file.path, title: p.basename(file.path)));
  }

  Widget _upNext() {
    final next = _nextTarget();
    if (next == null) return const SizedBox.shrink();
    final ep = next.episode;
    final name = ep == null ? null : next.item.meta?.episodes[ep.key]?.name;
    final label = [
      if (_lib.hasQueue || ep == null) next.item.title,
      ?ep?.code,
      if (name != null && name.isNotEmpty) name,
    ].join(' · ');
    return Positioned(
      right: 40,
      bottom: 120,
      child: Container(
        width: 340,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: const Color(0xEE1C1C22), borderRadius: BorderRadius.circular(8)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          const Text('Up next', style: TextStyle(color: YF.textDim)),
          const SizedBox(height: 4),
          Text(label, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
          Row(children: [
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black),
              onPressed: _advance,
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text('Play in $_upNextSeconds'),
            ),
            const SizedBox(width: 10),
            TextButton(onPressed: _close, child: const Text('Back to browse')),
          ]),
        ]),
      ),
    );
  }

  static String _fmt(Duration d) {
    final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
    String two(int n) => n.toString().padLeft(2, '0');
    return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }
}
