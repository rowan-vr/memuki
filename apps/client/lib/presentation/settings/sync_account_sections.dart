import 'dart:async';
import 'dart:async' as async show AsyncError;
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show TextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:logging/logging.dart';

import '../../domain/ids.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../storage/providers.dart';
import '../../storage/sync/sync_store.dart';
import '../../sync/oauth.dart';
import '../../sync/proto/memuki/sync/v1/accounts.pb.dart';
import '../../sync/proto/memuki/sync/v1/batches.pb.dart';
import '../../sync/proto/memuki/sync/v1/keys.pb.dart';
import '../../sync/sync_account.dart';
import '../../sync/sync_api.dart';
import '../../sync/sync_engine.dart';
import '../../sync/sync_keys.dart';
import '../components/animations.dart';
import '../components/buttons.dart';
import '../components/dialogs.dart';
import '../components/icon_badge.dart';
import '../components/icons.dart';
import '../components/indicators.dart';
import '../components/notice.dart';
import '../components/panel.dart';
import '../components/rows.dart';
import '../components/screen.dart';
import '../components/segmented_choice.dart';
import '../components/text_input.dart';
import '../routing/router.dart';
import '../theme/app_theme.dart';
import '../theme/motion.dart';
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
  bool _unlocking = false;
  KeySlotList? _slots;
  bool _hasWords = false;

  /// The account's collections on the server, and the names of this
  /// device's collections, for the storage rows.
  List<Collection> _collections = const [];
  Map<CollectionId, String> _localNames = const {};

  /// Why the last attempt to unlock didn't, for the locked panel.
  String? _unlockError;

  /// What the locked panel asks to type, or null for the ways to unlock.
  _Typed? _entering;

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
    final (collections, localNames) = await _loadCollections();
    if (mounted) {
      setState(() {
        _collections = collections;
        _localNames = localNames;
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

  /// Runs one way to unlock, then shows the account, or why it didn't.
  Future<void> _tryUnlock(Future<void> Function() unlock) async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _unlocking = true;
      _unlockError = null;
    });
    try {
      await _attempt(() async {
        try {
          await unlock();
          _recovery.clear();
          await _reload();
          unawaited(ref.read(syncEngineProvider.notifier).syncNow());
        } on Exception catch (e) {
          final error = switch (e) {
            WrongRecoveryKey() => l10n.syncWrongRecoveryKey,
            PasskeyCantUnlock() => l10n.syncPasskeyCantUnlock,
            WrongEnrollmentCode() => l10n.syncWrongEnrollmentCode,
            NoEnrollment() => l10n.syncNoEnrollment,
            _ => null,
          };
          if (error == null) rethrow;
          if (mounted) setState(() => _unlockError = error);
        }
      });
    } finally {
      if (mounted) setState(() => _unlocking = false);
    }
  }

  void _enter(_Typed? typed) => setState(() {
    _entering = typed;
    _unlockError = null;
    _recovery.clear();
  });

  Future<void> _submitTyped(_Typed typed) => _tryUnlock(
    () => switch (typed) {
      _Typed.recoveryKey => _sync.unlock(_recovery.text),
      _Typed.code => _sync.unlockWithCode(_recovery.text),
    },
  );

  /// Shows a code for another device to unlock with, until it has or the
  /// code expires.
  Future<void> _enroll() => _attempt(() async {
    final code = await _sync.startEnrollment();
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    await showDetails(
      context,
      title: l10n.syncEnrollTitle,
      body: _EnrollmentCode(code: code, sync: _sync),
    );
  });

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
    } on Object catch (caught) {
      // _reload's parallel loads fail together; report the first reason.
      final e = switch (caught) {
        ParallelWaitError(:final errors) => _firstError(errors) ?? caught,
        _ => caught,
      };
      switch (e) {
        case SyncApiException():
          _log.warning('account action failed', e);
          if (!mounted || e.signedOut) return;
          showNotice(context, switch (e) {
            SyncProtocolMismatch(serverOlder: true) => l10n.syncServerOutdated,
            SyncProtocolMismatch() => l10n.syncAppOutdated,
            _ when e.conflict && e.message.contains('another') =>
              l10n.syncMethodTaken,
            _ when e.conflict => l10n.syncMethodLast,
            _ => l10n.syncActionFailed,
          });
        case SignInCancelled():
          _log.info('browser step cancelled: ${e.reason}');
        case Exception():
          _log.warning('account action failed', e);
          if (mounted) showNotice(context, l10n.syncActionFailed);
        default:
          rethrow;
      }
    }
  }

  /// The first error of a failed `.wait` on [_reload]'s five loads.
  // shortcut: only matches a 5-record, extend if another record .wait goes through _attempt.
  static Object? _firstError(Object? errors) => switch (errors) {
    (
      final async.AsyncError? a,
      final async.AsyncError? b,
      final async.AsyncError? c,
      final async.AsyncError? d,
      final async.AsyncError? f,
    ) =>
      [a, b, c, d, f].nonNulls.firstOrNull?.error,
    _ => null,
  };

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

  Future<void> _deleteFromServer(CollectionId collection, String name) =>
      _attempt(() async {
        final l10n = AppLocalizations.of(context);
        if (!await confirm(
          context,
          title: l10n.syncDeleteCollectionTitle(name),
          message: l10n.syncDeleteCollectionBody,
          confirm: l10n.syncDeleteFromServer,
        )) {
          return;
        }
        await ref
            .read(unsyncedCollectionsProvider.notifier)
            .deleteFromServer(collection);
        await _refreshInfo();
      });

  Future<void> _resumeCollection(CollectionId collection) => _attempt(
    () => ref.read(unsyncedCollectionsProvider.notifier).resume(collection),
  );

  /// Each collection's size on the server, with deleting it there; those
  /// this device doesn't sync are in [_unsyncedRows] instead.
  List<Widget> _storageRows(AppLocalizations l10n) {
    final unsynced = ref.watch(unsyncedCollectionsProvider);
    return [
      for (final c in _collections)
        if (CollectionId.parse(c.id) case final id when !unsynced.contains(id))
          if (_localNames[id] ?? l10n.syncStorageOtherCollection
              case final name)
            ListRow(
              title: name,
              subtitle: sizeText(l10n, (c.bytes + c.mediaBytes).toInt()),
              trailing: IconAction(
                icon: MemukiIcons.delete,
                semanticLabel: l10n.syncDeleteFromServer,
                onPressed: () => _deleteFromServer(id, name),
              ),
            ),
    ];
  }

  /// This device's collections that don't sync, with syncing them again.
  List<Widget> _unsyncedRows(AppLocalizations l10n) {
    final unsynced = ref.watch(unsyncedCollectionsProvider);
    return [
      for (final MapEntry(key: id, value: name) in _localNames.entries)
        if (unsynced.contains(id))
          ListRow(
            title: name,
            subtitle: l10n.syncNotSyncedDetail,
            trailing: Button(
              label: l10n.syncResumeCollection,
              kind: ButtonKind.secondary,
              onPressed: () => _resumeCollection(id),
            ),
          ),
    ];
  }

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

  /// Refreshes the account info, such as storage used, after a sync.
  /// The server's collections (none when it can't be reached: the rest of
  /// the account still shows) and this device's collection names.
  Future<(List<Collection>, Map<CollectionId, String>)>
  _loadCollections() async {
    var collections = <Collection>[];
    try {
      collections = (await _sync.authed(
        (api, access) => api.collections(access),
      )).collections;
    } on SyncApiException catch (e) {
      _log.info('collections not loaded: $e');
    }
    return (
      collections,
      await SyncStore(ref.read(databaseProvider)).collectionNames(),
    );
  }

  Future<void> _refreshInfo() async {
    try {
      final info = await _sync.account();
      final (collections, localNames) = await _loadCollections();
      if (mounted) {
        setState(() {
          _info = info;
          _collections = collections;
          _localNames = localNames;
        });
      }
    } on SyncApiException catch (e) {
      _log.info('account info not refreshed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(syncEngineProvider, (before, now) {
      if ((before?.running ?? false) && !now.running && now.error == null) {
        _refreshInfo();
      }
    });
    final l10n = AppLocalizations.of(context);
    final info = _info;
    final devices = _devices;
    if (info == null || devices == null) {
      // The account couldn't load: show why sync fails instead of nothing.
      final error = ref.watch(syncEngineProvider).error;
      // Locked is no failure: the account shows how to unlock once loaded.
      if (error == null || error is SyncLocked) {
        return const Padding(
          padding: EdgeInsets.only(top: Spacing.xl),
          child: Skeleton(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBar(width: 0.3),
                SizedBox(height: Spacing.md),
                SkeletonBar(height: 120),
                SizedBox(height: Spacing.xl),
                SkeletonBar(width: 0.3),
                SizedBox(height: Spacing.md),
                SkeletonBar(height: 80),
              ],
            ),
          ),
        );
      }
      final (title, body) = switch (error) {
        SyncProtocolMismatch(serverOlder: true) => (
          l10n.syncServerOutdatedTitle,
          l10n.syncServerOutdated,
        ),
        SyncProtocolMismatch() => (
          l10n.syncAppOutdatedTitle,
          l10n.syncAppOutdated,
        ),
        _ => (l10n.loadErrorTitle, l10n.syncFailed),
      };
      return Padding(
        padding: const EdgeInsets.only(top: Spacing.xl),
        child: _DangerBlock(
          title: title,
          body: body,
          action: Button(
            label: l10n.syncRefresh,
            kind: ButtonKind.secondary,
            onPressed: () {
              unawaited(ref.read(syncEngineProvider.notifier).syncNow());
              unawaited(_reload());
            },
          ),
        ),
      );
    }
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
          SectionHeader(title: l10n.syncStatus),
          const _SyncStatusRow(),
          const SizedBox(height: Spacing.xl),
          SectionHeader(title: l10n.syncRecoveryMethods),
          RowGroup(
            children: [
              // Every kind of method, with whether it is set up.
              ListRow(
                leading: Padding(
                  padding: const EdgeInsets.all(Spacing.sm),
                  child: Icon(MemukiIcons.otherDevice, color: muted),
                ),
                title: l10n.syncOtherDevice,
                subtitle: l10n.syncOtherDeviceDetail,
                trailing: Button(
                  label: l10n.syncEnroll,
                  kind: ButtonKind.secondary,
                  onPressed: _enroll,
                ),
              ),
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
                  ? l10n.syncStorageUsed(
                      sizeText(l10n, info.storageUsed.toInt()),
                    )
                  : l10n.syncStorageUsedOf(
                      sizeText(l10n, info.storageUsed.toInt()),
                      sizeText(l10n, info.storageQuota.toInt()),
                    ),
              style: context.type.body,
            ),
          ),
          if (_storageRows(l10n) case final rows when rows.isNotEmpty) ...[
            const SizedBox(height: Spacing.sm),
            RowGroup(children: rows),
          ],
          if (_unsyncedRows(l10n) case final rows when rows.isNotEmpty) ...[
            const SizedBox(height: Spacing.xl),
            SectionHeader(title: l10n.syncNotSynced),
            RowGroup(children: rows),
          ],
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
    final otherDevice =
        _devices?.devices.any(
          (d) => !d.current && d.kind == DeviceKind.DEVICE_KIND_APP,
        ) ??
        false;
    // With only the recovery key, there is nothing to choose between.
    final typed =
        _entering ?? (passkeySlot || otherDevice ? null : _Typed.recoveryKey);
    final error = _unlockError;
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
                switch (typed) {
                  null => l10n.syncLockedChoose,
                  _Typed.recoveryKey => l10n.syncLockedBody,
                  _Typed.code => l10n.syncLockedCodeBody,
                },
                style: context.type.body.copyWith(
                  color: context.colors.textMuted,
                ),
              ),
              const SizedBox(height: Spacing.lg),
              if (typed == null) ...[
                // One button per way this account can unlock, best first.
                if (passkeySlot) ...[
                  Button(
                    label: l10n.syncUseYourPasskey,
                    icon: MemukiIcons.passkey,
                    expand: true,
                    onPressed: _unlocking
                        ? null
                        : () => _tryUnlock(_sync.unlockWithPasskey),
                  ),
                  const SizedBox(height: Spacing.sm),
                ],
                if (otherDevice) ...[
                  Button(
                    label: l10n.syncUseOtherDevice,
                    icon: MemukiIcons.otherDevice,
                    kind: passkeySlot
                        ? ButtonKind.secondary
                        : ButtonKind.primary,
                    expand: true,
                    onPressed: _unlocking ? null : () => _enter(_Typed.code),
                  ),
                  const SizedBox(height: Spacing.sm),
                ],
                Button(
                  label: l10n.syncEnterRecoveryKey,
                  icon: MemukiIcons.recoveryKey,
                  kind: ButtonKind.secondary,
                  expand: true,
                  onPressed: _unlocking
                      ? null
                      : () => _enter(_Typed.recoveryKey),
                ),
                if (error != null) ...[
                  const SizedBox(height: Spacing.sm),
                  Text(
                    error,
                    style: context.type.caption.copyWith(
                      color: context.colors.danger,
                    ),
                  ),
                ],
              ] else ...[
                TextInput(
                  controller: _recovery,
                  label: typed == _Typed.code
                      ? l10n.syncEnrollmentCodeField
                      : l10n.syncRecoveryKeyField,
                  error: error,
                  onSubmitted: (_) => _submitTyped(typed),
                  // shortcut: the cursor jumps to the end after each edit;
                  // keep its place if mid-code edits turn out to matter.
                  inputFormatters: typed == _Typed.code
                      ? [
                          TextInputFormatter.withFunction((_, value) {
                            final text = formatEnrollmentCode(value.text);
                            return TextEditingValue(
                              text: text,
                              selection: TextSelection.collapsed(
                                offset: text.length,
                              ),
                            );
                          }),
                        ]
                      : null,
                  style: typed == _Typed.code
                      ? context.type.body.copyWith(
                          letterSpacing: 2,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        )
                      : null,
                ),
                const SizedBox(height: Spacing.md),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: Spacing.sm,
                  runSpacing: Spacing.sm,
                  children: [
                    if (passkeySlot || otherDevice)
                      QuietButton(
                        label: l10n.syncBack,
                        onPressed: () => _enter(null),
                      ),
                    Button(
                      label: l10n.syncUnlock,
                      onPressed: _unlocking ? null : () => _submitTyped(typed),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// What the locked panel asks to type.
enum _Typed { recoveryKey, code }

/// An enrollment code, large, with the time left. It checks every few
/// seconds whether the other device used it, and ends the enrollment when
/// closed so the code stops working.
class _EnrollmentCode extends StatefulWidget {
  const _EnrollmentCode({required this.code, required this.sync});

  final String code;
  final SyncAccountNotifier sync;

  @override
  State<_EnrollmentCode> createState() => _EnrollmentCodeState();
}

class _EnrollmentCodeState extends State<_EnrollmentCode> {
  static const _lifetime = Duration(minutes: 5);

  /// Allows for the server's clock and the requests' time.
  static const _margin = Duration(seconds: 10);
  late final _expires = DateTime.now().add(_lifetime);
  late final Timer _tick;
  var _used = false;
  var _checks = 0;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _check());
  }

  Future<void> _check() async {
    if (_used || _expired) return;
    setState(() {}); // the time left
    if (++_checks % 3 != 0) return;
    try {
      final waiting = await widget.sync.enrollmentWaiting();
      // Gone well before it expires: the other device used it.
      final early = _expires.difference(DateTime.now()) > _margin;
      if (!waiting && mounted && early) setState(() => _used = true);
    } on Exception catch (e) {
      _log.info('enrollment check failed: $e');
    }
  }

  bool get _expired => !DateTime.now().isBefore(_expires);

  @override
  void dispose() {
    _tick.cancel();
    if (!_used) {
      unawaited(
        widget.sync.endEnrollment().catchError(
          (Object e) => _log.info('enrollment not ended: $e'),
        ),
      );
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final muted = context.type.body.copyWith(color: context.colors.textMuted);
    final left = _expires.difference(DateTime.now());
    final seconds = left.inSeconds.clamp(0, _lifetime.inSeconds);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(l10n.syncEnrollBody, style: muted),
        const SizedBox(height: Spacing.lg),
        Center(
          child: SelectableText(
            widget.code,
            style: context.type.display.copyWith(
              letterSpacing: 2,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: _used || _expired
                  ? context.colors.textFaint
                  : context.colors.text,
            ),
          ),
        ),
        const SizedBox(height: Spacing.md),
        Center(
          child: Text(
            _used
                ? l10n.syncEnrollDone
                : _expired
                ? l10n.syncEnrollExpired
                : l10n.syncEnrollExpiresIn(
                    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}',
                  ),
            style: _used
                ? context.type.bodyStrong.copyWith(
                    color: context.colors.good.base,
                  )
                : muted,
          ),
        ),
      ],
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
/// The running sync's title: syncing data, or moving media files after it.
String syncRunningText(AppLocalizations l10n, SyncStatus status) =>
    status.phase.media ? l10n.syncSyncingMedia : l10n.syncSyncing;

/// What the running sync is doing, for the line under "Syncing…"; null
/// when there is nothing to count yet.
String? syncProgressText(AppLocalizations l10n, SyncStatus status) =>
    switch (status.phase) {
      SyncPhase.checking => l10n.syncChecking,
      SyncPhase.downloading => l10n.syncDownloading(status.done, status.total),
      SyncPhase.uploading when status.total > 0 => l10n.syncUploading(
        status.done,
        status.total,
      ),
      SyncPhase.uploading => null,
      SyncPhase.scheduling => l10n.syncScheduling,
      SyncPhase.mediaChecking => l10n.syncChecking,
      SyncPhase.mediaRemoving => l10n.syncMediaRemoving(status.total),
      SyncPhase.mediaUploading => l10n.syncUploading(status.done, status.total),
      SyncPhase.mediaDownloading => l10n.syncDownloading(
        status.done,
        status.total,
      ),
    };

/// How the last sync went, with a button to sync now.
class _SyncStatusRow extends ConsumerWidget {
  const _SyncStatusRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final status = ref.watch(syncEngineProvider);
    final synced = status.lastSynced;
    return RowGroup(
      children: [
        ListRow(
          title: status.running
              ? syncRunningText(l10n, status)
              : synced == null
              ? l10n.syncNotYet
              : l10n.syncLastSynced(
                  DateFormat.jm(l10n.localeName).format(synced),
                ),
          subtitle: status.running
              ? syncProgressText(l10n, status)
              : switch (status.error) {
                  null => null,
                  SyncProtocolMismatch(serverOlder: true) =>
                    l10n.syncServerOutdated,
                  SyncProtocolMismatch() => l10n.syncAppOutdated,
                  SyncLocked() => l10n.syncFailedLocked,
                  // No answer at all: the request never got there.
                  SyncApiException(status: null) => l10n.syncFailedOffline,
                  _ => l10n.syncFailed,
                },
          trailing: Button(
            label: l10n.syncNow,
            kind: ButtonKind.secondary,
            onPressed: status.running
                ? null
                : ref.read(syncEngineProvider.notifier).syncNow,
          ),
        ),
        if (status.clockWrong) _clockRow(context, l10n, status.clockOffset),
      ],
    );
  }

  Widget _clockRow(
    BuildContext context,
    AppLocalizations l10n,
    Duration offset,
  ) {
    final (:hours, :count, :zone) = _clockOff(offset);
    return ListRow(
      leading: Icon(MemukiIcons.warning, color: context.colors.danger),
      title: hours
          ? l10n.syncClockOffHours(count)
          : l10n.syncClockOffMinutes(count),
      subtitle: zone ? l10n.syncClockOffTimeZone : l10n.syncClockOffDetail,
    );
  }
}

/// How far off the device clock is, rounded to hours from an hour up, and
/// whether that looks like a wrong time zone.
({bool hours, int count, bool zone}) _clockOff(Duration offset) {
  final minutes = offset.abs().inSeconds / 60;
  final quarter = (minutes / 15).round() * 15;
  final hours = minutes >= 59.5;
  return (
    hours: hours,
    count: (hours ? minutes / 60 : minutes).round(),
    // A clock set right for the wrong zone is off by whole quarter hours.
    zone: (minutes - quarter).abs() < 1,
  );
}

/// The second line of the navigation's clock warning: how far off it is.
String syncClockOffShortText(AppLocalizations l10n, Duration offset) {
  final (:hours, :count, zone: _) = _clockOff(offset);
  return hours
      ? l10n.syncClockOffShortHours(count)
      : l10n.syncClockOffShortMinutes(count);
}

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
String sizeText(AppLocalizations l10n, int bytes) {
  final number = NumberFormat.decimalPatternDigits(
    locale: l10n.localeName,
    decimalDigits: 1,
  );
  const mb = 1 << 20, gb = 1 << 30;
  return bytes < gb
      ? l10n.syncSizeMB(number.format(bytes / mb))
      : l10n.syncSizeGB(number.format(bytes / gb));
}

/// A problem that stops sync, in the danger colour, with what to do about it.
class _DangerBlock extends StatelessWidget {
  const _DangerBlock({
    required this.title,
    required this.body,
    required this.action,
  });

  final String title;
  final String body;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(Spacing.md + 4),
        decoration: BoxDecoration(
          color: colors.danger.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(Radii.md),
          border: Border.all(color: colors.danger.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            Icon(MemukiIcons.warning, color: colors.danger),
            const SizedBox(width: Spacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: context.type.bodyStrong),
                  const SizedBox(height: Spacing.xs),
                  Text(
                    body,
                    style: context.type.body.copyWith(color: colors.textMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: Spacing.md),
            action,
          ],
        ),
      ),
    );
  }
}

