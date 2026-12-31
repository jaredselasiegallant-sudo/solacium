import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

import 'entertainment.dart';
import 'music_tools.dart';

enum MusicRepeat { off, all, one }

/// Holds the play order independently of the current library filter.
class MusicQueue {
  final _songs = <Song>[];
  int _index = 0;
  int get index => _index;
  int get length => _songs.length;
  Song operator [](int i) => _songs[i];
  Song? get current => _songs.isEmpty ? null : _songs[_index];
  MusicRepeat repeat = MusicRepeat.off;

  void replace(List<Song> tracks, int start) {
    RangeError.checkValidIndex(start, tracks);
    _songs
      ..clear()
      ..addAll(tracks);
    _index = start;
  }

  void add(Song song, {bool next = false}) {
    _songs.insert(next && _songs.isNotEmpty ? _index + 1 : length, song);
  }

  void remove(int i) {
    if (i == _index) return;
    _songs.removeAt(i);
    if (i < _index) _index--;
  }

  void move(int from, int to) {
    if (to < 0 || to >= length || from == to) return;
    _songs.insert(to, _songs.removeAt(from));
    if (_index == from) {
      _index = to;
    } else if (from < _index && to >= _index) {
      _index--;
    } else if (from > _index && to <= _index) {
      _index++;
    }
  }

  int? next({bool automatic = false}) {
    if (current == null) return null;
    if (automatic && repeat == MusicRepeat.one) return _index;
    if (_index + 1 < length) return _index + 1;
    return repeat == MusicRepeat.all ? 0 : null;
  }
}

/// The session belongs to the library so browsing away never destroys playback.
class MusicSession extends ChangeNotifier {
  MusicSession({Player Function()? createPlayer}) : _factory = createPlayer;
  final Player Function()? _factory;
  final queue = MusicQueue();
  Player? _player;
  Player? get player => _player;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  Timer? _timer;
  int? sleepMinutes;
  double rate = 1;
  String? error;
  bool _opening = false;
  bool _disposed = false;
  bool _finished = false;
  bool _pausedForVideo = false;

  int fadeSeconds = 0;
  List<int> gains = List.filled(equalizerBands.length, 0);
  Player? _outgoing;
  Timer? _fadeTimer;

  Future<void> _applyEq(Player p) async {
    final native = p.platform;
    if (native is NativePlayer) await native.setProperty('af', equalizerFilter(gains));
  }

  Future<void> setEqualizer(List<int> values) async {
    if (values.length != equalizerBands.length || values.any((g) => g.abs() > 12)) return;
    gains = List.unmodifiable(values);
    notifyListeners();
    final p = _player;
    if (p != null) await _applyEq(p);
  }

  void setCrossfade(int seconds) {
    fadeSeconds = seconds.clamp(0, 12);
    if (fadeSeconds == 0) _endFade();
    notifyListeners();
  }

  void _unsubscribe() {
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    _subscriptions.clear();
  }

  void _endFade() {
    _fadeTimer?.cancel();
    final old = _outgoing;
    if (old == null) return;
    _outgoing = null;
    old.dispose();
    _player?.setVolume(100);
  }

  void _checkFade(Player p, Duration position) {
    if (fadeSeconds == 0 ||
        sleepMinutes == 0 ||
        _pausedForVideo ||
        _opening ||
        _finished ||
        _outgoing != null ||
        p != _player ||
        !p.state.playing ||
        queue.repeat == MusicRepeat.one) {
      return;
    }
    final next = queue.next(automatic: true);
    if (next == null || next == queue.index) return;
    final duration = p.state.duration;
    final remaining = (duration - position).inMilliseconds;
    if (remaining < 250 || remaining > fadeWindow(fadeSeconds, duration, rate)) return;
    _unsubscribe();
    _outgoing = p;
    _player = null;
    jump(next, overlapMs: (remaining / rate).round());
  }

