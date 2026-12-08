import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:logging/logging.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../sync/oauth.dart';
import '../../sync/proto/memuki/sync/v1/accounts.pb.dart';
import '../../sync/proto/memuki/sync/v1/keys.pb.dart';
import '../../sync/sync_account.dart';
import '../../sync/sync_api.dart';
import '../components/animations.dart';
import '../components/buttons.dart';
import '../components/dialogs.dart';
import '../components/icon_badge.dart';
import '../components/icons.dart';
import '../components/notice.dart';
import '../components/panel.dart';
import '../components/rows.dart';
import '../components/screen.dart';
import '../components/segmented_choice.dart';
import '../components/text_input.dart';
import '../theme/app_theme.dart';
import '../theme/radii.dart';
import '../theme/spacing.dart';

final _log = Logger('sync.account.screen');

/// The signed-in account's storage, sign-in methods, and devices, and
/// deleting it. Changing methods and deleting need a recent sign-in, which
/// is asked for when it is out of date.
class SyncAccountSections extends ConsumerStatefulWidget {
  const SyncAccountSections({super.key, required this.account});

  final SyncAccount account;

  @override
  ConsumerState<SyncAccountSections> createState() =>
      _SyncAccountSectionsState();
}

class _SyncAccountSectionsState extends ConsumerState<SyncAccountSections> {
  AccountInfo? _info;
  DeviceList? _devices;
  AuthMethods? _providers;
  SyncKeyState? _keys;
  Map<String, String> _names = const {};
  final _recovery = TextEditingController();
  bool _wrongRecovery = false;
  bool _unlocking = false;
  KeySlotList? _slots;
  bool _hasWords = false;
  bool _passkeyCantUnlock = false;

  /// Whether the locked panel shows the recovery key field rather than the
  /// ways to unlock.
  bool _enteringWords = false;

  SyncAccountNotifier get _sync => ref.read(syncAccountProvider.notifier);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  @override
  void dispose() {
    _recovery.dispose();
    super.dispose();
  }

  Future<void> _reload() => _attempt(() async {
    // Before the devices, so this device's name is set when it was just
    // unlocked or set up.
    final keys = await _sync.keyState();
    final (info, devices, providers, slots, words) = await (
      _sync.account(),
      _sync.devices(),
      _sync.methods(widget.account.server),
      _sync.keySlots(),
      _sync.recoveryWords(),
    ).wait;
    final names = {
      for (final d in devices.devices) d.id: ?await _sync.deviceName(d),
    };
    if (mounted) {
      setState(() {
        _keys = keys;
        _info = info;
        _devices = devices;
        _providers = providers;
        _names = names;
        _slots = slots;
        _hasWords = words != null;
      });
    }
  });

  Future<void> _unlock() async {
    setState(() {
      _unlocking = true;
      _wrongRecovery = false;
    });
    try {
      await _attempt(() async {
        try {
          await _sync.unlock(_recovery.text);
          _recovery.clear();
          await _reload();
        } on WrongRecoveryKey {
          if (mounted) setState(() => _wrongRecovery = true);
        }
      });
    } finally {
      if (mounted) setState(() => _unlocking = false);
    }
  }

  void _enterWords(bool entering) => setState(() {
    _enteringWords = entering;
    _wrongRecovery = false;
    _passkeyCantUnlock = false;
  });

  Future<void> _unlockWithPasskey() async {
    setState(() {
      _unlocking = true;
      _passkeyCantUnlock = false;
    });
    try {
      await _attempt(() async {
        try {
          await _sync.unlockWithPasskey();
          await _reload();
        } on PasskeyCantUnlock {
          if (mounted) setState(() => _passkeyCantUnlock = true);
        }
      });
    } finally {
      if (mounted) setState(() => _unlocking = false);
    }
  }

  Future<void> _addPasskeySlot() => _attempt(() async {
    final l10n = AppLocalizations.of(context);
    try {
      final slots = await _sync.addPasskeySlot();
      if (!mounted) return;
      setState(() => _slots = slots);
      showNotice(context, l10n.syncPasskeySlotAdded);
    } on PasskeyCantUnlock {
      if (mounted) showNotice(context, l10n.syncPasskeyCantUnlock);
    }
  });

