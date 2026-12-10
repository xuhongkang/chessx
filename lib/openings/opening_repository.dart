import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import 'package:chessx/objectives/models.dart';

/// Bump when [assets/openings/eco.json] or tags overlay changes so installs re-seed.
const int kOpeningsAssetVersion = 3;

class OpeningCard {
  const OpeningCard({
    required this.eco,
    required this.name,
    required this.moveSan,
    required this.uci,
    this.tags = const [],
    this.trap,
    this.path = '',
    this.starred = false,
  });

  final String eco;
  final String name;
  final String moveSan;
  final String uci;
  final List<OpeningTag> tags;
  final OpeningTrap? trap;

  /// Space-joined UCI path of the position after this move (star key).
  final String path;
  final bool starred;

  bool get isTrap => trap != null;
}

class OpeningLine {
  const OpeningLine({
    required this.eco,
    required this.name,
    required this.moves,
    required this.uci,
    this.tags = const [],
    this.trap,
  });

  final String eco;
  final String name;
  final List<String> moves;
  final List<String> uci;
  final List<OpeningTag> tags;
  final OpeningTrap? trap;
}

class _OverlayEntry {
  const _OverlayEntry({required this.tags, this.trap});
  final List<OpeningTag> tags;
  final OpeningTrap? trap;
}

class OpeningRepository {
  Database? _db;
  List<OpeningLine> _lines = [];

  /// Named book lines through each path: how much theory sits under a
  /// move, used as the popularity fallback.
  Map<String, int> _depthWeight = {};

  /// Curated move shares for the busiest early positions
  /// (assets/openings/popularity.json). Never shown to the player.
  Map<String, Map<String, int>> _prior = {};

  /// UCI path ("e2e4 e7e5 …") → overlay metadata.
  Map<String, _OverlayEntry> _overlay = {};

  /// UCI path → generated plan tags for every book position.
  Map<String, PlanInfo> _plans = {};

  /// Every named book line (for browsing).
  List<OpeningLine> get lines => List.unmodifiable(_lines);

  /// Named lines whose name (or ECO code) contains every word of [query],
  /// shortest first so the main line of a family leads.
  List<OpeningLine> search(String query, {int limit = 30}) {
    final words = query
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return const [];
    final hits = _lines.where((l) {
      final hay = '${l.name} ${l.eco}'.toLowerCase();
      return words.every(hay.contains);
    }).toList()..sort((a, b) => a.uci.length.compareTo(b.uci.length));
    return hits.take(limit).toList();
  }

