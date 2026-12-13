import 'package:material_ui/material_ui.dart';

import '../theme/termx_theme.dart';

/// Shared chrome for the document and its live log. The pane that opened the
/// route stays mounted, including its directory history and scroll position.
class FileScaffold extends StatelessWidget {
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
  });

  final String title;
  final String subtitle;
  final VoidCallback? onBack;
  final List<Widget> actions;
  final Widget? status;
  final Widget? search;
  final Widget? nameField;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final p = TermxPalette.of(context);
    final canvas = p.isDark ? p.bg : p.card;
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
                    icon: const Icon(Icons.arrow_back_rounded),
                    onPressed: onBack ?? () => Navigator.maybePop(context),
                  ),
                  if (search != null)
                    Expanded(child: search!)
                  else ...[
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            nameField ??
                                Tooltip(
                                  message: title,
                                  excludeFromSemantics: true,
                                  child: Text(
                                    title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TermxTypography.section(p.ink),
                                  ),
                                ),
                            Row(
                              children: [
                                if (status != null) ...[
                                  status!,
                                  const SizedBox(width: 6),
                                ],
                                Expanded(
                                  child: Text(
                                    subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TermxTypography.caption(p.ink3),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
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
