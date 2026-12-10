import 'package:flutter/foundation.dart';

/// Tunables for [FeedbackSystem]. Persist later via objectives/settings store.
class FeedbackSettings extends ChangeNotifier {
  bool masterEnabled = true;
  bool sfxEnabled = true;

  /// Background music, separate from sound effects.
  bool musicEnabled = true;

  /// 0..1; even at full, music sits under the sound effects.
  double musicVolume = 0.5;

  /// 0..1 master gain applied after per-intent gain.
  double masterVolume = 0.7;

  /// Soft intents (keyword hover) sit lower so they never dominate.
  double softVolume = 0.2;
  double actionVolume = 0.55;
  double rewardVolume = 0.62;

  /// Moves, captures, check, results.
  double gameVolume = 0.6;

  /// Min gap between soft sounds (ms).
  int softThrottleMs = 140;

  bool get audible => masterEnabled && sfxEnabled;

  void toggleMute() => update(sfxEnabled: !sfxEnabled);

  void toggleMusic() => update(musicEnabled: !musicEnabled);

  void update({
    bool? masterEnabled,
    bool? sfxEnabled,
    bool? musicEnabled,
    double? musicVolume,
    double? masterVolume,
    double? softVolume,
    double? actionVolume,
    double? rewardVolume,
    double? gameVolume,
    int? softThrottleMs,
  }) {
    this.masterEnabled = masterEnabled ?? this.masterEnabled;
    this.sfxEnabled = sfxEnabled ?? this.sfxEnabled;
    this.musicEnabled = musicEnabled ?? this.musicEnabled;
    this.musicVolume = musicVolume ?? this.musicVolume;
    this.masterVolume = masterVolume ?? this.masterVolume;
    this.softVolume = softVolume ?? this.softVolume;
    this.actionVolume = actionVolume ?? this.actionVolume;
    this.rewardVolume = rewardVolume ?? this.rewardVolume;
    this.gameVolume = gameVolume ?? this.gameVolume;
    this.softThrottleMs = softThrottleMs ?? this.softThrottleMs;
    notifyListeners();
  }
}