  Future<void> init() async {
    await _loadOverlay();
    await loadPlans();

    final dir = await getApplicationDocumentsDirectory();
    final dbPath = p.join(dir.path, 'chessx_openings.db');
    _db = await openDatabase(
      dbPath,
      version: 3,
      onCreate: (db, version) async {
        await _createSchema(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        await db.execute('DROP TABLE IF EXISTS openings');
        await db.execute('DROP TABLE IF EXISTS meta');
        await _createSchema(db);
      },
    );

    final seededVersion =
        Sqflite.firstIntValue(
          await _db!.rawQuery(
            "SELECT CAST(value AS INTEGER) FROM meta WHERE key = 'asset_version'",
          ),
        ) ??
        0;
    final count =
        Sqflite.firstIntValue(
          await _db!.rawQuery('SELECT COUNT(*) FROM openings'),
        ) ??
        0;

    if (count == 0 || seededVersion != kOpeningsAssetVersion) {
      await _db!.delete('openings');
      await _seedFromAsset();
      await _db!.insert('meta', {
        'key': 'asset_version',
        'value': '$kOpeningsAssetVersion',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await _loadCache();
    await _loadPopularity();
  }

  Future<void> _createSchema(Database db) async {
    await db.execute('''
      CREATE TABLE openings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        eco TEXT NOT NULL,
        name TEXT NOT NULL,
        moves_json TEXT NOT NULL,
        uci_json TEXT NOT NULL,
        depth INTEGER NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX idx_openings_depth ON openings(depth)');
    await db.execute('''
      CREATE TABLE meta (
        key TEXT PRIMARY KEY NOT NULL,
        value TEXT NOT NULL
      )
    ''');
  }

  Future<void> _loadOverlay() async {
    try {
      final raw = await rootBundle.loadString(
        'assets/openings/tags_overlay.json',
      );
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final entries = <String, _OverlayEntry>{};
      for (final e in map.entries) {
        final body = e.value as Map<String, dynamic>;
        final tags = <OpeningTag>[
          for (final t in (body['tags'] as List<dynamic>? ?? const []))
            if (OpeningTag.tryParse(t.toString()) != null)
              OpeningTag.tryParse(t.toString())!,
        ];
        OpeningTrap? trap;
        final trapJson = body['trap'];
        if (trapJson is Map<String, dynamic>) {
          trap = OpeningTrap.fromJson(trapJson);
        }
        entries[_normalizePath(e.key)] = _OverlayEntry(tags: tags, trap: trap);
      }
      _overlay = entries;
    } catch (_) {
      _overlay = {};
    }
  }

  /// Loads assets/openings/opening_plans.json. Safe to call alone (tests).
  Future<void> loadPlans() async {
    try {
      final raw = await rootBundle.loadString(
        'assets/openings/opening_plans.json',
      );
      final map = jsonDecode(raw) as Map<String, dynamic>;
      _plans = {
        for (final e in map.entries)
          e.key: _parsePlan(e.value as List<dynamic>),
      };
    } catch (_) {
      _plans = {};
    }
  }

  static PlanInfo _parsePlan(List<dynamic> v) => PlanInfo(
    white: OpeningPlan.tryParse(v[0] as String) ?? OpeningPlan.center,
    black: OpeningPlan.tryParse(v[1] as String) ?? OpeningPlan.center,
    structure: v[2] as String,
    why: v[3] as String,
    tags: [for (final t in v.skip(4)) ?OpeningTag.tryParse(t as String)],
  );

  /// Plan of the deepest book position along [uci] (null before move 1 or
  /// when nothing along the path is in the book).
  PlanInfo? planFor(List<String> uci) {
    for (var n = uci.length; n > 0; n--) {
      final hit = _plans[uci.sublist(0, n).join(' ')];
      if (hit != null) return hit;
    }
    return null;
  }

  /// Plan the position would have after playing [nextUci].
  PlanInfo? planAfter(List<String> uci, String nextUci) =>
      planFor([...uci, nextUci]);

  String _normalizePath(String path) =>
      path.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).join(' ');

  _OverlayEntry? _resolveOverlay(List<String> uci) {
    // Longest matching prefix wins (switch points override parents).
    _OverlayEntry? best;
    var bestLen = -1;
    for (final e in _overlay.entries) {
      final parts = e.key.isEmpty ? <String>[] : e.key.split(' ');
      if (parts.length > uci.length) continue;
      var match = true;
      for (var i = 0; i < parts.length; i++) {
        if (parts[i] != uci[i]) {
          match = false;
          break;
        }
      }
      if (!match) continue;
      if (parts.length >= bestLen) {
        bestLen = parts.length;
        best = e.value;
      }
    }
    return best;
  }

  List<OpeningTag> tagsFor(List<String> uci) =>
      {...?planFor(uci)?.tags, ...?_resolveOverlay(uci)?.tags}.toList();

  OpeningTrap? trapFor(List<String> uci) => _resolveOverlay(uci)?.trap;

  /// Trap on a continuation one ply deeper than [uci], if any.
  OpeningTrap? trapAmongNext(List<String> uci) {
    for (final line in _lines) {
      if (line.uci.length != uci.length + 1) continue;
      var match = true;
      for (var i = 0; i < uci.length; i++) {
        if (line.uci[i] != uci[i]) {
          match = false;
          break;
        }
      }
      if (!match) continue;
      final trap = line.trap ?? _resolveOverlay(line.uci)?.trap;
      if (trap != null) return trap;
    }
    return null;
  }

  /// Loads book, overlay and plans straight from the bundled JSON, without
  /// SQLite (unit and widget tests).
  @visibleForTesting
  Future<void> initFromAssets() async {
    await _loadOverlay();
    await loadPlans();
    await _loadPopularity();
    final raw = await rootBundle.loadString('assets/openings/eco.json');
    _lines =
        [
          for (final item in jsonDecode(raw) as List<dynamic>)
            if (item case final Map<String, dynamic> map)
              _lineFrom(
                map['eco'] as String,
                map['name'] as String,
                [for (final m in map['moves'] as List<dynamic>) m.toString()],
                [for (final u in map['uci'] as List<dynamic>) u.toString()],
              ),
        ]..sort((a, b) {
          final d = a.uci.length.compareTo(b.uci.length);
          return d != 0 ? d : a.name.compareTo(b.name);
        });
    _indexWeights();
  }

  OpeningLine _lineFrom(
    String eco,
    String name,
    List<String> moves,
    List<String> uci,
  ) {
    final overlay = _resolveOverlay(uci);
    return OpeningLine(
      eco: eco,
      name: name,
      moves: moves,
      uci: uci,
      tags: overlay?.tags ?? const [],
      trap: overlay?.trap,
    );
  }

  Future<void> _seedFromAsset() async {
    final raw = await rootBundle.loadString('assets/openings/eco.json');
    final list = jsonDecode(raw) as List<dynamic>;
    final batch = _db!.batch();
    for (final item in list) {
      final map = item as Map<String, dynamic>;
      final moves = (map['moves'] as List<dynamic>)
          .map((e) => e.toString())
          .toList();
      final uci = (map['uci'] as List<dynamic>)
          .map((e) => e.toString())
          .toList();
      batch.insert('openings', {
        'eco': map['eco'],
        'name': map['name'],
        'moves_json': jsonEncode(moves),
        'uci_json': jsonEncode(uci),
        'depth': uci.length,
      });
    }
    await batch.commit(noResult: true);
  }

  Future<void> _loadCache() async {
    final rows = await _db!.query('openings', orderBy: 'depth ASC, name ASC');
    _lines = [
      for (final r in rows)
        _lineFrom(
          r['eco'] as String,
          r['name'] as String,
          [
            for (final m in jsonDecode(r['moves_json'] as String) as List)
              m.toString(),
          ],
          [
            for (final u in jsonDecode(r['uci_json'] as String) as List)
              u.toString(),
          ],
        ),
    ];
    _indexWeights();
  }

  /// Returns next-move cards that continue recognized opening-book lines.
  /// Book continuations, most popular first; [starred] paths jump the queue.
  List<OpeningCard> nextMoves(
    List<String> currentUci, {
    Set<String> starred = const {},
  }) {
    final depth = currentUci.length;
    final position = currentUci.join(' ');
    final seen = <String>{};
    final cards = <OpeningCard>[];

    for (final line in _lines) {
      if (line.uci.length <= depth) continue;
      var matches = true;
      for (var i = 0; i < depth; i++) {
        if (line.uci[i] != currentUci[i]) {
          matches = false;
          break;
        }
      }
      if (!matches) continue;
      final nextUci = line.uci[depth];
      if (!seen.add(nextUci)) continue;
      final nextSan = depth < line.moves.length ? line.moves[depth] : nextUci;
      final path = [...currentUci, nextUci];
      final key = path.join(' ');
      final overlay = _resolveOverlay(path);
      cards.add(
        OpeningCard(
          eco: line.eco,
          name: line.name,
          moveSan: nextSan,
          uci: nextUci,
          tags: overlay?.tags ?? line.tags,
          trap:
              overlay?.trap ??
              (line.uci.length == path.length ? line.trap : null),
          path: key,
          starred: starred.contains(key),
        ),
      );
    }
    int rank(OpeningCard a, OpeningCard b) {
      if (a.starred != b.starred) return a.starred ? -1 : 1;
      final (pa, da) = _popularity(position, a.uci);
      final (pb, db) = _popularity(position, b.uci);
      if (pa != pb) return pb.compareTo(pa);
      return db.compareTo(da);
    }

    cards.sort(rank);
    return cards;
  }

  Future<void> _loadPopularity() async {
    try {
      final raw = await rootBundle.loadString(
        'assets/openings/popularity.json',
      );
      _prior = {
        for (final e in (jsonDecode(raw) as Map<String, dynamic>).entries)
          e.key: {
            for (final m in (e.value as Map<String, dynamic>).entries)
              m.key: (m.value as num).toInt(),
          },
      };
    } catch (_) {
      _prior = {};
    }
  }

  void _indexWeights() {
    final w = <String, int>{};
    for (final line in _lines) {
      var key = '';
      for (final u in line.uci) {
        key = key.isEmpty ? u : '$key $u';
        w[key] = (w[key] ?? 0) + 1;
      }
    }
    _depthWeight = w;
  }

  /// Sort key for a book move from [position]: curated share first, then
  /// the amount of theory under it.
  (int, int) _popularity(String position, String move) {
    final path = position.isEmpty ? move : '$position $move';
    return (_prior[position]?[move] ?? 0, _depthWeight[path] ?? 0);
  }

  /// Deepest named book position the game passed through.
  OpeningLine? deepestLine(List<String> uci) {
    OpeningLine? best;
    for (final line in _lines) {
      if (line.uci.isEmpty || line.uci.length > uci.length) continue;
      if (best != null && line.uci.length <= best.uci.length) continue;
      var matches = true;
      for (var i = 0; i < line.uci.length; i++) {
        if (line.uci[i] != uci[i]) {
          matches = false;
          break;
        }
      }
      if (matches) best = line;
    }
    return best;
  }

  OpeningLine? currentLine(List<String> currentUci) {
    OpeningLine? best;
    for (final line in _lines) {
      if (line.uci.length < currentUci.length) continue;
      var matches = true;
      for (var i = 0; i < currentUci.length; i++) {
        if (line.uci[i] != currentUci[i]) {
          matches = false;
          break;
        }
      }
      if (!matches) continue;
      if (best == null || line.uci.length < best.uci.length) {
        if (line.uci.length == currentUci.length) {
          final overlay = _resolveOverlay(currentUci);
          return OpeningLine(
            eco: line.eco,
            name: line.name,
            moves: line.moves,
            uci: line.uci,
            tags: overlay?.tags ?? line.tags,
            trap: overlay?.trap ?? line.trap,
          );
        }
        best = line;
      }
    }
    if (best == null) return null;
    final overlay = _resolveOverlay(currentUci);
    return OpeningLine(
      eco: best.eco,
      name: best.name,
      moves: best.moves,
      uci: best.uci,
      tags: overlay?.tags ?? best.tags,
      trap: overlay?.trap ?? best.trap,
    );
  }
}
