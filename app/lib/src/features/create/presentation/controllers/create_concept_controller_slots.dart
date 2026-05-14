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

  /// Insert slots after [index]: current slot gets images[0], then (images.length - 1) new slots with the rest. EXIF read for new slots in background.
  void insertSlotsAfter(int index, List<SelectedImageData> images) {
    if (images.isEmpty || index < 0 || index >= _slots.length) return;
    setSlotImage(index, images[0]);
    for (var i = 1; i < images.length; i++) {
      final insertAt = index + i;
      final image = images[i];
      _slots.insert(insertAt, CardSlotData(image: image));
      final slot = _slots[insertAt];
      readExifPhotoMetadataFromBytes(image.bytes).then((meta) {
        if (slot.image == image && meta.photoCreatedAt != null) {
          slot.cachedExifMetadata = meta;
          _notifyCreateConceptListeners();
        }
      });
    }
    _notifyCreateConceptListeners();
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

  void setSelectedImage(SelectedImageData? image) {
    if (_selectedImage != image) {
      _selectedImage = image;
      _cachedExifMetadata = null;
      if (image != null) {
        readExifPhotoMetadataFromBytes(image.bytes).then((meta) {
          if (_selectedImage == image && meta.photoCreatedAt != null) {
            _cachedExifMetadata = meta;
            _notifyCreateConceptListeners();
          }
        });
      }
      _notifyCreateConceptListeners();
    }
  }
}
