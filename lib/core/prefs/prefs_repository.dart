import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/audio/domain/audio_speed.dart';
import '../../features/onboarding/domain/onboarding_draft.dart';
import '../../features/onboarding/domain/onboarding_step.dart';
import '../../features/onboarding/domain/user_level.dart';
import '../../features/onboarding/domain/user_prefs.dart';
import '../../features/reading/domain/reading_mode.dart';
import '../../features/reminders/domain/reminder_settings.dart';
import 'prefs_keys.dart';

class PrefsRepository {
  PrefsRepository(this._prefs);

  final SharedPreferences _prefs;

  SharedPreferences get preferences => _prefs;

  static const int currentSchemaVersion = 2;

  Future<void> ensureSchemaVersion() async {
    final stored = _prefs.getInt(PrefsKeys.schemaVersion);
    if (stored == currentSchemaVersion) return;
    // v1 -> v2: completed installs never resume a stale onboarding draft.
    if (_prefs.getBool(PrefsKeys.onboardingCompleted) == true) {
      await clearOnboardingDraft();
    }
    await _prefs.setInt(PrefsKeys.schemaVersion, currentSchemaVersion);
  }

  Future<void> saveOnboardingDraft(OnboardingDraft draft) async {
    await _prefs.setString(PrefsKeys.onboardingStep, draft.step.id);
    await _prefs.setInt(PrefsKeys.onboardingQuestion, draft.questionIndex);
    await _prefs.setString(
      PrefsKeys.onboardingAnswers,
      jsonEncode(draft.answers),
    );
    await _prefs.setStringList(PrefsKeys.onboardingInterests, draft.interests);
    final level = draft.level;
    if (level == null) {
      await _prefs.remove(PrefsKeys.onboardingLevel);
    } else {
      await _prefs.setString(PrefsKeys.onboardingLevel, level.id);
    }
  }

  OnboardingDraft? loadOnboardingDraft() {
    final step = OnboardingStep.fromId(
      _prefs.getString(PrefsKeys.onboardingStep),
    );
    if (step == null || step == OnboardingStep.welcome) return null;
    final answers = _readDraftAnswers();
    final rawQuestion = _prefs.getInt(PrefsKeys.onboardingQuestion);
    final questionIndex = rawQuestion is int && rawQuestion >= 0
        ? min(rawQuestion, answers.length)
        : answers.length;
    return OnboardingDraft(
      step: step,
      questionIndex: questionIndex,
      answers: answers,
      interests:
          _prefs.getStringList(PrefsKeys.onboardingInterests) ?? const [],
      level: _readDraftLevel(),
    );
  }

  Future<void> clearOnboardingDraft() async {
    await _prefs.remove(PrefsKeys.onboardingStep);
    await _prefs.remove(PrefsKeys.onboardingQuestion);
    await _prefs.remove(PrefsKeys.onboardingAnswers);
    await _prefs.remove(PrefsKeys.onboardingInterests);
    await _prefs.remove(PrefsKeys.onboardingLevel);
  }

