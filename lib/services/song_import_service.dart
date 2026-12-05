import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:offline_music/models/file_save_result.dart';
import 'package:offline_music/models/import_result.dart';
import 'package:offline_music/models/import_summary.dart';
import 'package:offline_music/models/imported_cover.dart';
import 'package:offline_music/models/song.dart';

import 'audio_service.dart';
import 'cover_service.dart';
import 'data_service.dart';
import 'file_service.dart';

class SongImportService {
  final DataService dataService;
  final FileService fileService;
  final AudioService audioService;
  final CoverService coverService;

  SongImportService({
    required this.dataService,
    required this.fileService,
    required this.audioService,
    required this.coverService,
  });

  Future<String?> validateAndGetHash(File originalFile) async {
    if (!fileService.isMusicSupportedFormat(originalFile)) {
      return null;
    }

    final fileHash = await fileService.getFileHash(originalFile);
    final alreadyExists = await dataService.songExists(fileHash);

    if (alreadyExists) {
      return null;
    }

    return fileHash;
  }

  /// Extracts and stores an optional cover for the given audio file.
  ///
  /// Cover failures do not fail the music import. A cleanup failure must not
  /// mask the result of cover processing.
  Future<ImportedCover> processCover(File originalFile, String fileHash) async {
    final result = await _processCover(originalFile, fileHash);
    return result.cover;
  }

  Future<_CoverProcessingResult> _processCover(
    File originalFile,
    String fileHash,
  ) async {
    File? temporaryCover;
    FileSaveResult? savedCover;
    String? coverPath;
    int? coverColor;

    try {
      temporaryCover = await coverService.createCoverFile(originalFile);
    } catch (error, stackTrace) {
      debugPrint('Cover extraction failed: $error\n$stackTrace');
    }

    if (temporaryCover != null) {
      try {
        savedCover = await fileService.saveCoverFileIfAbsent(
          temporaryCover,
          fileHash,
        );

        coverPath = savedCover.file.path;

        final color = await coverService.extractDominantColor(savedCover.file);
        coverColor = color?.toARGB32();
      } catch (error, stackTrace) {
        debugPrint('Cover processing failed: $error\n$stackTrace');
      } finally {
        await _deleteTemporaryCover(temporaryCover);
      }
    }

    return _CoverProcessingResult(
      cover: ImportedCover(coverPath: coverPath, coverColor: coverColor),
      savedFile: savedCover,
    );
  }

  Future<void> _deleteTemporaryCover(File temporaryCover) async {
    try {
      if (await temporaryCover.exists()) {
        await temporaryCover.delete();
      }
    } catch (error, stackTrace) {
      // A temporary-file cleanup failure must not fail the music import.
      debugPrint('Temporary cover cleanup failed: $error\n$stackTrace');
    }
  }

  Future<void> _deleteIfCreated(FileSaveResult? saveResult) async {
    if (saveResult == null || !saveResult.created) {
      return;
    }

    try {
      if (await saveResult.file.exists()) {
        await fileService.deleteFile(saveResult.file);
      }
    } catch (error, stackTrace) {
      // Preserve the original import error if cleanup also fails.
      debugPrint('Imported file cleanup failed: $error\n$stackTrace');
    }
  }

  Future<void> createAndSaveSong({
    required String title,
    required String filePath,
    required String fileHash,
    required ImportedCover cover,
  }) async {
    final tempSong = Song(
      title: title,
      duration: Duration.zero,
      filePath: filePath,
      fileHash: fileHash,
    );

    final duration = await audioService.loadSong(tempSong);

    final song = Song(
      title: title,
      duration: duration ?? Duration.zero,
      filePath: filePath,
      fileHash: fileHash,
      coverPath: cover.coverPath,
      coverColor: cover.coverColor,
    );

    await dataService.saveSong(song);
  }

  Future<ImportResult> importFile(File originalFile) async {
    if (!fileService.isMusicSupportedFormat(originalFile)) {
      return const ImportResult(ImportStatus.unsupportedFormat);
    }

    final fileHash = await validateAndGetHash(originalFile);

    if (fileHash == null) {
      return const ImportResult(ImportStatus.alreadyExists);
    }

    FileSaveResult? savedMusic;
    _CoverProcessingResult? coverResult;

    try {
      savedMusic = await fileService.saveMusicFileIfAbsent(
        originalFile,
        fileHash,
      );

      final title = path.basenameWithoutExtension(originalFile.path);

      coverResult = await _processCover(originalFile, fileHash);

      await createAndSaveSong(
        title: title,
        filePath: savedMusic.file.path,
        fileHash: fileHash,
        cover: coverResult.cover,
      );

      return const ImportResult(ImportStatus.imported);
    } catch (_) {
      // Only remove files created by this import. Reused files may belong
      // to another existing or concurrently processed song.
      await _deleteIfCreated(coverResult?.savedFile);
      await _deleteIfCreated(savedMusic);
      rethrow;
    }
  }

  Future<ImportSummary> importFiles(
    List<File> files, {
    void Function(int processed, int total)? onProgress,
  }) async {
    var imported = 0;
    var skipped = 0;
    var failed = 0;
    var processed = 0;

    for (final file in files) {
      try {
        final result = await importFile(file);

        switch (result.status) {
          case ImportStatus.imported:
            imported++;
            break;

          case ImportStatus.alreadyExists:
          case ImportStatus.unsupportedFormat:
            skipped++;
            break;
        }
      } catch (error, stackTrace) {
        failed++;
        debugPrint('Import failed for ${file.path}: $error\n$stackTrace');
      } finally {
        processed++;

        try {
          onProgress?.call(processed, files.length);
        } catch (error, stackTrace) {
          // A progress callback failure must not stop the remaining imports.
          debugPrint('Import progress callback failed: $error\n$stackTrace');
        }
      }
    }

    return ImportSummary(imported: imported, skipped: skipped, failed: failed);
  }
}

class _CoverProcessingResult {
  final ImportedCover cover;
  final FileSaveResult? savedFile;

  const _CoverProcessingResult({required this.cover, required this.savedFile});
}
