/// Which AI model's version of stored content the user sees, per kind (text, images).
///
/// [selected] is "newest" or a model name; [options] are the models to choose from,
/// newest first. With a pinned model, older versions are the fallback.
class AiModelChoice {
  const AiModelChoice({required this.selected, required this.options});

  static const String newest = 'newest';

  final String selected;
  final List<String> options;

  bool get followsNewest => selected == newest;

  factory AiModelChoice.fromJson(Map<String, dynamic>? json) {
    final options = <String>[
      for (final model in (json?['options'] as List?) ?? const [])
        if (model is String && model.trim().isNotEmpty) model.trim(),
    ];
    final selected = (json?['selected'] as String?)?.trim();
    return AiModelChoice(
      selected: selected == null || selected.isEmpty ? newest : selected,
      options: options,
    );
  }
}

class AiModels {
  const AiModels({required this.text, required this.image});

  final AiModelChoice text;
  final AiModelChoice image;

  factory AiModels.fromJson(Map<String, dynamic> json) => AiModels(
        text: AiModelChoice.fromJson(json['text'] as Map<String, dynamic>?),
        image: AiModelChoice.fromJson(json['image'] as Map<String, dynamic>?),
      );
}
