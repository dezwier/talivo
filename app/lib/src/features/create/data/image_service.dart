import 'dart:io';
import 'dart:typed_data';
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/core/api/network_utils.dart';
import 'package:archipelago/src/core/images/concept_image_cache.dart';

class ImageService {
  /// Upload an image for a concept.
  /// 
  /// Provide either [imageFile] (mobile/desktop) or [bytes] + [filename] (e.g. web).
  /// Returns a map with:
  /// - 'success': bool
  /// - 'message': String
  static Future<Map<String, dynamic>> uploadConceptImage({
    required int conceptId,
    File? imageFile,
    List<int>? bytes,
    String? filename,
    String? previousImageUrl,
  }) async {
    try {
      final Map<String, dynamic> files;
      if (bytes != null && filename != null) {
        files = {'file': (bytes: bytes, filename: filename)};
      } else if (imageFile != null) {
        files = {'file': imageFile};
      } else {
        return {
          'success': false,
          'message': 'Either imageFile or bytes and filename must be provided',
        };
      }
      final response = await ApiClient().postMultipart(
        '/concept-image/upload/$conceptId',
        files: files,
      );
      await ConceptImageCache.evictConcept(
        conceptId,
        previousUrl: previousImageUrl,
      );
      final uploadedBytes = bytes ??
          (imageFile != null ? await imageFile.readAsBytes() : null);
      if (uploadedBytes != null && uploadedBytes.isNotEmpty) {
        ConceptImageCache.warmLocalImageForConcept(
          conceptId,
          Uint8List.fromList(uploadedBytes),
        );
      }
      final imageUrl = response is Map<String, dynamic>
          ? (response['image_url'] as String?)?.trim()
          : null;
      return {
        'success': true,
        'message': 'Image uploaded successfully',
        if (imageUrl != null && imageUrl.isNotEmpty) 'image_url': imageUrl,
      };
    } on NetworkException catch (e) {
      String errorMessage = e.message;
      final errorStr = e.toString();
      if (errorStr.contains('Failed host lookup') ||
          errorStr.contains('SocketException')) {
        final baseUrl = ApiConfig.baseUrl;
        errorMessage = 'Cannot connect to server at $baseUrl.\n\n'
            'Please ensure:\n'
            '• The API server is running\n'
            '• You are using the correct API URL for your platform';
      }
      return {
        'success': false,
        'message': errorMessage,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': NetworkUtils.formatNetworkError(e),
      };
    }
  }

  /// Generate an image preview (backend LLM) without creating a concept.
  /// 
  /// Returns a map with:
  /// - 'success': bool
  /// - 'message': String
  /// - 'data': File? (if successful, contains the generated image file)
  static Future<Map<String, dynamic>> generateImagePreview({
    required String term,
    String? description,
    String? topicDescription,
  }) async {
    // Validate term is not empty
    final trimmedTerm = term.trim();
    if (trimmedTerm.isEmpty) {
      return {
        'success': false,
        'message': 'Term cannot be empty',
      };
    }
    
    try {
      final body = <String, dynamic>{
        'term': trimmedTerm,
      };
      
      if (description != null && description.trim().isNotEmpty) {
        body['description'] = description.trim();
      }
      
      if (topicDescription != null && topicDescription.trim().isNotEmpty) {
        body['topic_description'] = topicDescription.trim();
      }
      
      try {
        final imageBytes = await ApiClient().postBytes(
          '/concept-image/generate-preview',
          body: body,
          timeout: ApiClient.longTimeout,
        );
        
        // Check if response actually contains image data
        if (imageBytes.isEmpty) {
          return {
            'success': false,
            'message': 'Failed to generate image, no image in data response',
          };
        }
        
        // Validate that we have actual image data (at least some bytes)
        if (imageBytes.length < 100) {
          // Very small response is likely not a valid image
          return {
            'success': false,
            'message': 'Failed to generate image, response too small to be valid image data',
          };
        }
        
        // Save the image bytes to a temporary file
        final tempDir = Directory.systemTemp;
        final timestamp = DateTime.now().millisecondsSinceEpoch;
        final tempFile = File('${tempDir.path}/generated_image_$timestamp.jpg');
        await tempFile.writeAsBytes(imageBytes);
        
        return {
          'success': true,
          'message': 'Image generated successfully',
          'data': tempFile,
        };
      } on ApiException catch (e) {
        return {
          'success': false,
          'message': e.message,
        };
      }
    } catch (e) {
      return {
        'success': false,
        'message': NetworkUtils.formatNetworkError(e),
      };
    }
  }

