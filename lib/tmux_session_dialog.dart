import 'package:material_ui/material_ui.dart';

import 'host_store.dart';
import 'ssh_connection.dart';
import 'theme/termx_theme.dart';
import 'ui/common_widgets.dart';

const defaultTmuxSession = 'termx';
typedef TmuxSessionSelection = ({String? name});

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
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  late bool _useTmux = widget.useTmux;
  Future<List<TmuxSessionInfo>>? _sessions;
  bool _killingSession = false;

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
      if (mounted) {
        setState(() => _sessions = widget.loadSessions?.call());
      }
    } catch (_) {
      if (!mounted) return;
      showTermxToast(context, '无法终止 tmux 会话 ${session.name}');
    } finally {
      if (mounted) setState(() => _killingSession = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);

    return FutureBuilder<List<TmuxSessionInfo>>(
      future: _sessions,
      builder: (context, snapshot) {
        final remoteByName = <String, TmuxSessionInfo>{
          for (final info in snapshot.data ?? const <TmuxSessionInfo>[])
            info.name: info,
        };
        final allNames = {...widget.localNames, ...remoteByName.keys};
        final suggested = _suggestName(allNames);

        void submit() {
          if (!_useTmux) {
            _open(null);
          } else if (_form.currentState!.validate()) {
            final name = _name.text.trim();
            _open(name.isEmpty ? suggested : name);
          }
        }

        return TermxSheetFrame(
          title: '打开会话',
          subtitle:
              widget.hostLabel ??
              (_useTmux ? '连接或新建远端 tmux 持久会话' : '打开独立的交互式 SSH Shell'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              TermxSettingsGroup(
                children: [
                  TermxSettingsRow(
                    label: '使用 tmux',
                    subtitle: '断网重连可无损恢复运行中的任务',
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
                Form(
                  key: _form,
                  child: TextFormField(
                    controller: _name,
                    style: TermxTypography.mono(
                      fontSize: TermxTypography.bodySize,
                      color: palette.ink,
                    ),
                    autocorrect: false,
                    textInputAction: TextInputAction.done,
                    decoration: InputDecoration(
                      labelText: '会话名称',
                      hintText: suggested,
                      prefixIcon: const Icon(
                        Icons.tag_rounded,
                        size: TermxSizes.iconStd,
                      ),
                    ),
                    validator: validateTmuxSessionName,
                    onFieldSubmitted: (_) => submit(),
                  ),
                ),
                if (snapshot.connectionState == ConnectionState.waiting) ...[
                  const SizedBox(height: TermxSpacing.s2),
                  const LinearProgressIndicator(),
                ],
                if (snapshot.hasError)
                  Padding(
                    padding: const EdgeInsets.only(top: TermxSpacing.s2),
                    child: Text(
                      '无法读取服务器会话列表，仍可直接输入名称打开。',
                      style: TermxTypography.sub(palette.ink3),
                    ),
                  ),
                if (allNames.isNotEmpty) ...[
                  const SizedBox(height: TermxSpacing.s4),
                  Text(
                    '已有会话',
                    style: TermxTypography.sub(
                      palette.ink2,
                      weight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: TermxSpacing.s2),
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
              const SizedBox(height: TermxSpacing.s4),
              Row(
                children: [
                  Expanded(
                    child: TermxSecondaryButton(
                      label: '取消',
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                  const SizedBox(width: TermxSpacing.itemGap),
                  Expanded(
                    flex: 2,
                    child: TermxPrimaryButton(label: '打开', onPressed: submit),
                  ),
                ],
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
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: TermxSpacing.cardP,
          vertical: TermxSpacing.s3,
        ),
        child: Row(
          children: [
            Icon(
              Icons.layers_outlined,
              size: TermxSizes.iconStd,
              color: isOpenLocally ? palette.live : palette.accent,
            ),
            const SizedBox(width: TermxSpacing.s3),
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
                    const SizedBox(height: 2),
                    Text(
                      '${info!.windows} 个窗口 · ${info!.attached ? '已附加' : '后台运行'}',
                      style: TermxTypography.meta(palette.ink3),
                    ),
                  ],
                ],
              ),
            ),
            if (isOpenLocally)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: palette.liveSoft,
                  borderRadius: TermxRadius.brPill,
                ),
                child: Text(
                  '已打开',
                  style: TermxTypography.meta(
                    palette.okInk,
                    weight: FontWeight.w600,
                  ),
                ),
              ),
            if (onKill != null)
              IconButton(
                tooltip: '终止此 tmux 会话',
                visualDensity: VisualDensity.compact,
                onPressed: onKill,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: TermxSizes.iconStd,
                  color: palette.danger,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
