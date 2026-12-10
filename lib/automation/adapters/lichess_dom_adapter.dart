import 'package:chessx/automation/adapters/dom_adapter_base.dart';
import 'package:chessx/automation/adapters/platform_adapter.dart';
import 'package:chessx/automation/bridge/webview_bridge.dart';
import 'package:chessx/automation/selectors/selector_pack.dart';

class LichessDomAdapter extends DomAdapterBase {
  LichessDomAdapter({required super.bridge, required super.pack});

  @override
  ChessPlatform get platform => ChessPlatform.lichess;

  static Future<LichessDomAdapter> create(WebViewBridge bridge) async {
    final pack = await SelectorPack.load('lichess');
    return LichessDomAdapter(bridge: bridge, pack: pack);
  }

  @override
  Future<void> seek(TimeControlOption tc) async {
    await attach();
    for (var attempt = 0; attempt < 2; attempt++) {
      await bridge.loadUrl(pack.lobbyUrl);
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      await bridge.injectBridge();
      await bridge.setSelectors(pack.selectors);
      if (await bridge.call('isLoggedIn') != true) {
        emit(
          const AdapterErrorEvent(
            code: 'not_logged_in',
            message: 'Lichess is signed out. Sign in again to play online.',
          ),
        );
        return;
      }
      final result = await bridge.call('startSeek', [
        {
          'id': tc.id,
          'label': tc.label,
          'minutes': tc.minutes,
          'increment': tc.increment,
        },
      ]);
      if (result is Map && (result['ok'] == true || result['ok'] == 'true')) {
        emit(const SearchingEvent());
        return;
      }
    }
    emit(
      AdapterErrorEvent(
        code: 'time_control_missing',
        message: 'Time control button not found: ${tc.id}',
      ),
    );
  }
}
