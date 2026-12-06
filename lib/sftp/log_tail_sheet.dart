import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../host_store.dart';
import '../l10n/termx_l10n.dart';
import '../ssh_connection.dart';
import '../theme/termx_theme.dart';
import '../ui/common_widgets.dart';

Future<void> showLogTailSheet(
  BuildContext context, {
  required SshClientLease lease,
  required String path,
}) => showTermxSheet<void>(
  context,
  builder: (_) => _LogTailSheet(lease: lease, path: path),
);

class _LogTailSheet extends StatefulWidget {
  const _LogTailSheet({required this.lease, required this.path});

  final SshClientLease lease;
  final String path;

  @override
  State<_LogTailSheet> createState() => _LogTailSheetState();
}

class _LogTailSheetState extends State<_LogTailSheet> {
  static const _maxCharacters = 32 * 1024;
  final _scroll = ScrollController();
  late final _command = SshCommand(
    widget.lease.client,
    'exec tail -f -- ${quotePosixShellArgument(widget.path)}',
  );
  String _output = '';
  Timer? _refresh;
  bool _ended = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_follow());
  }

  Future<void> _follow() async {
    var failed = false;
    try {
      final result = await _command.run(onOutput: _append);
      failed = result.exitCode != 0 || result.exitSignal != null;
    } catch (_) {
      failed = true;
    }
    if (mounted) {
      setState(() {
        _ended = true;
        _failed = failed;
      });
    }
  }

  void _append(String data) {
    if (!mounted) return;
    _output += data;
    if (_output.length > _maxCharacters) {
      _output = _output.substring(_output.length - _maxCharacters);
    }
    _refresh ??= Timer(TermxMotion.fast, () {
      _refresh = null;
      if (!mounted) return;
      final follow = !_scroll.hasClients || _scroll.position.extentAfter < 32;
      setState(() {});
      if (follow) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) {
            _scroll.jumpTo(_scroll.position.maxScrollExtent);
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _refresh?.cancel();
    _command.close();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = TermxPalette.of(context);
    return TermxSheetFrame(
      title: l10n.tailInTerminal,
      subtitle: widget.path,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: TermxSizes.previewMaxH,
            decoration: BoxDecoration(
              color: palette.heroBgStart,
              borderRadius: TermxRadius.brLg,
              border: Border.all(color: palette.heroRing),
            ),
            child: _output.isEmpty && !_ended
                ? Center(
                    child: SizedBox(
                      width: TermxSizes.spinnerSm,
                      height: TermxSizes.spinnerSm,
                      child: CircularProgressIndicator(
                        strokeWidth: TermxSizes.spinnerStroke,
                        color: palette.accent,
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    controller: _scroll,
                    padding: TermxSpacing.compactCardPadding,
                    child: SelectableText(
                      _output,
                      style: TermxTypography.mono(
                        height: TermxTypography.lhProse,
                        color: palette.heroInk,
                      ),
                    ),
                  ),
          ),
          if (_ended) ...[
            const SizedBox(height: TermxSpacing.s2),
            Text(
              _failed ? l10n.sftpTailFailed : l10n.sessionEnded,
              style: TermxTypography.caption(
                _failed ? palette.danger : palette.ink3,
                weight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
