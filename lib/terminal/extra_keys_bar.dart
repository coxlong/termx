import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm3/xterm.dart';

import '../l10n/termx_l10n.dart';
import '../theme/terminal_palettes.dart';
import '../theme/termx_theme.dart';
import '../ui/common_widgets.dart';
import 'virtual_keyboard.dart';

/// Full-width docked terminal extra-keys bar with comfortable keycaps,
/// one-shot/locked CTRL & ALT modifiers, paste, and pinned SFTP folder shortcut.
class ExtraKeysBar extends StatefulWidget {
  const ExtraKeysBar({
    super.key,
    required this.controller,
    required this.enabled,
    required this.hapticsEnabled,
    required this.onSendKey,
    required this.onSendText,
    this.terminalBrightness,
    this.chrome,
    this.bottomInset = 0,
    this.onPaste,
    this.onOpenSftp,
  });

  final VirtualKeyboardController controller;
  final bool enabled;
  final bool hapticsEnabled;
  final void Function(TerminalKey key) onSendKey;
  final void Function(String text) onSendText;
  final Brightness? terminalBrightness;
  final TermxTerminalChrome? chrome;
  final double bottomInset;
  final VoidCallback? onPaste;
  final VoidCallback? onOpenSftp;

  @override
  State<ExtraKeysBar> createState() => _ExtraKeysBarState();
}

