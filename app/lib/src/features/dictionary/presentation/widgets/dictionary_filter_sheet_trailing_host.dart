import 'dart:async';

import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_resource_cache.dart';
import 'package:archipelago/src/common_widgets/learning_script_filter_trailing.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/language_visibility_manager.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/sheets/visibility_options_sheet.dart';
import 'package:archipelago/src/features/learn/data/learn_service.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';

/// Trailing content for the dictionary filter sheet: optional scripts + visibility.
/// Hydrates scripts from cache/network without blocking sheet open.
class DictionaryFilterSheetTrailingHost extends StatefulWidget {
  const DictionaryFilterSheetTrailingHost({
    super.key,
    required this.learningLanguageCode,
    required this.scriptCodes,
    required this.controller,
    required this.visibilityContentKey,
    required this.allLanguages,
    required this.languageVisibilityManager,
    required this.onLanguageVisibilityToggled,
    required this.onRefetchGeneratePreview,
  });

  final String? learningLanguageCode;
  final FilterSheetPendingScriptCodes scriptCodes;
  final DictionaryController controller;
  final GlobalKey<VisibilityOptionsContentState> visibilityContentKey;
  final List<Language> allLanguages;
  final LanguageVisibilityManager languageVisibilityManager;
  final ValueChanged<String> onLanguageVisibilityToggled;
  final VoidCallback onRefetchGeneratePreview;

  @override
  State<DictionaryFilterSheetTrailingHost> createState() =>
      _DictionaryFilterSheetTrailingHostState();
}

class _DictionaryFilterSheetTrailingHostState
    extends State<DictionaryFilterSheetTrailingHost> {
  List<Map<String, dynamic>> _scriptOptions = [];

  @override
  void initState() {
    super.initState();
    final lang = widget.learningLanguageCode?.trim() ?? '';
    if (lang.isNotEmpty) {
      final peek =
          FilterSheetResourceCache.instance.peekLanguageScripts(lang);
      _scriptOptions =
          List<Map<String, dynamic>>.from(peek ?? const <Map<String, dynamic>>[]);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_hydrateScripts());
    });
  }

  Future<void> _hydrateScripts() async {
    final lang = widget.learningLanguageCode?.trim() ?? '';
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
      _scriptOptions = List<Map<String, dynamic>>.from(rows);
      if (widget.scriptCodes.codes.isEmpty && allCodes.isNotEmpty) {
        widget.scriptCodes.codes.addAll(allCodes);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final allScriptCodes = _scriptOptions
        .map((r) => (r['script_code'] as String?)?.toLowerCase() ?? '')
        .where((c) => c.isNotEmpty)
        .toSet();
    final scriptSection = allScriptCodes.length > 1
        ? LearningScriptFilterTrailing(
            scriptOptions: _scriptOptions,
            allScriptCodes: allScriptCodes,
            selectedCodes: widget.scriptCodes.codes,
          )
        : null;

    final visibilityChild = VisibilityOptionsContent(
      key: widget.visibilityContentKey,
      allLanguages: widget.allLanguages,
      languageVisibility: widget.languageVisibilityManager.languageVisibility,
      controller: widget.controller,
      onLanguageVisibilityToggled: (languageCode) {
        widget.onLanguageVisibilityToggled(languageCode);
        widget.onRefetchGeneratePreview();
      },
      showAdvancedHeader: false,
    );

    if (scriptSection == null) {
      return visibilityChild;
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        scriptSection,
        const Divider(height: 1),
        visibilityChild,
      ],
    );
  }
}
