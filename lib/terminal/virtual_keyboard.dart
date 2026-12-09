import 'package:material_ui/material_ui.dart';
import 'package:xterm3/xterm.dart';

enum ModifierState { off, armed, locked }

class VirtualKeyboardController extends ChangeNotifier {
  ModifierState _ctrl = ModifierState.off;
  ModifierState _alt = ModifierState.off;
  bool _suppressTransform = false;

  ModifierState get ctrl => _ctrl;
  ModifierState get alt => _alt;

  bool get isCtrlActive => _ctrl != ModifierState.off;
  bool get isAltActive => _alt != ModifierState.off;
  bool get hasActiveModifier => isCtrlActive || isAltActive;

  /// Runs [action] (such as clipboard paste) without applying virtual Ctrl/Alt
  /// transforms to emitted terminal output.
  void runWithoutModifiers(VoidCallback action) {
    _suppressTransform = true;
    try {
      action();
    } finally {
      _suppressTransform = false;
    }
  }

  void cycleCtrl() {
    _ctrl = switch (_ctrl) {
      ModifierState.off => ModifierState.armed,
      ModifierState.armed => ModifierState.locked,
      ModifierState.locked => ModifierState.off,
    };
    notifyListeners();
  }

  void lockCtrl() {
    _ctrl = _ctrl == ModifierState.locked
        ? ModifierState.off
        : ModifierState.locked;
    notifyListeners();
  }

  void cycleAlt() {
    _alt = switch (_alt) {
      ModifierState.off => ModifierState.armed,
      ModifierState.armed => ModifierState.locked,
      ModifierState.locked => ModifierState.off,
    };
    notifyListeners();
  }

  void lockAlt() {
    _alt = _alt == ModifierState.locked
        ? ModifierState.off
        : ModifierState.locked;
    notifyListeners();
  }

  void consumeTransientModifiers() {
    var changed = false;
    if (_ctrl == ModifierState.armed) {
      _ctrl = ModifierState.off;
      changed = true;
    }
    if (_alt == ModifierState.armed) {
      _alt = ModifierState.off;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  void resetAll() {
    if (_ctrl == ModifierState.off && _alt == ModifierState.off) return;
    _ctrl = ModifierState.off;
    _alt = ModifierState.off;
    notifyListeners();
  }

  /// Transforms single-character IME text output when a virtual Ctrl or Alt
  /// modifier is active on mobile soft keyboards.
  String transformOutput(String data) {
    if (_suppressTransform || !hasActiveModifier || data.length != 1) {
      return data;
    }
    final code = data.codeUnitAt(0);
    // Do not double-transform control characters already emitted by keyInput,
    // but do release one-shot armed modifiers so they never stay stuck.
    if (code < 0x20 || code == 0x7f) {
      consumeTransientModifiers();
      return data;
    }

    final useCtrl = isCtrlActive;
    final useAlt = isAltActive;
    String? transformed;

    if (useCtrl) {
      final ctrlCode = _ctrlCharCode(code);
      if (ctrlCode != null) {
        transformed = String.fromCharCode(ctrlCode);
      }
    } else {
      transformed = data;
    }

    if (transformed == null) {
      consumeTransientModifiers();
      return data;
    }

    if (useAlt) {
      transformed = '\x1b$transformed';
    }

    consumeTransientModifiers();
    return transformed;
  }

  static int? _ctrlCharCode(int code) {
    // a-z
    if (code >= 0x61 && code <= 0x7a) return code - 0x60;
    // A-Z
    if (code >= 0x41 && code <= 0x5a) return code - 0x40;
    // Space, @, or 2 -> NUL
    if (code == 0x20 || code == 0x40 || code == 0x32) return 0x00;
    // [ \ ] ^ _ -> 0x1b..0x1f
    if (code >= 0x5b && code <= 0x5f) return code - 0x40;
    // 3..7 -> ESC, FS, GS, RS (vim Ctrl-6), US
    if (code >= 0x33 && code <= 0x37) return code - 0x18;
    // / -> US (0x1f, undo)
    if (code == 0x2f) return 0x1f;
    // ~ -> RS (0x1e)
    if (code == 0x7e) return 0x1e;
    // ? or 8 -> DEL
    if (code == 0x3f || code == 0x38) return 0x7f;
    return null;
  }
}

class VirtualKeyboardInputHandler implements TerminalInputHandler {
  VirtualKeyboardInputHandler(
    this.controller, {
    this.delegate = defaultInputHandler,
  });

  final VirtualKeyboardController controller;
  final TerminalInputHandler delegate;

  @override
  String? call(TerminalKeyboardEvent event) {
    if (event.type == TerminalKeyEventType.release) {
      return delegate(event);
    }

    final useCtrl = event.ctrl || controller.isCtrlActive;
    final useAlt = event.alt || controller.isAltActive;

    if (!useCtrl && !useAlt) {
      return delegate(event);
    }

    final merged = event.copyWith(ctrl: useCtrl, alt: useAlt);
    String? output = delegate(merged);

    // Fallback for platforms where Alt-as-ESC is disabled when tapping virtual ALT.
    if (output == null && useAlt && !useCtrl) {
      if (merged.key.index >= TerminalKey.keyA.index &&
          merged.key.index <= TerminalKey.keyZ.index) {
        final offset = merged.key.index - TerminalKey.keyA.index;
        final base = merged.shift ? 0x41 : 0x61;
        output = String.fromCharCodes([0x1b, base + offset]);
      }
    }

    if (output != null && controller.hasActiveModifier) {
      controller.consumeTransientModifiers();
    }
    return output;
  }
}