class _ExtraKeysBarState extends State<ExtraKeysBar> {
  final _scroll = ScrollController();
  bool _canScrollLeft = false;
  bool _canScrollRight = true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_updateFade);
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateFade());
  }

  @override
  void dispose() {
    _scroll.removeListener(_updateFade);
    _scroll.dispose();
    super.dispose();
  }

  void _updateFade() {
    if (!mounted || !_scroll.hasClients) return;
    final pos = _scroll.position;
    final left = pos.pixels > 2;
    final right = pos.maxScrollExtent - pos.pixels > 2;
    if (left != _canScrollLeft || right != _canScrollRight) {
      setState(() {
        _canScrollLeft = left;
        _canScrollRight = right;
      });
    }
  }

  void _haptic({bool strong = false}) {
    if (!widget.hapticsEnabled) return;
    if (strong) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.selectionClick();
    }
  }

  void _sendKey(TerminalKey key) {
    if (!widget.enabled) return;
    _haptic();
    widget.onSendKey(key);
  }

  void _sendRaw(String text) {
    if (!widget.enabled) return;
    _haptic();
    widget.onSendText(text);
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    final effectiveBrightness =
        widget.terminalBrightness ?? Theme.of(context).brightness;
    final c =
        widget.chrome ??
        TerminalPaletteId.adaptive.resolveChrome(
          effectiveBrightness,
          palette.colorway,
        );

    return Theme(
      data: Theme.of(context).copyWith(brightness: c.brightness),
      child: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final ctrl = widget.controller.ctrl;
          final alt = widget.controller.alt;

          return Container(
            padding: EdgeInsets.only(bottom: widget.bottomInset),
            decoration: BoxDecoration(
              color: c.dock,
              border: Border(top: BorderSide(color: c.line)),
            ),
            child: SizedBox(
              height: TermxSizes.extraKeysBar,
              child: Row(
                children: [
                  Expanded(
                    child: _fadeEdges(
                      SingleChildScrollView(
                        controller: _scroll,
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.only(
                          left: TermxSpacing.s15,
                          right: TermxSpacing.s3,
                        ),
                        child: Row(children: _buildKeys(c, l10n, ctrl, alt)),
                      ),
                    ),
                  ),
                  if (widget.onOpenSftp != null) ...[
                    Container(
                      width: 1,
                      height: TermxSpacing.s5,
                      color: c.line,
                    ),
                    const SizedBox(width: TermxSpacing.s05),
                    _UtilityIconButton(
                      chrome: c,
                      icon: Icons.folder_rounded,
                      tooltip: l10n.keyFiles,
                      enabled: widget.enabled,
                      onTap: () {
                        _haptic();
                        widget.onOpenSftp!();
                      },
                    ),
                    const SizedBox(width: TermxSpacing.s1),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _fadeEdges(Widget child) {
    if (!_canScrollLeft && !_canScrollRight) return child;
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (rect) => LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          _canScrollLeft ? Colors.transparent : Colors.black,
          Colors.black,
          Colors.black,
          _canScrollRight ? Colors.transparent : Colors.black,
        ],
        stops: const [0.0, 0.05, 0.93, 1.0],
      ).createShader(rect),
      child: child,
    );
  }

  List<Widget> _buildKeys(
    TermxTerminalChrome c,
    TermxL10n l10n,
    ModifierState ctrl,
    ModifierState alt,
  ) => [
    _KeyCap(
      chrome: c,
      label: 'ESC',
      enabled: widget.enabled,
      onTap: () => _sendKey(TerminalKey.escape),
    ),
    _KeyCap(
      chrome: c,
      label: 'TAB',
      enabled: widget.enabled,
      onTap: () => _sendKey(TerminalKey.tab),
    ),
    _ModifierKeyCap(
      chrome: c,
      label: 'CTRL',
      state: ctrl,
      enabled: widget.enabled,
      onTap: () {
        _haptic(strong: ctrl == ModifierState.armed);
        widget.controller.cycleCtrl();
      },
      onLongPress: () {
        _haptic(strong: true);
        widget.controller.lockCtrl();
      },
    ),
    _ModifierKeyCap(
      chrome: c,
      label: 'ALT',
      state: alt,
      enabled: widget.enabled,
      onTap: () {
        _haptic(strong: alt == ModifierState.armed);
        widget.controller.cycleAlt();
      },
      onLongPress: () {
        _haptic(strong: true);
        widget.controller.lockAlt();
      },
    ),
    _KeyCap(
      chrome: c,
      icon: Icons.keyboard_arrow_up_rounded,
      tooltip: l10n.keyUp,
      enabled: widget.enabled,
      onTap: () => _sendKey(TerminalKey.arrowUp),
    ),
    _KeyCap(
      chrome: c,
      icon: Icons.keyboard_arrow_down_rounded,
      tooltip: l10n.keyDown,
      enabled: widget.enabled,
      onTap: () => _sendKey(TerminalKey.arrowDown),
    ),
    _KeyCap(
      chrome: c,
      icon: Icons.keyboard_arrow_left_rounded,
      tooltip: l10n.keyLeft,
      enabled: widget.enabled,
      onTap: () => _sendKey(TerminalKey.arrowLeft),
    ),
    _KeyCap(
      chrome: c,
      icon: Icons.keyboard_arrow_right_rounded,
      tooltip: l10n.keyRight,
      enabled: widget.enabled,
      onTap: () => _sendKey(TerminalKey.arrowRight),
    ),
    if (widget.onPaste != null)
      _KeyCap(
        chrome: c,
        icon: Icons.content_paste_rounded,
        iconSize: TermxSizes.iconSm,
        tooltip: l10n.keyPaste,
        enabled: widget.enabled,
        onTap: () {
          _haptic();
          widget.onPaste!();
        },
      ),
    _KeyCap(
      chrome: c,
      label: '^C',
      accentColor: c.err,
      enabled: widget.enabled,
      onTap: () => _sendRaw('\x03'),
    ),
    _KeyCap(
      chrome: c,
      label: '|',
      enabled: widget.enabled,
      onTap: () => _sendRaw('|'),
    ),
    _KeyCap(
      chrome: c,
      label: '/',
      enabled: widget.enabled,
      onTap: () => _sendRaw('/'),
    ),
    _KeyCap(
      chrome: c,
      label: '-',
      enabled: widget.enabled,
      onTap: () => _sendRaw('-'),
    ),
    _KeyCap(
      chrome: c,
      label: '~',
      enabled: widget.enabled,
      onTap: () => _sendRaw('~'),
    ),
    _KeyCap(
      chrome: c,
      label: 'HOME',
      enabled: widget.enabled,
      onTap: () => _sendKey(TerminalKey.home),
    ),
    _KeyCap(
      chrome: c,
      label: 'END',
      enabled: widget.enabled,
      onTap: () => _sendKey(TerminalKey.end),
    ),
    _KeyCap(
      chrome: c,
      label: 'PGUP',
      enabled: widget.enabled,
      onTap: () => _sendKey(TerminalKey.pageUp),
    ),
    _KeyCap(
      chrome: c,
      label: 'PGDN',
      enabled: widget.enabled,
      onTap: () => _sendKey(TerminalKey.pageDown),
    ),
    _KeyCap(
      chrome: c,
      label: '^D',
      enabled: widget.enabled,
      onTap: () => _sendRaw('\x04'),
    ),
  ];
}

class _KeyCap extends StatelessWidget {
  const _KeyCap({
    required this.chrome,
    this.label,
    this.icon,
    this.iconSize,
    this.tooltip,
    this.accentColor,
    required this.enabled,
    required this.onTap,
  });

  final TermxTerminalChrome chrome;
  final String? label;
  final IconData? icon;
  final double? iconSize;
  final String? tooltip;
  final Color? accentColor;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = accentColor ?? chrome.chrome;

    Widget cap = Padding(
      padding: const EdgeInsets.symmetric(horizontal: TermxSpacing.s075),
      child: TermxPressable(
        enabled: enabled,
        pressedScale: 0.91,
        child: Opacity(
          opacity: enabled ? 1.0 : TermxOpacity.disabled,
          child: Material(
            color: chrome.key,
            borderRadius: TermxRadius.brXs,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: enabled ? onTap : null,
              child: Container(
                height: TermxSizes.extraKeyH,
                constraints: const BoxConstraints(
                  minWidth: TermxSizes.extraKeyMinW,
                ),
                padding: EdgeInsets.symmetric(
                  horizontal: icon != null
                      ? TermxSpacing.s15
                      : TermxSpacing.s25,
                ),
                decoration: BoxDecoration(
                  borderRadius: TermxRadius.brXs,
                  border: Border.all(color: chrome.line),
                ),
                alignment: Alignment.center,
                child: icon != null
                    ? Icon(icon, size: iconSize ?? TermxSizes.iconBar, color: fg)
                    : Text(
                        label!,
                        style: TermxTypography.mono(
                          fontSize: TermxTypography.codeSize,
                          fontWeight: FontWeight.w700,
                          color: fg,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );

    if (tooltip != null) cap = Tooltip(message: tooltip!, child: cap);
    return cap;
  }
}

class _ModifierKeyCap extends StatelessWidget {
  const _ModifierKeyCap({
    required this.chrome,
    required this.label,
    required this.state,
    required this.enabled,
    required this.onTap,
    required this.onLongPress,
  });

  final TermxTerminalChrome chrome;
  final String label;
  final ModifierState state;
  final bool enabled;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final isLocked = state == ModifierState.locked;
    final isArmed = state == ModifierState.armed;
    final bg = isLocked
        ? chrome.chrome
        : isArmed
        ? chrome.dockActive
        : chrome.key;
    final fg = isLocked ? chrome.bg : chrome.chrome;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: TermxSpacing.s075),
      child: TermxPressable(
        enabled: enabled,
        pressedScale: 0.91,
        child: Opacity(
          opacity: enabled ? 1.0 : TermxOpacity.disabled,
          child: Material(
            color: Colors.transparent,
            borderRadius: TermxRadius.brXs,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: enabled ? onTap : null,
              onLongPress: enabled ? onLongPress : null,
              child: AnimatedContainer(
                duration: TermxMotion.fast,
                curve: TermxMotion.ease,
                height: TermxSizes.extraKeyH,
                constraints: const BoxConstraints(
                  minWidth: TermxSizes.extraKeyMinW,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: TermxSpacing.s25,
                ),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: TermxRadius.brXs,
                  border: Border.all(
                    color: isArmed ? chrome.accent : chrome.line,
                    width: isArmed ? 1.5 : 1,
                  ),
                ),
                alignment: Alignment.center,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: TermxTypography.mono(
                        fontSize: TermxTypography.codeSize,
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ),
                    ),
                    if (isArmed) ...[
                      const SizedBox(width: TermxSpacing.s1),
                      Container(
                        width: TermxSpacing.s1,
                        height: TermxSpacing.s1,
                        decoration: BoxDecoration(
                          color: chrome.accent,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ] else if (isLocked) ...[
                      const SizedBox(width: TermxSpacing.s1),
                      Icon(
                        Icons.lock_rounded,
                        size: TermxSizes.iconXxs,
                        color: fg,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UtilityIconButton extends StatelessWidget {
  const _UtilityIconButton({
    required this.chrome,
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
  });

  final TermxTerminalChrome chrome;
  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: TermxPressable(
      enabled: enabled,
      pressedScale: 0.90,
      child: Opacity(
        opacity: enabled ? 1.0 : TermxOpacity.disabled,
        child: Material(
          color: Colors.transparent,
          borderRadius: TermxRadius.brXs,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled ? onTap : null,
            child: SizedBox(
              width: TermxSizes.circleBtn,
              height: TermxSizes.circleBtn,
              child: Icon(
                icon,
                size: TermxSizes.iconBar,
                color: chrome.chromeMuted,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
