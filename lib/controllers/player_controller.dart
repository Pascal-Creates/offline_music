import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import 'package:offline_music/models/song.dart';
import 'package:offline_music/services/cover_service.dart';
import 'package:offline_music/services/audio_service.dart';

class PlayerController extends ChangeNotifier {
  final AudioService _audioService = AudioService();
  final CoverService _coverService = CoverService();

  Color? currentCoverColor;

  Song? currentSong;
  List<Song> queue = [];
  int currentIndex = -1;

  bool isShuffleEnabled = false;
  List<Song>? _originalQueue;

  bool isReplayEnabled = false;

  bool isPlaying = false;
  bool _isChangingSong = false;

  // Identifiziert den jeweils neuesten Ladevorgang.
  int _loadRequestId = 0;

  String? playbackError;

  Duration currentPosition = Duration.zero;
  Duration totalDuration = Duration.zero;

  StreamSubscription<Duration>? _positionSubscription;
  StreamSubscription<PlayerState>? _playerStateSubscription;
  StreamSubscription<Duration?>? _durationSubscription;

  PlayerController() {
    _positionSubscription = _audioService.positionStream.listen((position) {
      currentPosition = position;
      notifyListeners();
    });

    _durationSubscription = _audioService.durationStream.listen((duration) {
      totalDuration = duration ?? Duration.zero;
      notifyListeners();
    });

    _playerStateSubscription = _audioService.playerStateStream.listen((
      state,
    ) async {
      isPlaying = state.playing;
      notifyListeners();

      if (state.processingState == ProcessingState.completed &&
          !isReplayEnabled &&
          !_isChangingSong &&
          queue.isNotEmpty &&
          currentIndex >= 0 &&
          currentIndex < queue.length) {
        _isChangingSong = true;

        try {
          currentIndex = (currentIndex + 1) % queue.length;
          await _loadCurrentSong(autoplay: true);
        } finally {
          _isChangingSong = false;
        }
      }
    });
  }

  Future<void> playSong({
    required List<Song> songs,
    required int index,
    bool autoplay = true,
  }) async {
    if (songs.isEmpty || index < 0 || index >= songs.length) {
      return;
    }

    // Einen neuen Ladevorgang starten und ältere ungültig machen.
    _loadRequestId++;

    // Wiedergabemodi für die neue Wiedergabeliste zurücksetzen.
    isShuffleEnabled = false;
    _originalQueue = null;
    isReplayEnabled = false;

    await _audioService.setLoopMode(LoopMode.off);

    queue = List<Song>.of(songs);
    currentIndex = index;

    await _loadCurrentSong(autoplay: autoplay);
  }