  void _fadeIn(Player incoming, int milliseconds) {
    final old = _outgoing;
    if (old == null) return;
    final clock = Stopwatch()..start();
    _fadeTimer = Timer.periodic(const Duration(milliseconds: 40), (_) {
      final progress = clock.elapsedMilliseconds / milliseconds;
      if (progress >= 1 || old.state.completed) {
        _endFade();
        return;
      }
      old.setVolume(100 * (1 - progress));
      incoming.setVolume(100 * progress);
    });
  }

  Future<void> seek(Duration position) async {
    _endFade();
    await _player?.seek(position);
  }

  Player _createPlayer() {
    final p = _factory?.call() ?? Player(configuration: const PlayerConfiguration(title: 'Solacium'));
    _subscriptions.add(p.stream.position.listen((position) => _checkFade(p, position)));
    _subscriptions.add(p.stream.error.listen((_) => _failed()));
    _subscriptions.add(
      p.stream.completed.listen((done) {
        if (!done || _opening || _finished || _disposed) return;
        _finished = true;
        if (_pausedForVideo) return;
        if (sleepMinutes == 0) {
          setSleep(null);
          return;
        }
        final next = queue.next(automatic: true);
        if (next != null) jump(next);
      }),
    );
    return p;
  }

  void _failed() {
    if (_disposed) return;
    _endFade();
    error = 'Unable to play this track.';
    notifyListeners();
  }

  Future<void> play(List<Song> songs, int index) async {
    if (_opening || songs.isEmpty) return;
    queue.replace(songs, index);
    await jump(index);
  }

  Future<void> jump(int index, {int overlapMs = 0}) async {
    if (_opening || index < 0 || index >= queue.length) return;
    if (overlapMs == 0) _endFade();
    _opening = true;
    _pausedForVideo = false;
    _finished = false;
    error = null;
    queue._index = index;
    try {
      final p = _player ??= _createPlayer();
      notifyListeners();
      final media = Media(queue.current!.path);
      if (overlapMs > 0) await p.setVolume(0);
      if (gains.any((v) => v != 0)) await _applyEq(p);
      if (_player != p || _disposed) return;
      await p.open(media);
      if (_player != p || _disposed) return;
      if (_pausedForVideo) await p.pause();
      if (rate != 1) await p.setRate(rate);
      if (overlapMs > 0 && _player == p) {
        if (_outgoing != null) {
          _fadeIn(p, overlapMs);
        } else {
          await p.setVolume(100);
        }
      }
    } catch (_) {
      _failed();
    } finally {
      _opening = false;
    }
  }

  void enqueue(Song song, {required bool next}) {
    if (queue.current == null) {
      play([song], 0);
      return;
    }
    queue.add(song, next: next);
    notifyListeners();
  }

  void move(int from, int to) {
    queue.move(from, to);
    notifyListeners();
  }

  void remove(int index) {
    queue.remove(index);
    notifyListeners();
  }

  void toggle() {
    _endFade();
    _pausedForVideo = false;
    if (_finished || error != null) {
      jump(queue.index);
    } else {
      _player?.playOrPause();
    }
  }

  void cycleRepeat() {
    queue.repeat = MusicRepeat.values[(queue.repeat.index + 1) % MusicRepeat.values.length];
    notifyListeners();
  }

  Future<void> setRate(double speed) async {
    await _player?.setRate(speed);
    if (_disposed) return;
    rate = speed;
    notifyListeners();
  }

  /// Zero waits for the next actual playback completion, even after a seek.
  void setSleep(int? minutes) {
    _timer?.cancel();
    sleepMinutes = minutes;
    if (minutes != null && minutes > 0) {
      _timer = Timer(Duration(minutes: minutes), () {
        _endFade();
        _player?.pause();
        setSleep(null);
      });
    }
    notifyListeners();
  }

  Future<void> pauseForVideo() async {
    _endFade();
    _pausedForVideo = true;
    if (_player != null) await _player!.pause();
  }

  void stop() {
    _timer?.cancel();
    sleepMinutes = null;
    _unsubscribe();
    _endFade();
    _player?.dispose();
    _player = null;
    queue._songs.clear();
    queue._index = 0;
    error = null;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    stop();
    super.dispose();
  }
}
