import 'dart:io';
import 'package:native_exif/native_exif.dart';
import 'package:archipelago/src/utils/exif_photo_metadata.dart';

/// Reads EXIF metadata from an image file (photo date/time).
Future<ExifPhotoMetadata> readExifPhotoMetadata(dynamic imageFile) async {
  final file = imageFile as File;
  if (!file.existsSync()) {
    return const ExifPhotoMetadata();
  }
  try {
    final exif = await Exif.fromPath(file.path);
    try {
      final originalDate = await exif.getOriginalDate();
      await exif.close();
      return ExifPhotoMetadata(photoCreatedAt: originalDate);
    } catch (_) {
      await exif.close();
      return const ExifPhotoMetadata();
    }
  } catch (_) {
    return const ExifPhotoMetadata();
  }
}

/// Reads EXIF metadata from image bytes (writes to temp file, then reads).
Future<ExifPhotoMetadata> readExifPhotoMetadataFromBytes(
    List<int> bytes) async {
  try {
    final tempDir = Directory.systemTemp;
    final tempFile = File(
        '${tempDir.path}/exif_read_${DateTime.now().millisecondsSinceEpoch}.jpg');
    try {
      await tempFile.writeAsBytes(bytes);
      // Await before the finally deletes the file the read still needs.
      return await readExifPhotoMetadata(tempFile);
    } finally {
      if (await tempFile.exists()) {
        await tempFile.delete();
      }
    }
  } catch (_) {
    return const ExifPhotoMetadata();
  }
}
