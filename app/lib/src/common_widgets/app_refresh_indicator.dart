import 'dart:async';

import 'package:flutter/material.dart';

/// Pull-to-refresh wrapper around [RefreshIndicator] with a single source of
/// truth for color, displacement, and re-entrancy guarding.
///
/// While a refresh is in flight, additional pulls are no-ops; the underlying
/// [Future] is shared so the indicator stays visible until the original call
/// completes. Without this guard, fast or accidental double pulls can trigger
/// duplicate fetches against the API.
class AppRefreshIndicator extends StatefulWidget {
  final Future<void> Function() onRefresh;
  final Widget child;
  final double displacement;
  final Color? color;
  final Color? backgroundColor;

  const AppRefreshIndicator({
    super.key,
    required this.onRefresh,
    required this.child,
    this.displacement = 40.0,
    this.color,
    this.backgroundColor,
  });

  @override
  State<AppRefreshIndicator> createState() => _AppRefreshIndicatorState();
}

class _AppRefreshIndicatorState extends State<AppRefreshIndicator> {
  Future<void>? _inFlight;

  Future<void> _handleRefresh() {
    final existing = _inFlight;
    if (existing != null) return existing;
    final next = widget.onRefresh().whenComplete(() {
      if (mounted) {
        setState(() {
          _inFlight = null;
        });
      } else {
        _inFlight = null;
      }
    });
    setState(() {
      _inFlight = next;
    });
    return next;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return RefreshIndicator(
      onRefresh: _handleRefresh,
      displacement: widget.displacement,
      color: widget.color ?? theme.colorScheme.primary,
      backgroundColor: widget.backgroundColor,
      child: widget.child,
    );
  }
}