  /// Aktiviert oder deaktiviert Shuffle.
  ///
  /// Der aktuelle Song bleibt beim Umschalten derselbe.
  void toggleShuffle() {
    if (queue.length < 2 || currentIndex < 0 || currentIndex >= queue.length) {
      return;
    }

    final current = currentSong;
    if (current == null) return;

    if (!isShuffleEnabled) {
      // Ursprüngliche Reihenfolge sichern.
      _originalQueue = List<Song>.of(queue);

      // Alle Songs außer dem aktuellen Song mischen.
      final remainingSongs = List<Song>.of(queue);
      remainingSongs.removeAt(currentIndex);
      remainingSongs.shuffle(Random());

      // Aktuellen Song an den Anfang der Shuffle-Warteschlange setzen.
      queue = [current, ...remainingSongs];
      currentIndex = 0;
      isShuffleEnabled = true;
    } else {
      // Ursprüngliche Reihenfolge wiederherstellen.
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

    notifyListeners();
  }

  /// Aktiviert oder deaktiviert die Dauerschleife für den aktuellen Song.
  Future<void> toggleReplay() async {
    final newReplayState = !isReplayEnabled;

    try {
      await _audioService.setLoopMode(
        newReplayState ? LoopMode.one : LoopMode.off,
      );

      isReplayEnabled = newReplayState;
      notifyListeners();
    } catch (e) {
      playbackError = 'Replay konnte nicht geändert werden.';
      notifyListeners();
    }
  }

  // Coverfarbe aus der Datenbank verwenden.
  // Nur wenn keine Farbe gespeichert ist, das Cover analysieren.
  Future<void> _updateCoverColor(Song song, int requestId) async {
    if (requestId != _loadRequestId) return;

    final savedColor = song.coverColor;

    if (savedColor != null) {
      currentCoverColor = Color(savedColor);
      notifyListeners();
      return;
    }

    final coverPath = song.coverPath;

    if (coverPath == null || coverPath.isEmpty) {
      currentCoverColor = null;
      notifyListeners();
      return;
    }

    try {
      final coverFile = File(coverPath);

      if (!await coverFile.exists()) {
        if (requestId != _loadRequestId) return;

        currentCoverColor = null;
        notifyListeners();
        return;
      }

      final color = await _coverService.extractDominantColor(coverFile);

      // Eine verspätete Analyse eines alten Songs ignorieren.
      if (requestId != _loadRequestId) return;

      currentCoverColor = color;
      notifyListeners();
    } catch (error, stackTrace) {
      debugPrint('Cover color loading failed: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (requestId != _loadRequestId) return;

      currentCoverColor = null;
      notifyListeners();
    }
  }

  Future<void> _loadCurrentSong({required bool autoplay}) async {
    if (queue.isEmpty || currentIndex < 0 || currentIndex >= queue.length) {
      return;
    }

    final requestId = ++_loadRequestId;
    final song = queue[currentIndex];

    currentSong = song;
    currentCoverColor = null;

    // Coverfarbe unabhängig vom Audio-Ladevorgang aktualisieren.
    unawaited(_updateCoverColor(song, requestId));

    currentPosition = Duration.zero;
    totalDuration = Duration.zero;
    playbackError = null;
    isPlaying = false;

    notifyListeners();

    try {
      final duration = await _audioService.loadSong(song);

      // Ignorieren, falls inzwischen ein anderer Song angefordert wurde.
      if (requestId != _loadRequestId) return;

      totalDuration = duration ?? Duration.zero;

      if (autoplay) {
        await _audioService.play();

        if (requestId != _loadRequestId) return;
      }
    } catch (e) {
      if (requestId != _loadRequestId) return;

      playbackError = 'Song konnte nicht geladen oder abgespielt werden.';
      isPlaying = false;
    }

    if (requestId == _loadRequestId) {
      notifyListeners();
    }
  }

  Future<void> togglePlayPause() async {
    if (currentSong == null || playbackError != null) return;

    try {
      if (isPlaying) {
        await _audioService.pause();
      } else {
        await _audioService.play();
      }
    } catch (e) {
      playbackError = 'Wiedergabe konnte nicht gestartet werden.';
      isPlaying = false;
      notifyListeners();
    }
  }

  Future<void> seek(Duration position) async {
    if (currentSong == null || playbackError != null) return;

    try {
      await _audioService.seek(position);
    } catch (e) {
      playbackError = 'Wiedergabeposition konnte nicht geändert werden.';
      notifyListeners();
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
    if (queue.isEmpty || currentIndex < 0 || currentIndex >= queue.length) {
      return;
    }

    final wasPlaying = isPlaying;
    currentIndex = (currentIndex + 1) % queue.length;

    await _loadCurrentSong(autoplay: wasPlaying);
  }

  Future<void> previousSong() async {
    if (queue.isEmpty || currentIndex < 0 || currentIndex >= queue.length) {
      return;
    }

    final wasPlaying = isPlaying;
    currentIndex = (currentIndex - 1 + queue.length) % queue.length;

    await _loadCurrentSong(autoplay: wasPlaying);
  }

  Future<void> prepareSongsForDeletion(Set<int> songIds) async {
    final currentSongId = currentSong?.id;
    final deletingCurrentSong =
        currentSongId != null && songIds.contains(currentSongId);

    // Laufende Wiedergabe beenden, falls der aktuelle Song gelöscht wird.
    if (deletingCurrentSong) {
      _loadRequestId++;
      await _audioService.stop();

      currentSong = null;
      currentCoverColor = null;
      currentPosition = Duration.zero;
      totalDuration = Duration.zero;
      playbackError = null;
      isPlaying = false;
    }

    // Gelöschte Songs aus der Warteschlange entfernen.
    queue.removeWhere((song) => song.id != null && songIds.contains(song.id));

    // Gelöschte Songs aus der gespeicherten Originalreihenfolge entfernen.
    _originalQueue?.removeWhere(
      (song) => song.id != null && songIds.contains(song.id),
    );

    // Den Index des aktuellen Songs aktualisieren.
    if (currentSong == null) {
      currentIndex = -1;
    } else {
      currentIndex = queue.indexWhere((song) => song.id == currentSong!.id);
    }

    // Shuffle beenden, falls weniger als zwei Songs übrig sind.
    if (queue.length < 2) {
      isShuffleEnabled = false;
      _originalQueue = null;
    }

    notifyListeners();
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    _playerStateSubscription?.cancel();
    _durationSubscription?.cancel();
    _audioService.dispose();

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
