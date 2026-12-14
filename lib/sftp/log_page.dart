import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../l10n/termx_l10n.dart';
import '../ssh_connection.dart';
import '../theme/termx_theme.dart';
import '../ui/common_widgets.dart';
import 'file_scaffold.dart';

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

Future<void> openLogTail(
  BuildContext context, {
  required SshClientLease? lease,
  required String hostName,
  List<String>? initialLines,
  required String path,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute<void>(
    builder: (_) => LogPage(
      lease: lease,
      hostName: hostName,
      path: path,
      initialLines: initialLines,
    ),
  ),
);

class LogPage extends StatefulWidget {
  const LogPage({
    super.key,
    required this.lease,
    required this.path,
    required this.hostName,
    this.initialLines,
  });

  final SshClientLease? lease;
  final String path;
  final String hostName;
  final List<String>? initialLines;

  @override
  State<LogPage> createState() => _LogPageState();
}

class _LogPageState extends State<LogPage> {
  static const int _maxLines = 300;
  final _scroll = ScrollController();
  SshCommand? _command;
  final List<String> _lines = [];
  String _partialLine = '';
  Timer? _refresh;
  String? _pausedText;
  bool get _paused => _pausedText != null;

  bool _ended = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialLines != null) {
      _lines.addAll(widget.initialLines!.map(stripAnsiEscapes));
      _toEnd();
      return;
    }
    unawaited(_startFollow());
  }

  Future<void> _startFollow() async {
    final lease = widget.lease;
    if (lease == null || !lease.isAlive) {
      if (mounted) {
        setState(() {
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
      _ended = false;
      _failed = false;
      _partialLine = '';
      _lines.clear();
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
      if (follow && !_paused) _toEnd();
    });
  }

  void _toEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients && !_paused) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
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
    final endMessage = _failed ? l10n.sftpTailFailed : l10n.sessionEnded;
    final retry = widget.lease?.isAlive == true ? _startFollow : null;

    return FileScaffold(
      title: widget.path.split('/').last,
      subtitle:
          '${_paused ? l10n.paused : l10n.tailInTerminal} · ${widget.hostName}',
      status: TermxLiveDot(
        tone: _ended
            ? (_failed ? TermxDotTone.danger : TermxDotTone.idle)
            : _paused
            ? TermxDotTone.warn
            : TermxDotTone.live,
      ),
      actions: [
        if (!_ended)
          IconButton(
            tooltip: _paused ? l10n.resume : l10n.pause,
            icon: Icon(
              _paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
            ),
            onPressed: () {
              TermxFeedback.selection(context);
              setState(() => _pausedText = _paused ? null : _displayText);
              if (!_paused) _toEnd();
            },
          ),
        if (text.isNotEmpty)
          IconButton(
            tooltip: l10n.copy,
            icon: const Icon(Icons.content_copy_rounded),
            onPressed: () => copyTermxText(context, text),
          ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: text.isEmpty
                ? Center(
                    child: SingleChildScrollView(
                      padding: TermxSpacing.cardPadding,
                      child: _ended
                          ? TermxListState(
                              message: endMessage,
                              icon: _failed
                                  ? Icons.cloud_off_rounded
                                  : Icons.stop_circle_outlined,
                              onRetry: retry,
                            )
                          : Text(
                              l10n.sftpWaitingForLogs,
                              style: TermxTypography.mono(color: palette.ink3),
                            ),
                    ),
                  )
                : Scrollbar(
                    controller: _scroll,
                    child: SingleChildScrollView(
                      controller: _scroll,
                      padding: TermxSpacing.cardPadding,
                      child: SelectableText(
                        text,
                        style: TermxTypography.mono(
                          fontSize: 14,
                          height: 1.6,
                          color: palette.ink,
                        ),
                      ),
                    ),
                  ),
          ),
          if (_ended && text.isNotEmpty) ...[
            const Divider(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      endMessage,
                      style: TermxTypography.sub(
                        _failed ? palette.danger : palette.ink3,
                      ),
                    ),
                  ),
                  if (retry != null)
                    TextButton(onPressed: retry, child: Text(l10n.retry)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
