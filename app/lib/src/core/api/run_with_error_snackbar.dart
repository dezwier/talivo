import 'package:flutter/widgets.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';

/// Run an async API call with the recurring `try/catch + AppSnackbar.showError +
/// finally onSettle` pattern. Returns the call's result on success, or `null`
/// when [NetworkException]/[ApiException] is thrown.
///
/// Use this whenever a UI handler maps a backend failure to a snackbar (which
/// is how the app surfaces almost every error). Keeps call sites focused on
/// success-path logic. Non-API exceptions are rethrown so caller-specific
/// handling still applies.
Future<T?> runWithErrorSnackbar<T>(
  BuildContext context,
  Future<T> Function() action, {
  VoidCallback? onSettle,
  String Function(ApiException error)? errorMessage,
}) async {
  try {
    return await action();
  } on NetworkException catch (e) {
    if (context.mounted) {
      AppSnackbar.showError(context, errorMessage?.call(e) ?? e.message);
    }
    return null;
  } on ApiException catch (e) {
    if (context.mounted) {
      AppSnackbar.showError(context, errorMessage?.call(e) ?? e.message);
    }
    return null;
  } finally {
    onSettle?.call();
  }
}
