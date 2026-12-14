import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm3/xterm.dart';

import '../l10n/termx_l10n.dart';
import '../theme/terminal_palettes.dart';
import '../theme/termx_theme.dart';
import '../ui/common_widgets.dart';
import '../ui/line_icon.dart';
import 'virtual_keyboard.dart';

/// Full-width docked terminal extra-keys bar with comfortable keycaps,
/// one-shot/locked CTRL & ALT modifiers, paste, and keyboard toggle.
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
    this.onToggleKeyboard,
    this.keyboardVisible,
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
  final VoidCallback? onToggleKeyboard;
  final bool? keyboardVisible;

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
    final keyboardVisible =
        widget.keyboardVisible ?? (MediaQuery.viewInsetsOf(context).bottom > 0);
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
            decoration: BoxDecoration(color: c.dock),
            child: SizedBox(
              height: TermxSizes.extraKeysBar,
              child: Row(
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, bounds) {
                        final keys = _buildKeys(c, l10n, ctrl, alt);
                        final columns = (bounds.maxWidth / 44).floor().clamp(
                          1,
                          keys.length,
                        );
                        final width = bounds.maxWidth / columns;
                        return _fadeEdges(
                          SingleChildScrollView(
                            controller: _scroll,
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final key in keys)
                                  SizedBox(width: width, child: key),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  if (widget.onToggleKeyboard != null)
                    _UtilityIconButton(
                      chrome: c,
                      icon: keyboardVisible
                          ? Icons.keyboard_hide_outlined
                          : Icons.keyboard_outlined,
                      tooltip: keyboardVisible
                          ? l10n.hideKeyboard
                          : l10n.showKeyboard,
                      enabled: widget.enabled,
                      onTap: () {
                        _haptic();
                        widget.onToggleKeyboard!();
                      },
                    ),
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
        stops: const [0.0, 0.025, 0.975, 1.0],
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
      label: 'Esc',
      enabled: widget.enabled,
      onTap: () => _sendKey(TerminalKey.escape),
    ),
    _KeyCap(
      chrome: c,
      label: 'Tab',
      enabled: widget.enabled,
      onTap: () => _sendKey(TerminalKey.tab),
    ),
    _ModifierKeyCap(
      chrome: c,
      label: 'Ctrl',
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
    _KeyCap(
      chrome: c,
      icon: Icons.arrow_upward_rounded,
      iconSize: 17,
      tooltip: l10n.keyUp,
      enabled: widget.enabled,
      onTap: () => _sendKey(TerminalKey.arrowUp),
    ),
    _KeyCap(
      chrome: c,
      icon: Icons.arrow_downward_rounded,
      iconSize: 17,
      tooltip: l10n.keyDown,
      enabled: widget.enabled,
      onTap: () => _sendKey(TerminalKey.arrowDown),
    ),
    _KeyCap(
      chrome: c,
      icon: Icons.arrow_back_rounded,
      iconSize: 17,
      tooltip: l10n.keyLeft,
      enabled: widget.enabled,
      onTap: () => _sendKey(TerminalKey.arrowLeft),
    ),
    _KeyCap(
      chrome: c,
      icon: Icons.arrow_forward_rounded,
      iconSize: 17,
      tooltip: l10n.keyRight,
      enabled: widget.enabled,
      onTap: () => _sendKey(TerminalKey.arrowRight),
    ),
    _ModifierKeyCap(
      chrome: c,
      label: 'Alt',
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

    Widget cap = TermxPressable(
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
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2.5, vertical: 6),
              child: Ink(
                height: TermxSizes.extraKeyH,
                decoration: BoxDecoration(
                  color: Colors.transparent,
                  borderRadius: TermxRadius.brXs,
                ),
                child: Center(
                  child: icon != null
                      ? Icon(
                          icon,
                          size: iconSize ?? TermxSizes.iconBar,
                          color: fg,
                        )
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label!,
                            style: TermxTypography.mono(
                              fontSize: TermxTypography.codeSize,
                              fontWeight: FontWeight.w500,
                              color: fg,
                            ),
                          ),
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
        : Colors.transparent;
    final fg = isLocked ? chrome.bg : chrome.chrome;

    return TermxPressable(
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
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2.5, vertical: 6),
              child: AnimatedContainer(
                duration: TermxMotion.fast,
                curve: TermxMotion.ease,
                height: TermxSizes.extraKeyH,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: TermxRadius.brXs,
                  border: Border.all(
                    color: isArmed ? chrome.accent : Colors.transparent,
                    width: isArmed ? 1.5 : 1,
                  ),
                ),
                alignment: Alignment.center,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          style: TermxTypography.mono(
                            fontSize: TermxTypography.codeSize,
                            fontWeight: FontWeight.w500,
                            color: fg,
                          ),
                        ),
                      ),
                    ),
                    if (isLocked)
                      Positioned(
                        right: 2,
                        top: 2,
                        child: Icon(
                          Icons.lock_rounded,
                          size: TermxSizes.iconXxs,
                          color: fg,
                        ),
                      ),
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
              width: TermxSizes.topBar,
              height: TermxSizes.topBar,
              child: Center(
                child: icon == Icons.keyboard_outlined
                    ? LineIcon(
                        Glyph.keyboard,
                        size: 20,
                        color: chrome.chromeMuted,
                      )
                    : Icon(icon, size: 20, color: chrome.chromeMuted),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
