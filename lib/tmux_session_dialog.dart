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
  String baseSessionName = defaultTmuxSession,
  Future<List<TmuxSessionInfo>> Function()? loadSessions,
  Future<void> Function(String id)? onKillSession,
}) => showModalBottomSheet<TmuxSessionSelection>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => TmuxSessionDialog(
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
    this.baseSessionName = defaultTmuxSession,
    this.loadSessions,
    this.onKillSession,
  });

  final bool useTmux;
  final Set<String> localNames;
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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('无法终止 tmux 会话 ${session.name}')));
    } finally {
      if (mounted) setState(() => _killingSession = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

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

        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const SheetDragHandle(),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: _useTmux
                          ? palette.lavender
                          : palette.lavenderSoft,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      _useTmux
                          ? Icons.layers_rounded
                          : Icons.terminal_rounded,
                      size: 20,
                      color: _useTmux
                          ? palette.inkOnPastel
                          : (Theme.of(context).brightness == Brightness.dark
                                ? palette.lavender
                                : palette.obsidian),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '打开会话',
                          style: TextStyle(
                            fontSize: 17.5,
                            fontWeight: FontWeight.w800,
                            color: palette.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _useTmux ? '连接或新建远端 tmux 持久会话' : '打开独立的交互式 SSH Shell',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: palette.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Material(
                color: palette.surfaceSubtle,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                clipBehavior: Clip.antiAlias,
                child: SwitchListTile(
                  title: const Text('使用 tmux'),
                  subtitle: const Text('断网重连可无损恢复运行中的任务'),
                  value: _useTmux,
                  onChanged: (value) => setState(() {
                    _useTmux = value;
                    if (value) _sessions ??= widget.loadSessions?.call();
                  }),
                ),
              ),
              if (_useTmux) ...[
                const SizedBox(height: 14),
                Form(
                  key: _form,
                  child: TextFormField(
                    controller: _name,
                    style: termxMonoStyle(
                      fontSize: 14,
                      color: palette.textPrimary,
                    ),
                    autocorrect: false,
                    textInputAction: TextInputAction.done,
                    decoration: InputDecoration(
                      labelText: '会话名称',
                      hintText: suggested,
                      prefixIcon: const Icon(Icons.tag_rounded, size: 19),
                    ),
                    validator: validateTmuxSessionName,
                    onFieldSubmitted: (_) => submit(),
                  ),
                ),
                if (snapshot.connectionState == ConnectionState.waiting) ...[
                  const SizedBox(height: 10),
                  const LinearProgressIndicator(),
                ],
                if (snapshot.hasError)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      '无法读取服务器会话列表，仍可直接输入名称打开。',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
                if (allNames.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    '已有会话',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: palette.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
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
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('取消'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: submit,
                      child: const Text('打开'),
                    ),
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: palette.surfaceSubtle,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(
                  Icons.layers_outlined,
                  size: 18,
                  color: isOpenLocally ? palette.connected : palette.tmuxAccent,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: termxMonoStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                      if (info != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          '${info!.windows} 个窗口 · ${info!.attached ? '已附加' : '后台运行'}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: palette.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (isOpenLocally)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: palette.mint,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '已打开',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: palette.inkOnPastel,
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
                      size: 18,
                      color: palette.disconnected,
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
