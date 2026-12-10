import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:chessx/objectives/models.dart';

/// Durable preferences + last game harness state across sessions.
class ObjectivesStore {
  static const _fileName = 'objectives_store.json';

  bool questsEnabled = true;
  PlayerStance preferredStance = PlayerStance.undecided;
  PositionCharacter? lastPositionCharacter;
  Map<String, QuestState> questHistory = {};
  String? lastGameId;

  Future<void> load() async {
    try {
      final file = await _file();
      if (!await file.exists()) return;
      final map = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      questsEnabled = map['questsEnabled'] as bool? ?? true;
      final stance = map['preferredStance'] as String?;
      if (stance != null) {
        preferredStance = PlayerStance.values.firstWhere(
          (s) => s.name == stance,
          orElse: () => PlayerStance.undecided,
        );
      }
      final char = map['lastPositionCharacter'] as String?;
      if (char != null) {
        lastPositionCharacter = PositionCharacter.values.firstWhere(
          (c) => c.name == char,
          orElse: () => PositionCharacter.unknown,
        );
      }
      lastGameId = map['lastGameId'] as String?;
      final hist = map['questHistory'] as Map<String, dynamic>? ?? {};
      questHistory = hist.map(
        (k, v) => MapEntry(k, QuestState.fromJson(v as Map<String, dynamic>)),
      );
    } catch (_) {
      // Corrupt store — keep defaults.
    }
  }

  Future<void> save() async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final map = {
      'questsEnabled': questsEnabled,
      'preferredStance': preferredStance.name,
      if (lastPositionCharacter != null)
        'lastPositionCharacter': lastPositionCharacter!.name,
      if (lastGameId != null) 'lastGameId': lastGameId,
      'questHistory': questHistory.map((k, v) => MapEntry(k, v.toJson())),
    };
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert(map));
  }

  Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File(p.join(dir.path, 'chessx', _fileName));
  }
}
