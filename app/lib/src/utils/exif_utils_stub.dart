import 'package:archipelago/src/utils/exif_photo_metadata.dart';

/// Stub: EXIF not available on web. Returns empty metadata.
Future<ExifPhotoMetadata> readExifPhotoMetadata(dynamic imageFile) async {
  return const ExifPhotoMetadata();
}

/// Stub: EXIF not available on web. Returns empty metadata.
Future<ExifPhotoMetadata> readExifPhotoMetadataFromBytes(List<int> bytes) async {
  return const ExifPhotoMetadata();
}
