import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/create/data/lemma_service.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/utils/ipa_utils.dart';

const int _kMaxPhraseLength = 100;
const int _kMaxIpaLength = 100;
const int _kMaxDescriptionLength = 300;

/// Bottom sheet to edit a lemma's phrase, IPA and description.
class EditLemmaDrawer extends StatefulWidget {
  final DictionaryCard card;
  final VoidCallback onSaved;
  final VoidCallback onCancel;

  const EditLemmaDrawer({
    super.key,
    required this.card,
    required this.onSaved,
    required this.onCancel,
  });

  @override
  State<EditLemmaDrawer> createState() => _EditLemmaDrawerState();
}

class _EditLemmaDrawerState extends State<EditLemmaDrawer> {
  late final TextEditingController _phraseController;
  late final TextEditingController _ipaController;
  late final TextEditingController _descriptionController;
  bool _isSaving = false;
  bool _isGeneratingIpa = false;
  bool _isGeneratingDescription = false;

  @override
  void initState() {
    super.initState();
    _phraseController = TextEditingController(
      text: widget.card.translation,
    );
    _ipaController = TextEditingController(
      text: normalizeIpa(widget.card.ipa),
    );
    _descriptionController = TextEditingController(
      text: widget.card.description ?? '',
    );
  }

  @override
  void dispose() {
    _phraseController.dispose();
    _ipaController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final phrase = _phraseController.text.trim();
    if (phrase.isEmpty) {
      AppSnackbar.showWarning(
          context, AppLocalizations.of(context)!.commonPleaseEnterTitle);
      return;
    }
    setState(() => _isSaving = true);
    try {
      if (widget.card.id == 0) {
        await DictionaryService.instance.createCard(
          conceptId: widget.card.conceptId,
          languageCode: widget.card.languageCode,
          translation: phrase,
          ipa: normalizeIpaOrNull(_ipaController.text),
          description: _descriptionController.text.trim().isEmpty
              ? null
              : _descriptionController.text.trim(),
        );
      } else {
        await DictionaryService.instance.updateCard(
          cardId: widget.card.id,
          translation: phrase,
          ipa: normalizeIpaOrNull(_ipaController.text),
          description: _descriptionController.text.trim().isEmpty
              ? null
              : _descriptionController.text.trim(),
        );
      }
      if (!mounted) return;
      AppSnackbar.showSuccess(
          context, AppLocalizations.of(context)!.lemmaEditSaved);
      widget.onSaved();
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.showError(context,
          AppLocalizations.of(context)!.lemmaRegenerateError(e.toString()));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  String get _currentPhrase => _phraseController.text.trim();

  Future<void> _generateIpa() async {
    if (_currentPhrase.isEmpty) {
      AppSnackbar.showWarning(
        context,
        AppLocalizations.of(context)!.commonPleaseEnterTitle,
      );
      return;
    }
    setState(() => _isGeneratingIpa = true);
    try {
      final result = await LemmaService.generateIpaFromPhrase(
        phrase: _currentPhrase,
        targetLanguage: widget.card.languageCode,
      );
      if (!mounted) return;
      if (result['success'] == true) {
        final data = result['data'] as Map<String, dynamic>?;
        final ipa = data?['ipa'] as String?;
        final normalizedIpa = normalizeIpa(ipa);
        if (normalizedIpa.isNotEmpty) {
          _ipaController.text = normalizedIpa;
          AppSnackbar.showSuccess(
            context,
            AppLocalizations.of(context)!.lemmaGenerateIpaSuccess,
          );
        }
      } else {
        AppSnackbar.showError(
          context,
          result['message']?.toString() ??
              AppLocalizations.of(context)!.lemmaGenerateIpaErrorUnknown,
        );
      }
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.showError(
        context,
        AppLocalizations.of(context)!.lemmaRegenerateError(e.toString()),
      );
    } finally {
      if (mounted) setState(() => _isGeneratingIpa = false);
    }
  }

  Future<void> _generateDescription() async {
    if (_currentPhrase.isEmpty) {
      AppSnackbar.showWarning(
        context,
        AppLocalizations.of(context)!.commonPleaseEnterTitle,
      );
      return;
    }
    setState(() => _isGeneratingDescription = true);
    try {
      final result = await LemmaService.generateDescriptionFromPhrase(
        phrase: _currentPhrase,
        targetLanguage: widget.card.languageCode,
      );
      if (!mounted) return;
      if (result['success'] == true) {
        final data = result['data'] as Map<String, dynamic>?;
        final description = data?['description'] as String?;
        if (description != null && description.trim().isNotEmpty) {
          _descriptionController.text = description.trim();
          AppSnackbar.showSuccess(
            context,
            AppLocalizations.of(context)!.lemmaGenerateDescriptionSuccess,
          );
        }
      } else {
        AppSnackbar.showError(
          context,
          result['message']?.toString() ??
              AppLocalizations.of(context)!
                  .lemmaGenerateDescriptionErrorUnknown,
        );
      }
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.showError(
        context,
        AppLocalizations.of(context)!.lemmaRegenerateError(e.toString()),
      );
    } finally {
      if (mounted) setState(() => _isGeneratingDescription = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final mediaQuery = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom:
            mediaQuery.viewPadding.bottom + mediaQuery.viewInsets.bottom + 16,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.lemmaActionEditLemma,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _phraseController,
                decoration: InputDecoration(
                  labelText: l10n.lemmaEditPhraseLabel,
                  border: const OutlineInputBorder(),
                  counterText: '',
                ),
                textCapitalization: TextCapitalization.sentences,
                maxLength: _kMaxPhraseLength,
                maxLengthEnforcement: MaxLengthEnforcement.enforced,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _ipaController,
                decoration: InputDecoration(
                  labelText: l10n.lemmaEditIpaLabel,
                  border: const OutlineInputBorder(),
                  counterText: '',
                  suffixIcon: _isGeneratingIpa
                      ? const Padding(
                          padding: EdgeInsets.all(12.0),
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 1.8),
                          ),
                        )
                      : IconButton(
                          tooltip: l10n.lemmaGenerateIpaTooltip,
                          onPressed: _isSaving || _isGeneratingDescription
                              ? null
                              : _generateIpa,
                          icon: const Icon(Icons.auto_awesome, size: 18),
                        ),
                ),
                maxLength: _kMaxIpaLength,
                maxLengthEnforcement: MaxLengthEnforcement.enforced,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _descriptionController,
                decoration: InputDecoration(
                  labelText: l10n.lemmaEditDescriptionLabel,
                  border: const OutlineInputBorder(),
                  counterText: '',
                  suffixIcon: _isGeneratingDescription
                      ? const Padding(
                          padding: EdgeInsets.all(12.0),
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 1.8),
                          ),
                        )
                      : IconButton(
                          tooltip: l10n.lemmaGenerateDescriptionTooltip,
                          onPressed: _isSaving || _isGeneratingIpa
                              ? null
                              : _generateDescription,
                          icon: const Icon(Icons.auto_awesome, size: 18),
                        ),
                ),
                textCapitalization: TextCapitalization.sentences,
                maxLength: _kMaxDescriptionLength,
                maxLengthEnforcement: MaxLengthEnforcement.enforced,
                maxLines: 3,
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _isSaving ? null : widget.onCancel,
                    child: Text(l10n.commonCancelButton),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _isSaving ? null : _save,
                    child: _isSaving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(l10n.commonSaveButton),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
