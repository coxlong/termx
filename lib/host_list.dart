import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'connection_credentials.dart';
import 'gesture_guide_sheet.dart';
import 'host_editor.dart';
import 'host_store.dart';
import 'key_vault.dart';
import 'l10n/termx_l10n.dart';
import 'platform/session_keep_alive.dart';
import 'platform/terminal_platform.dart';
import 'settings_sheet.dart';
import 'settings_store.dart';
import 'terminal_page.dart';
import 'theme/termx_theme.dart';
import 'ui/common_widgets.dart';
import 'ui/swipeable_host_row.dart';
import 'ui/workspace_art.dart';

enum _HostAction {
  newSession,
  openMonitor,
  togglePin,
  copyAddress,
  edit,
  forgetKey,
  forgetPassword,
  forgetFingerprint,
  delete,
}

class HostList extends StatefulWidget {
  const HostList({
    super.key,
    required this.store,
    this.settingsController,
    this.keyVault,
    this.keepAliveBridge,
  });

  final HostStore store;
  final SettingsController? settingsController;
  final KeyVault? keyVault;
  final SessionKeepAliveBridge? keepAliveBridge;

  @override
  State<HostList> createState() => _HostListState();
}

class _HostListState extends State<HostList> {
  final _workspace = GlobalKey<TerminalWorkspaceState>();
  SettingsController? _fallbackSettings;
  KeyVault? _fallbackVault;
  SessionKeepAliveBridge? _fallbackKeepAlive;

  List<HostProfile>? _hosts;
  List<StoredKeyProfile> _vaultKeys = const [];
  bool _loadFailed = false;
  bool _saving = false;
  bool _showingTerminals = false;
  String? _swipedHostId;
  String? _search;

  void _setSearch(String? query) {
    setState(() {
      _swipedHostId = null;
      _search = query;
    });
  }

  Future<void> _pendingHostMutation = Future.value();

  SettingsController get _settings =>
      widget.settingsController ??
      (_fallbackSettings ??= SettingsController(persist: false));

  KeyVault get _keyVault => widget.keyVault ?? (_fallbackVault ??= KeyVault());

  SessionKeepAliveBridge get _keepAlive =>
      widget.keepAliveBridge ??
      (_fallbackKeepAlive ??= SessionKeepAliveBridge());

  void _clearSwipe() {
    if (_swipedHostId != null) setState(() => _swipedHostId = null);
  }

  void _showHosts() {
    setState(() {
      _showingTerminals = false;
      _swipedHostId = null;
    });
    _syncPlatformKeepAlive();
  }

  void _onTabsChanged() {
    if (mounted) {
      setState(() {});
      _syncPlatformKeepAlive();
    }
  }

  void _syncPlatformKeepAlive() {
    if (!mounted) return;
    final settings = _settings.settings;
    final snapshots = _workspace.currentState?.tabSnapshots ?? const [];
    final connectedCount = snapshots.where((t) => t.isConnected).length;
    final keepScreen =
        settings.keepScreenOn && _showingTerminals && snapshots.isNotEmpty;
    unawaited(_keepAlive.setKeepScreenOn(keepScreen));
    final l10n = context.l10n;
    unawaited(
      _keepAlive.updateKeepAlive(
        active: settings.backgroundKeepAlive && connectedCount > 0,
        sessionCount: connectedCount,
        title: l10n.keepAliveNotificationTitle(connectedCount),
        body: l10n.keepAliveNotificationBody,
      ),
    );
  }

