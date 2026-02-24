import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';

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

  @override
  void initState() {
    super.initState();
    _phraseController = TextEditingController(
      text: widget.card.translation,
    );
    _ipaController = TextEditingController(
      text: widget.card.ipa ?? '',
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
          ipa: _ipaController.text.trim().isEmpty
              ? null
              : _ipaController.text.trim(),
          description: _descriptionController.text.trim().isEmpty
              ? null
              : _descriptionController.text.trim(),
        );
      } else {
        await DictionaryService.instance.updateCard(
          cardId: widget.card.id,
          translation: phrase,
          ipa: _ipaController.text.trim().isEmpty
              ? null
              : _ipaController.text.trim(),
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
      AppSnackbar.showError(
          context, AppLocalizations.of(context)!.lemmaRegenerateError(e.toString()));
    } finally {
      if (mounted) setState(() => _isSaving = false);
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
        bottom: mediaQuery.viewPadding.bottom + mediaQuery.viewInsets.bottom + 16,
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
                ),
                maxLength: _kMaxPhraseLength,
                maxLengthEnforcement: MaxLengthEnforcement.enforced,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _ipaController,
                decoration: InputDecoration(
                  labelText: l10n.lemmaEditIpaLabel,
                  border: const OutlineInputBorder(),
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
                ),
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
