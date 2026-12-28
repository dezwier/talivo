import 'package:flutter/widgets.dart';
import 'package:archipelago/src/common_widgets/dismiss_modal_overlays.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';

/// "Start a lesson for this card": [conceptId], in the Learn tab of its [kind].
typedef SingleConceptLessonRequest = ({int conceptId, CardKind kind});

/// One-shot notifier used to request "start lesson for one concept" from
/// places outside the Learn tab (e.g. concept drawers).
class SingleConceptLessonNotifier extends ChangeNotifier {
  static final SingleConceptLessonNotifier _instance = SingleConceptLessonNotifier._internal();
  factory SingleConceptLessonNotifier() => _instance;
  SingleConceptLessonNotifier._internal();

  SingleConceptLessonRequest? _requested;

  SingleConceptLessonRequest? get requested => _requested;

  void request(int conceptId, {required CardKind kind, required BuildContext context}) {
    dismissModalOverlayRoutesForLessonStart(context);
    _requested = (conceptId: conceptId, kind: kind);
    notifyListeners();
  }

  void clear() {
    _requested = null;
  }
}
