import 'package:material_ui/material_ui.dart';

import '../theme/termx_theme.dart';
import 'file_session_scope.dart';
import '../ui/line_icon.dart';

/// Shared chrome for the document and its live log. The pane that opened the
/// route stays mounted, including its directory history and scroll position.
class FileScaffold extends StatefulWidget {
  const FileScaffold({
    super.key,
    required this.title,
    required this.subtitle,
    required this.actions,
    required this.body,
    this.onBack,
    this.status,
    this.search,
    this.nameField,
    this.hasDraft,
    this.saving,
  });

  final String title;
  final String subtitle;
  final VoidCallback? onBack;
  final List<Widget> actions;
  final Widget? status;
  final Widget? search;
  final Widget? nameField;
  final Widget body;

  final bool Function()? hasDraft;
  final bool Function()? saving;

  @override
  State<FileScaffold> createState() => _FileScaffoldState();
}

class _FileScaffoldState extends State<FileScaffold> {
  FileGuard? _guard;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.hasDraft == null) return;
    _guard = FileSessionScope.of(context)?.guard;
    _guard?.hasDraft = _dirty;
    _guard?.saving = _saving;
  }

  bool _dirty() => widget.hasDraft?.call() == true;
  bool _saving() => widget.saving?.call() == true;

  @override
  void dispose() {
    if (_guard?.hasDraft == _dirty) {
      _guard?.hasDraft = null;
      _guard?.saving = null;
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final FileScaffold(
      :title,
      :subtitle,
      :actions,
      :body,
      :onBack,
      :status,
      :search,
      :nameField,
    ) = widget;
    final scope = FileSessionScope.of(context);
    final p = TermxPalette.of(context);
    final canvas = p.isDark ? p.bg : p.card;
    final subtitleRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (status != null) ...[status, const SizedBox(width: 6)],
        Flexible(
          child: Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TermxTypography.caption(p.ink3),
          ),
        ),
      ],
    );
    final label = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        nameField ??
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TermxTypography.section(p.ink),
            ),
        subtitleRow,
      ],
    );
    return Scaffold(
      backgroundColor: canvas,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Row(
                children: [
                  IconButton(
                    tooltip: MaterialLocalizations.of(context)
                        .backButtonTooltip,
                    icon: const LineIcon(Glyph.back),
                    onPressed: onBack ?? () => Navigator.maybePop(context),
                  ),
                  if (search != null)
                    Expanded(child: search)
                  else ...[
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: scope == null || nameField != null
                            ? label
                            : scope.title(label, p.ink3),
                      ),
                    ),
                    if (scope != null && nameField != null)
                      SizedBox(width: 44, child: scope.title(null, p.ink3)),
                    ...actions,
                  ],
                ],
              ),
            ),
            const Divider(),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}