  /// Daily AI image/caption quota (used_today, limit, remaining_today, is_subscriber).
  static Future<Map<String, dynamic>> getDailyQuota() async {
    try {
      final data =
          await ApiClient().get('/concept-image/daily-quota') as Map<String, dynamic>;
      final usedToday = data['used_today'] as int? ?? data['usedToday'] as int? ?? 0;
      final limit = data['limit'] as int? ?? 0;
      final remainingFromApi =
          data['remaining_today'] as int? ?? data['remainingToday'] as int?;
      final remainingToday =
          remainingFromApi ?? (limit - usedToday).clamp(0, 0x7FFFFFFF);
      return {
        'success': true,
        'data': {
          'used_today': usedToday,
          'limit': limit,
          'remaining_today': remainingToday,
          'is_subscriber': data['is_subscriber'] as bool? ??
              data['isSubscriber'] as bool? ??
              false,
        },
      };
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': NetworkUtils.formatNetworkError(e)};
    }
  }

  /// Generate a caption for an image using the backend LLM endpoint.
  ///
  /// [contextPrompt]: Instruction and context (language, topic descriptions, 8-12 word rule).
  /// [bytes]: Image bytes.
  /// [filename]: Original filename (used for multipart upload).
  /// Returns the generated caption string.
  /// Throws [ApiException] or [NetworkException] on failure.
  static Future<String> generateCaption({
    required String contextPrompt,
    required List<int> bytes,
    required String filename,
  }) async {
    final result = await ApiClient().postMultipart(
      '/concept-image/generate-caption',
      fields: {'context_prompt': contextPrompt},
      files: {'file': (bytes: bytes, filename: filename)},
    );
    if (result == null) {
      throw ApiException('Caption generation returned no data');
    }
    if (result is! Map<String, dynamic>) {
      throw ApiException('Invalid response from caption generation');
    }
    final caption = result['caption'] as String?;
    if (caption == null || caption.trim().isEmpty) {
      throw ApiException('Caption generation returned empty caption');
    }
    return caption.trim();
  }

  /// Generate captions for multiple images in one request (batch, parallel on server).
  ///
  /// [contextPrompt]: Same instruction/context for all images.
  /// [images]: List of (bytes, filename) for each image.
  /// Returns list of captions in same order as [images].
  /// Throws [ApiException] or [NetworkException] on failure.
  static Future<List<String>> generateCaptions({
    required String contextPrompt,
    required List<({List<int> bytes, String filename})> images,
  }) async {
    if (images.isEmpty) {
      return [];
    }
    final result = await ApiClient().postMultipart(
      '/concept-image/generate-captions',
      fields: {'context_prompt': contextPrompt},
      files: {'files': images},
    );
    if (result == null) {
      throw ApiException('Caption generation returned no data');
    }
    if (result is! Map<String, dynamic>) {
      throw ApiException('Invalid response from caption generation');
    }
    final captionsList = result['captions'];
    if (captionsList is! List) {
      throw ApiException('Caption generation returned invalid captions list');
    }
    if (captionsList.length != images.length) {
      throw ApiException(
        'Caption count (${captionsList.length}) does not match image count (${images.length})',
      );
    }
    final out = <String>[];
    for (var i = 0; i < captionsList.length; i++) {
      final c = captionsList[i];
      if (c is! String) {
        throw ApiException('Caption at index $i is not a string');
      }
      out.add(c.trim());
    }
    return out;
  }
}