  /// Shows the recovery key's words, with a way to replace them unless they
  /// were just made ([words] given).
  Future<void> _showRecoveryWords([List<String>? words]) => _attempt(() async {
    final replace = words == null;
    words ??= await _sync.recoveryWords();
    if (words == null || !mounted) return;
    final l10n = AppLocalizations.of(context);
    // The dialog is on the root navigator, as showDialog puts it.
    final navigator = Navigator.of(context, rootNavigator: true);
    await showDetails(
      context,
      title: l10n.syncRecoveryWordsTitle,
      body: _RecoveryWords(words: words!, intro: l10n.syncRecoveryWordsBody),
      action: l10n.syncSaveToFile,
      onAction: () => _saveRecoveryWords(words!, navigator),
      // Replacing shows new words, so this dialog makes way for it.
      alternative: replace ? l10n.syncReplaceRecoveryKey : null,
      onAlternative: () {
        navigator.pop();
        _replaceRecovery();
      },
    );
  });

  /// Saves the recovery key's words to a text file the user picks, then
  /// closes the dialog [navigator] shows them in.
  Future<void> _saveRecoveryWords(
    List<String> words,
    NavigatorState navigator,
  ) => _attempt(() async {
    final l10n = AppLocalizations.of(context);
    final text = [
      l10n.syncRecoveryFileTitle(widget.account.server.host),
      '',
      for (final (i, w) in words.indexed) '${i + 1}. $w',
      '',
      l10n.syncRecoveryWordsBody,
      '',
    ].join('\n');
    final saved = await FilePicker.saveFile(
      dialogTitle: l10n.syncSaveToFile,
      fileName: 'memuki-recovery-key.txt',
      bytes: utf8.encode(text),
      mimeType: 'text/plain',
    );
    if (saved == null || !mounted) return;
    navigator.pop();
    showNotice(context, l10n.syncRecoverySaved);
  });

  Future<void> _replaceRecovery() => _attempt(() async {
    final l10n = AppLocalizations.of(context);
    if (!await confirm(
          context,
          title: l10n.syncReplaceRecoveryTitle,
          message: l10n.syncReplaceRecoveryBody,
          confirm: l10n.syncReplace,
        ) ||
        !mounted ||
        !await _confirmed()) {
      return;
    }
    await _showRecoveryWords(await _sync.replaceRecoveryKey());
    if (mounted) setState(() => _hasWords = true);
  });

  /// Runs [action], showing what went wrong as a notice.
  Future<void> _attempt(Future<void> Function() action) async {
    final l10n = AppLocalizations.of(context);
    try {
      await action();
    } on SyncApiException catch (e) {
      _log.warning('account action failed', e);
      if (!mounted || e.signedOut) return;
      showNotice(context, switch (e) {
        _ when e.conflict && e.message.contains('another') =>
          l10n.syncMethodTaken,
        _ when e.conflict => l10n.syncMethodLast,
        _ => l10n.syncActionFailed,
      });
    } on SignInCancelled catch (e) {
      _log.info('browser step cancelled: ${e.reason}');
    } on Exception catch (e) {
      _log.warning('account action failed', e);
      if (mounted) showNotice(context, l10n.syncActionFailed);
    }
  }

  /// Makes sure this device confirmed it's the owner recently, asking for a
  /// sign-in with one of the account's providers if not. Completes with
  /// whether it may go on.
  Future<bool> _confirmed() async {
    final info = _info;
    if (info == null) return false;
    if (info.verifiedUntil.toDateTime().isAfter(DateTime.now())) return true;
    final l10n = AppLocalizations.of(context);
    final names = {
      for (final m in info.methods)
        if (!m.passkey) m.name,
    };
    final providers = [
      for (final p in _providers?.providers ?? <AuthProvider>[])
        if (names.contains(p.name)) p,
    ];
    final passkeys = info.methods.any((m) => m.passkey);
    // A null value is a passkey.
    final picked = await choose<AuthProvider?>(
      context,
      title: l10n.syncConfirmTitle,
      choices: [
        for (final p in providers)
          Choice(
            p,
            l10n.syncContinueWith(p.name),
            icon: MemukiIcons.signIn,
            detail: l10n.syncInBrowser,
          ),
        if (passkeys)
          Choice(
            null,
            l10n.syncUsePasskey,
            icon: MemukiIcons.signIn,
            detail: l10n.syncInBrowser,
          ),
      ],
    );
    if (picked == null) return false;
    try {
      final info = switch (picked.value) {
        final provider? => await _sync.confirm(provider),
        null => await _sync.confirmWithPasskey(),
      };
      if (mounted) setState(() => _info = info);
      return true;
    } on SyncApiException catch (e) {
      if (mounted && e.needsConfirm) showNotice(context, l10n.syncNotYours);
      if (e.needsConfirm) return false;
      rethrow;
    }
  }

