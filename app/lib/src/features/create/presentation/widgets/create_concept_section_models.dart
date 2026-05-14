part of 'create_concept_section.dart';

/// Readiness for one-tap create: incomplete slots and whether create is allowed.
class CreateDrawerState {
  final int incompleteCount;
  final bool canCreate;
  final bool isOnline;

  const CreateDrawerState({
    required this.incompleteCount,
    required this.canCreate,
    required this.isOnline,
  });
}

/// Holds text controllers and focus node for one slot.
class _SlotControllers {
  final TextEditingController term;
  final TextEditingController description;
  final TextEditingController attribution;
  final FocusNode termFocusNode;
  _SlotControllers()
      : term = TextEditingController(),
        description = TextEditingController(),
        attribution = TextEditingController(),
        termFocusNode = FocusNode();
  void dispose() {
    term.dispose();
    description.dispose();
    attribution.dispose();
    termFocusNode.dispose();
  }
}
