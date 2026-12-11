import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/features/profile/domain/ai_models.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';

/// The user's text and image model picks (`/auth/ai-models`).
class AiModelsService {
  static Future<AiModels> get() async {
    final data = await ApiClient().get('/auth/ai-models') as Map<String, dynamic>;
    return AiModels.fromJson(data);
  }

  /// Pins a model, or follows the newest with [AiModelChoice.newest]. A null kind is left as
  /// it is. Cached content of the user is dropped: it may be another model's version.
  static Future<AiModels> update({
    String? textModel,
    String? imageModel,
    int? userId,
  }) async {
    final body = <String, dynamic>{
      if (textModel != null) 'text_model': textModel,
      if (imageModel != null) 'image_model': imageModel,
    };
    final data =
        await ApiClient().patch('/auth/ai-models', body: body) as Map<String, dynamic>;
    await ApiResponseCache.instance.clearForUser(userId);
    return AiModels.fromJson(data);
  }
}
