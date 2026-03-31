import 'package:flutter/material.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/public_topic_islands_drawer.dart';

class DictionaryEmptyState extends StatelessWidget {
  const DictionaryEmptyState({super.key});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 84, 16, 16),
      child: Column(
        children: [
          Icon(
            Icons.view_carousel_outlined,
            size: 64,
            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.4),
          ),
          const SizedBox(height: 16),
          Text(
            'No cards yet',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            'Create new cards or remove your filters',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 80),
          Text(
            'Or add cards from public topic islands',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.72),
              fontWeight: FontWeight.w600,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          const PublicTopicIslandsCardSection(),
        ],
      ),
    );
  }
}

