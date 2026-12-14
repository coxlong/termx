import 'package:flutter/rendering.dart' show RenderEditable;
import 'package:material_ui/material_ui.dart';

import '../theme/termx_theme.dart';

/// The same field handles reading, selection and editing. Soft wraps, scale
/// and the viewport are therefore identical when toggling edit mode.
class DocumentController extends TextEditingController {
  final _field = GlobalKey();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  TextRange? _match;
  String? _indexed;
  final _starts = <int>[0];

  RenderEditable? get _render {
    final state = _field.currentState;
    if (state is! TextSelectionGestureDetectorBuilderDelegate) return null;
    return (state as TextSelectionGestureDetectorBuilderDelegate)
        .editableTextKey
        .currentState
        ?.renderEditable;
  }

  List<int> get _lineStarts {
    if (_indexed != text) {
      _indexed = text;
      _starts.length = 1;
      for (var i = 0; i < text.length; i++) {
        if (text.codeUnitAt(i) == 10) _starts.add(i + 1);
      }
    }
    return _starts;
  }

  void startEditing() {
    final render = _render;
    final position = render?.getPositionForPoint(
      render.localToGlobal(Offset(0, render.preferredLineHeight / 2)),
    );
    if (!selection.isValid ||
        (render != null &&
            !render.paintBounds.overlaps(
              render.getLocalRectForCaret(selection.extent),
            ))) {
      selection = TextSelection.collapsed(offset: position?.offset ?? 0);
    }
    _focus.requestFocus();
  }

  void highlight(TextRange? range) {
    final previous = _match;
    _match = range;
    if (range == null && previous != null) {
      // Editing after a search should start at the result, even after
      // the search field and keyboard have been dismissed.
      selection = TextSelection.collapsed(offset: previous.start);
    }
    notifyListeners();
    if (range == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_match != range || !_scroll.hasClients) return;
      final render = _render;
      if (render == null) return;
      final top = render
          .getLocalRectForCaret(TextPosition(offset: range.start))
          .top;
      final scroll = _scroll.position;
      final height = render.preferredLineHeight;
      final linesAbove = (scroll.viewportDimension * .3 / height).floor();
      final target = scroll.pixels + top - height * linesAbove;
      _scroll.jumpTo(target.clamp(0.0, scroll.maxScrollExtent));
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // Highlight common configuration keys, comments and log levels. Never
  // tokenize large files or interfere with an active IME composing range.
  static final _tokens = RegExp(
    r'^[ \t]*([#;][^\n]*|\[[^\n\]]+\])|^[ \t]*([a-zA-Z_][\w.-]*)(?=[ \t]*[:=])|\b(ERROR|WARN|INFO|DEBUG|true|false|null)\b',
    multiLine: true,
  );

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final p = TermxPalette.of(context);
    final content = text;
    final match = _match;
    if (withComposing && !value.composing.isCollapsed) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    final spans = <InlineSpan>[];
    var end = 0;
    void emit(int until, [Color? color]) {
      if (until <= end) return;
      final base = color == null ? null : TextStyle(color: color);
      if (match != null && match.start < until && match.end > end) {
        if (match.start > end) {
          spans.add(
            TextSpan(text: content.substring(end, match.start), style: base),
          );
        }
        spans.add(
          TextSpan(
            text: content.substring(
              end.clamp(match.start, match.end),
              until.clamp(match.start, match.end),
            ),
            style: TextStyle(backgroundColor: p.accent, color: p.btnPrimaryInk),
          ),
        );
        end = match.end.clamp(end, until);
      }
      if (end < until) {
        spans.add(TextSpan(text: content.substring(end, until), style: base));
      }
      end = until;
    }

    if (content.length <= 32768) {
      for (final m in _tokens.allMatches(content).take(1000)) {
        final color = switch (m[3]) {
          'ERROR' => p.danger,
          'WARN' => p.warn,
          'INFO' || 'true' => p.live,
          'DEBUG' => p.ink3,
          _ => m[1] != null && !m[1]!.startsWith('[') ? p.ink3 : p.accent,
        };
        emit(m.start);
        emit(m.end, color);
      }
    }
    emit(content.length);
    return TextSpan(style: style, children: spans);
  }
}

class DocumentEditor extends StatelessWidget {
  const DocumentEditor({
    super.key,
    required this.controller,
    required this.editable,
  });

  final DocumentController controller;
  final bool editable;

  @override
  Widget build(BuildContext context) {
    final p = TermxPalette.of(context);
    final scale = MediaQuery.textScalerOf(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final digits = controller._lineStarts.length
                .toString()
                .length
                .clamp(2, 6);
            final gutter = 20 + digits * scale.scale(12) * .65;
            return ColoredBox(
              color: p.isDark
                  ? p.card.withValues(alpha: .5)
                  : p.bg.withValues(alpha: .7),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: ClipRect(
                  child: CustomPaint(
                    size: Size(gutter, 0),
                    painter: _LineNumbers(controller, p, scale, editable),
                  ),
                ),
              ),
            );
          },
        ),
        Expanded(
          child: Scrollbar(
            controller: controller._scroll,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
              child: TextField(
                key: controller._field,
                controller: controller,
                scrollController: controller._scroll,
                focusNode: controller._focus,
                readOnly: !editable,
                expands: true,
                maxLines: null,
                textAlignVertical: TextAlignVertical.top,
                keyboardType: TextInputType.multiline,
                autocorrect: false,
                enableSuggestions: false,
                enableIMEPersonalizedLearning: false,
                smartQuotesType: SmartQuotesType.disabled,
                smartDashesType: SmartDashesType.disabled,
                keyboardAppearance: p.brightness,
                style: TermxTypography.mono(
                  fontSize: 14,
                  height: 1.6,
                  color: p.ink,
                ),
                decoration: null,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Use the field's laid-out caret positions so continuation lines remain
/// unnumbered even for CJK, tab stops and accessibility font sizes.
class _LineNumbers extends CustomPainter {
  _LineNumbers(this.controller, this.palette, this.scale, this.editable)
    : super(repaint: controller._scroll);
  final DocumentController controller;
  final TermxPalette palette;
  final TextScaler scale;
  final bool editable;

  @override
  void paint(Canvas canvas, Size size) {
    final render = controller._render;
    if (render == null || !render.hasSize || !render.attached) return;
    final starts = controller._lineStarts;
    final firstOffset = render
        .getPositionForPoint(render.localToGlobal(Offset.zero))
        .offset;
    var lo = 0, hi = starts.length;
    while (lo + 1 < hi) {
      final mid = (lo + hi) ~/ 2;
      if (starts[mid] <= firstOffset) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    final cursor = controller.selection.extentOffset;
    final label = TextPainter(
      textDirection: TextDirection.ltr,
      textScaler: scale,
    );
    for (var i = lo; i < starts.length; i++) {
      final rect = render.getLocalRectForCaret(TextPosition(offset: starts[i]));
      if (rect.top > size.height) break;
      final current =
          editable &&
          cursor >= starts[i] &&
          (i == starts.length - 1 || cursor < starts[i + 1]);
      label.text = TextSpan(
        text: '${i + 1}',
        style: TermxTypography.mono(
          fontSize: 12,
          color: current ? palette.accent : palette.ink3,
        ),
      );
      label.layout();
      label.paint(
        canvas,
        Offset(
          size.width - label.width - 10,
          rect.center.dy - label.height / 2,
        ),
      );
    }
    label.dispose();
  }

  @override
  bool shouldRepaint(_LineNumbers oldDelegate) => true;
}
