import 'package:archipelago/src/features/learn/presentation/controllers/learn_state_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('choosing a learning language does not keep "set your language" up', () {
    final state = LearnStateController()..setNoLearningLanguageError();
    expect(state.errorMessage, LearnStateController.noLearningLanguageError);
    expect(state.errorHeldThroughLanguageSwitch, isNull);
  });

  test('another error stays up while the languages switch', () {
    final state = LearnStateController()..setErrorMessage('No connection');
    expect(state.errorHeldThroughLanguageSwitch, 'No connection');
    state.setErrorMessage(null);
    expect(state.errorHeldThroughLanguageSwitch, isNull);
  });
}
