import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm3/xterm.dart';

import '../l10n/termx_l10n.dart';
import '../theme/terminal_palettes.dart';
import '../theme/termx_theme.dart';
import 'virtual_keyboard.dart';

/// Compact dual-mode terminal dock:
/// - Browse Mode: floating glass pill with quick keys, paste, monitor, SFTP & keyboard.
/// - Keyboard-Up Mode: flush 19-key typing bar with CTRL/ALT modifiers, paste & dismiss.
class ExtraKeysBar extends StatelessWidget {
  const ExtraKeysBar({
    super.key,
    required this.controller,
    required this.enabled,
    required this.hapticsEnabled,
    required this.onSendKey,
    required this.onSendText,
    required this.onToggleKeyboard,
    this.terminalBrightness,
    this.chrome,
    this.keyboardUp = false,
    this.showExtraKeys = true,
    this.onPaste,
    this.onOpenMonitor,
    this.onOpenSftp,
    this.onMinimizeDock,
  });

  final VirtualKeyboardController controller;
  final bool enabled;
  final bool hapticsEnabled;
  final void Function(TerminalKey key) onSendKey;
  final void Function(String text) onSendText;
  final VoidCallback onToggleKeyboard;
  final Brightness? terminalBrightness;
  final TermxTerminalChrome? chrome;
  final bool keyboardUp;
  final bool showExtraKeys;
  final VoidCallback? onPaste;
  final VoidCallback? onOpenMonitor;
  final VoidCallback? onOpenSftp;
  final VoidCallback? onMinimizeDock;

