import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/prefs/user_prefs_provider.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/app_card.dart';
import 'analytics_providers.dart';

class ConsentCard extends ConsumerWidget {
  const ConsentCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(userPrefsProvider);
    final consent = ref.watch(analyticsConsentProvider);
    if (!prefs.onboardingCompleted || consent != null) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final controller = ref.read(analyticsConsentProvider.notifier);

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Aidez-nous à améliorer Storylingo',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Nous pouvons partager des statistiques d’usage anonymes : '
              'écrans ouverts, sessions, conversions. Jamais le contenu de '
              'vos lectures ni de données personnelles.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: controller.grantConsent,
                    child: const Text('Partager'),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: OutlinedButton(
                    onPressed: controller.declineConsent,
                    child: const Text('Non merci'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
