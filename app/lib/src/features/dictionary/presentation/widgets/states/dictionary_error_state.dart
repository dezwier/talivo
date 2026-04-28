import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/offline_state_widgets.dart';

class DictionaryErrorState extends StatelessWidget {
  final String errorMessage;
  final String? offlineDetailMessage;
  final VoidCallback onRetry;
  final bool isOffline;
  final String retryLabel;

  const DictionaryErrorState({
    super.key,
    required this.errorMessage,
    required this.onRetry,
    this.isOffline = false,
    this.retryLabel = 'Retry',
    this.offlineDetailMessage,
  });

  @override
  Widget build(BuildContext context) {
    if (isOffline) {
      return OfflinePlaceholderCard(
        title: errorMessage,
        message: offlineDetailMessage ?? '',
        onRetry: onRetry,
        retryLabel: retryLabel,
      );
    }
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            isOffline ? Icons.wifi_off_rounded : Icons.error_outline,
            size: 64,
            color: isOffline
                ? Theme.of(context).colorScheme.onSurfaceVariant
                : Theme.of(context).colorScheme.error,
          ),
          const SizedBox(height: 16),
          Text(
            errorMessage,
            style: Theme.of(context).textTheme.bodyLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: onRetry,
            child: Text(retryLabel),
          ),
        ],
      ),
    );
  }
}

