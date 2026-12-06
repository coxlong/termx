import 'package:material_ui/material_ui.dart';

import '../host_store.dart';
import '../l10n/termx_l10n.dart';
import '../theme/terminal_palettes.dart';
import '../theme/termx_theme.dart';
import '../ui/common_widgets.dart';

/// Inline micro-dots (2–4 sessions) or compact `1/N` counter (5+ sessions).
class SessionMicroDots extends StatelessWidget {
  const SessionMicroDots({
    super.key,
    required this.count,
    required this.activeIndex,
    required this.chrome,
  });

  final int count;
  final int activeIndex;
  final TermxTerminalChrome chrome;

  @override
  Widget build(BuildContext context) {
    if (count >= 5) {
      return Text(
        '${activeIndex + 1}/$count',
        style: TermxTypography.mono(
          fontSize: TermxTypography.metaSize,
          fontWeight: FontWeight.w600,
          color: chrome.chromeMuted.withValues(alpha: TermxOpacity.dim),
          tabular: true,
        ),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < count; i++) ...[
          if (i > 0) const SizedBox(width: TermxSpacing.s05 + 1),
          AnimatedContainer(
            duration: TermxMotion.med,
            curve: TermxMotion.spring,
            width: i == activeIndex ? TermxSpacing.s25 : TermxSpacing.s1,
            height: TermxSpacing.s1,
            decoration: BoxDecoration(
              color: i == activeIndex
                  ? chrome.accent
                  : chrome.chromeMuted.withValues(alpha: TermxOpacity.subtle),
              borderRadius: TermxRadius.brPill,
            ),
          ),
        ],
      ],
    );
  }
}

/// 1:1 peeking edge badge revealed during horizontal session swipe.
class SessionPeekPill extends StatelessWidget {
  const SessionPeekPill({
    super.key,
    required this.label,
    required this.hostName,
    required this.isFromRight,
    required this.progress,
    required this.ready,
  });

  final String label;
  final String hostName;
  final bool isFromRight;
  final double progress;
  final bool ready;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final fg = ready ? palette.btnPrimaryInk : palette.ink;
    final subFg = ready ? palette.btnPrimaryInk : palette.ink2;

    return Opacity(
      opacity: (progress * 1.4).clamp(0.0, 1.0),
      child: Transform.scale(
        scale: 0.92 + progress * 0.08,
        child: Container(
          height: TermxSizes.peekPillH,
          padding: const EdgeInsets.symmetric(horizontal: TermxSpacing.s35),
          decoration: BoxDecoration(
            color: ready ? null : palette.card,
            gradient: ready ? palette.accentGradient : null,
            borderRadius: TermxRadius.brPill,
            border: ready ? null : palette.cardBorder,
            boxShadow: ready ? palette.accentShadow : palette.floatShadow,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!isFromRight) ...[
                Icon(
                  Icons.chevron_left_rounded,
                  size: TermxSizes.iconSm,
                  color: fg,
                ),
                const SizedBox(width: TermxSpacing.s1),
              ],
              Text(
                hostName,
                style: TermxTypography.caption(subFg, weight: FontWeight.w500),
              ),
              const SizedBox(width: TermxSpacing.s15),
              Text(
                label,
                style: TermxTypography.mono(
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
              if (isFromRight) ...[
                const SizedBox(width: TermxSpacing.s1),
                Icon(
                  Icons.chevron_right_rounded,
                  size: TermxSizes.iconSm,
                  color: fg,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Sculpted connecting status overlay inside a terminal pane.
class ConnectingStateOverlay extends StatelessWidget {
  const ConnectingStateOverlay({
    super.key,
    required this.host,
    required this.tmuxSession,
    required this.stageLabel,
    required this.elapsedSeconds,
    required this.chrome,
    required this.onCancel,
  });

  final HostProfile host;
  final String? tmuxSession;
  final String stageLabel;
  final int elapsedSeconds;
  final TermxTerminalChrome chrome;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Container(
      color: chrome.overlayBg,
      padding: TermxSpacing.cardPadding,
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: TermxSizes.spinnerLg,
            height: TermxSizes.spinnerLg,
            child: CircularProgressIndicator(
              strokeWidth: TermxSizes.spinnerStroke,
              color: chrome.accent,
            ),
          ),
          const SizedBox(height: TermxSpacing.s4),
          Text(host.name, style: TermxTypography.title(chrome.chrome)),
          const SizedBox(height: TermxSpacing.s1),
          Text(
            tmuxSession != null
                ? '${host.address} · $tmuxSession'
                : host.address,
            style: TermxTypography.mono(
              fontSize: TermxTypography.metaSize,
              color: chrome.chromeMuted,
            ),
          ),
          const SizedBox(height: TermxSpacing.s3),
          Text(
            elapsedSeconds > 0
                ? '$stageLabel (${elapsedSeconds}s)'
                : stageLabel,
            style: TermxTypography.sub(chrome.chromeMuted),
          ),
          const SizedBox(height: TermxSpacing.s5),
          TermxSecondaryButton(
            label: l10n.cancel,
            height: TermxSizes.circleBtn,
            onPressed: onCancel,
          ),
        ],
      ),
    );
  }
}

/// Compact floating recovery card shown when a terminal session disconnects.
class DisconnectedBanner extends StatelessWidget {
  const DisconnectedBanner({
    super.key,
    required this.message,
    required this.onReconnect,
    required this.onReconnectWithPrompt,
    required this.onClose,
  });

  final String message;
  final VoidCallback onReconnect;
  final VoidCallback onReconnectWithPrompt;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    return Container(
      padding: TermxSpacing.cardPadding,
      decoration: BoxDecoration(
        color: palette.sheetGroup,
        borderRadius: TermxRadius.brXl,
        border: palette.cardBorder,
        boxShadow: palette.floatShadow,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const TermxLiveDot(tone: TermxDotTone.danger),
              const SizedBox(width: TermxSpacing.s2),
              Expanded(
                child: Text(
                  message,
                  style: TermxTypography.sub(
                    palette.ink,
                    weight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: TermxSpacing.s3),
          Row(
            children: [
              Expanded(
                child: TermxSecondaryButton(
                  label: l10n.close,
                  height: TermxSizes.circleBtn,
                  onPressed: onClose,
                ),
              ),
              const SizedBox(width: TermxSpacing.itemGap),
              Expanded(
                child: TermxSecondaryButton(
                  label: l10n.changeCredentials,
                  height: TermxSizes.circleBtn,
                  onPressed: onReconnectWithPrompt,
                ),
              ),
              const SizedBox(width: TermxSpacing.itemGap),
              Expanded(
                child: TermxPrimaryButton(
                  label: l10n.reconnect,
                  height: TermxSizes.circleBtn,
                  onPressed: onReconnect,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
