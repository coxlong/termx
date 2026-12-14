import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../host_store.dart';
import '../l10n/termx_l10n.dart';
import '../theme/termx_theme.dart';
import '../ui/common_widgets.dart';
import '../ui/line_icon.dart';

/// Immutable summary of an open tab for the Cross-Host × Session Switcher Sheet.
class SwitcherTabItem {
  const SwitcherTabItem({
    required this.tabId,
    this.hasDraft = false,
    required this.host,
    required this.sessionLabel,
    required this.isActive,
    required this.isConnected,
    this.isConnecting = false,
    required this.type,
    required this.isFile,
  });

  final String tabId;
  final bool hasDraft;
  final HostProfile host;
  final String sessionLabel;
  final String type;
  final bool isFile;
  final bool isActive;
  final bool isConnected;
  final bool isConnecting;
}

/// Only open sessions appear here. The host picker lives in the new-session sheet.
class WorkspaceSwitcherSheet extends StatelessWidget {
  const WorkspaceSwitcherSheet({
    super.key,
    required this.tabs,
    required this.onSelectTab,
    required this.onCloseTab,
    required this.onNewSession,
  });

  final List<SwitcherTabItem> tabs;
  final ValueChanged<String> onSelectTab;
  final ValueChanged<String> onCloseTab;
  final VoidCallback onNewSession;

  @override
  Widget build(BuildContext context) {
    final p = TermxPalette.of(context);
    final l10n = context.l10n;
    final groups = <String, List<SwitcherTabItem>>{};
    final active = tabs.where((t) => t.isActive).firstOrNull;
    if (active != null) groups[active.host.id] = [];
    for (final tab in tabs) {
      groups.putIfAbsent(tab.host.id, () => []).add(tab);
    }
    return TermxSheetFrame(
      title: l10n.switchWorkspace,
      trailing: IconButton(
        tooltip: l10n.newSession,
        onPressed: onNewSession,
        icon: LineIcon(Glyph.plus, color: p.accent),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final group in groups.values) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(11, 8, 10, 6),
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      group.first.host.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TermxTypography.caption(p.ink2),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      group.first.host.displayAddress,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TermxTypography.mono(
                        color: p.ink3,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            TermxSettingsGroup(
              children: [
                for (final tab in group)
                  SessionListRow(
                    key: ValueKey(tab.tabId),
                    tab: tab,
                    onTap: () => onSelectTab(tab.tabId),
                    onClose: () => onCloseTab(tab.tabId),
                  ),
              ],
            ),
            const SizedBox(height: 14),
          ],
        ],
      ),
    );
  }
}

class SessionListRow extends StatelessWidget {
  const SessionListRow({
    super.key,
    required this.tab,
    required this.onTap,
    required this.onClose,
  });
  final SwitcherTabItem tab;
  final VoidCallback onTap;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = TermxPalette.of(context);
    final color = tab.isActive ? p.accent : p.ink;
    final file = tab.isFile;
    return Material(
      borderRadius: TermxRadius.brMd,
      clipBehavior: Clip.antiAlias,
      color: tab.isActive
          ? Color.lerp(p.card, p.accent, .085)
          : Colors.transparent,
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 6, 14),
                child: Row(
                  children: [
                    if (!tab.isConnected) ...[
                      TermxLiveDot(
                        size: 6,
                        color: tab.isConnecting ? p.warn : p.ink3,
                      ),
                      const SizedBox(width: 5),
                    ],
                    LineIcon(
                      file ? Glyph.folder : Glyph.shell,
                      size: 17,
                      color: tab.isActive ? p.accent : p.ink3,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        tab.sessionLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TermxTypography.mono(
                          color: color,
                          fontSize: 14,
                          fontWeight: tab.isActive
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                    if (tab.hasDraft) TermxLiveDot(size: 6, color: p.accent),
                    if (tab.type != tab.sessionLabel) ...[
                      const SizedBox(width: 8),
                      Text(tab.type, style: TermxTypography.caption(p.ink3)),
                    ],
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: context.l10n.closeTab,
            onPressed: onClose,
            icon: LineIcon(Glyph.close, size: 16, color: p.ink3),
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
    Navigator.pop(context, (kind: SessionActionKind.rename, newName: next));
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
          if (hasTmux && widget.isConnected) ...[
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
              onPressed: _saveName,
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
                onTap: () => Navigator.pop(context, (
                  kind: SessionActionKind.closeTab,
                  newName: null,
                )),
              ),
            ],
          ),
          if (hasTmux && widget.isConnected) ...[
            const SizedBox(height: TermxSpacing.stackGap),
            TermxDangerSoftButton(
              label: l10n.killRemoteTmux,
              onPressed: () => Navigator.pop(context, (
                kind: SessionActionKind.killRemote,
                newName: null,
              )),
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
  builder: (_) =>
      _RenameSessionSheet(hostName: hostName, currentName: currentName),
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
          TermxPrimaryButton(label: l10n.saveSessionName, onPressed: _save),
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
        titleLeading: Icon(
          Icons.shield_outlined,
          size: 22,
          color: palette.accent,
        ),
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
        titleLeading: Icon(
          Icons.warning_amber_rounded,
          size: 22,
          color: palette.danger,
        ),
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