  void _haptic({bool strong = false}) {
    if (!hapticsEnabled) return;
    if (strong) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.selectionClick();
    }
  }

  void _sendKey(TerminalKey key) {
    if (!enabled) return;
    _haptic();
    onSendKey(key);
  }

  void _sendRaw(String text) {
    if (!enabled) return;
    _haptic();
    onSendText(text);
  }

  @override
  Widget build(BuildContext context) {
    if (keyboardUp && !showExtraKeys) return const SizedBox.shrink();

    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    final effectiveBrightness =
        terminalBrightness ?? Theme.of(context).brightness;
    final resolvedChrome =
        chrome ??
        TerminalPaletteId.adaptive.resolveChrome(
          effectiveBrightness,
          palette.colorway,
        );

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (keyboardUp) {
          return _buildTypingBar(
            palette,
            resolvedChrome,
            l10n,
            controller.ctrl,
            controller.alt,
          );
        }
        return _buildBrowsePill(palette, resolvedChrome, l10n);
      },
    );
  }

  Widget _buildBrowsePill(
    TermxPalette palette,
    TermxTerminalChrome c,
    TermxL10n l10n,
  ) {
    final pill = GestureDetector(
      onVerticalDragEnd: onMinimizeDock == null
          ? null
          : (details) {
              if ((details.primaryVelocity ?? 0) > 140) {
                _haptic();
                onMinimizeDock!();
              }
            },
      child: Container(
        height: TermxSizes.dockBrowse,
        padding: const EdgeInsets.symmetric(horizontal: TermxSpacing.s15),
        decoration: BoxDecoration(
          color: c.pillBg,
          borderRadius: TermxRadius.brPill,
          border: Border.all(color: c.pillRing),
          boxShadow: c.pillShadow,
        ),
        child: Row(
          mainAxisSize: showExtraKeys ? MainAxisSize.max : MainAxisSize.min,
          children: [
            if (showExtraKeys) ...[
              Expanded(
                child: _fadeRightEdge(
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.only(right: TermxSpacing.s3),
                    child: Row(children: _buildBrowseKeys(c, l10n)),
                  ),
                ),
              ),
              Container(
                width: 1,
                height: TermxSpacing.s4,
                margin: const EdgeInsets.symmetric(horizontal: TermxSpacing.s05),
                color: c.line,
              ),
            ],
            if (onOpenMonitor != null)
              _DockActionButton(
                chrome: c,
                palette: palette,
                icon: Icons.monitor_heart_outlined,
                tooltip: l10n.keyMonitor,
                enabled: true,
                onTap: () {
                  _haptic();
                  onOpenMonitor!();
                },
              ),
            if (onOpenSftp != null)
              _DockActionButton(
                chrome: c,
                palette: palette,
                icon: Icons.folder_outlined,
                tooltip: l10n.keyFiles,
                enabled: true,
                onTap: () {
                  _haptic();
                  onOpenSftp!();
                },
              ),
            _DockActionButton(
              chrome: c,
              palette: palette,
              icon: Icons.keyboard_alt_outlined,
              tooltip: l10n.keyKeyboard,
              primary: true,
              enabled: enabled,
              onTap: () {
                _haptic();
                onToggleKeyboard();
              },
            ),
            if (onMinimizeDock != null)
              _DockActionButton(
                chrome: c,
                palette: palette,
                icon: Icons.chevron_right_rounded,
                tooltip: l10n.collapseDock,
                enabled: true,
                compactWidth: true,
                onTap: () {
                  _haptic();
                  onMinimizeDock!();
                },
              ),
          ],
        ),
      ),
    );

    if (!showExtraKeys) return Align(alignment: Alignment.centerRight, child: pill);
    return pill;
  }

  Widget _buildTypingBar(
    TermxPalette palette,
    TermxTerminalChrome c,
    TermxL10n l10n,
    ModifierState ctrl,
    ModifierState alt,
  ) => Container(
    height: TermxSizes.circleBtn,
    padding: const EdgeInsets.symmetric(horizontal: TermxSpacing.s15),
    decoration: BoxDecoration(
      color: c.dock,
      border: Border(top: BorderSide(color: c.line)),
    ),
    child: Row(
      children: [
        Expanded(
          child: _fadeRightEdge(
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(right: TermxSpacing.s3),
              child: Row(children: _buildTypingKeys(c, l10n, ctrl, alt)),
            ),
          ),
        ),
        _DockActionButton(
          chrome: c,
          palette: palette,
          icon: Icons.keyboard_arrow_down_rounded,
          tooltip: l10n.keyHideKeyboard,
          compactSquare: true,
          enabled: enabled,
          onTap: () {
            _haptic();
            onToggleKeyboard();
          },
        ),
      ],
    ),
  );

  Widget _fadeRightEdge(Widget child) => ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (rect) => const LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: [Colors.black, Colors.black, Colors.transparent],
      stops: [0.0, 0.90, 1.0],
    ).createShader(rect),
    child: child,
  );

  List<Widget> _buildBrowseKeys(TermxTerminalChrome c, TermxL10n l10n) => [
    _CompactKeyCap(chrome: c, label: '^C', enabled: enabled, onTap: () => _sendRaw('\x03')),
    _CompactKeyCap(chrome: c, label: 'ESC', enabled: enabled, onTap: () => _sendKey(TerminalKey.escape)),
    _CompactKeyCap(chrome: c, label: '↑', tooltip: l10n.keyUp, enabled: enabled, onTap: () => _sendKey(TerminalKey.arrowUp)),
    _CompactKeyCap(chrome: c, label: '↓', tooltip: l10n.keyDown, enabled: enabled, onTap: () => _sendKey(TerminalKey.arrowDown)),
    _CompactKeyCap(chrome: c, icon: Icons.keyboard_return_rounded, tooltip: l10n.keyEnter, primary: true, enabled: enabled, onTap: () => _sendKey(TerminalKey.enter)),
    _CompactKeyCap(chrome: c, label: 'TAB', enabled: enabled, onTap: () => _sendKey(TerminalKey.tab)),
    if (onPaste != null)
      _CompactKeyCap(
        chrome: c,
        icon: Icons.content_paste_rounded,
        tooltip: l10n.keyPaste,
        enabled: enabled,
        onTap: () {
          _haptic();
          onPaste!();
        },
      ),
    _CompactKeyCap(chrome: c, label: '←', tooltip: l10n.keyLeft, enabled: enabled, onTap: () => _sendKey(TerminalKey.arrowLeft)),
    _CompactKeyCap(chrome: c, label: '→', tooltip: l10n.keyRight, enabled: enabled, onTap: () => _sendKey(TerminalKey.arrowRight)),
  ];

  List<Widget> _buildTypingKeys(
    TermxTerminalChrome c,
    TermxL10n l10n,
    ModifierState ctrl,
    ModifierState alt,
  ) => [
    _CompactKeyCap(chrome: c, label: 'ESC', typingMode: true, enabled: enabled, onTap: () => _sendKey(TerminalKey.escape)),
    _CompactKeyCap(chrome: c, label: 'TAB', typingMode: true, enabled: enabled, onTap: () => _sendKey(TerminalKey.tab)),
    _ModifierKeyCap(
      chrome: c,
      label: 'CTRL',
      state: ctrl,
      enabled: enabled,
      onTap: () {
        _haptic(strong: ctrl == ModifierState.armed);
        controller.cycleCtrl();
      },
      onLongPress: () {
        _haptic(strong: true);
        controller.lockCtrl();
      },
    ),
    _ModifierKeyCap(
      chrome: c,
      label: 'ALT',
      state: alt,
      enabled: enabled,
      onTap: () {
        _haptic(strong: alt == ModifierState.armed);
        controller.cycleAlt();
      },
      onLongPress: () {
        _haptic(strong: true);
        controller.lockAlt();
      },
    ),
    if (onPaste != null)
      _CompactKeyCap(
        chrome: c,
        icon: Icons.content_paste_rounded,
        tooltip: l10n.keyPaste,
        typingMode: true,
        enabled: enabled,
        onTap: () {
          _haptic();
          onPaste!();
        },
      ),
    _CompactKeyCap(chrome: c, label: '↑', tooltip: l10n.keyUp, typingMode: true, enabled: enabled, onTap: () => _sendKey(TerminalKey.arrowUp)),
    _CompactKeyCap(chrome: c, label: '↓', tooltip: l10n.keyDown, typingMode: true, enabled: enabled, onTap: () => _sendKey(TerminalKey.arrowDown)),
    _CompactKeyCap(chrome: c, label: '←', tooltip: l10n.keyLeft, typingMode: true, enabled: enabled, onTap: () => _sendKey(TerminalKey.arrowLeft)),
    _CompactKeyCap(chrome: c, label: '→', tooltip: l10n.keyRight, typingMode: true, enabled: enabled, onTap: () => _sendKey(TerminalKey.arrowRight)),
    _CompactKeyCap(chrome: c, label: '|', typingMode: true, enabled: enabled, onTap: () => _sendRaw('|')),
    _CompactKeyCap(chrome: c, label: '/', typingMode: true, enabled: enabled, onTap: () => _sendRaw('/')),
    _CompactKeyCap(chrome: c, label: '-', typingMode: true, enabled: enabled, onTap: () => _sendRaw('-')),
    _CompactKeyCap(chrome: c, label: '~', typingMode: true, enabled: enabled, onTap: () => _sendRaw('~')),
    _CompactKeyCap(chrome: c, label: '^C', typingMode: true, enabled: enabled, onTap: () => _sendRaw('\x03')),
    _CompactKeyCap(chrome: c, label: 'HOME', typingMode: true, enabled: enabled, onTap: () => _sendKey(TerminalKey.home)),
    _CompactKeyCap(chrome: c, label: 'END', typingMode: true, enabled: enabled, onTap: () => _sendKey(TerminalKey.end)),
    _CompactKeyCap(chrome: c, label: 'PGUP', typingMode: true, enabled: enabled, onTap: () => _sendKey(TerminalKey.pageUp)),
    _CompactKeyCap(chrome: c, label: 'PGDN', typingMode: true, enabled: enabled, onTap: () => _sendKey(TerminalKey.pageDown)),
    _CompactKeyCap(chrome: c, label: '^D', typingMode: true, enabled: enabled, onTap: () => _sendRaw('\x04')),
  ];
}

