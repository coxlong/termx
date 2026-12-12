import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/termx_l10n.dart';
import '../ssh_connection.dart';
import '../theme/termx_theme.dart';
import '../ui/common_widgets.dart';

final _ansiEscapePattern = RegExp(
  r'\x1B(?:\[[0-?]*[ -/]*[@-~]|\][^\x07\x1B]*(?:\x07|\x1B\\)|[@-Z\\-_])',
);

/// Strips ANSI CSI/OSC escape sequences for clean log readability.
String stripAnsiEscapes(String input) =>
    input.replaceAll(_ansiEscapePattern, '');

/// Safe cross-shell `tail -f` command (immune to fish/csh shell injection).
String buildLogTailCommand(String path) => buildShellSafeSingleArgCommand(
  commandPrefix: 'exec tail -f --',
  argument: path,
);

Future<void> showLogTailSheet(
  BuildContext context, {
  required SshClientLease lease,
  required String path,
}) => showTermxSheet<void>(
  context,
  builder: (_) => LogTailSheet(lease: lease, path: path),
);

class LogTailSheet extends StatefulWidget {
  const LogTailSheet({
    super.key,
    required this.lease,
    required this.path,
    this.initialLines,
  });

  final SshClientLease? lease;
  final String path;
  final List<String>? initialLines;

  @override
  State<LogTailSheet> createState() => _LogTailSheetState();
}

class _LogTailSheetState extends State<LogTailSheet> {
  static const int _maxLines = 300;
  final _scroll = ScrollController();
  SshCommand? _command;
  final List<String> _lines = [];
  String _partialLine = '';
  Timer? _refresh;
  String? _pausedText;
  bool get _paused => _pausedText != null;
  bool _started = false;
  bool _ended = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialLines != null) {
      _lines.addAll(widget.initialLines!.map(stripAnsiEscapes));
      _started = true;
      return;
    }
    unawaited(_startFollow());
  }

  Future<void> _startFollow() async {
    final lease = widget.lease;
    if (lease == null || !lease.isAlive) {
      if (mounted) {
        setState(() {
          _started = true;
          _ended = true;
          _failed = true;
        });
      }
      return;
    }
    _command?.close(sendTerm: true);
    final cmd = SshCommand(lease.client, buildLogTailCommand(widget.path));
    _command = cmd;
    setState(() {
      _started = true;
      _ended = false;
      _failed = false;
    });
    var failed = false;
    try {
      final result = await cmd.run(onOutput: _append);
      failed = result.exitCode != 0 || result.exitSignal != null;
    } catch (_) {
      failed = true;
    }
    if (mounted && identical(_command, cmd)) {
      setState(() {
        _ended = true;
        _pausedText = null;
        _failed = failed;
      });
    }
  }

  void _append(String data) {
    if (!mounted) return;
    final clean = stripAnsiEscapes(data).replaceAll('\r\n', '\n');
    final combined = '$_partialLine$clean';
    final parts = combined.split('\n');
    _partialLine = parts.removeLast();
    if (parts.isNotEmpty) {
      _lines.addAll(parts);
      if (_lines.length > _maxLines) {
        _lines.removeRange(0, _lines.length - _maxLines);
      }
    }
    if (_paused) return;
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

  String get _displayText {
    if (_lines.isEmpty && _partialLine.isEmpty) return '';
    if (_partialLine.isEmpty) return _lines.join('\n');
    if (_lines.isEmpty) return _partialLine;
    return '${_lines.join('\n')}\n$_partialLine';
  }

  @override
  void dispose() {
    _refresh?.cancel();
    _command?.close(sendTerm: true);
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = TermxPalette.of(context);
    final text = _pausedText ?? _displayText;

    return TermxSheetFrame(
      titleLeading: TermxLiveDot(
        tone: _ended
            ? (_failed ? TermxDotTone.danger : TermxDotTone.idle)
            : _paused
            ? TermxDotTone.warn
            : TermxDotTone.live,
      ),
      title: l10n.tailInTerminal,
      subtitle: widget.path,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!_ended)
            Tooltip(
              message: _paused ? l10n.resume : l10n.pause,
              child: TermxPressable(
                pressedScale: 0.90,
                child: Material(
                  color: palette.btnBg,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      TermxFeedback.selection(context);
                      setState(
                        () => _pausedText = _paused ? null : _displayText,
                      );
                    },
                    child: SizedBox(
                      width: TermxSizes.touchMin,
                      height: TermxSizes.touchMin,
                      child: Icon(
                        _paused
                            ? Icons.play_arrow_rounded
                            : Icons.pause_rounded,
                        size: TermxSizes.iconMd,
                        color: palette.ink2,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (text.isNotEmpty) ...[
            const SizedBox(width: TermxSpacing.s15),
            Tooltip(
              message: l10n.copy,
              child: TermxPressable(
                pressedScale: 0.90,
                child: Material(
                  color: palette.btnBg,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      TermxFeedback.tap(context);
                      Clipboard.setData(ClipboardData(text: text));
                      showTermxToast(context, l10n.copied);
                    },
                    child: SizedBox(
                      width: TermxSizes.touchMin,
                      height: TermxSizes.touchMin,
                      child: Icon(
                        Icons.content_copy_rounded,
                        size: TermxSizes.iconSm,
                        color: palette.ink2,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: TermxSizes.previewMaxH,
            decoration: BoxDecoration(
              color: palette.sheetInput,
              borderRadius: TermxRadius.brMd,
              border: Border.all(color: palette.hairline),
            ),
            child: text.isEmpty && !_ended
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!_started)
                          SizedBox(
                            width: TermxSizes.spinnerSm,
                            height: TermxSizes.spinnerSm,
                            child: CircularProgressIndicator(
                              strokeWidth: TermxSizes.spinnerStroke,
                              color: palette.accent,
                            ),
                          )
                        else
                          Text(
                            l10n.sftpWaitingForLogs,
                            style: TermxTypography.mono(color: palette.ink3),
                          ),
                      ],
                    ),
                  )
                : SingleChildScrollView(
                    controller: _scroll,
                    padding: TermxSpacing.compactCardPadding,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SelectableText(
                        text,
                        style: TermxTypography.mono(
                          fontSize: 13,
                          height: TermxTypography.lhProse,
                          color: palette.ink,
                        ),
                      ),
                    ),
                  ),
          ),
          if (_ended) ...[
            const SizedBox(height: TermxSpacing.s3),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _failed ? l10n.sftpTailFailed : l10n.sessionEnded,
                    style: TermxTypography.caption(
                      _failed ? palette.danger : palette.ink3,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
                if (widget.lease?.isAlive == true) ...[
                  const SizedBox(width: TermxSpacing.s2),
                  Material(
                    color: palette.accentSoft,
                    borderRadius: TermxRadius.brPill,
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => unawaited(_startFollow()),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: TermxSpacing.s3,
                          vertical: TermxSpacing.s15,
                        ),
                        child: Text(
                          l10n.retry,
                          style: TermxTypography.sub(
                            palette.accent,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}
