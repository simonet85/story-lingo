import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../analytics/presentation/consent_step.dart';
import '../application/onboarding_controller.dart';
import '../data/level_test_repository.dart';
import '../domain/interest.dart';
import '../domain/user_level.dart';
import 'account_step.dart';
import 'interests_screen.dart';
import 'level_result_screen.dart';
import 'level_test_screen.dart';
import 'welcome_screen.dart';

class OnboardingFlowScreen extends ConsumerWidget {
  const OnboardingFlowScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(onboardingControllerProvider);
    final controller = ref.read(onboardingControllerProvider.notifier);
    final levelTest = ref.watch(levelTestProvider);

    final Widget step = switch (state.step) {
      OnboardingStep.welcome => WelcomeScreen(onStart: controller.start),
      OnboardingStep.interests => InterestsScreen(
        selected: state.interests,
        onBack: () => controller.back(),
      ),
      OnboardingStep.levelTest => levelTest.when(
        data: (test) {
          final index = state.questionIndex.clamp(0, test.questions.length - 1);
          return LevelTestScreen(
            questions: test.questions,
            answers: state.answers,
            index: index,
            onSelect: controller.selectAnswer,
            onNext: () => controller.nextQuestion(test.questions),
            onBack: () => controller.back(),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => _LevelTestLoadError(
          onRetry: () => ref.invalidate(levelTestProvider),
          onBack: () => controller.back(),
        ),
      ),
      OnboardingStep.result => LevelResultScreen(
        level: state.level ?? UserLevel.a2,
        interests: Interest.orderedIds(state.interests),
        onContinue: controller.continueFromResult,
        onBack: () => controller.back(),
      ),
      OnboardingStep.consent => ConsentStep(
        onContinue: controller.continueFromConsent,
        onBack: () => controller.back(),
      ),
      OnboardingStep.account => AccountStep(
        onContinue: () => _finish(context, ref),
        onBack: () => controller.back(),
      ),
    };

    return PopScope(
      canPop: state.step == OnboardingStep.welcome,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          controller.back();
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSizes.contentMaxWidth,
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: AnimatedSwitcher(
                  duration: AppDurations.medium,
                  switchInCurve: Curves.easeOut,
                  switchOutCurve: Curves.easeIn,
                  transitionBuilder: (child, animation) =>
                      FadeTransition(opacity: animation, child: child),
                  child: KeyedSubtree(key: ValueKey(state.step), child: step),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _finish(BuildContext context, WidgetRef ref) async {
    final completed = await ref
        .read(onboardingControllerProvider.notifier)
        .complete();
    if (!context.mounted) return;
    if (completed) {
      context.go('/today');
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Enregistrement impossible. Réessaie.')),
    );
  }
}

class _LevelTestLoadError extends StatelessWidget {
  const _LevelTestLoadError({required this.onRetry, required this.onBack});

  final VoidCallback onRetry;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'Impossible de charger le test de niveau.',
          style: Theme.of(context).textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.md),
        FilledButton(onPressed: onRetry, child: const Text('Réessayer')),
        const SizedBox(height: AppSpacing.sm),
        TextButton(onPressed: onBack, child: const Text('Étape précédente')),
      ],
    );
  }
}
