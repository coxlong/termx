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
  });

  final String tabId;
  final HostProfile host;
  final String sessionLabel;
  final bool isActive;
  final bool isConnected;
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
            TermxSettingsGroup(
              children: [
                for (final host in orderedHosts)
                  _SwitcherHostGroupRow(
                    host: host,
                    tabs: tabsByHost[host.id] ?? const [],
                    onSelectTab: onSelectTab,
                    onCloseTab: onCloseTab,
                    onNewSession: () => onNewSessionForHost(host),
                    onConnectIdle: () => onConnectIdleHost(host),
                  ),
              ],
            ),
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

class _SwitcherHostGroupRow extends StatelessWidget {
  const _SwitcherHostGroupRow({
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
      return InkWell(
        onTap: onConnectIdle,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: TermxSpacing.cardP,
            vertical: TermxSpacing.s3,
          ),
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
                  color: palette.accentSoft,
                  borderRadius: TermxRadius.brPill,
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
      );
    }

    return Padding(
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
              Expanded(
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
              const SizedBox(width: TermxSpacing.s2),
              Text(
                host.address,
                style: TermxTypography.mono(
                  fontSize: TermxTypography.metaSize,
                  color: palette.ink3,
                ),
              ),
            ],
          ),
          const SizedBox(height: TermxSpacing.s25),
          Wrap(
            spacing: TermxSpacing.s15,
            runSpacing: TermxSpacing.s15,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final tab in tabs)
                TermxSessionChip(
                  label: tab.sessionLabel,
                  isConnected: tab.isConnected,
                  isActive: tab.isActive,
                  onTap: () => onSelectTab(tab.tabId),
                  onClose: () => onCloseTab(tab.tabId),
                ),
              Tooltip(
                message: l10n.newSession,
                child: Material(
                  color: palette.accentSoft,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: onNewSession,
                    child: SizedBox(
                      width: TermxSizes.chip,
                      height: TermxSizes.chip,
                      child: Icon(
                        Icons.add_rounded,
                        size: TermxSizes.iconSm,
                        color: palette.accent,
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

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _saveName() {
    final l10n = context.l10n;
    if (!widget.isConnected) {
      setState(() => _error = l10n.sessionRenameOffline);
      return;
    }
    final next = _name.text.trim();
    final err = next.isEmpty
        ? l10n.validateTmuxEmpty
        : validateTmuxSessionName(next, l10n: l10n);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    Navigator.pop(
      context,
      (kind: SessionActionKind.rename, newName: next),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    final hasTmux = widget.tmuxSession != null;

    return TermxSheetFrame(
      title: l10n.sessionActions,
      subtitle: '${widget.hostName} / ${widget.sessionLabel}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasTmux) ...[
            TextField(
              controller: _name,
              enabled: widget.isConnected,
              style: TermxTypography.mono(
                fontSize: TermxTypography.bodySize,
                color: palette.ink,
              ),
              autocorrect: false,
              decoration: InputDecoration(
                labelText: l10n.renameSession,
                prefixIcon: const Icon(
                  Icons.edit_outlined,
                  size: TermxSizes.iconMd,
                ),
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              onSubmitted: (_) => _saveName(),
            ),
            if (_error != null) ...[
              const SizedBox(height: TermxSpacing.s2),
              Text(_error!, style: TermxTypography.sub(palette.danger)),
            ],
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

/// First-connection SSH host key fingerprint verification sheet.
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
      return TermxSheetFrame(
        title: l10n.verifyHostKeyTitle,
        subtitle: endpoint,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: TermxSpacing.cardPadding,
              decoration: BoxDecoration(
                color: palette.sheetInput,
                borderRadius: TermxRadius.brLg,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        algorithm,
                        style: TermxTypography.meta(
                          palette.accent,
                          weight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      InkWell(
                        onTap: () {
                          Clipboard.setData(
                            ClipboardData(text: '$algorithm $fingerprint'),
                          );
                          showTermxToast(sheetCtx, l10n.copied);
                        },
                        child: Icon(
                          Icons.copy_rounded,
                          size: TermxSizes.iconSm,
                          color: palette.ink3,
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
            const SizedBox(height: TermxSpacing.s4),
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
                  flex: 2,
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
