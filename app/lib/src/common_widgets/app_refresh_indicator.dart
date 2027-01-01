import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

/// Pull-to-refresh wrapper around [RefreshIndicator] with a single source of
/// truth for color, displacement, and re-entrancy guarding.
///
/// While a refresh is in flight, additional pulls are no-ops; the underlying
/// [Future] is shared so the indicator stays visible until the original call
/// completes. Without this guard, fast or accidental double pulls can trigger
/// duplicate fetches against the API.
///
/// A language switch that waits to be sent is tried first: until the API has it, the hubs fetch
/// nothing, and a pull is how the learner asks for it.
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

  Future<void> _refresh() async {
    final auth = context.read<AuthProvider?>();
    if (auth != null && auth.languageChangeWaiting) {
      await auth.sendLanguageChange();
      if (!mounted) return;
    }
    await widget.onRefresh();
  }

  Future<void> _handleRefresh() {
    final existing = _inFlight;
    if (existing != null) return existing;
    final next = _refresh().whenComplete(() {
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
