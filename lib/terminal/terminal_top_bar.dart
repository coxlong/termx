import 'package:material_ui/material_ui.dart';

import '../l10n/termx_l10n.dart';
import '../theme/terminal_palettes.dart';
import '../theme/termx_theme.dart';
import '../ui/common_widgets.dart';
import '../ui/session_header.dart';
import '../ui/line_icon.dart';
import 'terminal_pane.dart';

/// One fixed-height row for session switching and terminal actions.
class TerminalTopBar extends StatelessWidget {
  const TerminalTopBar({
    super.key,
    required this.chrome,
    required this.hostName,
    required this.sessionLabel,
    required this.status,
    required this.onBack,
    required this.onFiles,
    required this.onNewSession,
    this.onLauncher,
    required this.onMenu,
    required this.onSwitch,
    required this.onSessionActions,
    required this.onCycle,
    this.command,
    this.count = 1,
  });

  final TermxTerminalChrome chrome;
  final int count;
  final String hostName;
  final String sessionLabel;
  final TerminalPaneStatus? status;
  final ({bool running, int? exitCode})? command;
  final VoidCallback onBack;
  final VoidCallback onFiles;
  final VoidCallback onNewSession;
  final VoidCallback? onLauncher;
  final VoidCallback onMenu;
  final VoidCallback onSwitch;
  final VoidCallback onSessionActions;
  final ValueChanged<int> onCycle;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final enabled = status != null;
    Widget action(
      Glyph glyph,
      String label,
      VoidCallback? onTap, {
      VoidCallback? onHold,
      double size = 20,
    }) => Tooltip(
      message: label,
      triggerMode: onHold == null
          ? TooltipTriggerMode.longPress
          : TooltipTriggerMode.manual,
      child: InkWell(
        onTap: onTap,
        onLongPress: onHold,
        borderRadius: TermxRadius.brSm,
        child: SizedBox.square(
          dimension: TermxSizes.topBar,
          child: Center(
            child: LineIcon(
              glyph,
              size: size,
              color: onTap == null ? chrome.chromeSubtle : chrome.chromeMuted,
            ),
          ),
        ),
      ),
    );

    return Material(
      color: chrome.bg,
      child: SizedBox(
        height: TermxSizes.topBar,
        child: Row(
          children: [
            action(Glyph.back, l10n.backToHosts, onBack),
            Expanded(
              child: enabled
                  ? _selector(chrome, l10n)
                  : const SizedBox.shrink(),
            ),
            action(
              Glyph.folder,
              l10n.fileManager,
              enabled ? onFiles : null,
              size: 19,
            ),
            Semantics(
              hint: l10n.gestureHoldPlus,
              child: action(
                Glyph.plus,
                l10n.newSsh,
                enabled ? onNewSession : null,
                onHold: enabled ? onLauncher : null,
                size: 22,
              ),
            ),
            action(
              Glyph.dots,
              l10n.terminalMenu,
              enabled ? onMenu : null,
              size: 18,
            ),
          ],
        ),
      ),
    );
  }

  Widget _selector(TermxTerminalChrome chrome, TermxL10n l10n) {
    final (statusLabel, color) = switch (status) {
      TerminalPaneStatus.connected => (l10n.connected, chrome.user),
      TerminalPaneStatus.connecting ||
      TerminalPaneStatus.preparing => (l10n.sshStageConnecting, chrome.warn),
      _ => (l10n.disconnected, chrome.muted),
    };
    final command = this.command;
    final commandLabel = switch (command) {
      (running: true, exitCode: _) => l10n.shellCommandRunning,
      (running: false, exitCode: null) => l10n.shellCommandFinished,
      (running: false, exitCode: 0) => l10n.shellCommandSucceeded,
      (running: false, exitCode: final int code) => l10n.shellCommandFailed(
        code,
      ),
      null => null,
    };

    return SessionHeader(
      count: count,
      color: chrome.chromeMuted,
      onSwitch: onSwitch,
      onActions: onSessionActions,
      onCycle: onCycle,
      child: Semantics(
        label: statusLabel,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (status != TerminalPaneStatus.connected) ...[
              TermxLiveDot(size: 6, color: color),
              const SizedBox(width: 5),
            ],
            Flexible(
              child: SessionTitle(
                host: hostName,
                session: sessionLabel,
                foreground: chrome.chrome,
                muted: chrome.muted,
              ),
            ),
            if (commandLabel != null && command != null) ...[
              const SizedBox(width: 4),
              Tooltip(
                message: commandLabel,
                child: Icon(
                  command.running
                      ? Icons.timelapse
                      : switch (command.exitCode) {
                          0 => Icons.check_rounded,
                          null => Icons.terminal,
                          _ => Icons.error_outline,
                        },
                  size: 14,
                  color: (command.exitCode ?? 0) != 0
                      ? chrome.err
                      : chrome.chromeMuted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
