import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/prefs/user_prefs_provider.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_mode_provider.dart';
import 'features/account/presentation/auth_provider.dart';
import 'features/billing/application/entitlement_provider.dart';
import 'features/program/presentation/program_provider.dart';
import 'features/reading/presentation/reading_anchor_saver.dart';
import 'features/reminders/presentation/reminder_providers.dart';
import 'features/sync/presentation/sync_provider.dart';
import 'features/telemetry/presentation/telemetry_provider.dart';

class StorylingoApp extends ConsumerStatefulWidget {
  const StorylingoApp({super.key});

  @override
  ConsumerState<StorylingoApp> createState() => _StorylingoAppState();
}

class _StorylingoAppState extends ConsumerState<StorylingoApp>
    with WidgetsBindingObserver {
  StreamSubscription<void>? _reminderTaps;
  DateTime? _lastReminderOpenAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reminderTaps = ref
        .read(notificationGatewayProvider)
        .taps
        .listen((_) => _openReminder());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final prefs = ref.read(userPrefsProvider);
      unawaited(
        ref
            .read(telemetryProvider.notifier)
            .record(
              'app_opened',
              properties: {
                'level': prefs.level.id,
                'onboardingCompleted': prefs.onboardingCompleted,
              },
            ),
      );
      unawaited(ref.read(reminderSettingsProvider.notifier).bootstrap());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_reminderTaps?.cancel());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycleState) {
    if (lifecycleState == AppLifecycleState.resumed) {
      unawaited(ref.read(reminderSettingsProvider.notifier).syncSchedule());
    }
  }

  void _openReminder() {
    if (!mounted) return;
    // A cold start reports the same tap twice: launch details and the
    // response callback. One navigation and one event per tap burst.
    final now = DateTime.now();
    final last = _lastReminderOpenAt;
    if (last != null && now.difference(last) < const Duration(seconds: 1)) {
      return;
    }
    _lastReminderOpenAt = now;
    ref.read(readingAnchorSaverProvider).saveNow();
    ref.read(routerProvider).go('/today');
    if (ref.read(userPrefsProvider).onboardingCompleted) {
      unawaited(ref.read(telemetryProvider.notifier).record('reminder_opened'));
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(programLegacyMigrationProvider);
    ref.listen(programProgressProvider, (previous, next) {
      if (previous != null && previous.doneToday != next.doneToday) {
        unawaited(ref.read(reminderSettingsProvider.notifier).syncSchedule());
      }
    });
    ref.listen(authControllerProvider, (previous, next) {
      final previousUserId = previous?.session?.userId;
      final nextUserId = next.session?.userId;
      if (next.isSignedIn && previousUserId != nextUserId) {
        unawaited(
          ref.read(syncControllerProvider.notifier).syncNow(silent: true),
        );
        if (nextUserId != null) {
          unawaited(
            ref
                .read(entitlementControllerProvider.notifier)
                .linkAccount(nextUserId),
          );
        }
      } else if (!next.isSignedIn && previous?.isSignedIn == true) {
        unawaited(
          ref.read(entitlementControllerProvider.notifier).unlinkAccount(),
        );
      }
    });
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: 'Storylingo',
      debugShowCheckedModeBanner: false,
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ref.watch(themeModeProvider),
      routerConfig: router,
    );
  }
}
