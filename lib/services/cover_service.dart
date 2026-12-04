import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_thumbnail_gdx_plus/video_thumbnail_gdx_plus.dart';
import 'package:palette_generator_plus/palette_generator_plus.dart';

class CoverService {
  static const String _logTag = '[CoverService]';

  /// Extracts a frame from a video file
  /// and returns it as JPEG bytes.
  ///
  /// Returns null if the source file is missing or
  /// no valid image data can be generated.
  /// Unexpected errors are logged and rethrown.
  Future<Uint8List?> extractCover(
    File videoFile, {
    int timeMs = 1000,
    int maxWidth = 1200,
    int quality = 85,
  }) async {
    try {
      final exists = await videoFile.exists();

      if (!exists) {
        return null;
      }

      final fileSize = await videoFile.length();

      if (fileSize == 0) {
        return null;
      }

      final bytes = await VideoThumbnail.thumbnailData(
        video: videoFile.path,
        imageFormat: ImageFormat.JPEG,
        timeMs: timeMs,
        maxWidth: maxWidth,
        quality: quality,
      );

      if (bytes == null) {
        return null;
      }

      if (bytes.isEmpty) {
        return null;
      }

      // Check whether the data starts with the JPEG signature.
      final isJpeg =
          bytes.length >= 3 &&
          bytes[0] == 0xFF &&
          bytes[1] == 0xD8 &&
          bytes[2] == 0xFF;

      if (!isJpeg) {
        return null;
      }

      return bytes;
    } catch (error, stackTrace) {
      debugPrintStack(
        label: '$_logTag Extraction stack trace',
        stackTrace: stackTrace,
      );

      // The calling import code can catch the error.
      rethrow;
    }
  }

  /// Extracts a frame and saves it as a
  /// temporary JPEG file.
  ///
  /// Returns null if no cover image could be generated.
  Future<File?> createCoverFile(
    File videoFile, {
    int timeMs = 1000,
    int maxWidth = 1200,
    int quality = 85,
  }) async {
    File? coverFile;

    try {
      final bytes = await extractCover(
        videoFile,
        timeMs: timeMs,
        maxWidth: maxWidth,
        quality: quality,
      );

      if (bytes == null) {
        return null;
      }

      final tempDirectory = await getTemporaryDirectory();

      final fileName = 'cover_${DateTime.now().microsecondsSinceEpoch}.jpg';

      coverFile = File('${tempDirectory.path}/$fileName');

      await coverFile.writeAsBytes(bytes, flush: true);

      final exists = await coverFile.exists();
      final savedSize = exists ? await coverFile.length() : 0;

      if (!exists || savedSize == 0) {
        return null;
      }

      return coverFile;
    } catch (error, stackTrace) {
      debugPrintStack(
        label: '$_logTag File creation stack trace',
        stackTrace: stackTrace,
      );

      rethrow;
    }
  }

  /// Determines the dominant color of an existing cover image.
  ///
  /// Returns null if the image is missing or
  /// no dominant color can be determined.
  Future<Color?> extractDominantColor(File imageFile) async {
    try {
      if (!await imageFile.exists()) {
        return null;
      }

      final palette = await PaletteGenerator.fromImageProvider(
        FileImage(imageFile),
      );

      final color = palette.dominantColor?.color;

      if (color == null) {
        return null;
      }

      final hsl = HSLColor.fromColor(color);

      return hsl
          .withLightness((hsl.lightness + 0.15).clamp(0.0, 1.0))
          .withSaturation((hsl.saturation + 0.20).clamp(0.0, 1.0))
          .toColor();
    } catch (error, stackTrace) {
      debugPrint('$_logTag Error during color analysis: $error');
      debugPrintStack(stackTrace: stackTrace);
      return null;
    }
  }
}
