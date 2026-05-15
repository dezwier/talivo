import 'package:flutter/widgets.dart';
import 'package:archipelago/src/common_widgets/dismiss_modal_overlays.dart';

/// One-shot notifier used to request "start lesson for one concept" from
/// places outside the Learn tab (e.g. concept drawers).
class SingleConceptLessonNotifier extends ChangeNotifier {
  static final SingleConceptLessonNotifier _instance = SingleConceptLessonNotifier._internal();
  factory SingleConceptLessonNotifier() => _instance;
  SingleConceptLessonNotifier._internal();

  int? _requestedConceptId;

  int? get requestedConceptId => _requestedConceptId;

  void request(int conceptId, {required BuildContext context}) {
    dismissModalOverlayRoutesForLessonStart(context);
    _requestedConceptId = conceptId;
    notifyListeners();
  }

  void clear() {
    _requestedConceptId = null;
  }
}
