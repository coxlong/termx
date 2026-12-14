import 'package:material_ui/material_ui.dart';

import '../host_store.dart';
import '../l10n/termx_l10n.dart';
import '../theme/termx_theme.dart';
import 'common_widgets.dart';
import 'line_icon.dart';

enum SessionKind { ssh, sftp, tmux }

enum LauncherShortcut { addHost, quickConnect }

typedef SessionTarget = ({HostProfile host, SessionKind kind});

class SessionLaunchBar extends StatelessWidget {
  const SessionLaunchBar({super.key, required this.onSelected});
  final ValueChanged<SessionKind> onSelected;

  @override
  Widget build(BuildContext context) {
    final p = TermxPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              context.l10n.newLabel,
              style: TermxTypography.sub(p.ink3),
            ),
          ),
          for (final kind in SessionKind.values)
            Flexible(
              flex: 1,
              fit: FlexFit.tight,
              child: InkWell(
                borderRadius: TermxRadius.brSm,
                onTap: () => onSelected(kind),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        kind == SessionKind.tmux
                            ? 'tmux'
                            : kind.name.toUpperCase(),
                        style: TermxTypography.mono(
                          color: p.ink,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class SessionLauncher extends StatelessWidget {
  const SessionLauncher({
    super.key,
    required this.hosts,
    this.currentId,
    required this.shortcuts,
  });

  final List<HostProfile> hosts;
  final String? currentId;
  final Set<LauncherShortcut> shortcuts;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = TermxPalette.of(context);
    return TermxSheetFrame(
      title: l.newSession,
      footer: shortcuts.isEmpty
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: p.hairline, width: .8)),
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                children: [
                  for (final shortcut in shortcuts)
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: p.ink2,
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                      ),
                      onPressed: () => Navigator.pop(context, shortcut),
                      icon: LineIcon(
                        shortcut == LauncherShortcut.addHost
                            ? Glyph.plus
                            : Glyph.bolt,
                        size: 16,
                      ),
                      label: Text(
                        shortcut == LauncherShortcut.addHost
                            ? l.addHost
                            : l.quickConnect,
                      ),
                    ),
                ],
              ),
            ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final host in hosts)
            _TargetRow(
              key: ValueKey(host.id),
              host: host,
              current: host.id == currentId,
            ),
        ],
      ),
    );
  }
}

class _TargetRow extends StatelessWidget {
  const _TargetRow({super.key, required this.host, required this.current});
  final HostProfile host;
  final bool current;
  @override
  Widget build(BuildContext context) {
    final p = TermxPalette.of(context);
    final l = context.l10n;
    Widget target(SessionKind kind, String label, Widget child) => Semantics(
      label: '${host.name} · $label',
      button: true,
      excludeSemantics: true,
      onTap: () => Navigator.pop(context, (host: host, kind: kind)),
      child: InkWell(
        borderRadius: TermxRadius.brSm,
        onTap: () {
          TermxFeedback.tap(context);
          Navigator.pop(context, (host: host, kind: kind));
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 65, minWidth: 46),
          child: child,
        ),
      ),
    );
    return Row(
      children: [
        Expanded(
          child: target(
            SessionKind.ssh,
            l.newSsh,
            Padding(
              padding: const EdgeInsets.only(left: 10, right: 6),
              child: Row(
                children: [
                  LineIcon(
                    Glyph.shell,
                    size: 18,
                    color: current ? p.accent : p.ink3,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                host.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TermxTypography.body(
                                  p.ink,
                                  weight: FontWeight.w600,
                                ).copyWith(fontSize: 15.5, letterSpacing: -.3),
                              ),
                            ),
                            if (current) ...[
                              const SizedBox(width: 6),
                              Text(
                                l.currentHost,
                                style: TermxTypography.caption(p.accent)
                                    .copyWith(fontSize: 10),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          host.displayAddress,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TermxTypography.mono(
                            color: p.ink3,
                            fontSize: 11.5,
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
        target(
          SessionKind.sftp,
          l.newFiles,
          Center(child: LineIcon(Glyph.folder, size: 19, color: p.ink2)),
        ),
        target(
          SessionKind.tmux,
          l.chooseTmux,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Center(
              child: Text(
                'tmux',
                style: TermxTypography.mono(
                  color: p.ink2,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
