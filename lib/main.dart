import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:chessx/app_router.dart';
import 'package:chessx/coach/agnes_key_store.dart';
import 'package:chessx/game/app_controller.dart';
import 'package:chessx/history/famous_dialogue.dart';
import 'package:chessx/history/game_history.dart';
import 'package:chessx/history/share_links.dart';
import 'package:chessx/ui/feedback/feedback_system.dart';
import 'package:chessx/ui/feedback/music_system.dart';
import 'package:chessx/openings/book_stars.dart';
import 'package:chessx/practice/practice_progress.dart';
import 'package:chessx/ui/settings/app_settings.dart';
import 'package:chessx/ui/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  final container = ProviderContainer();
  await container.read(appControllerProvider).bootstrap();
  await AppSettings.instance.load();
  await PracticeProgress.instance.load();
  unawaited(AgnesKeyStore.instance.load());
  await BookStars.instance.load();
  await GameHistory.instance.load();
  unawaited(FamousDialogue.instance.load());
  // ignore: unawaited_futures
  FeedbackSystem.instance.preload();

  runApp(
    UncontrolledProviderScope(container: container, child: const ChessXApp()),
  );
  final router = container.read(appRouterProvider);
  unawaited(listenForShareLinks(router));
  void cueMusic() => unawaited(
    MusicSystem.instance.cue(
      MusicTrack.forPath(router.routerDelegate.currentConfiguration.uri.path),
    ),
  );
  router.routerDelegate.addListener(cueMusic);
  cueMusic();
}

class ChessXApp extends ConsumerWidget {
  const ChessXApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    return MaterialApp.router(
      title: 'ChessX',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      routerConfig: router,
    );
  }
}
