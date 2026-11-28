import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../domain/onboarding_step.dart';

/// Shared "Étape N sur 5" header with an optional step-back action.
class OnboardingStepHeader extends StatelessWidget {
  const OnboardingStepHeader({
    required this.step,
    this.onBack,
    this.backTooltip = 'Étape précédente',
    super.key,
  });

  final OnboardingStep step;
  final VoidCallback? onBack;
  final String backTooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final number = step.number ?? 1;

    return Row(
      children: [
        if (onBack != null) ...[
          IconButton(
            onPressed: onBack,
            tooltip: backTooltip,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.arrow_back),
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
        Expanded(
          child: Text(
            'Étape $number sur ${OnboardingStep.totalNumberedSteps}',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}
