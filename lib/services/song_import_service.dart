import 'dart:io';

import 'data_service.dart';
import 'file_service.dart';
import 'audio_service.dart';
import 'cover_service.dart';

import 'package:offline_music/models/imported_cover.dart';
import 'package:offline_music/models/song.dart';
import 'package:offline_music/models/import_result.dart';
import 'package:offline_music/models/import_summary.dart';

import 'package:path/path.dart' as path;
import 'package:flutter/foundation.dart';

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
    final exists = await dataService.songExists(fileHash);

    if (exists) {
      return null;
    }

    return fileHash;
  }

  Future<ImportedCover> processCover(File originalFile, String fileHash) async {
    File? temporaryCover;
    String? coverPath;
    int? coverColor;

    try {
      temporaryCover = await coverService.createCoverFile(originalFile);

      if (temporaryCover != null) {
        try {
          final savedCover = await fileService.saveCoverFile(
            temporaryCover,
            fileHash,
          );

          coverPath = savedCover.path;

          final color = await coverService.extractDominantColor(savedCover);

          coverColor = color?.toARGB32();
        } catch (error) {
          debugPrint('Cover processing failed: $error');
        }
      }
    } catch (error) {
      debugPrint('Cover extraction failed: $error');
    } finally {
      if (temporaryCover != null && await temporaryCover.exists()) {
        await temporaryCover.delete();
      }
    }

    return ImportedCover(coverPath: coverPath, coverColor: coverColor);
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

    final savedFile = await fileService.saveMusicFile(originalFile, fileHash);

    final title = path.basenameWithoutExtension(originalFile.path);

    final cover = await processCover(originalFile, fileHash);

    await createAndSaveSong(
      title: title,
      filePath: savedFile.path,
      fileHash: fileHash,
      cover: cover,
    );

    return const ImportResult(ImportStatus.imported);
  }

  Future<ImportSummary> importFiles(
    List<File> files, {
    void Function(int processed, int total)? onProgress,
  }) async {
    int imported = 0;
    int skipped = 0;
    int failed = 0;
    int processed = 0;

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
      } catch (error) {
        failed++;
        debugPrint('Import failed for ${file.path}: $error');
      } finally {
        processed++;
        onProgress?.call(processed, files.length);
      }
    }

    return ImportSummary(imported: imported, skipped: skipped, failed: failed);
  }
}
