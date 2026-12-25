import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import 'package:offline_music/models/song.dart';
import 'package:offline_music/services/audio_service.dart';
import 'package:offline_music/services/cover_service.dart';

class PlayerController extends ChangeNotifier {
  final AudioService _audioService = AudioService();
  final CoverService _coverService = CoverService();

  // Current playback information.
  Song? currentSong;
  List<Song> queue = [];
  int currentIndex = -1;

  Color? currentCoverColor;

  bool isShuffleEnabled = false;
  bool isReplayEnabled = false;
  bool isPlaying = false;

  String? playbackError;

  Duration currentPosition = Duration.zero;
  Duration totalDuration = Duration.zero;

  // Original queue is retained while shuffle is active.
  List<Song>? _originalQueue;

  // Invalidates outdated song loading requests.
  int _loadRequestId = 0;

  // Prevents multiple automatic song changes.
  bool _isChangingSong = false;

  // Prevents operations after controller disposal.
  bool _disposed = false;

  // Serializes operations that modify the AudioPlayer.
  Future<void> _audioOperationQueue = Future<void>.value();

  StreamSubscription<Duration>? _positionSubscription;
  StreamSubscription<PlayerState>? _playerStateSubscription;
  StreamSubscription<Duration?>? _durationSubscription;

  PlayerController() {
    _positionSubscription = _audioService.positionStream.listen((position) {
      if (_disposed) return;

      currentPosition = position;
      _notify();
    });

    _durationSubscription = _audioService.durationStream.listen((duration) {
      if (_disposed) return;

      totalDuration = duration ?? Duration.zero;
      _notify();
    });

    _playerStateSubscription = _audioService.playerStateStream.listen(
      _handlePlayerState,
    );
  }

  // ---------------------------------------------------------------------------
  // Internal state helpers
  // ---------------------------------------------------------------------------

  bool _isCurrentRequest(int requestId) {
    return !_disposed && requestId == _loadRequestId;
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  /// Executes AudioPlayer operations sequentially.
  ///
  /// A failed operation does not block subsequent operations.
  Future<T> _runAudioOperation<T>(Future<T> Function() operation) {
    final result = _audioOperationQueue.then<T>((_) => operation());

    _audioOperationQueue = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('Audio operation failed: $error');
      },
    );

