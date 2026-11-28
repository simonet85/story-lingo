import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/app_card.dart';
import '../application/onboarding_controller.dart';
import '../domain/level_test_question.dart';
import 'onboarding_step_header.dart';

class LevelTestScreen extends StatelessWidget {
  const LevelTestScreen({
    required this.questions,
    required this.answers,
    required this.index,
    required this.onSelect,
    required this.onNext,
    required this.onBack,
    super.key,
  });

  final List<LevelTestQuestion> questions;
  final List<int> answers;
  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onNext;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final question = questions[index];
    final selected = index < answers.length ? answers[index] : null;
    final answered = selected != null;
    final isLast = index == questions.length - 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OnboardingStepHeader(
          step: OnboardingStep.levelTest,
          onBack: onBack,
          backTooltip: 'Question précédente',
        ),
        const SizedBox(height: AppSpacing.xs),
        ClipRRect(
          borderRadius: AppRadii.pillBorder,
          child: LinearProgressIndicator(
            value: (index + 1) / questions.length,
            minHeight: 6,
            semanticsLabel: 'Question ${index + 1} sur ${questions.length}',
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Question ${index + 1} sur ${questions.length}',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(question.prompt, style: theme.textTheme.headlineSmall),
                const SizedBox(height: AppSpacing.lg),
                for (
                  var optionIndex = 0;
                  optionIndex < question.options.length;
                  optionIndex++
                )
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: _AnswerOption(
                      index: optionIndex,
                      label: question.options[optionIndex],
                      selected: selected == optionIndex,
                      revealed: answered,
                      correct: optionIndex == question.answerIndex,
                      onTap: answered ? null : () => onSelect(optionIndex),
                    ),
                  ),
                if (selected != null)
                  _AnswerFeedback(
                    correct: selected == question.answerIndex,
                    correctLetter:
                        _letters[question.answerIndex % _letters.length],
                    correctLabel: question.options[question.answerIndex],
                    explanation: question.explanationFr,
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        FilledButton(
          onPressed: selected == null ? null : onNext,
          child: Text(isLast ? 'Voir mon niveau' : 'Suivant'),
        ),
      ],
    );
  }
}

const _letters = ['A', 'B', 'C', 'D'];

class _AnswerOption extends StatelessWidget {
  const _AnswerOption({
    required this.index,
    required this.label,
    required this.selected,
    required this.revealed,
    required this.correct,
    required this.onTap,
  });

  final int index;
  final String label;
  final bool selected;
  final bool revealed;
  final bool correct;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isCorrect = revealed && correct;
    final isWrongChoice = revealed && selected && !correct;

    final cardColor = isCorrect
        ? scheme.primaryContainer
        : isWrongChoice
        ? scheme.errorContainer
        : null;
    final badgeColor = isCorrect
        ? scheme.primary
        : isWrongChoice
        ? scheme.error
        : scheme.surfaceContainerHigh;
    final badgeForeground = isCorrect
        ? scheme.onPrimary
        : isWrongChoice
        ? scheme.onError
        : scheme.onSurfaceVariant;

    return Semantics(
      key: ValueKey('answer-$index'),
      selected: selected,
      button: !revealed,
      child: AppCard(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        color: cardColor,
        onTap: onTap,
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: badgeColor,
                shape: BoxShape.circle,
              ),
              child: Text(
                _letters[index % _letters.length],
                style: theme.textTheme.labelLarge?.copyWith(
                  color: badgeForeground,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(label, style: theme.textTheme.bodyLarge),
              ),
            ),
            if (isCorrect)
              Icon(
                Icons.check_circle,
                size: 20,
                color: scheme.primary,
                semanticLabel: 'Bonne réponse',
              )
            else if (isWrongChoice)
              Icon(
                Icons.cancel,
                size: 20,
                color: scheme.error,
                semanticLabel: 'Ta réponse, incorrecte',
              ),
          ],
        ),
      ),
    );
  }
}

class _AnswerFeedback extends StatelessWidget {
  const _AnswerFeedback({
    required this.correct,
    required this.correctLetter,
    required this.correctLabel,
    required this.explanation,
  });

  final bool correct;
  final String correctLetter;
  final String correctLabel;
  final String explanation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final foreground = correct
        ? scheme.onPrimaryContainer
        : scheme.onErrorContainer;
    final title = correct
        ? 'Bonne réponse !'
        : 'La bonne réponse est $correctLetter : $correctLabel';

    return Semantics(
      liveRegion: true,
      child: AppCard(
        color: correct ? scheme.primaryContainer : scheme.errorContainer,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              correct ? Icons.check_circle : Icons.info_outline,
              size: 22,
              color: foreground,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: foreground,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    explanation,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: foreground,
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
