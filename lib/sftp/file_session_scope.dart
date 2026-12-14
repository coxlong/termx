import 'package:material_ui/material_ui.dart';

import '../ui/session_header.dart';

class FileGuard {
  bool Function()? hasDraft;
  bool Function()? saving;
}

class FileSessionScope extends InheritedWidget {
  const FileSessionScope({
    super.key,
    required this.guard,
    required this.onSwitch,
    required this.onCycle,
    required this.onActions,
    required this.onMenu,
    required this.count,
    required super.child,
  });
  final FileGuard guard;
  final VoidCallback onSwitch;
  final ValueChanged<int> onCycle;
  final VoidCallback onActions;
  final VoidCallback onMenu;
  final int count;

  static FileSessionScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FileSessionScope>();

  @override
  bool updateShouldNotify(FileSessionScope oldWidget) =>
      count != oldWidget.count ||
      guard != oldWidget.guard ||
      onSwitch != oldWidget.onSwitch ||
      onCycle != oldWidget.onCycle ||
      onMenu != oldWidget.onMenu ||
      onActions != oldWidget.onActions;

  Widget title(Widget? child, Color color) => SessionHeader(
    count: count,
    color: color,
    onSwitch: onSwitch,
    onCycle: onCycle,
    onActions: onActions,
    child: child,
  );
}
