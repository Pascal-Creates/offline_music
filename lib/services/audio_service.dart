import 'package:just_audio/just_audio.dart';
import 'package:offline_music/models/song.dart';

class AudioService {
  final AudioPlayer _player = AudioPlayer();

  Future<Duration?> loadSong(Song song) async {
    await _player.setFilePath(song.filePath);

    return _player.duration;
  }

  Future<void> play() async {
    await _player.play();
  }

  Future<void> pause() async {
    await _player.pause();
  }

  Future<void> stop() async {
    await _player.stop();
  }

  Future<void> seek(Duration position) async {
    await _player.seek(position);
  }

  Future<void> setVolume(double volume) async {
    await _player.setVolume(volume);
  }

  Stream<Duration> get positionStream {
    return _player.positionStream;
  }

  Stream<Duration?> get durationStream {
    return _player.durationStream;
  }

  Stream<PlayerState> get playerStateStream {
    return _player.playerStateStream;
  }

  Future<void> dispose() async {
    await _player.dispose();
  }

  Future<void> setLoopMode(LoopMode mode) async {
    await _player.setLoopMode(mode);
  }
}