  Future<void> _addMethod() => _attempt(() async {
    final l10n = AppLocalizations.of(context);
    if (!await _confirmed() || !mounted) return;
    final linked = {for (final m in _info?.methods ?? <SignInMethod>[]) m.name};
    final picked = await choose<AuthProvider?>(
      context,
      title: l10n.syncAddMethod,
      choices: [
        if (_providers?.passkeys ?? false)
          Choice(
            null,
            l10n.syncPasskey,
            icon: MemukiIcons.add,
            detail: l10n.syncAddPasskeyDetail,
          ),
        for (final p in _providers?.providers ?? <AuthProvider>[])
          if (linked.contains(p.name))
            Choice(
              p,
              p.name,
              icon: MemukiIcons.check,
              detail: l10n.syncAlreadyAdded,
              enabled: false,
            )
          else
            Choice(
              p,
              p.name,
              icon: MemukiIcons.add,
              detail: l10n.syncInBrowser,
            ),
      ],
    );
    if (picked == null) return;
    final provider = picked.value;
    final info = provider == null
        ? await _sync.addPasskey()
        : await _sync.link(provider);
    // A new passkey may have become a recovery method too.
    final slots = await _sync.keySlots();
    if (!mounted) return;
    setState(() {
      _info = info;
      _slots = slots;
    });
    showNotice(
      context,
      l10n.syncMethodAdded(provider?.name ?? l10n.syncPasskey),
    );
  });

  Future<void> _removeMethod(SignInMethod method) => _attempt(() async {
    final l10n = AppLocalizations.of(context);
    if (!await confirm(
          context,
          title: l10n.syncRemoveMethodTitle(method.name),
          message: l10n.syncRemoveMethodBody,
          confirm: l10n.syncRemove,
        ) ||
        !mounted ||
        !await _confirmed()) {
      return;
    }
    final info = await _sync.unlink(method.id);
    if (mounted) setState(() => _info = info);
  });

  Future<void> _removeDevice(Device device) => _attempt(() async {
    final l10n = AppLocalizations.of(context);
    if (!await confirm(
      context,
      title: l10n.syncRemoveDeviceTitle,
      message: l10n.syncRemoveDeviceBody,
      confirm: l10n.syncSignOut,
    )) {
      return;
    }
    await _sync.removeDevice(device.id);
    final devices = await _sync.devices();
    if (mounted) setState(() => _devices = devices);
  });

