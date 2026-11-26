import 'dart:async';

import 'package:mixpanel_flutter/mixpanel_flutter.dart';

import '../domain/analytics_sink.dart';

/// Mixpanel adapter pinned to EU residency, opt-out until consent is granted.
class MixpanelAnalyticsSink implements AnalyticsSink {
  MixpanelAnalyticsSink(String token) {
    _ready = _initialize(token);
  }

  static const String _euHost = 'https://api-eu.mixpanel.com';

  late final Future<Mixpanel?> _ready;
  bool _enabled = false;

  Future<Mixpanel?> _initialize(String token) async {
    try {
      final mixpanel = await Mixpanel.init(
        token,
        optOutTrackingDefault: true,
        trackAutomaticEvents: false,
        serverURL: _euHost,
      );
      mixpanel.setUseIpAddressForGeolocation(false);
      if (_enabled) mixpanel.optInTracking();
      return mixpanel;
    } catch (_) {
      return null;
    }
  }

  @override
  void identify(String distinctId) {
    unawaited(_run((mixpanel) => mixpanel.identify(distinctId)));
  }

  @override
  void setEnabled(bool enabled) {
    _enabled = enabled;
    unawaited(
      _run((mixpanel) {
        if (enabled) {
          mixpanel.optInTracking();
        } else {
          mixpanel.optOutTracking();
        }
        return Future<void>.value();
      }),
    );
  }

  @override
  void track(String name, Map<String, Object?> properties) {
    if (!_enabled) return;
    final payload = <String, dynamic>{
      for (final entry in properties.entries) entry.key: entry.value,
    };
    unawaited(_run((mixpanel) => mixpanel.track(name, properties: payload)));
  }

  @override
  Future<void> flush() => _run((mixpanel) => mixpanel.flush());

  Future<void> _run(Future<void> Function(Mixpanel mixpanel) action) async {
    try {
      final mixpanel = await _ready;
      if (mixpanel != null) await action(mixpanel);
    } catch (_) {
      // Analytics failures stay invisible to the product.
    }
  }
}
