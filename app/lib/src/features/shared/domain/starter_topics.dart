import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';

/// The topic filter a learning language starts with when nothing was saved for it on this device
/// (a language not learned before): in Words the A1.1 deck only. Without one among [candidates] (ids
/// of [topics]), and in Phrases (no levels there), every candidate stays selected.
Set<int> starterTopicIds(List<Topic> topics, Set<int> candidates, CardKind kind) {
  if (kind == CardKind.sentences) return candidates;
  final starters = topics
      .where((t) => candidates.contains(t.id) && _isStarter(t.name))
      .map((t) => t.id)
      .toSet();
  return starters.isEmpty ? candidates : starters;
}

final _starterName = RegExp(r'^a1\.1\b', caseSensitive: false);

bool _isStarter(String name) => _starterName.hasMatch(name.trim());
