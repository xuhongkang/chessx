import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chessx/automation/adapters/platform_adapter.dart';
import 'package:chessx/game/credential_store.dart';
import 'package:chessx/game/secret_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('old separate items move into one and are removed', () async {
    FlutterSecureStorage.setMockInitialValues({
      'chessx.lichess.username': 'magnus',
      'chessx.lichess.password': 'pw',
      'chessx.agnes.apiKey': 'sk-1',
    });
    final storage = const FlutterSecureStorage();
    final creds = CredentialStore(secrets: SecretStore(storage: storage));

    final got = await creds.load(ChessPlatform.lichess);
    expect(got?.username, 'magnus');
    expect(got?.password, 'pw');
    expect(await creds.load(ChessPlatform.chesscom), isNull);

    final all = await storage.readAll();
    expect(all.keys, ['chessx.secrets']);
  });

  test('platforms and the AI key share the item without clobbering', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final storage = const FlutterSecureStorage();
    final secrets = SecretStore(storage: storage);
    final creds = CredentialStore(secrets: secrets);

    await creds.save(
      ChessPlatform.lichess,
      const StoredCredentials(username: 'a', password: '1'),
    );
    await creds.save(
      ChessPlatform.chesscom,
      const StoredCredentials(username: 'b', password: '2'),
    );
    await secrets.write('agnes.apiKey', 'sk-2');
    await creds.clear(ChessPlatform.lichess);

    final fresh = CredentialStore(secrets: SecretStore(storage: storage));
    expect(await fresh.load(ChessPlatform.lichess), isNull);
    expect((await fresh.load(ChessPlatform.chesscom))?.username, 'b');
    expect(await SecretStore(storage: storage).read('agnes.apiKey'), 'sk-2');
    expect((await storage.readAll()).length, 1);
  });
}