  Future<void> _deleteAccount() => _attempt(() async {
    final l10n = AppLocalizations.of(context);
    // Held from now: this screen changes to signed out once it is deleted.
    final messenger = ScaffoldMessenger.of(context);
    if (!await confirm(
          context,
          title: l10n.syncDeleteTitle,
          message: l10n.syncDeleteBody,
          confirm: l10n.syncDeleteAccount,
        ) ||
        !mounted ||
        !await _confirmed()) {
      return;
    }
    await _sync.deleteAccount();
    if (messenger.mounted) {
      showNotice(messenger.context, l10n.syncDeleted, messenger: messenger);
    }
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final info = _info;
    final devices = _devices;
    if (info == null || devices == null) return const SizedBox.shrink();
    if (_keys == SyncKeyState.locked) return _locked(l10n);
    final passkeySlots = [
      for (final k in _slots?.slots ?? <KeySlot>[])
        if (k.kind == 'passkey') k,
    ];
    final hasPasskey = info.methods.any((m) => m.passkey);
    final date = DateFormat.yMMMd(l10n.localeName);
    final muted = context.colors.textMuted;
    return Entrance(
      index: 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: Spacing.xl),
          SectionHeader(title: l10n.syncRecoveryMethods),
          RowGroup(
            children: [
              // Every kind of method, with whether it is set up.
              ListRow(
                leading: IconBadge(
                  icon: MemukiIcons.recoveryKey,
                  tone: context.colors.good,
                ),
                title: l10n.syncRecoveryKey,
                subtitle: !_hasWords
                    ? l10n.syncRecoveryKeyNotHere
                    : passkeySlots.isEmpty
                    ? l10n.syncRecoveryKeyDetail
                    : l10n.syncRecoveryKeyBackupDetail,
                trailing: Button(
                  label: l10n.syncManage,
                  kind: ButtonKind.secondary,
                  // A device unlocked by passkey doesn't have the words.
                  onPressed: _hasWords ? _showRecoveryWords : _replaceRecovery,
                ),
              ),
              for (final slot in passkeySlots)
                ListRow(
                  leading: IconBadge(
                    icon: MemukiIcons.passkey,
                    tone: context.colors.good,
                  ),
                  title: l10n.syncPasskey,
                  subtitle: l10n.syncMethodSince(
                    date.format(slot.createdAt.toDateTime().toLocal()),
                  ),
                  trailing: const _SetUp(),
                ),
              if (passkeySlots.isEmpty)
                ListRow(
                  // Unbadged, the size of a badge, so the titles line up.
                  leading: Padding(
                    padding: const EdgeInsets.all(Spacing.sm),
                    child: Icon(
                      MemukiIcons.passkey,
                      color: context.colors.textFaint,
                    ),
                  ),
                  title: l10n.syncPasskey,
                  subtitle: hasPasskey
                      ? l10n.syncPasskeyUnlockDetail
                      : l10n.syncPasskeyNeedsSignIn,
                  trailing: hasPasskey
                      ? Button(
                          label: l10n.syncSetUp,
                          kind: ButtonKind.secondary,
                          onPressed: _addPasskeySlot,
                        )
                      : Text(
                          l10n.syncNotSetUp,
                          style: context.type.caption.copyWith(
                            color: context.colors.textFaint,
                          ),
                        ),
                )
              else if (hasPasskey)
                ListRow(
                  leading: Padding(
                    padding: const EdgeInsets.all(Spacing.sm),
                    child: Icon(MemukiIcons.add, color: muted),
                  ),
                  title: l10n.syncPasskeyUnlockAnother,
                  onTap: _addPasskeySlot,
                ),
            ],
          ),
          const SizedBox(height: Spacing.xl),
          SectionHeader(title: l10n.syncStorage),
          Panel(
            child: Text(
              info.storageQuota == 0
                  ? l10n.syncStorageUsed(_size(l10n, info.storageUsed.toInt()))
                  : l10n.syncStorageUsedOf(
                      _size(l10n, info.storageUsed.toInt()),
                      _size(l10n, info.storageQuota.toInt()),
                    ),
              style: context.type.body,
            ),
          ),
          const SizedBox(height: Spacing.xl),
          SectionHeader(title: l10n.syncMethods),
          RowGroup(
            children: [
              for (final m in info.methods)
                ListRow(
                  title: m.name,
                  subtitle: l10n.syncMethodSince(
                    date.format(m.createdAt.toDateTime().toLocal()),
                  ),
                  trailing: IconAction(
                    icon: MemukiIcons.delete,
                    semanticLabel: l10n.syncRemoveMethodTitle(m.name),
                    onPressed: () => _removeMethod(m),
                  ),
                ),
              ListRow(
                leading: Icon(MemukiIcons.add, color: muted),
                title: l10n.syncAddMethod,
                onTap: _addMethod,
              ),
            ],
          ),
          const SizedBox(height: Spacing.xl),
          SectionHeader(title: l10n.syncDevices),
          RowGroup(
            children: [
              for (final d in devices.devices)
                ListRow(
                  title: d.current
                      ? l10n.syncThisDevice
                      : _names[d.id] ??
                            (d.kind == DeviceKind.DEVICE_KIND_WEB
                                ? l10n.syncDeviceWeb
                                : l10n.syncDeviceApp),
                  subtitle: l10n.syncDeviceLastSeen(
                    date.format(d.lastSeenAt.toDateTime().toLocal()),
                  ),
                  trailing: d.current
                      ? const SizedBox.shrink()
                      : IconAction(
                          icon: MemukiIcons.signOut,
                          semanticLabel: l10n.syncRemoveDeviceTitle,
                          onPressed: () => _removeDevice(d),
                        ),
                ),
            ],
          ),
          const SizedBox(height: Spacing.xl),
          SectionHeader(title: l10n.settingsDangerGroup),
          RowGroup(
            children: [
              ListRow(
                leading: Icon(MemukiIcons.delete, color: context.colors.danger),
                title: l10n.syncDeleteAccount,
                subtitle: l10n.syncDeleteAccountDetail,
                onTap: _deleteAccount,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

extension on _SyncAccountSectionsState {
  /// Asks for the recovery key, in place of the account's settings, while
  /// this device can't read the account's data.
  Widget _locked(AppLocalizations l10n) {
    final passkeySlot = _slots?.slots.any((k) => k.kind == 'passkey') ?? false;
    // With only the recovery key, there is nothing to choose between.
    final words = _enteringWords || !passkeySlot;
    return Entrance(
      index: 1,
      child: Padding(
        padding: const EdgeInsets.only(top: Spacing.xl),
        child: Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.syncLockedTitle, style: context.type.title),
              const SizedBox(height: Spacing.sm),
              Text(
                words ? l10n.syncLockedBody : l10n.syncLockedChoose,
                style: context.type.body.copyWith(
                  color: context.colors.textMuted,
                ),
              ),
              const SizedBox(height: Spacing.lg),
              if (!words) ...[
                // One button per way this account can unlock, best first.
                Button(
                  label: l10n.syncUseYourPasskey,
                  icon: MemukiIcons.passkey,
                  expand: true,
                  onPressed: _unlocking ? null : _unlockWithPasskey,
                ),
                const SizedBox(height: Spacing.sm),
                Button(
                  label: l10n.syncEnterRecoveryKey,
                  icon: MemukiIcons.recoveryKey,
                  kind: ButtonKind.secondary,
                  expand: true,
                  onPressed: _unlocking ? null : () => _enterWords(true),
                ),
              ] else ...[
                TextInput(
                  controller: _recovery,
                  label: l10n.syncRecoveryKeyField,
                  error: _wrongRecovery ? l10n.syncWrongRecoveryKey : null,
                  onSubmitted: (_) => _unlock(),
                ),
                const SizedBox(height: Spacing.md),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: Spacing.sm,
                  runSpacing: Spacing.sm,
                  children: [
                    if (passkeySlot)
                      QuietButton(
                        label: l10n.syncBack,
                        onPressed: () => _enterWords(false),
                      ),
                    Button(
                      label: l10n.syncUnlock,
                      onPressed: _unlocking ? null : _unlock,
                    ),
                  ],
                ),
              ],
              if (_passkeyCantUnlock) ...[
                const SizedBox(height: Spacing.sm),
                Text(
                  l10n.syncPasskeyCantUnlock,
                  style: context.type.caption.copyWith(
                    color: context.colors.danger,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Marks a recovery method that is set up: a soft pill, so it doesn't
/// read as a button.
class _SetUp extends StatelessWidget {
  const _SetUp();

  @override
  Widget build(BuildContext context) {
    final tone = context.colors.good;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tone.soft,
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.sm,
          vertical: Spacing.xs / 2,
        ),
        child: Text(
          AppLocalizations.of(context).syncIsSetUp,
          style: context.type.caption.copyWith(color: tone.onSoft),
        ),
      ),
    );
  }
}

/// A recovery key's words, numbered, in three columns read across,
/// selectable for copying.
class _RecoveryWords extends StatelessWidget {
  const _RecoveryWords({required this.words, required this.intro});

  final List<String> words;
  final String intro;

  @override
  Widget build(BuildContext context) {
    final style = context.type.body.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final number = TextStyle(color: context.colors.textMuted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          intro,
          style: context.type.body.copyWith(color: context.colors.textMuted),
        ),
        const SizedBox(height: Spacing.lg),
        SelectionArea(
          child: Column(
            children: [
              for (var row = 0; row < words.length; row += 3)
                Padding(
                  padding: const EdgeInsets.only(bottom: Spacing.sm),
                  child: Row(
                    children: [
                      for (var i = row; i < row + 3 && i < words.length; i++)
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(text: '${i + 1}. ', style: number),
                                TextSpan(text: '${words[i]} '),
                              ],
                            ),
                            style: style,
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// [bytes] in MB under a gigabyte, otherwise in GB.
String _size(AppLocalizations l10n, int bytes) {
  final number = NumberFormat.decimalPatternDigits(
    locale: l10n.localeName,
    decimalDigits: 1,
  );
  const mb = 1 << 20, gb = 1 << 30;
  return bytes < gb
      ? l10n.syncSizeMB(number.format(bytes / mb))
      : l10n.syncSizeGB(number.format(bytes / gb));
}
