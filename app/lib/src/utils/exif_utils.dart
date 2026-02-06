import 'dart:io';
import 'package:native_exif/native_exif.dart';

/// Result of reading EXIF photo metadata from an image file.
class ExifPhotoMetadata {
  final DateTime? photoCreatedAt;

  const ExifPhotoMetadata({
    this.photoCreatedAt,
  });
}

/// Reads EXIF metadata from an image file (photo date/time).
/// Returns null for any missing or unsupported data.
/// Fails gracefully (returns null) on unsupported platforms (e.g. web) or errors.
Future<ExifPhotoMetadata> readExifPhotoMetadata(File imageFile) async {
  if (!imageFile.existsSync()) {
    return const ExifPhotoMetadata();
  }
  try {
    final exif = await Exif.fromPath(imageFile.path);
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
