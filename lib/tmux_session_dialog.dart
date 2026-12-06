import 'package:material_ui/material_ui.dart';

import 'host_store.dart';
import 'l10n/termx_l10n.dart';
import 'ssh_connection.dart';
import 'theme/termx_theme.dart';
import 'ui/common_widgets.dart';

const defaultTmuxSession = 'termx';
typedef TmuxSessionSelection = ({String? name});

const _quickSessionPresets = <String>['logs', 'build', 'monitor', 'shell'];

Future<TmuxSessionSelection?> showTmuxSessionSheet(
  BuildContext context, {
  required bool useTmux,
  required Set<String> localNames,
  String? hostLabel,
  String baseSessionName = defaultTmuxSession,
  Future<List<TmuxSessionInfo>> Function()? loadSessions,
  Future<void> Function(String id)? onKillSession,
}) => showTermxSheet<TmuxSessionSelection>(
  context,
  builder: (_) => TmuxSessionDialog(
    hostLabel: hostLabel,
    useTmux: useTmux,
    localNames: localNames,
    baseSessionName: baseSessionName,
    loadSessions: loadSessions,
    onKillSession: onKillSession,
  ),
);

class TmuxSessionDialog extends StatefulWidget {
  const TmuxSessionDialog({
    super.key,
    required this.useTmux,
    required this.localNames,
    this.hostLabel,
    this.baseSessionName = defaultTmuxSession,
    this.loadSessions,
    this.onKillSession,
  });

  final bool useTmux;
  final Set<String> localNames;
  final String? hostLabel;
  final String baseSessionName;
  final Future<List<TmuxSessionInfo>> Function()? loadSessions;
  final Future<void> Function(String id)? onKillSession;

  @override
  State<TmuxSessionDialog> createState() => _TmuxSessionDialogState();
}

class _TmuxSessionDialogState extends State<TmuxSessionDialog> {
  final _name = TextEditingController();
  late bool _useTmux = widget.useTmux;
  Future<List<TmuxSessionInfo>>? _sessions;
  bool _killingSession = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (_useTmux) _sessions = widget.loadSessions?.call();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String _suggestName(Set<String> names) {
    final base = widget.baseSessionName.trim().isEmpty
        ? defaultTmuxSession
        : widget.baseSessionName.trim();
    if (!names.contains(base)) return base;
    var suffix = 2;
    while (names.contains('$base-$suffix')) {
      suffix++;
    }
    return '$base-$suffix';
  }

  void _open(String? name) => Navigator.pop(context, (name: name));

