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
          color: chrome.chromeMuted,
          tabular: true,
        ),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < count; i++) ...[
          if (i > 0) const SizedBox(width: TermxSpacing.s075),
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
    this.chrome,
  });

  final String label;
  final String hostName;
  final bool isFromRight;
  final double progress;
  final bool ready;
  final TermxTerminalChrome? chrome;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final c = chrome;
    final fg = ready
        ? (c != null
              ? (c.accent.computeLuminance() > 0.35
                    ? c.bg
                    : palette.btnPrimaryInk)
              : palette.btnPrimaryInk)
        : (c?.chrome ?? palette.ink);
    final subFg = ready ? fg : (c?.chromeMuted ?? palette.ink2);
    final idleBg = c?.pillBg ?? palette.card;
    final idleBorder = c != null
        ? Border.all(color: c.pillRing)
        : palette.cardBorder;
    final idleShadow = c?.pillShadow ?? palette.floatShadow;

    return Opacity(
      opacity: (progress * 1.4).clamp(0.0, 1.0),
      child: Transform.scale(
        scale: 0.92 + progress * 0.08,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 240),
          child: Container(
            height: TermxSizes.peekPillH,
            padding: const EdgeInsets.symmetric(horizontal: TermxSpacing.s35),
            decoration: BoxDecoration(
              color: ready ? c?.accent : idleBg,
              gradient: ready && c == null ? palette.accentGradient : null,
              borderRadius: TermxRadius.brPill,
              border: ready ? null : idleBorder,
              boxShadow: ready ? palette.accentShadow : idleShadow,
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
                Flexible(
                  child: Text(
                    hostName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TermxTypography.caption(
                      subFg,
                      weight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: TermxSpacing.s15),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TermxTypography.mono(
                      fontWeight: FontWeight.w700,
                      color: fg,
                    ),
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
      ),
    );
  }
}

/// Sculpted connecting status overlay (`m-connecting-light.png`).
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

  String get _formattedElapsed {
    final m = (elapsedSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (elapsedSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Theme(
      data: Theme.of(context).copyWith(brightness: chrome.brightness),
      child: Container(
        color: chrome.overlayBg,
        alignment: Alignment.center,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(TermxSpacing.s6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: TermxSizes.spinnerLg,
                height: TermxSizes.spinnerLg,
                child: CircularProgressIndicator(
                  strokeWidth: TermxSizes.spinnerStroke,
                  backgroundColor: chrome.line,
                  color: chrome.accent,
                ),
              ),
              const SizedBox(height: TermxSpacing.stackGap),
              Text(
                stageLabel,
                textAlign: TextAlign.center,
                style: TermxTypography.title(chrome.chrome),
              ),
              const SizedBox(height: TermxSpacing.stackGap),
              Text(
                tmuxSession != null
                    ? '${host.address} · $tmuxSession'
                    : host.address,
                textAlign: TextAlign.center,
                style: TermxTypography.mono(
                  fontSize: TermxTypography.subSize,
                  color: chrome.chromeMuted,
                ),
              ),
              const SizedBox(height: TermxSpacing.stackGap),
              Text(
                _formattedElapsed,
                style: TermxTypography.mono(
                  fontSize: TermxTypography.subSize,
                  color: chrome.chromeMuted,
                  tabular: true,
                ),
              ),
              const SizedBox(height: TermxSpacing.stackGap),
              TermxPressable(
                pressedScale: 0.95,
                child: Material(
                  color: Colors.transparent,
                  borderRadius: TermxRadius.brPill,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      TermxFeedback.tap(context);
                      onCancel();
                    },
                    child: Container(
                      height: TermxSizes.row,
                      padding: const EdgeInsets.symmetric(
                        horizontal: TermxSpacing.s4,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        l10n.cancel,
                        style: TermxTypography.sub(
                          chrome.chromeMuted,
                          weight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Centered minimalist failed state overlay (`m-failed-dark.png`).
class ConnectionFailedOverlay extends StatelessWidget {
  const ConnectionFailedOverlay({
    super.key,
    required this.message,
    required this.chrome,
    required this.onRetry,
    required this.onChangeCredentials,
    required this.onClose,
  });

  final String message;
  final TermxTerminalChrome chrome;
  final VoidCallback onRetry;
  final VoidCallback onChangeCredentials;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = TermxPalette.of(context);
    final primaryFg = chrome.accent.computeLuminance() > 0.35
        ? chrome.bg
        : palette.btnPrimaryInk;
    return Theme(
      data: Theme.of(context).copyWith(brightness: chrome.brightness),
      child: Container(
        color: chrome.overlayBg,
        alignment: Alignment.center,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(TermxSpacing.s6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: TermxSizes.failIcon,
                height: TermxSizes.failIcon,
                decoration: BoxDecoration(
                  color: chrome.dock,
                  borderRadius: TermxRadius.brMd,
                  border: Border.all(color: chrome.line),
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.error_outline_rounded,
                  size: TermxSizes.iconLg,
                  color: chrome.err,
                ),
              ),
              const SizedBox(height: TermxSpacing.stackGap),
              Text(
                l10n.connectFailedTitle,
                textAlign: TextAlign.center,
                style: TermxTypography.title(chrome.chrome),
              ),
              const SizedBox(height: TermxSpacing.stackGap),
              ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: TermxSizes.stateSubMaxW,
                ),
                child: Text(
                  message,
                  textAlign: TextAlign.center,
                  style: TermxTypography.mono(
                    fontSize: TermxTypography.subSize,
                    height: TermxTypography.lhProse,
                    color: chrome.chromeMuted,
                  ),
                ),
              ),
              const SizedBox(height: TermxSpacing.s5),
              Wrap(
                spacing: TermxSpacing.itemGap,
                runSpacing: TermxSpacing.itemGap,
                alignment: WrapAlignment.center,
                children: [
                  _TerminalStatePill(
                    label: l10n.retry,
                    background: chrome.accent,
                    foreground: primaryFg,
                    onTap: onRetry,
                  ),
                  _TerminalStatePill(
                    label: l10n.changeCredentials,
                    background: chrome.dock,
                    foreground: chrome.chrome,
                    borderColor: chrome.line,
                    onTap: onChangeCredentials,
                  ),
                ],
              ),
              const SizedBox(height: TermxSpacing.s2),
              TermxPressable(
                pressedScale: 0.95,
                child: Material(
                  color: Colors.transparent,
                  borderRadius: TermxRadius.brPill,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      TermxFeedback.tap(context);
                      onClose();
                    },
                    child: Container(
                      height: TermxSizes.row,
                      padding: const EdgeInsets.symmetric(
                        horizontal: TermxSpacing.s4,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        l10n.close,
                        style: TermxTypography.sub(
                          chrome.chromeMuted,
                          weight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TerminalStatePill extends StatelessWidget {
  const _TerminalStatePill({
    required this.label,
    required this.background,
    required this.foreground,
    required this.onTap,
    this.borderColor,
  });

  final String label;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) => TermxPressable(
    pressedScale: 0.975,
    child: Material(
      color: background,
      borderRadius: TermxRadius.brMd,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          TermxFeedback.tap(context);
          onTap();
        },
        child: Container(
          height: TermxSizes.cta,
          padding: const EdgeInsets.symmetric(horizontal: TermxSpacing.s5),
          decoration: borderColor != null
              ? BoxDecoration(
                  borderRadius: TermxRadius.brMd,
                  border: Border.all(color: borderColor!),
                )
              : null,
          alignment: Alignment.center,
          child: Text(
            label,
            style: TermxTypography.body(foreground, weight: FontWeight.w600),
          ),
        ),
      ),
    ),
  );
}

/// Sleek single-line floating recovery pill (`m-dropped-dark.png`) shown when a live session drops.
class DisconnectedPill extends StatelessWidget {
  const DisconnectedPill({
    super.key,
    required this.message,
    required this.chrome,
    required this.onReconnect,
    required this.onReconnectWithPrompt,
    required this.onClose,
    this.onOpenPlainShell,
  });

  final String message;
  final TermxTerminalChrome chrome;
  final VoidCallback onReconnect;
  final VoidCallback onReconnectWithPrompt;
  final VoidCallback onClose;
  final VoidCallback? onOpenPlainShell;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Theme(
      data: Theme.of(context).copyWith(brightness: chrome.brightness),
      child: Center(
        child: Container(
          height: TermxSizes.row,
          padding: const EdgeInsets.fromLTRB(
            TermxSpacing.s4,
            0,
            TermxSpacing.s1,
            0,
          ),
          decoration: BoxDecoration(
            color: chrome.pillBg,
            borderRadius: TermxRadius.brPill,
            border: Border.all(color: chrome.pillRing),
            boxShadow: chrome.pillShadow,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TermxLiveDot(color: chrome.warn),
              const SizedBox(width: TermxSpacing.s2),
              Flexible(
                child: Text(
                  message,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TermxTypography.sub(
                    chrome.chrome,
                    weight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: TermxSpacing.s2),
              TermxPressable(
                pressedScale: 0.94,
                child: Material(
                  color: chrome.pillKey,
                  borderRadius: TermxRadius.brPill,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      TermxFeedback.tap(context);
                      (onOpenPlainShell ?? onReconnect)();
                    },
                    onLongPress: () {
                      TermxFeedback.confirm(context);
                      onReconnectWithPrompt();
                    },
                    child: Container(
                      height: TermxSizes.ctrl,
                      padding: const EdgeInsets.symmetric(
                        horizontal: TermxSpacing.s3,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        onOpenPlainShell != null
                            ? l10n.openPlainShellInstead
                            : l10n.reconnectNow,
                        style: TermxTypography.sub(
                          chrome.chrome,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: TermxSpacing.s05),
              Tooltip(
                message: l10n.close,
                child: TermxPressable(
                  pressedScale: 0.90,
                  child: Material(
                    color: Colors.transparent,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () {
                        TermxFeedback.tap(context);
                        onClose();
                      },
                      child: SizedBox(
                        width: TermxSizes.touchMin,
                        height: TermxSizes.touchMin,
                        child: Icon(
                          Icons.close_rounded,
                          size: TermxSizes.iconSm,
                          color: chrome.chromeMuted,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
