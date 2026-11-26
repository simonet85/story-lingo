/// Destination for product analytics. Implementations must never throw.
abstract interface class AnalyticsSink {
  void identify(String distinctId);

  void setEnabled(bool enabled);

  void track(String name, Map<String, Object?> properties);

  Future<void> flush();
}

/// Used when no token is configured: the app keeps working with zero network.
class NoopAnalyticsSink implements AnalyticsSink {
  const NoopAnalyticsSink();

  @override
  void identify(String distinctId) {}

  @override
  void setEnabled(bool enabled) {}

  @override
  void track(String name, Map<String, Object?> properties) {}

  @override
  Future<void> flush() async {}
}
