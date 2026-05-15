import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_resource_cache.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

/// Notifies open filter sheets to refetch per-topic counts after card/topic changes.
class FilterSheetTopicCountsRefreshNotifier extends ChangeNotifier {
  int? _lastUserId;

  /// Clears cached counts and notifies listeners (e.g. an open filter sheet).
  void request({int? userId}) {
    if (userId != null) {
      FilterSheetResourceCache.instance.invalidateTopicCounts(userId);
    }
    _lastUserId = userId;
    notifyListeners();
  }

  /// Whether an open sheet for [sheetUserId] should react to the last [request].
  bool appliesTo(int? sheetUserId) =>
      _lastUserId == null || _lastUserId == sheetUserId;
}

/// Global entry for controllers without [BuildContext] (wired once under [Provider]).
abstract final class FilterSheetTopicCountsRefresh {
  static FilterSheetTopicCountsRefreshNotifier? _attached;

  static void attach(FilterSheetTopicCountsRefreshNotifier notifier) {
    _attached = notifier;
  }

  static void detach(FilterSheetTopicCountsRefreshNotifier notifier) {
    if (identical(_attached, notifier)) {
      _attached = null;
    }
  }

  static void request({int? userId}) => _attached?.request(userId: userId);
}

/// Registers [FilterSheetTopicCountsRefresh] for the app lifetime.
class FilterSheetTopicCountsRefreshScope extends StatefulWidget {
  const FilterSheetTopicCountsRefreshScope({super.key, required this.child});

  final Widget child;

  @override
  State<FilterSheetTopicCountsRefreshScope> createState() =>
      _FilterSheetTopicCountsRefreshScopeState();
}

class _FilterSheetTopicCountsRefreshScopeState
    extends State<FilterSheetTopicCountsRefreshScope> {
  FilterSheetTopicCountsRefreshNotifier? _notifier;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = context.read<FilterSheetTopicCountsRefreshNotifier>();
    if (!identical(_notifier, next)) {
      if (_notifier != null) {
        FilterSheetTopicCountsRefresh.detach(_notifier!);
      }
      _notifier = next;
      FilterSheetTopicCountsRefresh.attach(next);
    }
  }

  @override
  void dispose() {
    if (_notifier != null) {
      FilterSheetTopicCountsRefresh.detach(_notifier!);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
