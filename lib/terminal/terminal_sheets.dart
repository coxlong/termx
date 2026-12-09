import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../host_store.dart';
import '../l10n/termx_l10n.dart';
import '../theme/termx_theme.dart';
import '../ui/common_widgets.dart';

/// Immutable summary of an open tab for the Cross-Host × Session Switcher Sheet.
class SwitcherTabItem {
  const SwitcherTabItem({
    required this.tabId,
    required this.host,
    required this.sessionLabel,
    required this.isActive,
    required this.isConnected,
    this.isConnecting = false,
  });

  final String tabId;
  final HostProfile host;
  final String sessionLabel;
  final bool isActive;
  final bool isConnected;
  final bool isConnecting;
}

/// Cross-Host × Session Switcher Sheet (opened via topbar center pill).
class WorkspaceSwitcherSheet extends StatelessWidget {
  const WorkspaceSwitcherSheet({
    super.key,
    required this.hosts,
    required this.tabs,
    required this.onSelectTab,
    required this.onCloseTab,
    required this.onNewSessionForHost,
    required this.onConnectIdleHost,
    this.onAddHost,
  });

  final List<HostProfile> hosts;
  final List<SwitcherTabItem> tabs;
  final ValueChanged<String> onSelectTab;
  final ValueChanged<String> onCloseTab;
  final ValueChanged<HostProfile> onNewSessionForHost;
  final ValueChanged<HostProfile> onConnectIdleHost;
  final VoidCallback? onAddHost;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;

    final tabsByHost = <String, List<SwitcherTabItem>>{};
    final hostById = <String, HostProfile>{};
    for (final h in hosts) {
      hostById[h.id] = h;
    }
    for (final t in tabs) {
      hostById.putIfAbsent(t.host.id, () => t.host);
      tabsByHost.putIfAbsent(t.host.id, () => []).add(t);
    }

    final orderedHosts = <HostProfile>[
      for (final id in tabsByHost.keys) hostById[id]!,
      for (final h in hosts)
        if (!tabsByHost.containsKey(h.id)) h,
    ];

    return TermxSheetFrame(
      title: l10n.switchWorkspace,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (orderedHosts.isEmpty)
            TermxCard(
              color: palette.sheetGroup,
              padding: TermxSpacing.cardPadding,
              child: Center(
                child: Text(
                  l10n.noOpenSessions,
                  style: TermxTypography.sub(palette.ink3),
                ),
              ),
            )
          else
            for (var i = 0; i < orderedHosts.length; i++) ...[
              if (i > 0) const SizedBox(height: TermxSpacing.stackGap),
              _SwitcherHostCard(
                host: orderedHosts[i],
                tabs: tabsByHost[orderedHosts[i].id] ?? const [],
                onSelectTab: onSelectTab,
                onCloseTab: onCloseTab,
                onNewSession: () => onNewSessionForHost(orderedHosts[i]),
                onConnectIdle: () => onConnectIdleHost(orderedHosts[i]),
              ),
            ],
          if (onAddHost != null) ...[
            const SizedBox(height: TermxSpacing.stackGap),
            TermxSecondaryButton(
              label: l10n.addHost,
              icon: Icons.add_rounded,
              onPressed: onAddHost,
            ),
          ],
        ],
      ),
    );
  }
}

class _SwitcherHostCard extends StatelessWidget {
  const _SwitcherHostCard({
    required this.host,
    required this.tabs,
    required this.onSelectTab,
    required this.onCloseTab,
    required this.onNewSession,
    required this.onConnectIdle,
  });

  final HostProfile host;
  final List<SwitcherTabItem> tabs;
  final ValueChanged<String> onSelectTab;
  final ValueChanged<String> onCloseTab;
  final VoidCallback onNewSession;
  final VoidCallback onConnectIdle;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    final hasLive = tabs.any((t) => t.isConnected);

