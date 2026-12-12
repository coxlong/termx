import 'package:material_ui/material_ui.dart';

import '../l10n/termx_l10n.dart';
import '../theme/terminal_palettes.dart';
import '../theme/termx_theme.dart';
import '../ui/common_widgets.dart';
import 'terminal_pane.dart';

/// One fixed-height row for session switching and terminal actions.
class TerminalTopBar extends StatefulWidget {
  const TerminalTopBar({
    super.key,
    required this.chrome,
    required this.hostName,
    required this.sessionLabel,
    required this.status,
    required this.onBack,
    required this.onFiles,
    required this.onNewSession,
    required this.onMenu,
    required this.onSwitch,
    required this.onSessionActions,
    required this.onCycle,
    this.command,
  });

  final TermxTerminalChrome chrome;
  final String hostName;
  final String sessionLabel;
  final TerminalPaneStatus? status;
  final ({bool running, int? exitCode})? command;
  final VoidCallback onBack;
  final VoidCallback onFiles;
  final VoidCallback onNewSession;
  final VoidCallback onMenu;
  final VoidCallback onSwitch;
  final VoidCallback onSessionActions;
  final ValueChanged<int> onCycle;

  @override
  State<TerminalTopBar> createState() => _TerminalTopBarState();
}

class _TerminalTopBarState extends State<TerminalTopBar> {
  double _swipeDx = 0;

  @override
  Widget build(BuildContext context) {
    final chrome = widget.chrome;
    final l10n = context.l10n;
    final enabled = widget.status != null;
    Widget action(IconData icon, String label, VoidCallback? onTap) => Tooltip(
      message: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: TermxRadius.brSm,
        focusColor: chrome.dockActive,
        child: SizedBox.square(
          dimension: TermxSizes.topBar,
          child: Icon(
            icon,
            size: 21,
            color: onTap == null ? chrome.chromeSubtle : chrome.chromeMuted,
          ),
        ),
      ),
    );

    return Material(
      color: chrome.dock,
      child: SizedBox(
        height: TermxSizes.topBar,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: chrome.line, width: .75)),
          ),
          child: Row(
            children: [
              action(Icons.arrow_back_rounded, l10n.backToHosts, widget.onBack),
              Expanded(
                child: enabled
                    ? _selector(chrome, l10n)
                    : const SizedBox.shrink(),
              ),
              action(
                Icons.folder_outlined,
                l10n.fileManager,
                enabled ? widget.onFiles : null,
              ),
              action(
                Icons.add_rounded,
                l10n.newSession,
                enabled ? widget.onNewSession : null,
              ),
              action(
                Icons.more_horiz_rounded,
                l10n.terminalMenu,
                enabled ? widget.onMenu : null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _selector(TermxTerminalChrome chrome, TermxL10n l10n) {
    final (status, color) = switch (widget.status) {
      TerminalPaneStatus.connected => (l10n.connected, chrome.user),
      TerminalPaneStatus.connecting ||
      TerminalPaneStatus.preparing => (l10n.sshStageConnecting, chrome.warn),
      _ => (l10n.disconnected, chrome.muted),
    };
    final command = widget.command;
    final commandLabel = switch (command) {
      (running: true, exitCode: _) => l10n.shellCommandRunning,
      (running: false, exitCode: null) => l10n.shellCommandFinished,
      (running: false, exitCode: 0) => l10n.shellCommandSucceeded,
      (running: false, exitCode: final int code) => l10n.shellCommandFailed(
        code,
      ),
      null => null,
    };

    return Semantics(
      button: true,
      label: l10n.switchWorkspace,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) => _swipeDx = 0,
        onHorizontalDragUpdate: (event) => _swipeDx += event.delta.dx,
        onHorizontalDragEnd: (event) {
          final velocity = event.velocity.pixelsPerSecond.dx;
          final direction = velocity.abs() >= 280 ? velocity : _swipeDx;
          if (direction.abs() >= 36) {
            TermxFeedback.selection(context);
            widget.onCycle(direction < 0 ? 1 : -1);
          }
        },
        child: InkWell(
          borderRadius: TermxRadius.brSm,
          focusColor: chrome.dockActive,
          onTap: () {
            TermxFeedback.tap(context);
            widget.onSwitch();
          },
          onLongPress: () {
            TermxFeedback.confirm(context);
            widget.onSessionActions();
          },
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        widget.hostName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TermxTypography.body(
                          chrome.chrome,
                          weight: FontWeight.w600,
                          height: 1.25,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.expand_more_rounded,
                      size: 17,
                      color: chrome.chromeMuted,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              Flexible(
                child: Row(
                  children: [
                    Tooltip(
                      message: status,
                      child: TermxLiveDot(size: 7, color: color),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        widget.sessionLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TermxTypography.mono(
                          color: chrome.chromeMuted,
                          fontSize: 12,
                          height: 1.25,
                        ),
                      ),
                    ),
                    if (commandLabel != null && command != null) ...[
                      const SizedBox(width: 5),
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
            ],
          ),
        ),
      ),
    );
  }
}