class _CompactKeyCap extends StatelessWidget {
  const _CompactKeyCap({
    required this.chrome,
    this.label,
    this.icon,
    this.tooltip,
    this.primary = false,
    this.typingMode = false,
    required this.enabled,
    required this.onTap,
  });

  final TermxTerminalChrome chrome;
  final String? label;
  final IconData? icon;
  final String? tooltip;
  final bool primary;
  final bool typingMode;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = primary
        ? chrome.dockActive
        : (typingMode ? chrome.key : chrome.pillKey);
    final fg = !enabled
        ? chrome.chromeMuted.withValues(alpha: TermxOpacity.disabled)
        : chrome.chrome;

    Widget cap = Padding(
      padding: EdgeInsets.only(
        right: typingMode ? TermxSpacing.s1 : TermxSpacing.s05,
      ),
      child: Material(
        color: bg,
        borderRadius: TermxRadius.brXs,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: Container(
            height: TermxSizes.dockKey,
            constraints: BoxConstraints(
              minWidth: typingMode
                  ? TermxSizes.dockKey
                  : TermxSizes.dockKeyMinW,
            ),
            padding: EdgeInsets.symmetric(
              horizontal: typingMode ? TermxSpacing.s2 : TermxSpacing.s15,
            ),
            decoration: primary
                ? BoxDecoration(
                    borderRadius: TermxRadius.brXs,
                    border: Border.all(color: chrome.accent, width: 1),
                  )
                : null,
            alignment: Alignment.center,
            child: icon != null
                ? Icon(icon, size: TermxSizes.iconXs, color: fg)
                : Text(
                    label!,
                    style: TermxTypography.mono(
                      fontSize: TermxTypography.metaSize,
                      fontWeight: primary
                          ? FontWeight.w700
                          : (typingMode ? FontWeight.w500 : FontWeight.w600),
                      color: fg,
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
    final fg = !enabled
        ? chrome.chromeMuted.withValues(alpha: TermxOpacity.disabled)
        : isLocked
        ? chrome.bg
        : chrome.chrome;

    return Padding(
      padding: const EdgeInsets.only(right: TermxSpacing.s1),
      child: Material(
        color: bg,
        borderRadius: TermxRadius.brXs,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          onLongPress: enabled ? onLongPress : null,
          child: Container(
            height: TermxSizes.dockKey,
            padding: const EdgeInsets.symmetric(horizontal: TermxSpacing.s2),
            decoration: isArmed
                ? BoxDecoration(
                    borderRadius: TermxRadius.brXs,
                    border: Border.all(color: chrome.accent, width: 1.5),
                  )
                : null,
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TermxTypography.mono(
                    fontSize: TermxTypography.metaSize,
                    fontWeight: (isLocked || isArmed)
                        ? FontWeight.w700
                        : FontWeight.w500,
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
                  Icon(Icons.lock_rounded, size: TermxSizes.iconXxs, color: fg),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DockActionButton extends StatelessWidget {
  const _DockActionButton({
    required this.chrome,
    required this.palette,
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
    this.primary = false,
    this.compactSquare = false,
    this.compactWidth = false,
  });

  final TermxTerminalChrome chrome;
  final TermxPalette palette;
  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onTap;
  final bool primary;
  final bool compactSquare;
  final bool compactWidth;

  @override
  Widget build(BuildContext context) {
    final radius = compactSquare ? TermxRadius.brXs : TermxRadius.brPill;
    final fg = primary
        ? palette.btnPrimaryInk
        : (enabled
              ? chrome.chromeMuted
              : chrome.chromeMuted.withValues(alpha: TermxOpacity.disabled));
    return Padding(
      padding: const EdgeInsets.only(left: TermxSpacing.s05),
      child: Tooltip(
        message: tooltip,
        child: Container(
          width: compactWidth ? TermxSizes.dockKeyMinW : TermxSizes.chip,
          height: compactSquare ? TermxSizes.dockKey : TermxSizes.chip,
          decoration: BoxDecoration(
            color: primary
                ? null
                : (compactSquare ? chrome.key : Colors.transparent),
            gradient: primary ? palette.accentGradient : null,
            borderRadius: radius,
            boxShadow: primary ? palette.accentGlowSm : null,
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: radius,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: enabled ? onTap : null,
              child: Center(
                child: Icon(icon, size: TermxSizes.iconSm, color: fg),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
