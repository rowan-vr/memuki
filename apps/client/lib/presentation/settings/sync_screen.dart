import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:logging/logging.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../sync/oauth.dart';
import '../../sync/proto/memuki/sync/v1/accounts.pb.dart';
import '../../sync/sync_account.dart';
import '../components/animations.dart';
import '../components/buttons.dart';
import '../components/icons.dart';
import '../components/notice.dart';
import '../components/panel.dart';
import '../components/screen.dart';
import '../components/text_input.dart';
import '../theme/app_theme.dart';
import '../theme/spacing.dart';
import 'sync_account_sections.dart';

final _log = Logger('sync.screen');

/// Signs this device in to a sync server, or shows the account it is signed
/// in to with a way to sign out.
class SyncScreen extends ConsumerStatefulWidget {
  const SyncScreen({super.key});

  @override
  ConsumerState<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends ConsumerState<SyncScreen> {
  late final TextEditingController _server;
  AuthMethods? _methods;
  // Whether passkeys go through the system sheet, which can't offer a new
  // account itself.
  bool _systemPasskeys = false;
  String? _error;
  bool _busy = false;
  bool _editServer = false;

  @override
  void initState() {
    super.initState();
    _server = TextEditingController(
      text: '${ref.read(syncAccountProvider.notifier).server}',
    );
    // _load reads localizations, which are not available until after initState.
    if (ref.read(syncAccountProvider) == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    }
  }

  @override
  void dispose() {
    _server.dispose();
    super.dispose();
  }

  Uri? get _serverUri {
    final text = _server.text.trim();
    final uri = Uri.tryParse(text.contains('://') ? text : 'https://$text');
    return uri == null || uri.host.isEmpty ? null : uri;
  }

  Future<void> _run(Future<void> Function() action, String failure) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on SignInCancelled catch (e) {
      // Cancelled here, or the browser came back without signing in.
      _log.info('sign-in cancelled: ${e.reason}');
    } on Exception catch (e) {
      _log.warning('sync action failed', e);
      if (mounted) setState(() => _error = failure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load() {
    final l10n = AppLocalizations.of(context);
    setState(() => _methods = null);
    return _run(() async {
      final uri = _serverUri;
      if (uri == null) throw const FormatException('not a server address');
      final methods = await ref.read(syncAccountProvider.notifier).methods(uri);
      final system = await systemPasskeysFor(methods);
      if (mounted) {
        setState(() {
          _methods = methods;
          _systemPasskeys = system;
        });
      }
    }, l10n.syncServerUnreachable);
  }

  Future<void> _signIn(AuthProvider provider) => _run(
    () => ref.read(syncAccountProvider.notifier).signIn(_serverUri!, provider),
    AppLocalizations.of(context).syncSignInFailed,
  );

  Future<void> _signInWithPasskey({bool create = false}) => _run(
    () => ref
        .read(syncAccountProvider.notifier)
        .signInWithPasskey(_serverUri!, create: create),
    AppLocalizations.of(context).syncSignInFailed,
  );

  Future<void> _signOut() async {
    final l10n = AppLocalizations.of(context);
    await _run(
      () => ref.read(syncAccountProvider.notifier).signOut(),
      l10n.syncSignInFailed,
    );
    if (!mounted) return;
    showNotice(context, l10n.syncSignedOut);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final account = ref.watch(syncAccountProvider);
    final method = account?.method == passkeyMethod
        ? l10n.syncPasskey
        : account?.method ?? '';
    // Signed out here, on another device, or by deleting the account.
    ref.listen(syncAccountProvider, (before, now) {
      if (before != null && now == null) _load();
    });
    final muted = context.type.body.copyWith(color: context.colors.textMuted);
    final children = account != null
        ? [
            Text(
              l10n.syncSignedInTo(serverName(account.server)),
              style: context.type.title,
            ),
            if (account.method.isNotEmpty) ...[
              const SizedBox(height: Spacing.xs),
              Text(switch (account.signedInAt) {
                final at? => l10n.syncSignedInWithOn(
                  method,
                  DateFormat.yMMMd(l10n.localeName).format(at),
                ),
                null => l10n.syncSignedInWith(method),
              }, style: muted),
            ],
            const SizedBox(height: Spacing.lg),
            Wrap(
              spacing: Spacing.sm,
              runSpacing: Spacing.sm,
              children: [
                Button(
                  label: l10n.syncManageAccount,
                  kind: ButtonKind.secondary,
                  onPressed: () => ref.read(openBrowserProvider)(
                    account.server.resolve('/account'),
                  ),
                ),
                QuietButton(
                  label: l10n.syncSignOut,
                  icon: MemukiIcons.signOut,
                  tone: QuietTone.neutral,
                  onPressed: _busy ? null : _signOut,
                ),
              ],
            ),
          ]
        : [
            Text(
              l10n.syncSignInTitle(serverName(_serverUri ?? defaultSyncServer)),
              style: context.type.title,
            ),
            const SizedBox(height: Spacing.xs),
            Text(l10n.syncIntro, style: muted),
            const SizedBox(height: Spacing.lg),
            if (_methods case final methods?)
              if (methods.providers.isEmpty && !methods.passkeys)
                Text(l10n.syncNoMethods, style: muted)
              else ...[
                for (final provider in methods.providers)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Spacing.sm),
                    child: ProviderButton(
                      provider: provider.id,
                      label: l10n.syncContinueWith(provider.name),
                      onPressed: _busy ? null : () => _signIn(provider),
                    ),
                  ),
                // The browser page also offers a new passkey account.
                if (methods.passkeys)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Spacing.sm),
                    child: Button(
                      label: l10n.syncContinueWithPasskey,
                      kind: ButtonKind.secondary,
                      expand: true,
                      onPressed: _busy ? null : _signInWithPasskey,
                    ),
                  ),
                if (_systemPasskeys)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Spacing.sm),
                    child: Button(
                      label: l10n.syncCreateWithPasskey,
                      kind: ButtonKind.secondary,
                      expand: true,
                      onPressed: _busy
                          ? null
                          : () => _signInWithPasskey(create: true),
                    ),
                  ),
              ],
            // Self-hosted servers have their own operators and terms.
            if (_methods != null &&
                (_serverUri ?? defaultSyncServer) == defaultSyncServer) ...[
              Text(l10n.syncAgreement, style: muted),
              Wrap(
                children: [
                  QuietButton(
                    label: l10n.settingsTerms,
                    tone: QuietTone.neutral,
                    onPressed: () =>
                        ref.read(openBrowserProvider)(termsOfService),
                  ),
                  QuietButton(
                    label: l10n.settingsPrivacy,
                    tone: QuietTone.neutral,
                    onPressed: () =>
                        ref.read(openBrowserProvider)(privacyPolicy),
                  ),
                ],
              ),
            ],
            if (_busy && _methods != null)
              Row(
                children: [
                  Expanded(
                    child: Text(l10n.syncWaitingForBrowser, style: muted),
                  ),
                  QuietButton(
                    label: l10n.commonCancel,
                    tone: QuietTone.neutral,
                    onPressed: cancelBrowserSignIn,
                  ),
                ],
              ),
            if (_error case final error?)
              Text(
                error,
                style: context.type.body.copyWith(color: context.colors.danger),
              ),
            const SizedBox(height: Spacing.lg),
            if (_editServer)
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextInput(
                      controller: _server,
                      label: l10n.syncServer,
                      onSubmitted: (_) => _load(),
                    ),
                  ),
                  const SizedBox(width: Spacing.sm),
                  Button(
                    label: l10n.syncServerLoad,
                    kind: ButtonKind.secondary,
                    onPressed: _busy ? null : _load,
                  ),
                ],
              )
            else
              Align(
                alignment: Alignment.centerLeft,
                child: QuietButton(
                  label: l10n.syncChangeServer,
                  tone: QuietTone.neutral,
                  onPressed: () => setState(() => _editServer = true),
                ),
              ),
          ];
    return Screen(
      maxWidth: PageWidth.standard,
      title: l10n.settingsSync,
      body: ListView(
        padding: const EdgeInsets.all(Spacing.lg),
        children: [
          PageWidth(
            maxWidth: PageWidth.standard,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Entrance(
                  child: Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: children,
                    ),
                  ),
                ),
                if (account != null)
                  SyncAccountSections(
                    key: ValueKey(account.accountId),
                    account: account,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// [server] as people know it: sync.memuki.app is "memuki.app".
String serverName(Uri server) =>
    server.host.replaceFirst(RegExp(r'^sync\.'), '');
