import 'dart:convert';

import 'package:flutter/services.dart';

class TimeControlOption {
  const TimeControlOption({
    required this.id,
    required this.label,
    required this.minutes,
    required this.increment,
    required this.category,
  });

  final String id;
  final String label;
  final int minutes;
  final int increment;
  final String category;

  factory TimeControlOption.fromJson(Map<String, dynamic> json) {
    return TimeControlOption(
      id: json['id'] as String,
      label: json['label'] as String,
      minutes: json['minutes'] as int,
      increment: json['increment'] as int,
      category: json['category'] as String? ?? 'blitz',
    );
  }
}

class SelectorPack {
  SelectorPack({
    required this.version,
    required this.platform,
    required this.baseUrl,
    required this.loginUrl,
    required this.lobbyUrl,
    required this.selectors,
    required this.timeControls,
  });

  final int version;
  final String platform;
  final String baseUrl;
  final String loginUrl;
  final String lobbyUrl;
  final Map<String, String> selectors;
  final List<TimeControlOption> timeControls;

  String? operator [](String key) => selectors[key];

  factory SelectorPack.fromJson(Map<String, dynamic> json) {
    final rawSelectors = (json['selectors'] as Map<String, dynamic>?) ?? {};
    final rawTc = (json['timeControls'] as List<dynamic>?) ?? [];
    return SelectorPack(
      version: json['version'] as int? ?? 1,
      platform: json['platform'] as String,
      baseUrl: json['baseUrl'] as String,
      loginUrl: json['loginUrl'] as String,
      lobbyUrl: json['lobbyUrl'] as String,
      selectors: rawSelectors.map((k, v) => MapEntry(k, v.toString())),
      timeControls: rawTc
          .map((e) => TimeControlOption.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  static Future<SelectorPack> load(String platform) async {
    final asset = platform == 'chesscom'
        ? 'assets/selectors/chesscom.json'
        : 'assets/selectors/lichess.json';
    final raw = await rootBundle.loadString(asset);
    return SelectorPack.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }
}
