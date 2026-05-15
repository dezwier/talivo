part of 'dictionary_item.dart';

extension _DictionaryItemFaceLanguageEval on _DictionaryItemWidgetState {
  bool _faceLangMatchesEval(
    DictionaryItemEvaluationData? evaluation,
    String norm,
  ) {
    final ev = evaluation;
    return ev != null && ev.languageCode.trim().toLowerCase() == norm;
  }

  String? _faceLangEvalPrimary(
    DictionaryItemEvaluationData? evaluation,
    bool applies,
  ) {
    if (!applies || evaluation == null) return null;
    final e = evaluation;
    return e.isNeutral
        ? e.correctText.trim()
        : e.isSuccess
            ? e.correctText.trim()
            : e.layout == DictionaryItemEvaluationLayout.stacked
                ? e.correctText.trim()
                : e.enteredText.trim();
  }

  Color? _faceLangEvalPrimaryColor(
    DictionaryItemEvaluationData? evaluation,
    bool applies,
  ) {
    if (!applies || evaluation == null) return null;
    final e = evaluation;
    return e.isNeutral
        ? _DictionaryItemFace._evaluationNeutralColor
        : e.isSuccess
            ? _DictionaryItemFace._evaluationSuccessColor
            : e.layout == DictionaryItemEvaluationLayout.stacked
                ? _DictionaryItemFace._evaluationSuccessColor
                : _DictionaryItemFace._evaluationErrorColor;
  }

  String? _faceLangEvalSecondary(
    DictionaryItemEvaluationData? evaluation,
    bool applies,
  ) {
    if (!applies || evaluation == null) return null;
    final e = evaluation;
    if (e.isSuccess || e.isNeutral) return null;
    if (e.layout == DictionaryItemEvaluationLayout.stacked) return null;
    return e.correctText.trim();
  }

  Color? _faceLangEvalSecondaryColor(
    DictionaryItemEvaluationData? evaluation,
    bool applies,
  ) {
    if (!applies || evaluation == null) return null;
    final e = evaluation;
    if (e.isSuccess || e.isNeutral) return null;
    return _DictionaryItemFace._evaluationSuccessColor;
  }

  bool _faceLangEvalStacked(
    DictionaryItemEvaluationData? evaluation,
    bool applies,
  ) {
    if (!applies || evaluation == null) return false;
    final e = evaluation;
    return !e.isSuccess &&
        !e.isNeutral &&
        e.layout == DictionaryItemEvaluationLayout.stacked;
  }

  String? _faceLangEvalTopLine(
    DictionaryItemEvaluationData? evaluation,
    bool applies,
  ) {
    if (!applies || evaluation == null) return null;
    final e = evaluation;
    if (e.isSuccess || e.isNeutral) return null;
    if (e.layout != DictionaryItemEvaluationLayout.stacked) return null;
    return e.enteredText.trim();
  }

  Color? _faceLangEvalTopLineColor(
    DictionaryItemEvaluationData? evaluation,
    bool applies,
  ) {
    if (!applies || evaluation == null) return null;
    final e = evaluation;
    if (e.isSuccess || e.isNeutral) return null;
    if (e.layout != DictionaryItemEvaluationLayout.stacked) return null;
    return _DictionaryItemFace._evaluationErrorColor;
  }

  bool _faceLangEvalForceSecondaryInline(
    DictionaryItemEvaluationData? evaluation,
    bool applies,
  ) {
    if (!applies) return false;
    final ev = evaluation;
    if (ev == null) return false;
    return ev.layout == DictionaryItemEvaluationLayout.sideBySide;
  }
}