  List<int> _readDraftAnswers() {
    final raw = _prefs.getString(PrefsKeys.onboardingAnswers);
    if (raw == null) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.whereType<int>().toList(growable: false);
      }
    } on FormatException {
      // A corrupted draft restarts the test rather than blocking the entry.
    }
    return const [];
  }

  UserLevel? _readDraftLevel() {
    final raw = _prefs.getString(PrefsKeys.onboardingLevel);
    for (final level in UserLevel.values) {
      if (level.id == raw) return level;
    }
    return null;
  }

  UserPrefs load() {
    final rawLevel = _prefs.get(PrefsKeys.userLevel);
    final rawCompleted = _prefs.get(PrefsKeys.onboardingCompleted);
    final rawThemeMode = _prefs.get(PrefsKeys.themeMode);

    return UserPrefs(
      level: UserLevel.fromId(rawLevel is String ? rawLevel : null),
      interests: _readInterests(),
      onboardingCompleted: rawCompleted is bool ? rawCompleted : false,
      themeMode: _themeModeFromId(rawThemeMode is String ? rawThemeMode : null),
    );
  }

  Future<void> save(UserPrefs prefs) async {
    await _prefs.setString(PrefsKeys.userLevel, prefs.level.id);
    await _prefs.setStringList(PrefsKeys.userInterests, prefs.interests);
    await _prefs.setBool(
      PrefsKeys.onboardingCompleted,
      prefs.onboardingCompleted,
    );
    await _prefs.setString(PrefsKeys.themeMode, _themeModeId(prefs.themeMode));
    await _touchSettings();
  }

  List<String> _readInterests() {
    final raw = _prefs.get(PrefsKeys.userInterests);
    if (raw is List) {
      return raw.whereType<String>().toList(growable: false);
    }
    return const [];
  }

  ReadingMode loadReadingMode() {
    final raw = _prefs.get(PrefsKeys.readingMode);
    return ReadingMode.fromId(raw is String ? raw : null);
  }

  Future<void> saveReadingMode(ReadingMode mode) async {
    await _prefs.setString(PrefsKeys.readingMode, mode.id);
    await _touchSettings();
  }

  double loadAudioSpeed() {
    final raw = _prefs.get(PrefsKeys.audioSpeed);
    if (raw is double && audioSpeedOptions.contains(raw)) return raw;
    return 1.0;
  }

  Future<void> saveAudioSpeed(double speed) async {
    if (!audioSpeedOptions.contains(speed)) return;
    await _prefs.setDouble(PrefsKeys.audioSpeed, speed);
    await _touchSettings();
  }

  Future<void> _touchSettings() {
    return _prefs.setInt(
      PrefsKeys.settingsUpdated,
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  int? loadSettingsUpdatedMs() {
    final raw = _prefs.get(PrefsKeys.settingsUpdated);
    return raw is int ? raw : null;
  }

  /// Null until the person answers the analytics consent prompt.
  bool? loadAnalyticsConsent() {
    final raw = _prefs.get(PrefsKeys.analyticsConsent);
    return raw is bool ? raw : null;
  }

  Future<void> saveAnalyticsConsent(bool shared) async {
    await _prefs.setBool(PrefsKeys.analyticsConsent, shared);
    await _touchSettings();
  }

  ReminderSettings loadReminderSettings() {
    final rawEnabled = _prefs.get(PrefsKeys.remindersEnabled);
    final rawMinute = _prefs.get(PrefsKeys.remindersMinuteOfDay);
    return ReminderSettings(
      enabled: rawEnabled is bool && rawEnabled,
      minuteOfDay: rawMinute is int
          ? ReminderSettings.clampMinuteOfDay(rawMinute)
          : defaultReminderMinuteOfDay,
    );
  }

  Future<void> saveReminderSettings(ReminderSettings settings) async {
    await _prefs.setBool(PrefsKeys.remindersEnabled, settings.enabled);
    await _prefs.setInt(PrefsKeys.remindersMinuteOfDay, settings.minuteOfDay);
    await _touchSettings();
  }

  /// Pseudonymous identity, generated once and never derived from an account.
  String analyticsDistinctId() {
    final raw = _prefs.get(PrefsKeys.analyticsDistinctId);
    if (raw is String && raw.trim().isNotEmpty) return raw;
    final generated = _uuidV4();
    unawaited(_prefs.setString(PrefsKeys.analyticsDistinctId, generated));
    return generated;
  }

  static String _uuidV4() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = [
      for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0'),
    ].join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }

  Map<String, Object?> exportProfile() {
    final prefs = load();
    return {
      'level': prefs.level.id,
      'interests': prefs.interests,
      'onboardingCompleted': prefs.onboardingCompleted,
      'themeMode': _themeModeId(prefs.themeMode),
      'readingMode': loadReadingMode().id,
      'audioSpeed': loadAudioSpeed(),
    };
  }

  /// Applies a remote profile without bumping the local edit timestamp.
  Future<void> applyProfile(
    Map<String, Object?> payload,
    int updatedAtMs,
  ) async {
    final rawLevel = payload['level'];
    final rawInterests = payload['interests'];
    final rawCompleted = payload['onboardingCompleted'];
    final rawTheme = payload['themeMode'];
    final rawReadingMode = payload['readingMode'];
    final rawSpeed = payload['audioSpeed'];

    final level = UserLevel.fromId(rawLevel is String ? rawLevel : null);
    final interests = rawInterests is List
        ? rawInterests.whereType<String>().toList(growable: false)
        : const <String>[];
    final onboardingCompleted = rawCompleted is bool ? rawCompleted : false;
    final themeMode = _themeModeFromId(rawTheme is String ? rawTheme : null);
    final readingMode = ReadingMode.fromId(
      rawReadingMode is String ? rawReadingMode : null,
    );
    final speed =
        rawSpeed is num && audioSpeedOptions.contains(rawSpeed.toDouble())
        ? rawSpeed.toDouble()
        : 1.0;

    await _prefs.setString(PrefsKeys.userLevel, level.id);
    await _prefs.setStringList(PrefsKeys.userInterests, interests);
    await _prefs.setBool(PrefsKeys.onboardingCompleted, onboardingCompleted);
    await _prefs.setString(PrefsKeys.themeMode, _themeModeId(themeMode));
    await _prefs.setString(PrefsKeys.readingMode, readingMode.id);
    await _prefs.setDouble(PrefsKeys.audioSpeed, speed);
    await _prefs.setInt(PrefsKeys.settingsUpdated, updatedAtMs);
  }

  String? loadActiveBookId() {
    final raw = _prefs.getString(PrefsKeys.programActiveBook);
    return raw == null || raw.trim().isEmpty ? null : raw;
  }

  Future<void> saveActiveBookId(String? bookId) {
    if (bookId == null || bookId.trim().isEmpty) {
      return _prefs.remove(PrefsKeys.programActiveBook);
    }
    return _prefs.setString(PrefsKeys.programActiveBook, bookId);
  }

  int loadSyncCursor() {
    final raw = _prefs.get(PrefsKeys.syncCursor);
    return raw is int && raw >= 0 ? raw : 0;
  }

  Future<void> saveSyncCursor(int revision) {
    return _prefs.setInt(PrefsKeys.syncCursor, revision);
  }

  DateTime? loadLastSyncAt() {
    final raw = _prefs.get(PrefsKeys.syncLastAt);
    return raw is int ? DateTime.fromMillisecondsSinceEpoch(raw) : null;
  }

  Future<void> saveLastSyncAt(DateTime at) {
    return _prefs.setInt(PrefsKeys.syncLastAt, at.millisecondsSinceEpoch);
  }

  static ThemeMode _themeModeFromId(String? id) => switch (id) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };

  static String _themeModeId(ThemeMode mode) => switch (mode) {
    ThemeMode.light => 'light',
    ThemeMode.dark => 'dark',
    ThemeMode.system => 'system',
  };
}
