import 'package:material_ui/material_ui.dart';

import 'l10n/termx_l10n.dart';
import 'theme/termx_theme.dart';
import 'ui/common_widgets.dart';

/// Concise sculpted reference sheet surfacing all TermX gestures & shortcuts.
Future<void> showGestureGuideSheet(
  BuildContext context, {
  Brightness? brightnessOverride,
}) => showTermxSheet<void>(
  context,
  brightnessOverride: brightnessOverride,
  builder: (_) => const _GestureGuideSheet(),
);

class _GestureGuideSheet extends StatelessWidget {
  const _GestureGuideSheet();

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    return TermxSheetFrame(
      title: l10n.gestureGuide,
      subtitle: l10n.gestureGuideSubtitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TermxSettingsGroup(
            header: l10n.gestureSectionHome,
            children: [
              _GuideRow(
                icon: Icons.swipe_left_rounded,
                title: l10n.gestureHomeSwipe,
                description: l10n.gestureHomeSwipeDesc,
                iconBg: palette.liveSoft,
                iconFg: palette.okInk,
              ),
              _GuideRow(
                icon: Icons.touch_app_rounded,
                title: l10n.gestureHomeLongPress,
                description: l10n.gestureHomeLongPressDesc,
                iconBg: palette.accentSoft,
                iconFg: palette.accent,
              ),
            ],
          ),
          const SizedBox(height: TermxSpacing.stackGap),
          TermxSettingsGroup(
            header: l10n.gestureSectionTerminal,
            children: [
              _GuideRow(
                icon: Icons.layers_rounded,
                title: l10n.gestureTopbarTap,
                description: l10n.gestureTopbarTapDesc,
                iconBg: palette.accentSoft,
                iconFg: palette.accent,
              ),
              _GuideRow(
                icon: Icons.swap_horiz_rounded,
                title: l10n.gestureTopbarSwipe,
                description: l10n.gestureTopbarSwipeDesc,
                iconBg: palette.chipBg,
                iconFg: palette.ink2,
              ),
              _GuideRow(
                icon: Icons.tune_rounded,
                title: l10n.gestureTopbarLongPress,
                description: l10n.gestureTopbarLongPressDesc,
                iconBg: palette.chipBg,
                iconFg: palette.ink2,
              ),
              _GuideRow(
                icon: Icons.pinch_rounded,
                title: l10n.gesturePinchZoom,
                description: l10n.gesturePinchZoomDesc,
                iconBg: palette.accentSoft,
                iconFg: palette.accent,
              ),
            ],
          ),
          const SizedBox(height: TermxSpacing.stackGap),
          TermxSettingsGroup(
            header: l10n.gestureSectionSftp,
            children: [
              _GuideRow(
                icon: Icons.swipe_right_rounded,
                title: l10n.gestureSftpSwipe,
                description: l10n.gestureSftpSwipeDesc,
                iconBg: palette.accentSoft,
                iconFg: palette.accent,
              ),
              _GuideRow(
                icon: Icons.more_horiz_rounded,
                title: l10n.gestureSftpLongPress,
                description: l10n.gestureSftpLongPressDesc,
                iconBg: palette.chipBg,
                iconFg: palette.ink2,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GuideRow extends StatelessWidget {
  const _GuideRow({
    required this.icon,
    required this.title,
    required this.description,
    required this.iconBg,
    required this.iconFg,
  });

  final IconData icon;
  final String title;
  final String description;
  final Color iconBg;
  final Color iconFg;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: TermxSpacing.cardP,
        vertical: TermxSpacing.s3,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: TermxSizes.compactBtn,
            height: TermxSizes.compactBtn,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: TermxRadius.brXs,
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: TermxSizes.iconMd, color: iconFg),
          ),
          const SizedBox(width: TermxSpacing.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TermxTypography.body(
                    palette.ink,
                    weight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: TermxSpacing.s05),
                Text(
                  description,
                  style: TermxTypography.sub(palette.ink3),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
