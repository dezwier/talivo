import 'dart:io';
import 'package:native_exif/native_exif.dart';

/// Result of reading EXIF photo metadata from an image file.
class ExifPhotoMetadata {
  final DateTime? photoCreatedAt;
  final double? latitude;
  final double? longitude;

  const ExifPhotoMetadata({
    this.photoCreatedAt,
    this.latitude,
    this.longitude,
  });
}

/// Reads EXIF metadata from an image file (photo date/time and GPS coordinates).
/// Returns null values for any missing or unsupported data.
/// Fails gracefully (returns all nulls) on unsupported platforms (e.g. web) or errors.
Future<ExifPhotoMetadata> readExifPhotoMetadata(File imageFile) async {
  if (!imageFile.existsSync()) {
    return const ExifPhotoMetadata();
  }
  try {
    final exif = await Exif.fromPath(imageFile.path);
    try {
      final originalDate = await exif.getOriginalDate();
      final latLong = await exif.getLatLong();
      await exif.close();
      return ExifPhotoMetadata(
        photoCreatedAt: originalDate,
        latitude: latLong?.latitude,
        longitude: latLong?.longitude,
      );
    } catch (_) {
      await exif.close();
      return const ExifPhotoMetadata();
    }
  } catch (_) {
    return const ExifPhotoMetadata();
  }
}
