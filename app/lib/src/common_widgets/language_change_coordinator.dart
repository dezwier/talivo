import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/dictionary/presentation/helpers/missing_lemma_notice.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';

/// Around the home: sends a language switch made without a connection when the connection is back
/// and when the app comes to the front (its start sends it too, [AuthProvider]), and says so when
/// the API refuses it. It listens before the tabs in [child] do, so the change goes before what
/// they send and load at the same moments.
class LanguageChangeCoordinator extends StatefulWidget {
  const LanguageChangeCoordinator({super.key, required this.child});

  final Widget child;

  @override
  State<LanguageChangeCoordinator> createState() => _LanguageChangeCoordinatorState();
}

class _LanguageChangeCoordinatorState extends State<LanguageChangeCoordinator> {
  late final AuthProvider _auth;
  late final ConnectivityProvider _connectivity;
  late final AppLifecycleListener _lifecycle;
  late bool _wasOnline;

  @override
  void initState() {
    super.initState();
    _auth = context.read<AuthProvider>()..addListener(_onAuthChanged);
    _connectivity = context.read<ConnectivityProvider>()..addListener(_onConnectivityChanged);
    _wasOnline = _connectivity.isOnline;
    _lifecycle = AppLifecycleListener(onResume: _send);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onAuthChanged()); // refused before this showed
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _connectivity.removeListener(_onConnectivityChanged);
    _auth.removeListener(_onAuthChanged);
    super.dispose();
  }

  void _send() => unawaited(_auth.sendLanguageChange());

  void _onConnectivityChanged() {
    final isRestored = _connectivity.isOnline && !_wasOnline;
    _wasOnline = _connectivity.isOnline;
    if (isRestored) _send();
  }

  void _onAuthChanged() {
    if (!mounted) return;
    final refusal = _auth.takeLanguageChangeRefusal();
    if (refusal == null) return;
    MissingLemmaNotice.languagesChanged();
    AppSnackbar.showError(context, refusal);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
