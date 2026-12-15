import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';

/// Whether the Course tab should ask the user to onboard "latest".
///
/// Only when the user is not on the newest course model, and has not already
/// said "not now" to this same newest model ([declinedLatest]).
bool shouldOfferLatestCourseModel(
  GrammarCatalogList catalog, {
  String? declinedLatest,
}) {
  final latest = catalog.latestCatalogModel?.trim() ?? '';
  if (!catalog.updateAvailable || latest.isEmpty) return false;
  return latest != declinedLatest?.trim();
}
