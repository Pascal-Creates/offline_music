import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart';
import 'package:crypto/crypto.dart';

import 'package:offline_music/models/file_save_result.dart';

class FileService {
  // Synchronizes writes to the same destination within this Dart isolate.
  static final Map<String, Future<void>> _writeLocks = {};

  Future<T> _withDestinationLock<T>(
    String destinationPath,
    Future<T> Function() action,
  ) async {
    final key = File(destinationPath).absolute.path;

    final previous = _writeLocks[key] ?? Future<void>.value();

    final completer = Completer<void>();
    final current = completer.future;

    _writeLocks[key] = current;

    await previous;

    try {
      return await action();
    } finally {
      completer.complete();

      if (identical(_writeLocks[key], current)) {
        _writeLocks.remove(key);
      }
    }
  }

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

  Future<FileSaveResult> saveMusicFileIfAbsent(
    File file,
    String fileHash,
  ) async {
    final musicDirectory = await getMusicDirectory();

    final fileExtension = extension(file.path);
    final fileName = '$fileHash$fileExtension';

    final destinationPath = join(musicDirectory.path, fileName);

    return _saveFileIfAbsent(file, destinationPath);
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

  Future<FileSaveResult> saveCoverFileIfAbsent(
    File file,
    String fileHash,
  ) async {
    final coversDirectory = await getCoversDirectory();

    final fileExtension = extension(file.path);
    final fileName = '$fileHash$fileExtension';

    final destinationPath = join(coversDirectory.path, fileName);

    return _saveFileIfAbsent(file, destinationPath);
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

  Future<FileSaveResult> _saveFileIfAbsent(
    File source,
    String destinationPath,
  ) async {
    return _withDestinationLock(destinationPath, () async {
      // Ensure the source file exists before starting the operation.
      if (!await source.exists()) {
        throw FileSystemException('Source file does not exist.', source.path);
      }

      // Calculate the source hash to verify the copied content.
      final sourceHash = await getFileHash(source);

      final destination = File(destinationPath);

      // Reuse an existing file only if its content matches.
      if (await destination.exists()) {
        final destinationHash = await getFileHash(destination);

        if (sourceHash != destinationHash) {
          throw FileSystemException(
            'An existing file has different content.',
            destinationPath,
          );
        }

        return FileSaveResult(file: destination, created: false);
      }

      // Create a unique temporary file in the destination directory.
      final temporaryPath =
          '$destinationPath.$pid.${DateTime.now().microsecondsSinceEpoch}.tmp';

      final temporaryFile = File(temporaryPath);

      IOSink? sink;
      var temporaryFileCreated = false;

      try {
        await temporaryFile.create(exclusive: true);
        temporaryFileCreated = true;

        sink = temporaryFile.openWrite();

        // Copy the source using a stream to support large files.
        await sink.addStream(source.openRead());

        await sink.flush();
        await sink.close();
        sink = null;

        // Verify that the temporary file contains the expected content.
        final temporaryHash = await getFileHash(temporaryFile);

        if (temporaryHash != sourceHash) {
          throw FileSystemException(
            'File integrity verification failed.',
            temporaryPath,
          );
        }

        // Check again before publishing the completed file.
        if (await destination.exists()) {
          final destinationHash = await getFileHash(destination);

          if (destinationHash != sourceHash) {
            throw FileSystemException(
              'An existing file has different content.',
              destinationPath,
            );
          }

          return FileSaveResult(file: destination, created: false);
        }

        // Publish the completed file from the same directory.
        await temporaryFile.rename(destinationPath);

        return FileSaveResult(file: destination, created: true);
      } catch (_) {
        // Close the stream before cleaning up the temporary file.
        if (sink != null) {
          try {
            await sink.close();
          } catch (_) {
            // Preserve the original exception.
          }
        }

        rethrow;
      } finally {
        // Remove only the temporary file created by this operation.
        if (temporaryFileCreated) {
          try {
            if (await temporaryFile.exists()) {
              await temporaryFile.delete();
            }
          } catch (_) {
            // Cleanup failures must not replace the original result.
          }
        }
      }
    });
  }
}
