import 'dart:async';

import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_resource_cache.dart';
import 'package:archipelago/src/common_widgets/learning_script_filter_trailing.dart';
import 'package:archipelago/src/features/learn/data/learn_service.dart';

/// Script filter row for Learn filter sheet trailing; hydrates options from cache/API.
class LearnFilterScriptTrailing extends StatefulWidget {
  const LearnFilterScriptTrailing({
    super.key,
    required this.learningLanguageCode,
    required this.scriptCodes,
    required this.initialOptionsFromParent,
    this.onOptionsLoaded,
  });

  final String learningLanguageCode;
  final FilterSheetPendingScriptCodes scriptCodes;
  final List<Map<String, dynamic>> initialOptionsFromParent;
  final ValueChanged<List<Map<String, dynamic>>>? onOptionsLoaded;

  @override
  State<LearnFilterScriptTrailing> createState() =>
      _LearnFilterScriptTrailingState();
}

class _LearnFilterScriptTrailingState extends State<LearnFilterScriptTrailing> {
  late List<Map<String, dynamic>> _options;

  @override
  void initState() {
    super.initState();
    if (widget.initialOptionsFromParent.isNotEmpty) {
      _options = List<Map<String, dynamic>>.from(widget.initialOptionsFromParent);
    } else {
      final lang = widget.learningLanguageCode.trim();
      final peek = lang.isNotEmpty
          ? FilterSheetResourceCache.instance.peekLanguageScripts(lang)
          : null;
      _options =
          List<Map<String, dynamic>>.from(peek ?? const <Map<String, dynamic>>[]);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_hydrate());
    });
  }

  Future<void> _hydrate() async {
    final lang = widget.learningLanguageCode.trim();
    if (lang.isEmpty) return;

    List<Map<String, dynamic>> rows;
    final peeked =
        FilterSheetResourceCache.instance.peekLanguageScripts(lang);
    if (peeked != null) {
      rows = List<Map<String, dynamic>>.from(peeked);
    } else {
      final fromDisk = await FilterSheetResourceCache.instance
          .readLanguageScriptsFromDisk(lang);
      if (fromDisk != null) {
        FilterSheetResourceCache.instance.putLanguageScripts(lang, fromDisk);
        rows = List<Map<String, dynamic>>.from(fromDisk);
      } else {
        rows = await LearnService.getLanguageScripts(languageCode: lang);
        FilterSheetResourceCache.instance.putLanguageScripts(lang, rows);
      }
    }

    if (!mounted) return;
    final allCodes = rows
        .map((r) => (r['script_code'] as String?)?.toLowerCase() ?? '')
        .where((c) => c.isNotEmpty)
        .toSet();
    setState(() {
      _options = List<Map<String, dynamic>>.from(rows);
      // Multi-script only: default pending selection to "all" when controller had none.
      if (widget.scriptCodes.codes.isEmpty && allCodes.length > 1) {
        widget.scriptCodes.codes.addAll(allCodes);
      }
    });
    widget.onOptionsLoaded?.call(_options);
  }

  @override
  Widget build(BuildContext context) {
    final allCodes = _options
        .map((r) => (r['script_code'] as String?)?.toLowerCase() ?? '')
        .where((c) => c.isNotEmpty)
        .toSet();
    if (allCodes.length < 2) {
      return const SizedBox.shrink();
    }
    return LearningScriptFilterTrailing(
      scriptOptions: _options,
      allScriptCodes: allCodes,
      selectedCodes: widget.scriptCodes.codes,
    );
  }
}
