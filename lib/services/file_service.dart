import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart';
import 'package:crypto/crypto.dart';

class FileService {
  // Music Functions
  Future<Directory> getMusicDirectory() async {
    final appDirectory = await getApplicationDocumentsDirectory();

    final musicDirectory = Directory('${appDirectory.path}/music');

    await musicDirectory.create(recursive: true);

    return musicDirectory;
  }

  Future<File?> pickMusicFile() async {
    final result = await FilePicker.pickFiles();

    if (result.isEmpty) return null;

    final resultPath = result.first.path;

    if (resultPath == null || resultPath.isEmpty) return null;

    final resultFile = File(resultPath);

    return resultFile;
  }

  Future<List<File>> pickMusicFiles() async {
    final results = await FilePicker.pickFiles();

    if (results.isEmpty) return [];

    final List<File> files = [];

    for (final result in results) {
      final resultPath = result.path;

      if (resultPath == null || resultPath.isEmpty) {
        continue;
      }

      files.add(File(resultPath));
    }

    return files;
  }

  Future<File> saveMusicFile(File file, String fileHash) async {
    final musicDirectory = await getMusicDirectory();

    final fileExtension = extension(file.path);
    final fileName = '$fileHash$fileExtension';

    final destinationPath = join(musicDirectory.path, fileName);

    final fileCopy = await file.copy(destinationPath);

    return fileCopy;
  }

  Future<List<File>> getMusicFiles() async {
    final musicDirectory = await getMusicDirectory();

    final entities = await musicDirectory.list().toList();

    final List<File> files = [];

    for (final entity in entities) {
      if (entity is File) files.add(entity);
    }

    return files;
  }

  bool isMusicSupportedFormat(File file) {
    final fileExtension = extension(file.path).toLowerCase();

    return fileExtension == '.webm' ||
        fileExtension == '.mp3' ||
        fileExtension == '.wav' ||
        fileExtension == '.m4a';
  }

  Future<void> recreateMusicDirectory() async {
    final musicDirectory = await getMusicDirectory();

    await musicDirectory.delete(recursive: true);

    await musicDirectory.create(recursive: true);
  }

  // Cover Functions
  Future<Directory> getCoversDirectory() async {
    final appDirectory = await getApplicationDocumentsDirectory();

    final coversDirectory = Directory('${appDirectory.path}/covers');

    await coversDirectory.create(recursive: true);

    return coversDirectory;
  }

  Future<File> saveCoverFile(File file, String fileHash) async {
    final coversDirectory = await getCoversDirectory();

    final fileExtension = extension(file.path);
    final fileName = '$fileHash$fileExtension';

    final destinationPath = join(coversDirectory.path, fileName);

    final fileCopy = await file.copy(destinationPath);

    return fileCopy;
  }

  Future<void> recreateCoversDirectory() async {
    final coversDirectory = await getCoversDirectory();

    await coversDirectory.delete(recursive: true);

    await coversDirectory.create(recursive: true);
  }

  // Other Functions
  Future<void> deleteFile(File file) async {
    await file.delete();
  }

  Future<String> getFileHash(File file) async {
    final hash = await sha256.bind(file.openRead()).first;

    return hash.toString();
  }
}
