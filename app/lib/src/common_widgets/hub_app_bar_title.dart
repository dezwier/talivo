import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/screen_title_text.dart';

/// Hub AppBar title: screen name and brand word.
///
/// Scales down when the bar is tight so it stays between the logo and the
/// language picker.
class HubAppBarTitle extends StatelessWidget {
  const HubAppBarTitle({
    super.key,
    required this.title,
    required this.brand,
  });

  final String title;
  final String brand;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: ScreenTitleText(
        title: title,
        brand: brand,
        inTopBar: true,
      ),
    );
  }
}
