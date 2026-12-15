import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' show Bidi;

/// Right to left for text that is mostly in a right-to-left script (Arabic,
/// Hebrew, Persian), else null: the surrounding direction.
///
/// Laid out left to right, an Arabic sentence ends with its full stop on the
/// wrong side, before its first word.
TextDirection? proseTextDirection(String text) =>
    Bidi.detectRtlDirectionality(text) ? TextDirection.rtl : null;
