part of 'create_concept_section.dart';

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
