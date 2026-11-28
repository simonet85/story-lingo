import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/app_card.dart';
import '../application/onboarding_controller.dart';
import '../domain/interest.dart';
import 'onboarding_step_header.dart';

class InterestsScreen extends ConsumerWidget {
  const InterestsScreen({
    required this.selected,
    required this.onBack,
    super.key,
  });

  final Set<String> selected;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final controller = ref.read(onboardingControllerProvider.notifier);
    final count = selected.length;
    final canContinue = count >= 2;
    final helper = count >= 2
        ? '$count genres sélectionnés'
        : 'Encore ${2 - count} genre${2 - count > 1 ? 's' : ''} à choisir';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OnboardingStepHeader(step: OnboardingStep.interests, onBack: onBack),
        const SizedBox(height: AppSpacing.md),
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Qu’est-ce qui te fait tourner les pages ?',
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Choisis au moins 2 genres pour personnaliser ton premier '
                  'livre.',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                AppCard(
                  child: Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      for (final interest in Interest.values)
                        FilterChip(
                          key: ValueKey('interest-${interest.id}'),
                          label: Text(interest.label),
                          selected: selected.contains(interest.id),
                          onSelected: (_) =>
                              controller.toggleInterest(interest.id),
                          materialTapTargetSize: MaterialTapTargetSize.padded,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Icon(
              canContinue ? Icons.check_circle : Icons.radio_button_unchecked,
              size: 18,
              color: canContinue
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                helper,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: canContinue
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        FilledButton(
          onPressed: canContinue ? controller.continueFromInterests : null,
          child: const Text('Suivant'),
        ),
      ],
    );
  }
}
