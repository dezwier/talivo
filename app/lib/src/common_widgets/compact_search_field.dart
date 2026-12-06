import 'package:flutter/material.dart';

/// The small filled "Search" field in list headers (community, topic sharing).
class CompactSearchField extends StatelessWidget {
  const CompactSearchField({
    super.key,
    required this.controller,
    this.focusNode,
    this.unfocusOnTapOutside = false,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final bool unfocusOnTapOutside;

  @override
  Widget build(BuildContext context) {
    final noBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide.none,
    );
    return TextField(
      controller: controller,
      focusNode: focusNode,
      onTapOutside: unfocusOnTapOutside
          ? (_) => FocusScope.of(context).unfocus()
          : null,
      style: Theme.of(context).textTheme.bodySmall,
      decoration: InputDecoration(
        hintText: 'Search',
        isDense: true,
        isCollapsed: true,
        prefixIcon: const Icon(Icons.search, size: 20),
        prefixIconConstraints: const BoxConstraints(
          minWidth: 32,
          minHeight: 32,
        ),
        filled: true,
        fillColor: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest
            .withValues(alpha: 0.45),
        border: noBorder,
        enabledBorder: noBorder,
        focusedBorder: noBorder,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      textCapitalization: TextCapitalization.none,
      autocorrect: false,
    );
  }
}
