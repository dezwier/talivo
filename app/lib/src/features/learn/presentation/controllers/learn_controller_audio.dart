part of 'learn_controller.dart';

extension _LearnControllerAudio on LearnController {
  Future<bool> _hasAudibleDeviceVolume() async {
    try {
      final volume = await VolumeController.instance.getVolume();
      return volume > 0;
    } catch (_) {
      // If platform volume check fails, keep current behavior.
      return true;
    }
  }

  List<Map<String, dynamic>>? _filterAudioExercisesByVolume({
    required List<dynamic>? exercisesList,
    required bool hasAudibleVolume,
  }) {
    if (exercisesList == null) {
      return null;
    }

    final typedExercises = exercisesList
        .whereType<Map<String, dynamic>>()
        .map((exercise) => Map<String, dynamic>.from(exercise))
        .toList();

    if (hasAudibleVolume) {
      return typedExercises;
    }

    return typedExercises.where((exercise) {
      final type = exercise['type'] as String?;
      return type == null || !LearnController._audioExerciseApiTypes.contains(type);
    }).toList();
  }
}
