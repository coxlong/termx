import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm3/xterm.dart';

import '../theme/termx_theme.dart';
import 'virtual_keyboard.dart';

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
  });

  final VirtualKeyboardController controller;
  final bool enabled;
  final bool hapticsEnabled;
  final void Function(TerminalKey key) onSendKey;
  final void Function(String text) onSendText;
  final VoidCallback onToggleKeyboard;
  final Brightness? terminalBrightness;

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
    final effectiveBrightness =
        terminalBrightness ?? Theme.of(context).brightness;
    final isDark = effectiveBrightness == Brightness.dark;
    final palette = isDark ? TermxPalette.dark : TermxPalette.light;
    final trayBg = isDark ? const Color(0xFF1F1D26) : const Color(0xFFECE9F4);

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final ctrl = controller.ctrl;
        final alt = controller.alt;

        return Container(
          height: 48,
          decoration: BoxDecoration(
            color: trayBg,
            border: Border(
              top: BorderSide(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.black.withValues(alpha: 0.04),
              ),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(left: 6, right: 4),
                  child: Row(
                    children: _buildKeys(palette, ctrl, alt),
                  ),
                ),
              ),
              _UtilityIconButton(
                palette: palette,
                icon: Icons.keyboard_alt_outlined,
                tooltip: '切换软键盘',
                enabled: enabled,
                onTap: () {
                  _haptic();
                  onToggleKeyboard();
                },
              ),
              const SizedBox(width: 4),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _buildKeys(
    TermxPalette palette,
    ModifierState ctrl,
    ModifierState alt,
  ) => [
    _KeyCap(
      palette: palette,
      label: 'ESC',
      enabled: enabled,
      onTap: () => _sendKey(TerminalKey.escape),
    ),
    _KeyCap(
      palette: palette,
      label: 'TAB',
      enabled: enabled,
      onTap: () => _sendKey(TerminalKey.tab),
    ),
    _ModifierKeyCap(
      palette: palette,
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
    _KeyCap(
      palette: palette,
      icon: Icons.keyboard_arrow_up_rounded,
      tooltip: '上方向键',
      enabled: enabled,
      onTap: () => _sendKey(TerminalKey.arrowUp),
    ),
    _KeyCap(
      palette: palette,
      icon: Icons.keyboard_arrow_down_rounded,
      tooltip: '下方向键',
      enabled: enabled,
      onTap: () => _sendKey(TerminalKey.arrowDown),
    ),
    _KeyCap(
      palette: palette,
      icon: Icons.keyboard_arrow_left_rounded,
      tooltip: '左方向键',
      enabled: enabled,
      onTap: () => _sendKey(TerminalKey.arrowLeft),
    ),
    _KeyCap(
      palette: palette,
      icon: Icons.keyboard_arrow_right_rounded,
      tooltip: '右方向键',
      enabled: enabled,
      onTap: () => _sendKey(TerminalKey.arrowRight),
    ),
    _KeyCap(
      palette: palette,
      label: '^C',
      accentColor: palette.disconnected,
      enabled: enabled,
      onTap: () => _sendRaw('\x03'),
    ),
    _ModifierKeyCap(
      palette: palette,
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
    _KeyCap(
      palette: palette,
      label: '|',
      enabled: enabled,
      onTap: () => _sendRaw('|'),
    ),
    _KeyCap(
      palette: palette,
      label: '/',
      enabled: enabled,
      onTap: () => _sendRaw('/'),
    ),
    _KeyCap(
      palette: palette,
      label: '-',
      enabled: enabled,
      onTap: () => _sendRaw('-'),
    ),
    _KeyCap(
      palette: palette,
      label: '~',
      enabled: enabled,
      onTap: () => _sendRaw('~'),
    ),
    _KeyCap(
      palette: palette,
      label: 'HOME',
      enabled: enabled,
      onTap: () => _sendKey(TerminalKey.home),
    ),
    _KeyCap(
      palette: palette,
      label: 'END',
      enabled: enabled,
      onTap: () => _sendKey(TerminalKey.end),
    ),
    _KeyCap(
      palette: palette,
      label: 'PGUP',
      enabled: enabled,
      onTap: () => _sendKey(TerminalKey.pageUp),
    ),
    _KeyCap(
      palette: palette,
      label: 'PGDN',
      enabled: enabled,
      onTap: () => _sendKey(TerminalKey.pageDown),
    ),
    _KeyCap(
      palette: palette,
      label: '^D',
      enabled: enabled,
      onTap: () => _sendRaw('\x04'),
    ),
  ];
}

class _KeyCap extends StatelessWidget {
  const _KeyCap({
    required this.palette,
    this.label,
    this.icon,
    this.tooltip,
    this.accentColor,
    required this.enabled,
    required this.onTap,
  });

  final TermxPalette palette;
  final String? label;
  final IconData? icon;
  final String? tooltip;
  final Color? accentColor;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = !enabled
        ? palette.textMuted
        : (accentColor ?? palette.textPrimary);

    Widget child = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2.5),
      child: Material(
        color: palette.keycap,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          splashColor: palette.lavender.withValues(alpha: 0.25),
          child: Container(
            height: 34,
            constraints: const BoxConstraints(minWidth: 36),
            padding: EdgeInsets.symmetric(horizontal: icon != null ? 6 : 9),
            alignment: Alignment.center,
            child: icon != null
                ? Icon(icon, size: 19, color: fg)
                : Text(
                    label!,
                    style: termxMonoStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: fg,
                    ),
                  ),
          ),
        ),
      ),
    );

    if (tooltip != null) {
      child = Tooltip(message: tooltip!, child: child);
    }
    return child;
  }
}

class _ModifierKeyCap extends StatelessWidget {
  const _ModifierKeyCap({
    required this.palette,
    required this.label,
    required this.state,
    required this.enabled,
    required this.onTap,
    required this.onLongPress,
  });

  final TermxPalette palette;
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
        ? palette.lime
        : isArmed
        ? palette.lavender
        : palette.keycap;
    final fg = !enabled
        ? palette.textMuted
        : (isLocked || isArmed)
        ? palette.inkOnPastel
        : palette.textPrimary;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2.5),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          onLongPress: enabled ? onLongPress : null,
          child: Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 9),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: termxMonoStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                ),
                if (isArmed) ...[
                  const SizedBox(width: 4),
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: palette.inkOnPastel,
                      shape: BoxShape.circle,
                    ),
                  ),
                ] else if (isLocked) ...[
                  const SizedBox(width: 4),
                  Icon(Icons.lock_rounded, size: 11, color: fg),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UtilityIconButton extends StatelessWidget {
  const _UtilityIconButton({
    required this.palette,
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
  });

  final TermxPalette palette;
  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: SizedBox(
          width: 36,
          height: 36,
          child: Icon(
            icon,
            size: 18,
            color: enabled ? palette.textSecondary : palette.textMuted,
          ),
        ),
      ),
    ),
  );
}