/// What sync needs the user to know while signed in, as the rail shows it:
/// it can't continue until the app or server is updated ([mismatch]), the
/// device's clock is off ([clockWrong]), or there are changes to sync or a
/// sync is running ([pending]).
({SyncProtocolMismatch? mismatch, bool clockWrong, bool pending}) syncTrouble(
  WidgetRef ref,
) {
  final sync = ref.watch(syncEngineProvider);
  final signedIn = ref.watch(syncAccountProvider) != null;
  return (
    mismatch: signedIn && !sync.running
        ? switch (sync.error) {
            final SyncProtocolMismatch e => e,
            _ => null,
          }
        : null,
    // Sync corrects for it, so it waits while there's syncing to show.
    clockWrong: signedIn && sync.clockWrong,
    pending: signedIn && (sync.pending || sync.running),
  );
}

/// A row saying sync can't continue or the clock is off, opening Settings
/// → Sync; nothing otherwise. For windows without the rail, which says so.
class SyncTroubleRow extends ConsumerWidget {
  const SyncTroubleRow({super.key, this.spacing = 0});

  /// Space below the row, when there is one.
  final double spacing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final trouble = syncTrouble(ref);
    final sync = ref.watch(syncEngineProvider);
    final (title, detail, color) = switch (trouble) {
      (mismatch: final m?, clockWrong: _, pending: _) => (
        l10n.syncCantSync,
        m.serverOlder
            ? l10n.syncServerOutdatedShort
            : l10n.syncAppOutdatedShort,
        colors.danger,
      ),
      (mismatch: null, clockWrong: true, pending: false) => (
        l10n.syncUnreliable,
        syncClockOffShortText(l10n, sync.clockOffset),
        colors.warning,
      ),
      _ => (null, null, null),
    };
    if (title == null) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(bottom: spacing),
      child: RowGroup(
        children: [
          ListRow(
            leading: Icon(MemukiIcons.warning, color: color),
            title: title,
            subtitle: detail,
            onTap: () => const SyncRoute().go(context),
          ),
        ],
      ),
    );
  }
}