    if (tabs.isEmpty) {
      return TermxPressable(
        pressedScale: 0.985,
        child: Container(
          decoration: BoxDecoration(
            color: palette.cardIdle,
            borderRadius: TermxRadius.brLg,
            border: palette.hairlineBorder,
          ),
          clipBehavior: Clip.antiAlias,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () {
                TermxFeedback.tap(context);
                onConnectIdle();
              },
              child: Padding(
                padding: TermxSpacing.cardPadding,
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            host.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TermxTypography.body(
                              palette.ink2,
                              weight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: TermxSpacing.s05),
                          Text(
                            host.address,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TermxTypography.mono(
                              fontSize: TermxTypography.metaSize,
                              color: palette.ink3,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: TermxSpacing.s2),
                    Container(
                      height: TermxSizes.ctrl,
                      padding: const EdgeInsets.symmetric(
                        horizontal: TermxSpacing.s35,
                      ),
                      decoration: BoxDecoration(
                        color: palette.isDark
                            ? palette.accentSoft
                            : palette.card,
                        borderRadius: TermxRadius.brPill,
                        boxShadow: palette.isDark ? null : palette.cardShadow,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        l10n.connect,
                        style: TermxTypography.sub(
                          palette.accent,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return TermxCard(
      color: palette.sheetGroup,
      padding: TermxSpacing.cardPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (hasLive) ...[
                const TermxLiveDot(),
                const SizedBox(width: TermxSpacing.s2),
              ],
              Flexible(
                child: Text(
                  host.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TermxTypography.body(
                    palette.ink,
                    weight: FontWeight.w600,
                  ),
                ),
              ),
              if (host.pinned) ...[
                const SizedBox(width: TermxSpacing.s15),
                Icon(
                  Icons.push_pin_rounded,
                  size: TermxSizes.iconXs,
                  color: palette.ink3,
                ),
              ],
            ],
          ),
          const SizedBox(height: TermxSpacing.s05),
          Text(
            host.address,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TermxTypography.mono(
              fontSize: TermxTypography.metaSize,
              color: palette.ink3,
            ),
          ),
          const SizedBox(height: TermxSpacing.s3),
          Wrap(
            spacing: TermxSpacing.s15,
            runSpacing: TermxSpacing.s15,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final tab in tabs)
                TermxSessionChip(
                  label: tab.sessionLabel,
                  isConnected: tab.isConnected,
                  isConnecting: tab.isConnecting,
                  isActive: tab.isActive,
                  onTap: () => onSelectTab(tab.tabId),
                  onClose: () => onCloseTab(tab.tabId),
                ),
              Tooltip(
                message: l10n.newSession,
                child: TermxPressable(
                  pressedScale: 0.90,
                  child: Material(
                    color: palette.accentSoft,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () {
                        TermxFeedback.tap(context);
                        onNewSession();
                      },
                      child: SizedBox(
                        width: TermxSizes.ctrl,
                        height: TermxSizes.ctrl,
                        child: Icon(
                          Icons.add_rounded,
                          size: TermxSizes.iconSm,
                          color: palette.accent,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

enum SessionActionKind { rename, closeTab, killRemote }

typedef SessionActionResult = ({SessionActionKind kind, String? newName});

/// Long-press Session Actions Sheet (rename, close tab, kill remote tmux).
class SessionActionsSheet extends StatefulWidget {
  const SessionActionsSheet({
    super.key,
    required this.hostName,
    required this.sessionLabel,
    required this.tmuxSession,
    required this.isConnected,
  });

  final String hostName;
  final String sessionLabel;
  final String? tmuxSession;
  final bool isConnected;

  @override
  State<SessionActionsSheet> createState() => _SessionActionsSheetState();
}

class _SessionActionsSheetState extends State<SessionActionsSheet> {
  late final _name = TextEditingController(text: widget.tmuxSession ?? '');
  String? _error;
  int _errorShake = 0;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _saveName() {
    final l10n = context.l10n;
    if (!widget.isConnected) {
      TermxFeedback.destructive(context);
      setState(() {
        _error = l10n.sessionRenameOffline;
        _errorShake++;
      });
      return;
    }
    final next = _name.text.trim();
    final err = next.isEmpty
        ? l10n.validateTmuxEmpty
        : validateTmuxSessionName(next, l10n: l10n);
    if (err != null) {
      TermxFeedback.destructive(context);
      setState(() {
        _error = err;
        _errorShake++;
      });
      return;
    }
    Navigator.pop(
      context,
      (kind: SessionActionKind.rename, newName: next),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final hasTmux = widget.tmuxSession != null;

    return TermxSheetFrame(
      title: l10n.sessionActions,
      subtitle: '${widget.hostName} / ${widget.sessionLabel}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasTmux) ...[
            TermxSettingsGroup(
              children: [
                TermxShake(
                  trigger: _errorShake,
                  child: TermxFormField(
                    label: l10n.quickSessionName,
                    controller: _name,
                    enabled: widget.isConnected,
                    hintText: l10n.renameSession,
                    errorText: _error,
                    mono: true,
                    textInputAction: TextInputAction.done,
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                    onSubmitted: (_) => _saveName(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: TermxSpacing.stackGap),
            TermxPrimaryButton(
              label: l10n.saveSessionName,
              onPressed: widget.isConnected ? _saveName : null,
            ),
            const SizedBox(height: TermxSpacing.stackGap),
          ],
          TermxSettingsGroup(
            children: [
              TermxSettingsRow(
                label: l10n.closeTab,
                leading: Icon(
                  Icons.close_rounded,
                  size: TermxSizes.iconMd,
                  color: TermxPalette.of(context).ink2,
                ),
                onTap: () => Navigator.pop(
                  context,
                  (kind: SessionActionKind.closeTab, newName: null),
                ),
              ),
            ],
          ),
          if (hasTmux && widget.isConnected) ...[
            const SizedBox(height: TermxSpacing.stackGap),
            TermxDangerSoftButton(
              label: l10n.killRemoteTmux,
              onPressed: () => Navigator.pop(
                context,
                (kind: SessionActionKind.killRemote, newName: null),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Focused sheet for renaming the active tmux session.
Future<String?> showRenameSessionSheet(
  BuildContext context, {
  required String hostName,
  required String currentName,
  Brightness? brightnessOverride,
}) => showTermxSheet<String>(
  context,
  brightnessOverride: brightnessOverride,
  builder: (_) => _RenameSessionSheet(
    hostName: hostName,
    currentName: currentName,
  ),
);

class _RenameSessionSheet extends StatefulWidget {
  const _RenameSessionSheet({
    required this.hostName,
    required this.currentName,
  });

  final String hostName;
  final String currentName;

  @override
  State<_RenameSessionSheet> createState() => _RenameSessionSheetState();
}

class _RenameSessionSheetState extends State<_RenameSessionSheet> {
  late final _name = TextEditingController(text: widget.currentName);
  String? _error;
  int _errorShake = 0;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final l10n = context.l10n;
    final next = _name.text.trim();
    final err = next.isEmpty
        ? l10n.validateTmuxEmpty
        : validateTmuxSessionName(next, l10n: l10n);
    if (err != null) {
      TermxFeedback.destructive(context);
      setState(() {
        _error = err;
        _errorShake++;
      });
      return;
    }
    Navigator.pop(context, next);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return TermxSheetFrame(
      title: l10n.renameSession,
      subtitle: '${widget.hostName} / ${widget.currentName}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          TermxSettingsGroup(
            children: [
              TermxShake(
                trigger: _errorShake,
                child: TermxFormField(
                  label: l10n.quickSessionName,
                  controller: _name,
                  autofocus: true,
                  hintText: l10n.renameSession,
                  errorText: _error,
                  mono: true,
                  textInputAction: TextInputAction.done,
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  onSubmitted: (_) => _save(),
                ),
              ),
            ],
          ),
          const SizedBox(height: TermxSpacing.s4),
          TermxPrimaryButton(
            label: l10n.saveSessionName,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}

/// First-connection SSH host key fingerprint verification sheet (`m-fp-light.png`).
Future<bool> showHostKeyVerifySheet(
  BuildContext context, {
  required String endpoint,
  required String algorithm,
  required String fingerprint,
}) async {
  final l10n = context.l10n;
  final confirmed = await showTermxSheet<bool>(
    context,
    builder: (sheetCtx) {
      final palette = TermxPalette.of(sheetCtx);
      final algoLabel = algorithm.toUpperCase().contains('SHA256')
          ? algorithm.toUpperCase()
          : '${algorithm.toUpperCase()} · SHA256';
      return TermxSheetFrame(
        title: l10n.verifyHostKeyTitle,
        subtitle: l10n.firstConnectSubtitle(endpoint),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: TermxSpacing.cardPadding,
              decoration: BoxDecoration(
                color: palette.sheetInput,
                borderRadius: TermxRadius.brMd,
                border: palette.hairlineBorder,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          algoLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TermxTypography.meta(
                            palette.ink3,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: TermxSpacing.s1),
                      Tooltip(
                        message: l10n.copy,
                        child: TermxPressable(
                          pressedScale: 0.90,
                          child: Material(
                            color: Colors.transparent,
                            shape: const CircleBorder(),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () {
                                TermxFeedback.tap(sheetCtx);
                                Clipboard.setData(
                                  ClipboardData(
                                    text: '$algorithm $fingerprint',
                                  ),
                                );
                                showTermxToast(sheetCtx, l10n.copied);
                              },
                              child: SizedBox(
                                width: TermxSizes.touchMin,
                                height: TermxSizes.touchMin,
                                child: Icon(
                                  Icons.content_copy_rounded,
                                  size: TermxSizes.iconSm,
                                  color: palette.ink3,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: TermxSpacing.s1),
                  SelectableText(
                    fingerprint,
                    style: TermxTypography.mono(
                      height: TermxTypography.lhProse,
                      color: palette.ink,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: TermxSpacing.stackGap),
            Row(
              children: [
                Expanded(
                  child: TermxSecondaryButton(
                    label: l10n.cancel,
                    onPressed: () => Navigator.pop(sheetCtx, false),
                  ),
                ),
                const SizedBox(width: TermxSpacing.itemGap),
                Expanded(
                  child: TermxPrimaryButton(
                    label: l10n.trustAndConnect,
                    onPressed: () => Navigator.pop(sheetCtx, true),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
  return confirmed == true;
}

/// Host key mismatch warning sheet (`m-mismatch-dark.png`).
Future<bool> showHostKeyMismatchSheet(
  BuildContext context, {
  required String endpoint,
  required String savedFingerprint,
  required String receivedFingerprint,
  String? algorithm,
}) async {
  final l10n = context.l10n;
  final trustAnyway = await showTermxSheet<bool>(
    context,
    builder: (sheetCtx) {
      final palette = TermxPalette.of(sheetCtx);
      final receivedHeader = algorithm != null && algorithm.isNotEmpty
          ? '${l10n.receivedFingerprint} · ${algorithm.toUpperCase()}'
          : l10n.receivedFingerprint;
      return TermxSheetFrame(
        title: l10n.hostKeyMismatchTitle,
        subtitle: endpoint,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.hostKeyMismatchBody(endpoint),
              style: TermxTypography.sub(
                palette.ink2,
                height: TermxTypography.lhProse,
              ),
            ),
            const SizedBox(height: TermxSpacing.stackGap),
            Container(
              padding: TermxSpacing.cardPadding,
              decoration: BoxDecoration(
                color: palette.sheetInput,
                borderRadius: TermxRadius.brMd,
                border: palette.hairlineBorder,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.savedFingerprint,
                    style: TermxTypography.meta(
                      palette.ink3,
                      weight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: TermxSpacing.s1),
                  SelectableText(
                    savedFingerprint,
                    style: TermxTypography.mono(
                      height: TermxTypography.lhProse,
                      color: palette.ink2,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: TermxSpacing.stackGap),
            Container(
              padding: TermxSpacing.cardPadding,
              decoration: BoxDecoration(
                color: palette.dangerSoft,
                borderRadius: TermxRadius.brMd,
                border: Border.all(color: palette.danger),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          receivedHeader,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TermxTypography.meta(
                            palette.danger,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: TermxSpacing.s1),
                      Tooltip(
                        message: l10n.copy,
                        child: TermxPressable(
                          pressedScale: 0.90,
                          child: Material(
                            color: Colors.transparent,
                            shape: const CircleBorder(),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () {
                                TermxFeedback.tap(sheetCtx);
                                Clipboard.setData(
                                  ClipboardData(
                                    text:
                                        algorithm != null &&
                                            algorithm.isNotEmpty
                                        ? '$algorithm $receivedFingerprint'
                                        : receivedFingerprint,
                                  ),
                                );
                                showTermxToast(sheetCtx, l10n.copied);
                              },
                              child: SizedBox(
                                width: TermxSizes.touchMin,
                                height: TermxSizes.touchMin,
                                child: Icon(
                                  Icons.content_copy_rounded,
                                  size: TermxSizes.iconSm,
                                  color: palette.danger,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: TermxSpacing.s1),
                  SelectableText(
                    receivedFingerprint,
                    style: TermxTypography.mono(
                      height: TermxTypography.lhProse,
                      color: palette.danger,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: TermxSpacing.stackGap),
            Row(
              children: [
                Expanded(
                  child: TermxPrimaryButton(
                    label: l10n.disconnect,
                    onPressed: () => Navigator.pop(sheetCtx, false),
                  ),
                ),
                const SizedBox(width: TermxSpacing.itemGap),
                Expanded(
                  child: TermxDangerSoftButton(
                    label: l10n.trustAnyway,
                    onPressed: () => Navigator.pop(sheetCtx, true),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
  return trustAnyway == true;
}
