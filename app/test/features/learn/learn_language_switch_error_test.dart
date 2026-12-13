import 'package:archipelago/src/features/learn/presentation/controllers/learn_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('choosing a learning language does not keep "set your language" up', () {
    expect(
      LearnController.errorHeldThroughLanguageSwitch(
        LearnController.noLearningLanguageError,
      ),
      isNull,
    );
  });

  test('another error stays up while the languages switch', () {
    expect(
      LearnController.errorHeldThroughLanguageSwitch('No connection'),
      'No connection',
    );
    expect(LearnController.errorHeldThroughLanguageSwitch(null), isNull);
  });
}