/// Pulling [child] down syncs now, while signed in to sync.
class PullToSync extends ConsumerWidget {
  const PullToSync({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(syncAccountProvider) == null) return child;
    return RefreshIndicator.adaptive(
      color: context.colors.accent.base,
      // Below the phone's top bar when the page scrolls under it.
      edgeOffset: MediaQuery.paddingOf(context).top,
      onRefresh: ref.read(syncEngineProvider.notifier).syncNow,
      child: child,
    );
  }
}

/// While a sync moves data, a pill saying so, for windows without the rail.
/// Quick checks that find nothing to move don't show.
class SyncProgressPill extends ConsumerWidget {
  const SyncProgressPill({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final status = ref.watch(syncEngineProvider);
    final show =
        ref.watch(syncAccountProvider) != null &&
        status.running &&
        status.total > 0;
    return IgnorePointer(
      child: AnimatedSwitcher(
        duration: Motion.enabled(context) ? Motion.standard : Duration.zero,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, 0.5),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        ),
        child: !show
            ? const SizedBox.shrink()
            : Semantics(
                liveRegion: true,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.md,
                    vertical: Spacing.sm,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceRaised,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: colors.border),
                    boxShadow: const [
                      BoxShadow(color: Color(0x1F000000), blurRadius: 12),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Spinner(size: 14),
                      const SizedBox(width: Spacing.sm),
                      Text(
                        syncProgressText(l10n, status) ??
                            syncRunningText(l10n, status),
                        style: context.type.caption.copyWith(
                          color: colors.textMuted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