  Future<void> _killSession(TmuxSessionInfo session) async {
    final onKill = widget.onKillSession;
    if (onKill == null || _killingSession) return;
    setState(() => _killingSession = true);
    try {
      await onKill(session.id);
      if (mounted) setState(() => _sessions = widget.loadSessions?.call());
    } catch (_) {
      if (!mounted) return;
      showTermxToast(context, context.l10n.tmuxKillFailed);
    } finally {
      if (mounted) setState(() => _killingSession = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;

    return FutureBuilder<List<TmuxSessionInfo>>(
      future: _sessions,
      builder: (context, snapshot) {
        final remoteByName = <String, TmuxSessionInfo>{
          for (final info in snapshot.data ?? const <TmuxSessionInfo>[])
            info.name: info,
        };
        final allNames = {...widget.localNames, ...remoteByName.keys};
        final suggested = _suggestName(allNames);
        final presets = [
          for (final p in _quickSessionPresets)
            if (!allNames.contains(p)) p,
        ];

        void submit() {
          if (!_useTmux) {
            _open(null);
            return;
          }
          final err = validateTmuxSessionName(_name.text, l10n: l10n);
          if (err != null) {
            setState(() => _error = err);
            return;
          }
          final name = _name.text.trim();
          _open(name.isEmpty ? suggested : name);
        }

        return TermxSheetFrame(
          title: l10n.newSession,
          subtitle: widget.hostLabel,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              TermxSettingsGroup(
                children: [
                  TermxSettingsRow(
                    label: l10n.useTmux,
                    subtitle: l10n.useTmuxSubtitle,
                    onTap: () => setState(() {
                      _useTmux = !_useTmux;
                      if (_useTmux) _sessions ??= widget.loadSessions?.call();
                    }),
                    trailing: TermxSpringSwitch(
                      value: _useTmux,
                      onChanged: (value) => setState(() {
                        _useTmux = value;
                        if (value) _sessions ??= widget.loadSessions?.call();
                      }),
                    ),
                  ),
                ],
              ),
              if (_useTmux) ...[
                const SizedBox(height: TermxSpacing.stackGap),
                TermxSoloInput(
                  controller: _name,
                  hintText: l10n.sessionNameHint,
                  errorText: _error,
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  onSubmitted: (_) => submit(),
                ),
                if (presets.isNotEmpty) ...[
                  const SizedBox(height: TermxSpacing.stackGap),
                  Wrap(
                    spacing: TermxSpacing.itemGap,
                    runSpacing: TermxSpacing.itemGap,
                    children: [
                      for (final preset in presets)
                        Material(
                          color: palette.chipBg,
                          borderRadius: TermxRadius.brPill,
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () {
                              _name.text = preset;
                              setState(() => _error = null);
                            },
                            child: SizedBox(
                              height: TermxSizes.compactBtn,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: TermxSpacing.s35,
                                ),
                                child: Center(
                                  widthFactor: 1,
                                  child: Text(
                                    preset,
                                    style: TermxTypography.mono(
                                      fontSize: TermxTypography.subSize,
                                      fontWeight: FontWeight.w500,
                                      color: palette.ink2,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                if (snapshot.connectionState == ConnectionState.waiting) ...[
                  const SizedBox(height: TermxSpacing.stackGap),
                  ClipRRect(
                    borderRadius: TermxRadius.brPill,
                    child: LinearProgressIndicator(
                      color: palette.accent,
                      backgroundColor: palette.chipBg,
                    ),
                  ),
                ],
                if (snapshot.hasError)
                  Padding(
                    padding: const EdgeInsets.only(top: TermxSpacing.s2),
                    child: Text(
                      l10n.sessionsLoadFailed,
                      style: TermxTypography.sub(palette.ink3),
                    ),
                  ),
                if (allNames.isNotEmpty) ...[
                  const SizedBox(height: TermxSpacing.stackGap),
                  TermxSettingsGroup(
                    children: [
                      for (final name in allNames)
                        _TmuxSessionRow(
                          name: name,
                          info: remoteByName[name],
                          isOpenLocally: widget.localNames.contains(name),
                          onTap: () => _open(name),
                          onKill:
                              widget.onKillSession != null &&
                                  !_killingSession &&
                                  snapshot.connectionState ==
                                      ConnectionState.done &&
                                  remoteByName.containsKey(name) &&
                                  !widget.localNames.contains(name)
                              ? () => _killSession(remoteByName[name]!)
                              : null,
                        ),
                    ],
                  ),
                ],
              ],
              const SizedBox(height: TermxSpacing.stackGap),
              TermxPrimaryButton(
                label: _useTmux ? l10n.createAndEnter : l10n.openPlainShell,
                onPressed: submit,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TmuxSessionRow extends StatelessWidget {
  const _TmuxSessionRow({
    required this.name,
    required this.info,
    required this.isOpenLocally,
    required this.onTap,
    this.onKill,
  });

  final String name;
  final TmuxSessionInfo? info;
  final bool isOpenLocally;
  final VoidCallback onTap;
  final VoidCallback? onKill;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: TermxSizes.cta),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: TermxSpacing.cardP,
            vertical: TermxSpacing.s25,
          ),
          child: Row(
            children: [
              TermxLiveDot(
                tone: isOpenLocally ? TermxDotTone.live : TermxDotTone.idle,
              ),
              const SizedBox(width: TermxSpacing.s25),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TermxTypography.mono(
                        fontSize: TermxTypography.subSize,
                        fontWeight: FontWeight.w600,
                        color: palette.ink,
                      ),
                    ),
                    if (info != null) ...[
                      const SizedBox(height: TermxSpacing.s05),
                      Text(
                        l10n.windowsStatus(
                          info!.windows,
                          attached: info!.attached,
                        ),
                        style: TermxTypography.meta(palette.ink3),
                      ),
                    ],
                  ],
                ),
              ),
              if (onKill != null)
                IconButton(
                  tooltip: l10n.killRemoteTmux,
                  visualDensity: VisualDensity.compact,
                  onPressed: onKill,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: TermxSizes.iconMd,
                    color: palette.danger,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
