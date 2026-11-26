import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/api_config.dart';
import '../../../core/prefs/user_prefs_provider.dart';
import '../../telemetry/presentation/telemetry_provider.dart';
import '../data/mixpanel_analytics_sink.dart';
import '../domain/analytics_sink.dart';

/// No token means no sink at all: no native SDK is initialized.
final analyticsSinkProvider = Provider<AnalyticsSink>((ref) {
  final token = ref.watch(mixpanelTokenProvider);
  return token.isEmpty
      ? const NoopAnalyticsSink()
      : MixpanelAnalyticsSink(token);
});

final analyticsConsentProvider =
    NotifierProvider<AnalyticsConsentController, bool?>(
      AnalyticsConsentController.new,
    );

class AnalyticsConsentController extends Notifier<bool?> {
  @override
  bool? build() {
    final repository = ref.watch(prefsRepositoryProvider);
    final consent = repository.loadAnalyticsConsent();
    final sink = ref.watch(analyticsSinkProvider);
    if (consent == true) {
      sink.identify(repository.analyticsDistinctId());
    }
    sink.setEnabled(consent == true);
    return consent;
  }

  Future<void> grantConsent() async {
    final repository = ref.read(prefsRepositoryProvider);
    await repository.saveAnalyticsConsent(true);
    state = true;
    final sink = ref.read(analyticsSinkProvider);
    sink.identify(repository.analyticsDistinctId());
    sink.setEnabled(true);
    await ref
        .read(telemetryProvider.notifier)
        .record('analytics_consent_granted');
  }

  Future<void> declineConsent() async {
    await ref.read(prefsRepositoryProvider).saveAnalyticsConsent(false);
    state = false;
    ref.read(analyticsSinkProvider).setEnabled(false);
  }
}
