import 'package:chessx/openings/opening_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late OpeningRepository repo;

  setUpAll(() async {
    repo = OpeningRepository();
    await repo.initFromAssets();
  });

  List<String> top(List<String> uci, {Set<String> starred = const {}}) =>
      repo.nextMoves(uci, starred: starred).take(3).map((c) => c.uci).toList();

  test('mainlines come first, sidelines sink', () {
    expect(top([]), ['e2e4', 'd2d4', 'g1f3']);
    expect(top(['e2e4', 'e7e5']).first, 'g1f3');
    expect(top(['e2e4', 'e7e5', 'g1f3', 'b8c6']).take(2), ['f1b5', 'f1c4']);
    final afterE5 = repo.nextMoves(['e2e4', 'e7e5']).map((c) => c.uci).toList();
    expect(afterE5.indexOf('d1h5'), greaterThan(afterE5.indexOf('f1c4')));
  });

  test('a starred move jumps to the top', () {
    final cards = repo.nextMoves(['e2e4', 'e7e5'], starred: {'e2e4 e7e5 d1h5'});
    expect(cards.first.uci, 'd1h5');
    expect(cards.first.starred, isTrue);
    expect(cards.first.path, 'e2e4 e7e5 d1h5');
  });
}
