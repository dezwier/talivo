part of 'create_concept_controller.dart';

extension CreateConceptControllerSlots on CreateConceptController {
  /// Number of card slots (always >= 1).
  int get slotCount => _slots.length;

  /// Slot at [index] (image + exif). Valid for index in 0..slotCount-1.
  CardSlotData slotAt(int index) => _slots[index];

  /// Add a new slot and notify.
  void addSlot() {
    _slots.add(CardSlotData());
    _notifyCreateConceptListeners();
  }

  /// Remove slot at [index]. Keeps at least one slot.
  void removeSlot(int index) {
    if (_slots.length <= 1) return;
    _slots.removeAt(index);
    _notifyCreateConceptListeners();
  }

  /// Remove [slots] (by identity), e.g. the ones a partly failed create made.
  /// Keeps at least one (empty) slot.
  void removeSlots(Iterable<CardSlotData> slots) {
    final gone = slots.toSet();
    _slots.removeWhere(gone.contains);
    if (_slots.isEmpty) _slots.add(CardSlotData());
    _notifyCreateConceptListeners();
  }

  /// Current index of [slot], or -1 once it was removed.
  int indexOfSlot(CardSlotData slot) => _slots.indexOf(slot);

  /// Set image for slot [index]. Optionally reads EXIF in background.
  void setSlotImage(int index, SelectedImageData? image) {
    if (index < 0 || index >= _slots.length) return;
    _slots[index].image = image;
    _slots[index].cachedExifMetadata = null;
    if (image != null) {
      final slot = _slots[index];
      readExifPhotoMetadataFromBytes(image.bytes).then((meta) {
        if (slot.image == image && meta.photoCreatedAt != null) {
          slot.cachedExifMetadata = meta;
          _notifyCreateConceptListeners();
        }
      });
    }
    _notifyCreateConceptListeners();
  }

  SelectedImageData? getSlotImage(int index) {
    if (index < 0 || index >= _slots.length) return null;
    return _slots[index].image;
  }

  /// Append new slots at the end with the given images. EXIF read for each in background. Never exceeds [maxSlotsForCreate].
  void appendSlots(List<SelectedImageData> images) {
    if (images.isEmpty) return;
    final maxNew = maxSlotsForCreate - _slots.length;
    if (maxNew <= 0) return;
    final toAdd = images.length > maxNew ? images.sublist(0, maxNew) : images;
    for (final image in toAdd) {
      final slot = CardSlotData(image: image);
      _slots.add(slot);
      readExifPhotoMetadataFromBytes(image.bytes).then((meta) {
        if (slot.image == image && meta.photoCreatedAt != null) {
          slot.cachedExifMetadata = meta;
          _notifyCreateConceptListeners();
        }
      });
    }
    _notifyCreateConceptListeners();
  }

  /// Indices of slots that have no image (empty), in order.
  List<int> get emptySlotIndices {
    final list = <int>[];
    for (var i = 0; i < _slots.length; i++) {
      if (_slots[i].image == null) list.add(i);
    }
    return list;
  }

}
