import 'package:flutter_test/flutter_test.dart';

/// Mirrors the bridge scrape heuristic for move-list tokens.
List<String> parseMoveTokens(String html) {
  final matches = RegExp(
    r'<(?:kwdb|san|move|span)[^>]*>([^<]+)</(?:kwdb|san|move|span)>',
    caseSensitive: false,
  ).allMatches(html);
  return matches
      .map((m) => m.group(1)!.trim())
      .where((s) => s.isNotEmpty && !RegExp(r'^\d+\.?$').hasMatch(s))
      .toList();
}

void main() {
  test('parses lichess-like move list fixture', () {
    const html = '''
      <l4x>
        <kwdb>e4</kwdb>
        <kwdb>c5</kwdb>
        <kwdb>Nf3</kwdb>
        <kwdb>d6</kwdb>
      </l4x>
    ''';
    expect(parseMoveTokens(html), ['e4', 'c5', 'Nf3', 'd6']);
  });
}