    return result;
  }

  void _handlePlayerState(PlayerState state) {
    if (_disposed) return;

    isPlaying = state.playing;
    _notify();

    if (state.processingState == ProcessingState.completed &&
        !isReplayEnabled &&
        !_isChangingSong &&
        queue.isNotEmpty &&
        currentIndex >= 0 &&
        currentIndex < queue.length) {
      unawaited(_advanceAfterCompletion());
    }
  }

  Future<void> _advanceAfterCompletion() async {
    if (_disposed || _isChangingSong) return;

    if (queue.isEmpty || currentIndex < 0 || currentIndex >= queue.length) {
      return;
    }

    _isChangingSong = true;

    try {
      currentIndex = (currentIndex + 1) % queue.length;

      await _loadCurrentSong(autoplay: true);
    } finally {
      _isChangingSong = false;
    }
  }

  // ---------------------------------------------------------------------------
  // Playback
  // ---------------------------------------------------------------------------

  Future<void> playSong({
    required List<Song> songs,
    required int index,
    bool autoplay = true,
  }) async {
    if (_disposed || songs.isEmpty || index < 0 || index >= songs.length) {
      return;
    }

    // Invalidate all previous loading requests.
    _loadRequestId++;

    // A new playlist starts with default playback modes.
    isShuffleEnabled = false;
    _originalQueue = null;
    isReplayEnabled = false;

    queue = List<Song>.of(songs);
    currentIndex = index;

    await _runAudioOperation(() async {
      await _audioService.setLoopMode(LoopMode.off);
    });

    if (_disposed) return;

    await _loadCurrentSong(autoplay: autoplay);
  }

  Future<void> _loadCurrentSong({required bool autoplay}) async {
    if (_disposed ||
        queue.isEmpty ||
        currentIndex < 0 ||
        currentIndex >= queue.length) {
      return;
    }

    final requestId = ++_loadRequestId;
    final song = queue[currentIndex];

    currentSong = song;
    currentCoverColor = null;

    currentPosition = Duration.zero;
    totalDuration = Duration.zero;
    playbackError = null;
    isPlaying = false;

    _notify();

    // Cover processing runs independently of audio loading.
    unawaited(_updateCoverColor(song, requestId));

    try {
      final duration = await _runAudioOperation(() async {
        // Do not load a song if a newer request is already waiting.
        if (!_isCurrentRequest(requestId)) {
          return null;
        }

        return await _audioService.loadSong(song);
      });

      if (!_isCurrentRequest(requestId)) return;

      totalDuration = duration ?? Duration.zero;

      _notify();

      if (autoplay) {
        await _startPlayback(requestId);
      }
    } catch (error, stackTrace) {
      debugPrint('Song loading failed: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (!_isCurrentRequest(requestId)) return;

      playbackError = 'Failed to load or play the song.';
      isPlaying = false;

      _notify();
    }
  }

  /// Starts playback without waiting for the entire song to finish.
  ///
  /// just_audio's play() Future can remain pending until playback completes.
  /// Therefore, it must not block the serialized operation queue.
  Future<void> _startPlayback(int requestId) async {
    await _runAudioOperation(() async {
      if (!_isCurrentRequest(requestId)) return;

      final playbackFuture = _audioService.play();

      unawaited(
        playbackFuture.catchError((Object error, StackTrace stackTrace) {
          if (!_isCurrentRequest(requestId)) return;

          debugPrint('Playback failed: $error');
          debugPrintStack(stackTrace: stackTrace);

          playbackError = 'Failed to start playback.';
          isPlaying = false;

          _notify();
        }),
      );
    });
  }

  Future<void> togglePlayPause() async {
    if (_disposed || currentSong == null || playbackError != null) {
      return;
    }

    final requestId = _loadRequestId;

    try {
      if (isPlaying) {
        await _runAudioOperation(() async {
          if (!_isCurrentRequest(requestId)) return;

          await _audioService.pause();
        });
      } else {
        await _startPlayback(requestId);
      }
    } catch (error, stackTrace) {
      debugPrint('Play/pause failed: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (!_isCurrentRequest(requestId)) return;

      playbackError = 'Failed to change playback state.';
      isPlaying = false;

      _notify();
    }
  }

  Future<void> seek(Duration position) async {
    if (_disposed || currentSong == null || playbackError != null) {
      return;
    }

    final requestId = _loadRequestId;

    try {
      await _runAudioOperation(() async {
        if (!_isCurrentRequest(requestId)) return;

        await _audioService.seek(position);
      });
    } catch (error, stackTrace) {
      debugPrint('Seek failed: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (!_isCurrentRequest(requestId)) return;

      playbackError = 'Failed to change playback position.';

      _notify();
    }
  }

  Future<void> skipBackward10Seconds() async {
    final newPosition = currentPosition - const Duration(seconds: 10);

    await seek(newPosition < Duration.zero ? Duration.zero : newPosition);
  }

  Future<void> skipForward10Seconds() async {
    final newPosition = currentPosition + const Duration(seconds: 10);

    await seek(newPosition > totalDuration ? totalDuration : newPosition);
  }

  Future<void> nextSong() async {
    if (_disposed ||
        queue.isEmpty ||
        currentIndex < 0 ||
        currentIndex >= queue.length) {
      return;
    }

    currentIndex = (currentIndex + 1) % queue.length;

    await _loadCurrentSong(autoplay: isPlaying);
  }

  Future<void> previousSong() async {
    if (_disposed ||
        queue.isEmpty ||
        currentIndex < 0 ||
        currentIndex >= queue.length) {
      return;
    }

    currentIndex = (currentIndex - 1 + queue.length) % queue.length;

    await _loadCurrentSong(autoplay: isPlaying);
  }

  // ---------------------------------------------------------------------------
  // Shuffle
  // ---------------------------------------------------------------------------

  void toggleShuffle() {
    if (_disposed ||
        queue.length < 2 ||
        currentIndex < 0 ||
        currentIndex >= queue.length) {
      return;
    }

    final current = currentSong;
    if (current == null) return;

    if (!isShuffleEnabled) {
      _originalQueue = List<Song>.of(queue);

      final remainingSongs = List<Song>.of(queue);
      remainingSongs.removeAt(currentIndex);
      remainingSongs.shuffle(Random());

      queue = [current, ...remainingSongs];
      currentIndex = 0;

      isShuffleEnabled = true;
    } else {
      final originalQueue = _originalQueue;

      if (originalQueue != null) {
        final restoredIndex = originalQueue.indexWhere(
          (song) => identical(song, current),
        );

        if (restoredIndex >= 0) {
          queue = List<Song>.of(originalQueue);
          currentIndex = restoredIndex;
        }
      }

      _originalQueue = null;
      isShuffleEnabled = false;
    }

    _notify();
  }

  // ---------------------------------------------------------------------------
  // Repeat
  // ---------------------------------------------------------------------------

  Future<void> toggleReplay() async {
    if (_disposed || currentSong == null) return;

    final newReplayState = !isReplayEnabled;
    final requestId = _loadRequestId;

    try {
      await _runAudioOperation(() async {
        if (!_isCurrentRequest(requestId)) return;

        await _audioService.setLoopMode(
          newReplayState ? LoopMode.one : LoopMode.off,
        );
      });

      if (!_isCurrentRequest(requestId)) return;

      isReplayEnabled = newReplayState;
      playbackError = null;

      _notify();
    } catch (error, stackTrace) {
      debugPrint('Changing repeat mode failed: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (!_isCurrentRequest(requestId)) return;

      playbackError = 'Failed to change repeat mode.';

      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // Cover color
  // ---------------------------------------------------------------------------

  Future<void> _updateCoverColor(Song song, int requestId) async {
    if (!_isCurrentRequest(requestId)) return;

    final savedColor = song.coverColor;

    if (savedColor != null) {
      currentCoverColor = Color(savedColor);
      _notify();
      return;
    }

    final coverPath = song.coverPath;

    if (coverPath == null || coverPath.isEmpty) {
      currentCoverColor = null;
      _notify();
      return;
    }

    try {
      final coverFile = File(coverPath);

      if (!await coverFile.exists()) {
        if (!_isCurrentRequest(requestId)) return;

        currentCoverColor = null;
        _notify();
        return;
      }

      final color = await _coverService.extractDominantColor(coverFile);

      if (!_isCurrentRequest(requestId)) return;

      currentCoverColor = color;
      _notify();
    } catch (error, stackTrace) {
      debugPrint('Cover color loading failed: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (!_isCurrentRequest(requestId)) return;

      currentCoverColor = null;
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // Song deletion
  // ---------------------------------------------------------------------------

  Future<void> prepareSongsForDeletion(Set<int> songIds) async {
    if (_disposed) return;

    final current = currentSong;
    final currentSongId = current?.id;

    final deletingCurrentSong =
        currentSongId != null && songIds.contains(currentSongId);

    if (deletingCurrentSong) {
      // Invalidate pending loading and playback requests.
      _loadRequestId++;

      currentSong = null;
      currentCoverColor = null;
      currentPosition = Duration.zero;
      totalDuration = Duration.zero;
      playbackError = null;
      isPlaying = false;

      try {
        await _runAudioOperation(() async {
          await _audioService.stop();
        });
      } catch (error, stackTrace) {
        debugPrint('Stopping deleted song failed: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    }

    if (_disposed) return;

    queue.removeWhere((song) => song.id != null && songIds.contains(song.id));

    _originalQueue?.removeWhere(
      (song) => song.id != null && songIds.contains(song.id),
    );

    if (currentSong == null) {
      currentIndex = -1;
    } else {
      currentIndex = queue.indexWhere((song) => identical(song, currentSong));
    }

    if (queue.length < 2) {
      isShuffleEnabled = false;
      _originalQueue = null;
    }

    _notify();
  }

  // ---------------------------------------------------------------------------
  // Disposal
  // ---------------------------------------------------------------------------

  @override
  void dispose() {
    if (_disposed) return;

    _disposed = true;

    // Invalidate all outstanding requests.
    _loadRequestId++;

    _positionSubscription?.cancel();
    _playerStateSubscription?.cancel();
    _durationSubscription?.cancel();

    // Dispose the AudioPlayer after pending operations have finished.
    unawaited(
      _runAudioOperation(() async {
        await _audioService.dispose();
      }),
    );

    super.dispose();
  }
}

class PlayerControllerScope extends InheritedNotifier<PlayerController> {
  const PlayerControllerScope({
    super.key,
    required PlayerController controller,
    required super.child,
  }) : super(notifier: controller);

  static PlayerController of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<PlayerControllerScope>();

    assert(scope != null, 'PlayerControllerScope not found');

    return scope!.notifier!;
  }
}
