import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/features/dictionary/domain/first_learner_status.dart';

class FirstLearnerService {
  FirstLearnerService._();

  static Future<FirstLearnerStatus> get() async {
    final data = await ApiClient().get('/users/me/first-learner')
        as Map<String, dynamic>;
    return FirstLearnerStatus.fromJson(data);
  }
}