  void _enterWorkspace(
    void Function(TerminalWorkspaceState ws) action, {
    bool postFrame = false,
  }) {
    _clearSwipe();
    if (_search != null) _setSearch(null);
    if (!postFrame) {
      final ws = _workspace.currentState;
      if (ws != null) action(ws);
    }
    setState(() => _showingTerminals = true);
    _syncPlatformKeepAlive();
    if (postFrame) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ws = _workspace.currentState;
        if (mounted && ws != null) {
          action(ws);
          _syncPlatformKeepAlive();
        }
      });
    }
  }

  void _openHost(HostProfile host) =>
      _enterWorkspace((ws) => ws.openHost(host));

  void _openTab(String tabId) => _enterWorkspace((ws) => ws.openTabById(tabId));

  void _openHostMonitor(HostProfile host) =>
      _enterWorkspace((ws) => ws.openHostMonitor(host), postFrame: true);

  void _openHostSftp(HostProfile host) =>
      _enterWorkspace((ws) => ws.openHostSftp(host), postFrame: true);

  void _openNewSession(HostProfile host) => _enterWorkspace(
    (ws) => ws.openNewSessionForHost(host, returnToHostsOnCancel: true),
    postFrame: true,
  );

  Future<void> _enqueueHostMutation(Future<void> Function() action) {
    final run = _pendingHostMutation.then((_) => action());
    _pendingHostMutation = run.catchError((Object _) {});
    return run;
  }

  Future<void> _saveTransformed(
    List<HostProfile> Function(List<HostProfile> current) transform,
  ) => _enqueueHostMutation(() async {
    final current = _hosts;
    if (current == null) return;
    final next = transform(current);
    await widget.store.saveHosts(next);
    if (mounted) setState(() => _hosts = next);
  });

  Future<void> _onHostConnected(HostProfile connectedHost) async {
    if (connectedHost.isTemporary) return;
    try {
      await _saveTransformed((hosts) {
        final index = hosts.indexWhere((h) => h.id == connectedHost.id);
        if (index == -1) return hosts;
        return [
          for (var i = 0; i < hosts.length; i++)
            if (i == index)
              hosts[i].copyWith(lastConnectedAt: DateTime.now())
            else
              hosts[i],
        ];
      });
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    TerminalPlatform.channel.setMethodCallHandler((call) async {
      if (call.method == 'openTab' && call.arguments is String) {
        _openNotificationTab(call.arguments as String);
      }
    });
    unawaited(
      TerminalPlatform.takeNotificationTab().then((tabId) {
        if (tabId != null) _openNotificationTab(tabId);
      }),
    );
    _settings.addListener(_onSettingsChanged);
    _load();
    unawaited(_loadVaultKeys());
  }

  void _openNotificationTab(String tabId) {
    if (!mounted || _workspace.currentState?.hasTab(tabId) != true) {
      return;
    }
    // A notification must not discard a draft or interrupt a file save.
    final navigator = Navigator.of(context);
    navigator.popUntil(
      (route) =>
          route.isFirst || route.popDisposition == RoutePopDisposition.doNotPop,
    );
    if (!navigator.canPop()) _openTab(tabId);
  }

  @override
  void didUpdateWidget(covariant HostList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settingsController != widget.settingsController) {
      (oldWidget.settingsController ?? _fallbackSettings)?.removeListener(
        _onSettingsChanged,
      );
      _settings.addListener(_onSettingsChanged);
    }
  }

  void _onSettingsChanged() {
    if (mounted) _syncPlatformKeepAlive();
  }

  Future<void> _loadVaultKeys() async {
    try {
      final keys = await _keyVault.loadKeys();
      if (mounted) setState(() => _vaultKeys = keys);
    } catch (_) {
      // Ignore vault read errors in environments without platform storage.
    }
  }

  Future<void> _importHosts(List<HostProfile> added) async {
    if (added.isEmpty) return;
    await _saveTransformed((hosts) => [...hosts, ...added]);
  }

  @override
  void dispose() {
    TerminalPlatform.channel.setMethodCallHandler(null);
    _settings.removeListener(_onSettingsChanged);
    unawaited(_keepAlive.dispose());
    _fallbackSettings?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loadFailed = false);
    try {
      final hosts = await widget.store.loadHosts();
      if (mounted) setState(() => _hosts = hosts);
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  Future<void> _update(Future<void> Function() update) async {
    setState(() => _saving = true);
    try {
      await update();
    } catch (_) {
      if (!mounted) return;
      showTermxToast(context, context.l10n.saveFailed);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openEditor({
    HostProfile? previous,
    bool quickConnect = false,
  }) async {
    _clearSwipe();
    var hasSavedKey = false;
    var hasSavedPassword = false;
    if (previous != null) {
      try {
        if (previous.authMethod == AuthMethod.privateKey) {
          hasSavedKey = (await widget.store.readPrivateKey(previous)) != null;
        } else {
          final pw = await widget.store.readPassword(previous);
          hasSavedPassword = pw != null && pw.isNotEmpty;
        }
      } catch (_) {}
    }
    if (!mounted) return;
    final result = await showHostEditorSheet(
      context,
      host: previous,
      hasSavedPrivateKey: hasSavedKey,
      hasSavedPassword: hasSavedPassword,
      quickConnect: quickConnect,
      vaultKeys: _vaultKeys,
    );
    if (result == null || !mounted) return;
    final host = result.profile;

    if (!result.saveToList) {
      await _primeInlineCredentials(host, result);
      if (mounted) _openHost(host);
      return;
    }

    if (_hosts == null) {
      if (mounted) showTermxToast(context, context.l10n.saveFailed);
      return;
    }

    var savedOk = false;
    await _update(() async {
      if (previous == null) {
        await _saveTransformed((hosts) => [...hosts, host]);
        if (result.passwordToSave != null) {
          await widget.store.rememberPassword(host, result.passwordToSave!);
        }
        if (result.privateKeyToSave != null) {
          await widget.store.rememberPrivateKey(host, result.privateKeyToSave!);
        }
        savedOk = true;
        return;
      }
      final connectionChanged = !host.hasSameConnectionAs(previous);
      await _saveTransformed(
        (hosts) => [
          for (final item in hosts)
            if (item.id == host.id) host else item,
        ],
      );
      if (!connectionChanged && result.forgetSavedPrivateKey) {
        await widget.store.forgetPrivateKey(previous);
      }
      if (!connectionChanged && result.forgetSavedPassword) {
        await widget.store.forgetPassword(previous);
      }
      if (result.passwordToSave != null) {
        await widget.store.rememberPassword(host, result.passwordToSave!);
      }
      if (result.privateKeyToSave != null) {
        await widget.store.rememberPrivateKey(host, result.privateKeyToSave!);
      }
      _workspace.currentState?.updateHost(host);
      if (result.forgetSavedPrivateKey ||
          result.forgetSavedPassword ||
          result.privateKeyToSave != null ||
          result.passwordToSave != null) {
        _workspace.currentState?.clearHostCredentials(host.id);
      }
      if (connectionChanged) {
        try {
          if (previous.authMethod == AuthMethod.password) {
            await widget.store.forgetPassword(previous);
          } else {
            await widget.store.forgetPrivateKey(previous);
          }
        } catch (_) {
          if (!mounted) return;
          showTermxToast(context, context.l10n.updatedHostOldCredFailed);
        }
      }
      savedOk = true;
    });

    if (savedOk && result.connectAfterSave && mounted) {
      _openHost(host);
    }
  }

  Future<void> _primeInlineCredentials(
    HostProfile host,
    HostEditorResult result,
  ) async {
    final ws = _workspace.currentState;
    if (ws == null) return;
    if (result.passwordToSave != null) {
      ws.primeHostCredentials(
        host,
        ConnectionCredentials.password(result.passwordToSave!),
      );
      return;
    }
    final pem = result.privateKeyToSave;
    if (pem == null) return;
    final inspected = TermxPemKeyField.inspect(pem);
    if (inspected.pem == null) return;
    if (inspected.encrypted) {
      ws.primeHostPendingPrivateKey(host, inspected.pem!);
      return;
    }
    try {
      final keys = await decodePrivateKeyPem(inspected.pem!);
      if (keys.isNotEmpty) {
        ws.primeHostCredentials(host, ConnectionCredentials.key(keys, null));
      }
    } catch (_) {
      ws.primeHostPendingPrivateKey(host, inspected.pem!);
    }
  }

  Future<void> _edit([HostProfile? previous]) =>
      _openEditor(previous: previous, quickConnect: false);

  Future<void> _quickConnect() => _openEditor(quickConnect: true);

  Future<void> _showHostActionsSheet(HostProfile host) async {
    _clearSwipe();
    final l10n = context.l10n;
    final action = await showTermxSheet<_HostAction>(
      context,
      builder: (sheetCtx) {
        final palette = TermxPalette.of(sheetCtx);
        return TermxSheetFrame(
          title: host.name,
          subtitle: host.address,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TermxSettingsGroup(
                children: [
                  TermxSettingsRow(
                    label: l10n.newSession,
                    leading: Icon(
                      Icons.add_rounded,
                      size: TermxSizes.iconBar,
                      color: palette.ink2,
                    ),
                    onTap: () =>
                        Navigator.pop(sheetCtx, _HostAction.newSession),
                  ),
                  TermxSettingsRow(
                    label: l10n.serverMonitor,
                    leading: Icon(
                      Icons.monitor_heart_outlined,
                      size: TermxSizes.iconBar,
                      color: palette.ink2,
                    ),
                    onTap: () =>
                        Navigator.pop(sheetCtx, _HostAction.openMonitor),
                  ),
                  TermxSettingsRow(
                    label: l10n.edit,
                    leading: Icon(
                      Icons.edit_rounded,
                      size: TermxSizes.iconMd,
                      color: palette.ink2,
                    ),
                    onTap: () => Navigator.pop(sheetCtx, _HostAction.edit),
                  ),
                  TermxSettingsRow(
                    label: host.pinned
                        ? l10n.hostActionUnpin
                        : l10n.hostActionPin,
                    leading: Icon(
                      Icons.push_pin_rounded,
                      size: TermxSizes.iconMd,
                      color: host.pinned ? palette.accent : palette.ink2,
                    ),
                    onTap: () => Navigator.pop(sheetCtx, _HostAction.togglePin),
                  ),
                  TermxSettingsRow(
                    label: l10n.hostActionCopySsh,
                    leading: Icon(
                      Icons.content_copy_rounded,
                      size: TermxSizes.iconMd,
                      color: palette.ink2,
                    ),
                    onTap: () =>
                        Navigator.pop(sheetCtx, _HostAction.copyAddress),
                  ),
                  if (host.authMethod == AuthMethod.privateKey)
                    TermxSettingsRow(
                      label: l10n.hostActionForgetKey,
                      leading: Icon(
                        Icons.key_off_rounded,
                        size: TermxSizes.iconMd,
                        color: palette.ink2,
                      ),
                      onTap: () =>
                          Navigator.pop(sheetCtx, _HostAction.forgetKey),
                    )
                  else
                    TermxSettingsRow(
                      label: l10n.hostActionForgetPassword,
                      leading: Icon(
                        Icons.lock_reset_rounded,
                        size: TermxSizes.iconMd,
                        color: palette.ink2,
                      ),
                      onTap: () =>
                          Navigator.pop(sheetCtx, _HostAction.forgetPassword),
                    ),
                  TermxSettingsRow(
                    label: l10n.hostActionForgetFingerprint,
                    leading: Icon(
                      Icons.fingerprint_rounded,
                      size: TermxSizes.iconMd,
                      color: palette.ink2,
                    ),
                    onTap: () =>
                        Navigator.pop(sheetCtx, _HostAction.forgetFingerprint),
                  ),
                ],
              ),
              const SizedBox(height: TermxSpacing.stackGap),
              TermxDangerSoftButton(
                label: l10n.delete,
                onPressed: () => Navigator.pop(sheetCtx, _HostAction.delete),
              ),
            ],
          ),
        );
      },
    );
    if (action != null && mounted) await _selectAction(host, action);
  }

  Future<void> _selectAction(HostProfile host, _HostAction action) async {
    final l10n = context.l10n;
    switch (action) {
      case _HostAction.newSession:
        _openNewSession(host);
        return;
      case _HostAction.openMonitor:
        _openHostMonitor(host);
        return;
      case _HostAction.copyAddress:
        await Clipboard.setData(ClipboardData(text: host.sshCommand));
        if (mounted) {
          showTermxToast(context, l10n.copiedSshCommand(host.address));
        }
        return;
      case _HostAction.togglePin:
        await _update(() async {
          await _saveTransformed(
            (hosts) => [
              for (final item in hosts)
                if (item.id == host.id)
                  item.copyWith(pinned: !item.pinned)
                else
                  item,
            ],
          );
        });
        return;
      case _HostAction.edit:
        await _edit(host);
        return;
      case _HostAction.forgetKey:
      case _HostAction.forgetPassword:
      case _HostAction.forgetFingerprint:
      case _HostAction.delete:
        break;
    }

    final (title, isDestructive) = switch (action) {
      _HostAction.forgetKey => (l10n.confirmForgetKeyTitle, false),
      _HostAction.forgetPassword => (l10n.confirmForgetPasswordTitle, false),
      _HostAction.forgetFingerprint => (
        l10n.confirmForgetFingerprintTitle,
        false,
      ),
      _HostAction.delete => (l10n.confirmDeleteHostTitle(host.name), true),
      _ => throw StateError('Unhandled action'),
    };
    if (!mounted) return;
    final confirmed = await showTermxConfirmSheet(
      context,
      title: title,
      subtitle: host.address,
      message: action == _HostAction.forgetFingerprint
          ? l10n.forgetFingerprintDisconnects
          : null,
      confirmLabel: isDestructive ? l10n.delete : l10n.confirm,
      destructive: isDestructive,
      destructiveIcon: Icons.delete_outline_rounded,
    );
    if (!confirmed || !mounted) return;
    await _update(() async {
      switch (action) {
        case _HostAction.forgetKey:
          await widget.store.forgetPrivateKey(host);
          if (host.keyId != null) {
            final unlinked = host.copyWith(clearKeyId: true);
            await _saveTransformed(
              (hosts) => [
                for (final item in hosts)
                  if (item.id == host.id) unlinked else item,
              ],
            );
            _workspace.currentState?.updateHost(unlinked);
          }
          _workspace.currentState?.clearHostCredentials(host.id);
        case _HostAction.forgetPassword:
          await widget.store.forgetPassword(host);
          _workspace.currentState?.clearHostCredentials(host.id);
        case _HostAction.forgetFingerprint:
          _workspace.currentState?.invalidateEndpoint(host.endpoint);
          await widget.store.forgetFingerprint(host);
        case _HostAction.delete:
          await Future.wait([
            widget.store.forgetPrivateKey(host),
            widget.store.forgetPassword(host),
          ]);
          await _saveTransformed(
            (hosts) => hosts.where((item) => item.id != host.id).toList(),
          );
          _workspace.currentState?.closeHostTabs(host.id);
        default:
          break;
      }
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_showingTerminals && _search == null,
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) return;
      if (!_showingTerminals) {
        _setSearch(null);
        return;
      }
      if (_workspace.currentState?.handleBack() == true) return;
      _showHosts();
    },
    child: Stack(
      fit: StackFit.expand,
      children: [
        Visibility(
          visible: !_showingTerminals,
          maintainState: true,
          child: _buildHostList(),
        ),
        Visibility(
          visible: _showingTerminals,
          maintainState: true,
          child: TerminalWorkspace(
            key: _workspace,
            store: widget.store,
            hosts: _hosts ?? const [],
            settingsController: _settings,
            keyVault: _keyVault,
            vaultKeyCount: _vaultKeys.length,
            onVaultChanged: () {
              unawaited(_loadVaultKeys());
              for (final h in _hosts ?? const <HostProfile>[]) {
                if (h.keyId != null) {
                  _workspace.currentState?.clearHostCredentials(h.id);
                }
              }
            },
            onImportHosts: _importHosts,
            isVisible: _showingTerminals,
            onShowHosts: _showHosts,
            onTabsChanged: _onTabsChanged,
            onHostConnected: _onHostConnected,
            onAddHost: _edit,
          ),
        ),
      ],
    ),
  );

  Widget _buildHostList() {
    final hosts = _hosts;
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    final tabs =
        _workspace.currentState?.tabSnapshots ?? const <WorkspaceTabSnapshot>[];
    final hasContent = hosts != null && (hosts.isNotEmpty || tabs.isNotEmpty);

    return ListenableBuilder(
      listenable: _settings,
      builder: (context, _) => Scaffold(
        backgroundColor: palette.bg,
        body: TermxCanvasBackground(
          child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHomeHeader(palette, l10n, hasContent),
                Expanded(
                  child: switch (hosts) {
                    null => Center(
                      child: SingleChildScrollView(
                        child: TermxListState(
                          message: _loadFailed
                              ? l10n.loadHostsFailed
                              : l10n.loading,
                          icon: _loadFailed
                              ? Icons.error_outline_rounded
                              : null,
                          onRetry: _loadFailed ? _load : null,
                        ),
                      ),
                    ),
                    [] when _search == null && tabs.isEmpty => _EmptyHostState(
                      onAddHost: _edit,
                      onQuickConnect: _quickConnect,
                    ),
                    _ => _buildHomeContent(hosts, palette, l10n, tabs),
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHomeHeader(
    TermxPalette palette,
    TermxL10n l10n,
    bool hasContent,
  ) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: TermxSizes.homeMaxW),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          TermxSpacing.pagePx,
          TermxSpacing.s2,
          TermxSpacing.pagePx,
          TermxSpacing.s1,
        ),
        child: _search != null
            ? SizedBox(
                height: 48,
                child: TextField(
                  autofocus: true,
                  autocorrect: false,
                  onChanged: _setSearch,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: l10n.searchHosts,
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: IconButton(
                      tooltip: l10n.cancel,
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => _setSearch(null),
                    ),
                  ),
                ),
              )
            : Row(
                children: [
                  const TermxLogoMark(),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'TermX',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TermxTypography.title(palette.ink)
                          .copyWith(fontSize: 24, letterSpacing: -.95),
                    ),
                  ),
                  if (hasContent)
                    IconButton(
                      icon: const Icon(Icons.search_rounded, size: 24),
                      tooltip: l10n.searchHosts,
                      onPressed: () => _setSearch(''),
                    ),
                  IconButton(
                    icon: const Icon(Icons.tune_rounded, size: 22),
                    tooltip: l10n.settings,
                    onPressed: () {
                      _clearSwipe();
                      showSettingsSheet(
                        context,
                        controller: _settings,
                        keyVault: _keyVault,
                        vaultKeyCount: _vaultKeys.length,
                        onVaultChanged: () => unawaited(_loadVaultKeys()),
                        getHosts: () => _hosts ?? const [],
                        onImportHosts: _importHosts,
                      );
                    },
                  ),
                  if (hasContent) ...[
                    const SizedBox(width: 6),
                    IconButton.filled(
                      style: IconButton.styleFrom(
                        backgroundColor: palette.btnPrimaryBg,
                        foregroundColor: palette.btnPrimaryInk,
                        minimumSize: const Size.square(38),
                        shape: const RoundedRectangleBorder(
                          borderRadius: TermxRadius.brMd,
                        ),
                      ),
                      icon: const Icon(Icons.add_rounded, size: 22),
                      tooltip: l10n.addHost,
                      onPressed: _saving ? null : _edit,
                    ),
                  ],
                ],
              ),
      ),
    ),
  );

  Widget _buildHomeContent(
    List<HostProfile> hosts,
    TermxPalette palette,
    TermxL10n l10n,
    List<WorkspaceTabSnapshot> tabs,
  ) {
    final query = _search?.trim().toLowerCase() ?? '';
    bool matches(HostProfile host) =>
        query.isEmpty ||
        host.name.toLowerCase().contains(query) ||
        host.address.toLowerCase().contains(query);

    final byId = {for (final host in hosts) host.id: host};
    final sessions = <String, List<WorkspaceTabSnapshot>>{};
    for (final tab in tabs) {
      final host = byId.putIfAbsent(tab.host.id, () => tab.host);
      if (!matches(host) && !tab.sessionLabel.toLowerCase().contains(query)) {
        continue;
      }
      final group = sessions.putIfAbsent(host.id, () => []);
      if (tab.isActive) {
        group.insert(0, tab);
      } else {
        group.add(tab);
      }
    }
    // A host appears only once, including quick connections and results
    // that matched just one of its session names.
    final visible = byId.values
        .where((h) => matches(h) || sessions.containsKey(h.id))
        .toList();
    int priority(HostProfile host) {
      if (host.pinned) return 0;
      final group = sessions[host.id];
      if (group == null) return 3;
      return group.first.isActive ? 1 : 2;
    }

    final index = {for (final (i, h) in visible.indexed) h.id: i};
    visible.sort((a, b) {
      final order = priority(a).compareTo(priority(b));
      if (order != 0) return order;
      final recency = (b.lastConnectedAt?.microsecondsSinceEpoch ?? 0)
          .compareTo(a.lastConnectedAt?.microsecondsSinceEpoch ?? 0);
      return recency == 0 ? index[a.id]!.compareTo(index[b.id]!) : recency;
    });
    final showGestureTip =
        _search == null &&
        hosts.isNotEmpty &&
        !_settings.settings.gestureTipDismissed;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: _clearSwipe,
      child: NotificationListener<ScrollStartNotification>(
        onNotification: (_) {
          _clearSwipe();
          return false;
        },
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: TermxSizes.homeMaxW),
            child: CustomScrollView(
              key: _search == null ? const PageStorageKey('hosts') : null,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverPadding(
                  padding: TermxSpacing.paneScrollPadding,
                  sliver: SliverMainAxisGroup(
                    slivers: [
                      if (_search == null)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.only(left: 3, bottom: 4),
                            child: Row(
                              children: [
                                Semantics(
                                  header: true,
                                  child: Text(
                                    l10n.hosts,
                                    style: TermxTypography.section(palette.ink),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${visible.length}',
                                  style: TermxTypography.mono(
                                    color: palette.ink3,
                                    fontSize: 13,
                                  ),
                                ),
                                Expanded(
                                  child: Align(
                                    alignment: Alignment.centerRight,
                                    child: _QuickConnectButton(
                                      onTap: _saving ? null : _quickConnect,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (visible.isNotEmpty)
                        SliverList.builder(
                          itemCount: visible.length,
                          itemBuilder: (context, i) {
                            final host = visible[i];
                            final group =
                                sessions[host.id] ??
                                const <WorkspaceTabSnapshot>[];
                            return TermxListTileSurface(
                              key: ValueKey(host.id),
                              first: i == 0,
                              last: i == visible.length - 1,
                              indent: 16,
                              child: Column(
                                children: [
                                  _hostRow(host, group, palette, l10n),
                                  if (group.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        12,
                                        0,
                                        12,
                                        12,
                                      ),
                                      child: Material(
                                        color:
                                            group.any((tab) => tab.isConnected)
                                            ? palette.accentSoft
                                            : palette.cardIdle,
                                        borderRadius: TermxRadius.brSm,
                                        clipBehavior: Clip.antiAlias,
                                        child: Column(
                                          children: [
                                            for (final tab in group)
                                              _SessionRow(
                                                tab: tab,
                                                onTap: () =>
                                                    _openTab(tab.tabId),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            );
                          },
                        )
                      else
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 44),
                            child: Text(
                              l10n.noMatches,
                              textAlign: TextAlign.center,
                              style: TermxTypography.body(palette.ink3),
                            ),
                          ),
                        ),
                      if (showGestureTip)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.only(
                              top: TermxSpacing.stackGap,
                            ),
                            child: _HomeGestureTipBanner(
                              onOpenGuide: () {
                                _clearSwipe();
                                unawaited(showGestureGuideSheet(context));
                              },
                              onDismiss: () {
                                TermxFeedback.selection(context);
                                _settings.setGestureTipDismissed(true);
                              },
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _hostRow(
    HostProfile host,
    List<WorkspaceTabSnapshot> hostTabs,
    TermxPalette palette,
    TermxL10n l10n,
  ) {
    final isOpen = hostTabs.isNotEmpty;

    final rightContent = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          style: IconButton.styleFrom(
            minimumSize: const Size.square(44),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: Icon(Icons.folder_outlined, color: palette.ink3),
          tooltip: l10n.fileManager,
          onPressed: _saving ? null : () => _openHostSftp(host),
        ),
        if (!host.isTemporary)
          IconButton(
            style: IconButton.styleFrom(
              minimumSize: const Size.square(44),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: Icon(Icons.more_horiz_rounded, color: palette.ink3),
            tooltip: l10n.swipeMore,
            onPressed: _saving ? null : () => _showHostActionsSheet(host),
          ),
      ],
    );

    return SwipeableHostRow(
      isSwiped: _swipedHostId == host.id,
      hasAnySwipedRow: _swipedHostId != null,
      onDismissAnySwipe: _clearSwipe,
      enabled: !_saving,
      onSwipeChanged: (opened) {
        setState(() {
          if (opened) {
            _swipedHostId = host.id;
          } else if (_swipedHostId == host.id) {
            _swipedHostId = null;
          }
        });
      },
      onOpenMonitor: () => _openHostMonitor(host),
      onOpenSftp: () => _openHostSftp(host),
      onOpenMore: host.isTemporary ? null : () => _showHostActionsSheet(host),
      onTapRow: () {
        TermxFeedback.tap(context);
        if (isOpen) {
          _openTab(hostTabs.first.tabId);
        } else {
          _openHost(host);
        }
      },
      onLongPressRow: host.isTemporary
          ? null
          : () {
              if (_settings.settings.hapticFeedback) {
                HapticFeedback.mediumImpact();
              }
              _showHostActionsSheet(host);
            },
      leftContent: Semantics(
        label: isOpen ? l10n.switchWorkspace : l10n.connect,
        child: HostIdentity(host: host),
      ),
      rightContent: rightContent,
    );
  }
}

class _QuickConnectButton extends StatelessWidget {
  const _QuickConnectButton({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return TextButton.icon(
      style: TextButton.styleFrom(
        foregroundColor: palette.accent,
        minimumSize: const Size(44, 44),
        padding: const EdgeInsets.symmetric(horizontal: 6),
      ),
      onPressed: onTap,
      icon: const Icon(Icons.bolt_rounded, size: 18),
      label: Text(
        context.l10n.quickConnect,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class _SessionRow extends StatelessWidget {
  const _SessionRow({required this.tab, required this.onTap});
  final WorkspaceTabSnapshot tab;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = TermxPalette.of(context);
    final l10n = context.l10n;
    final (status, color) = tab.isConnected
        ? (l10n.connected, p.live)
        : tab.isConnecting
        ? (l10n.sshStageConnecting, p.warn)
        : (l10n.disconnected, p.ink3);
    final output =
        tab.isConnected &&
        tab.latestLine != tab.host.address &&
        tab.latestLine.isNotEmpty;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            children: [
              Semantics(
                label: output ? status : null,
                child: TermxLiveDot(color: color, size: 7),
              ),
              const SizedBox(width: 9),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth:
                      MediaQuery.sizeOf(context).width.clamp(0, 600) * .32,
                ),
                child: Text(
                  tab.sessionLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TermxTypography.mono(
                    color: p.ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  output ? tab.latestLine : status,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: output
                      ? TermxTypography.mono(color: p.ink2, fontSize: 12)
                      : TermxTypography.caption(p.ink3),
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, size: 17, color: p.ink3),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyHostState extends StatelessWidget {
  const _EmptyHostState({
    required this.onAddHost,
    required this.onQuickConnect,
  });

  final VoidCallback onAddHost;
  final VoidCallback onQuickConnect;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          TermxSpacing.s6,
          TermxSpacing.s6,
          TermxSpacing.s6,
          TermxSpacing.s5,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight:
                (constraints.maxHeight - TermxSpacing.s6 - TermxSpacing.s5)
                    .clamp(0.0, double.infinity),
          ),
          child: IntrinsicHeight(
            child: Column(
              children: [
                const Spacer(),
                const WorkspaceIllustration(),
                const SizedBox(height: TermxSpacing.s5),
                Text(
                  l10n.emptyTitle,
                  textAlign: TextAlign.center,
                  style: TermxTypography.title(palette.ink),
                ),
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 250),
                  child: Text(
                    l10n.emptyHint,
                    textAlign: TextAlign.center,
                    style: TermxTypography.body(
                      palette.ink3,
                      weight: FontWeight.w400,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: 196,
                  child: TermxPrimaryButton(
                    label: l10n.addHost,
                    icon: Icons.add_rounded,
                    onPressed: onAddHost,
                  ),
                ),
                const SizedBox(height: 4),
                _QuickConnectButton(onTap: onQuickConnect),
                const Spacer(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Subtle, one-line first-time gesture discovery hint on Home.
class _HomeGestureTipBanner extends StatelessWidget {
  const _HomeGestureTipBanner({
    required this.onOpenGuide,
    required this.onDismiss,
  });

  final VoidCallback onOpenGuide;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    return TermxCard(
      color: palette.card,
      radius: TermxRadius.brMd,
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () {
                TermxFeedback.tap(context);
                onOpenGuide();
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  TermxSpacing.s35,
                  TermxSpacing.s25,
                  TermxSpacing.s1,
                  TermxSpacing.s25,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.tips_and_updates_outlined,
                      size: TermxSizes.iconSm,
                      color: palette.accent,
                    ),
                    const SizedBox(width: TermxSpacing.s2),
                    Expanded(
                      child: Text(
                        l10n.homeGestureTip,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TermxTypography.caption(palette.ink2),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Tooltip(
            message: l10n.dismissTip,
            child: InkWell(
              onTap: onDismiss,
              borderRadius: TermxRadius.brPill,
              child: SizedBox(
                width: TermxSizes.touchMin,
                height: TermxSizes.touchMin,
                child: Icon(
                  Icons.close_rounded,
                  size: TermxSizes.iconXs,
                  color: palette.ink3,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
