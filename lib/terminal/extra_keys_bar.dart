import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm3/xterm.dart';

import '../theme/terminal_palettes.dart';
import '../theme/termx_theme.dart';
import 'virtual_keyboard.dart';

/// Compact Dual-Mode Sculpted Dock (v0.4.0):
/// - Browse Mode (`keyboardUp == false`): 40px floating glass pill with 8 compact
///   28px squircle keys (`^C ESC ↑ ↓ ↵ TAB ← →`) + Monitor / SFTP / Keyboard actions.
///   Swipe down collapses to 0px Pure Reading Mode.
/// - Keyboard-Up Mode (`keyboardUp == true`): 38px flush docked full-width 18-key
///   typing strip with tri-state `CTRL`/`ALT` modifiers and shell symbols.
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
    if (keyboardUp && !showExtraKeys) {
      return const SizedBox.shrink();
    }

    final palette = TermxPalette.of(context);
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
        final ctrl = controller.ctrl;
        final alt = controller.alt;

        if (keyboardUp) {
          return _buildTypingBar(palette, resolvedChrome, ctrl, alt);
        }
        return _buildBrowsePill(palette, resolvedChrome);
      },
    );
  }

  Widget _buildBrowsePill(
    TermxPalette palette,
    TermxTerminalChrome c,
  ) {
    final pill = GestureDetector(
      onVerticalDragEnd: onMinimizeDock == null
          ? null
          : (details) {
              if ((details.primaryVelocity ?? 0) > 180) {
                _haptic();
                onMinimizeDock!();
              }
            },
      child: Container(
        height: TermxSizes.dockBrowseHeight,
        padding: const EdgeInsets.symmetric(horizontal: 5),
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
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(right: TermxSpacing.s1),
                  child: Row(children: _buildBrowseKeys(c)),
                ),
              ),
              Container(
                width: 1,
                height: 16,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                color: c.line,
              ),
            ],
            if (onOpenMonitor != null)
              _DockActionButton(
                chrome: c,
                icon: Icons.monitor_heart_outlined,
                tooltip: '服务器状态',
                enabled: true,
                onTap: () {
                  _haptic();
                  onOpenMonitor!();
                },
              ),
            if (onOpenSftp != null)
              _DockActionButton(
                chrome: c,
                icon: Icons.folder_outlined,
                tooltip: '文件管理',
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
              tooltip: '切换软键盘',
              primary: true,
              enabled: enabled,
              onTap: () {
                _haptic();
                onToggleKeyboard();
              },
            ),
          ],
        ),
      ),
    );

    if (!showExtraKeys) {
      return Align(alignment: Alignment.centerRight, child: pill);
    }
    return pill;
  }

  Widget _buildTypingBar(
    TermxPalette palette,
    TermxTerminalChrome c,
    ModifierState ctrl,
    ModifierState alt,
  ) {
    return Container(
      height: TermxSizes.dockTypingHeight,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: c.dock,
        border: Border(top: BorderSide(color: c.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(right: 6),
              child: Row(children: _buildTypingKeys(c, ctrl, alt)),
            ),
          ),
          _DockActionButton(
            chrome: c,
            icon: Icons.keyboard_arrow_down_rounded,
            tooltip: '切换软键盘',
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
  }

  List<Widget> _buildBrowseKeys(TermxTerminalChrome c) => [
    _CompactKeyCap(
      chrome: c,
      label: '^C',
      enabled: enabled,
      onTap: () => _sendRaw('\x03'),
    ),
    _CompactKeyCap(
      chrome: c,
      label: 'ESC',
      enabled: enabled,
      onTap: () => _sendKey(TerminalKey.escape),
    ),
    _CompactKeyCap(
      chrome: c,
      label: '↑',
      tooltip: '上方向键',
      enabled: enabled,
      onTap: () => _sendKey(TerminalKey.arrowUp),
    ),
    _CompactKeyCap(
      chrome: c,
      label: '↓',
      tooltip: '下方向键',
      enabled: enabled,
      onTap: () => _sendKey(TerminalKey.arrowDown),
    ),
    _CompactKeyCap(
      chrome: c,
      icon: Icons.keyboard_return_rounded,
      tooltip: '回车',
      primary: true,
      enabled: enabled,
      onTap: () => _sendKey(TerminalKey.enter),
    ),
    _CompactKeyCap(
      chrome: c,
      label: 'TAB',
      enabled: enabled,
      onTap: () => _sendKey(TerminalKey.tab),
    ),
    _CompactKeyCap(
      chrome: c,
      label: '←',
      tooltip: '左方向键',
      enabled: enabled,
      onTap: () => _sendKey(TerminalKey.arrowLeft),
    ),
    _CompactKeyCap(
      chrome: c,
      label: '→',
      tooltip: '右方向键',
      enabled: enabled,
      onTap: () => _sendKey(TerminalKey.arrowRight),
    ),
  ];

  List<Widget> _buildTypingKeys(
    TermxTerminalChrome c,
    ModifierState ctrl,
    ModifierState alt,
  ) => [
    _CompactKeyCap(
      chrome: c,
      label: 'ESC',
      typingMode: true,
      enabled: enabled,
      onTap: () => _sendKey(TerminalKey.escape),
    ),
    _CompactKeyCap(
      chrome: c,
      label: 'TAB',
      typingMode: true,
      enabled: enabled,
      onTap: () => _sendKey(TerminalKey.tab),
    ),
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
    _CompactKeyCap(
      chrome: c,
      label: '↑',
      tooltip: '上方向键',
      typingMode: true,
      enabled: enabled,
      onTap: () => _sendKey(TerminalKey.arrowUp),
    ),
    _CompactKeyCap(
      chrome: c,
      label: '↓',
      tooltip: '下方向键',
      typingMode: true,
      enabled: enabled,
      onTap: () => _sendKey(TerminalKey.arrowDown),
    ),
    _CompactKeyCap(
      chrome: c,
      label: '←',
      tooltip: '左方向键',
      typingMode: true,
      enabled: enabled,
      onTap: () => _sendKey(TerminalKey.arrowLeft),
    ),
    _CompactKeyCap(
      chrome: c,
      label: '→',
      tooltip: '右方向键',
      typingMode: true,
      enabled: enabled,
      onTap: () => _sendKey(TerminalKey.arrowRight),
    ),
    _CompactKeyCap(
      chrome: c,
      label: '|',
      typingMode: true,
      enabled: enabled,
      onTap: () => _sendRaw('|'),
    ),
    _CompactKeyCap(
      chrome: c,
      label: '/',
      typingMode: true,
      enabled: enabled,
      onTap: () => _sendRaw('/'),
    ),
    _CompactKeyCap(
      chrome: c,
      label: '-',
      typingMode: true,
      enabled: enabled,
      onTap: () => _sendRaw('-'),
    ),
    _CompactKeyCap(
      chrome: c,
      label: '~',
      typingMode: true,
      enabled: enabled,
      onTap: () => _sendRaw('~'),
    ),
    _CompactKeyCap(
      chrome: c,
      label: '^C',
      typingMode: true,
      enabled: enabled,
      onTap: () => _sendRaw('\x03'),
    ),
    _CompactKeyCap(
      chrome: c,
      label: 'HOME',
      typingMode: true,
      enabled: enabled,
      onTap: () => _sendKey(TerminalKey.home),
    ),
    _CompactKeyCap(
      chrome: c,
      label: 'END',
      typingMode: true,
      enabled: enabled,
      onTap: () => _sendKey(TerminalKey.end),
    ),
    _CompactKeyCap(
      chrome: c,
      label: 'PGUP',
      typingMode: true,
      enabled: enabled,
      onTap: () => _sendKey(TerminalKey.pageUp),
    ),
    _CompactKeyCap(
      chrome: c,
      label: 'PGDN',
      typingMode: true,
      enabled: enabled,
      onTap: () => _sendKey(TerminalKey.pageDown),
    ),
    _CompactKeyCap(
      chrome: c,
      label: '^D',
      typingMode: true,
      enabled: enabled,
      onTap: () => _sendRaw('\x04'),
    ),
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
    final fg = !enabled ? chrome.chromeMuted.withValues(alpha: 0.5) : chrome.chrome;

    Widget cap = Padding(
      padding: EdgeInsets.only(right: typingMode ? 3 : 2),
      child: Material(
        color: bg,
        borderRadius: TermxRadius.brXs,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: Container(
            height: TermxSizes.dockKeyHeight,
            constraints: BoxConstraints(
              minWidth: typingMode
                  ? TermxSizes.dockTypingKeyMinWidth
                  : TermxSizes.dockKeyMinWidth,
            ),
            padding: EdgeInsets.symmetric(horizontal: typingMode ? 7 : 5.5),
            decoration: primary
                ? BoxDecoration(
                    borderRadius: TermxRadius.brXs,
                    border: Border.all(color: chrome.accent, width: 1),
                  )
                : null,
            alignment: Alignment.center,
            child: icon != null
                ? Icon(icon, size: 14, color: fg)
                : Text(
                    label!,
                    style: TermxTypography.mono(
                      fontSize: TermxTypography.metaSize,
                      fontWeight: primary
                          ? FontWeight.w700
                          : (typingMode ? FontWeight.w500 : FontWeight.w600),
                      letterSpacing: -0.2,
                      color: fg,
                    ),
                  ),
          ),
        ),
      ),
    );

    if (tooltip != null) {
      cap = Tooltip(message: tooltip!, child: cap);
    }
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
        ? chrome.chromeMuted.withValues(alpha: 0.5)
        : isLocked
        ? chrome.bg
        : chrome.chrome;

    return Padding(
      padding: const EdgeInsets.only(right: 3),
      child: Material(
        color: bg,
        borderRadius: TermxRadius.brXs,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          onLongPress: enabled ? onLongPress : null,
          child: Container(
            height: TermxSizes.dockKeyHeight,
            padding: const EdgeInsets.symmetric(horizontal: 7),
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
                  const SizedBox(width: 3),
                  Container(
                    width: 4.5,
                    height: 4.5,
                    decoration: BoxDecoration(
                      color: chrome.accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                ] else if (isLocked) ...[
                  const SizedBox(width: 3),
                  Icon(Icons.lock_rounded, size: 10, color: fg),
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
    this.palette,
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
    this.primary = false,
    this.compactSquare = false,
  });

  final TermxTerminalChrome chrome;
  final TermxPalette? palette;
  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onTap;
  final bool primary;
  final bool compactSquare;

  @override
  Widget build(BuildContext context) {
    final radius = compactSquare ? TermxRadius.brXs : TermxRadius.brPill;
    final fg = primary
        ? Colors.white
        : (enabled
              ? chrome.chromeMuted
              : chrome.chromeMuted.withValues(alpha: 0.45));
    return Padding(
      padding: const EdgeInsets.only(left: 2),
      child: Tooltip(
        message: tooltip,
        child: Container(
          width: TermxSizes.dockActBtn,
          height: compactSquare
              ? TermxSizes.dockKeyHeight
              : TermxSizes.dockActBtn,
          decoration: BoxDecoration(
            color: primary
                ? null
                : (compactSquare ? chrome.key : Colors.transparent),
            gradient: primary ? palette?.accentGradient : null,
            borderRadius: radius,
            boxShadow: primary ? palette?.accentGlowSm : null,
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: radius,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: enabled ? onTap : null,
              child: Center(
                child: Icon(icon, size: TermxSizes.iconMd, color: fg),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
