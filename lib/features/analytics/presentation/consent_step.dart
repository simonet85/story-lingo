import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/app_card.dart';
import '../../onboarding/application/onboarding_controller.dart';
import '../../onboarding/presentation/onboarding_step_header.dart';
import 'analytics_providers.dart';

class ConsentStep extends ConsumerWidget {
  const ConsentStep({
    required this.onContinue,
    required this.onBack,
    super.key,
  });

  final VoidCallback onContinue;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final choice = ref.watch(analyticsConsentProvider);
    final controller = ref.read(analyticsConsentProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OnboardingStepHeader(step: OnboardingStep.consent, onBack: onBack),
        const SizedBox(height: AppSpacing.md),
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Aide-nous à améliorer Storylingo',
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'On peut partager des statistiques d’usage anonymes : écrans '
                  'ouverts, sessions, conversions. Jamais le contenu de tes '
                  'lectures ni de données personnelles.',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                _ConsentOption(
                  key: const ValueKey('consent-share'),
                  selected: choice == true,
                  title: 'Partager mes statistiques',
                  subtitle: 'Statistiques anonymes uniquement.',
                  onTap: controller.grantConsent,
                ),
                const SizedBox(height: AppSpacing.sm),
                _ConsentOption(
                  key: const ValueKey('consent-decline'),
                  selected: choice == false,
                  title: 'Non merci',
                  subtitle: 'Aucune statistique ne sera envoyée.',
                  onTap: controller.declineConsent,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        FilledButton(
          onPressed: choice == null ? null : onContinue,
          child: const Text('Suivant'),
        ),
      ],
    );
  }
}

class _ConsentOption extends StatelessWidget {
  const _ConsentOption({
    required this.selected,
    required this.title,
    required this.subtitle,
    required this.onTap,
    super.key,
  });

  final bool selected;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Semantics(
      selected: selected,
      button: true,
      child: AppCard(
        color: selected ? scheme.primaryContainer : null,
        onTap: onTap,
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: selected ? scheme.primary : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
