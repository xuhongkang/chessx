import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:chessx/automation/adapters/platform_adapter.dart';
import 'package:chessx/game/app_controller.dart';
import 'package:chessx/ui/arcade/px_button.dart';
import 'package:chessx/ui/arcade/px_controls.dart';
import 'package:chessx/ui/arcade/px_icons.dart';
import 'package:chessx/ui/arcade/px_panel.dart';
import 'package:chessx/ui/arcade/px_pressable.dart';
import 'package:chessx/ui/arcade/px_scaffold.dart';
import 'package:chessx/ui/theme/app_colors.dart';
import 'package:chessx/ui/theme/app_type.dart';

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _obscure = true;
  bool _remember = true;
  bool _loadingCached = true;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _loadCached();
  }

  Future<void> _loadCached() async {
    final controller = ref.read(appControllerProvider);
    final cached = await controller.cachedCredentials();
    if (cached != null) {
      _userCtrl.text = cached.username;
      _passCtrl.text = cached.password;
    }
    if (mounted) setState(() => _loadingCached = false);
  }

  @override
  void dispose() {
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final user = _userCtrl.text.trim();
    final pass = _passCtrl.text;
    if (user.isEmpty || pass.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter username and password')),
      );
      return;
    }

    setState(() => _submitting = true);
    final controller = ref.read(appControllerProvider);

    try {
      var session = controller.session;
      if (session == null && controller.platform != null) {
        await controller.selectPlatform(controller.platform!);
        session = controller.session;
      }
      if (session == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Select a platform first')),
        );
        context.go('/');
        return;
      }

      // Always advance into the app; site automation continues in background.
      session.enterLobbyLocally(user);

      // Credential persistence must not block Continue (keychain entitlement issues).
      try {
        if (_remember) {
          await controller.saveCredentials(user, pass);
        } else {
          await controller.clearCredentials();
        }
      } catch (e) {
        debugPrint('Credential persist skipped: $e');
      }

      // Kick off DOM login without blocking navigation.
      // ignore: unawaited_futures
      session.authenticateInBackground(user, pass);

      if (!mounted) return;
      context.go('/lobby');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Continue failed: $e')));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(appControllerProvider);
    final platformName = controller.platform?.displayName ?? 'Platform';

    return PxScaffold(
      top: PxTopBar(
        title: 'Sign in',
        onBack: _submitting ? null : () => context.go('/'),
      ),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: _loadingCached
                ? PxBlink(
                    child: Text(
                      'LOADING...',
                      textAlign: TextAlign.center,
                      style: AppType.display(size: 16, color: AppColors.accent),
                    ),
                  )
                : PxPanel(
                    title: 'Player 1 · $platformName',
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        PxTextField(
                          controller: _userCtrl,
                          label: 'Username',
                          enabled: !_submitting,
                          autofocus: _userCtrl.text.isEmpty,
                          autofillHints: const [AutofillHints.username],
                          textInputAction: TextInputAction.next,
                          onSubmitted: (_) =>
                              FocusScope.of(context).nextFocus(),
                        ),
                        const SizedBox(height: 16),
                        PxTextField(
                          controller: _passCtrl,
                          label: 'Password',
                          enabled: !_submitting,
                          obscureText: _obscure,
                          autofillHints: const [AutofillHints.password],
                          onSubmitted: (_) => _submit(),
                          suffix: Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: PxPressable(
                              tooltip: _obscure ? 'Show' : 'Hide',
                              onPressed: () =>
                                  setState(() => _obscure = !_obscure),
                              builder: (context, s) => Padding(
                                padding: const EdgeInsets.all(8),
                                child: PxIcon(
                                  _obscure ? PxIcons.eye : PxIcons.eyeOff,
                                  size: 16,
                                  color: s.active
                                      ? AppColors.accent
                                      : AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        PxToggle(
                          value: _remember,
                          enabled: !_submitting,
                          label: 'Remember on this device',
                          onChanged: (v) => setState(() => _remember = v),
                        ),
                        const SizedBox(height: 20),
                        PxButton(
                          title: _submitting ? 'Working...' : 'Continue',
                          primary: true,
                          enabled: !_submitting,
                          onPressed: _submit,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Continues into ChessX immediately. Site session sync runs in the background.',
                          textAlign: TextAlign.center,
                          style: AppType.bodySecondary(size: AppType.minBody),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
