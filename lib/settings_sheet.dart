import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:xterm3/xterm.dart';

import 'settings_store.dart';
import 'theme/terminal_palettes.dart';
import 'theme/termx_theme.dart';
import 'ui/common_widgets.dart';

Future<void> showSettingsSheet(
  BuildContext context, {
  required SettingsController controller,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _SettingsSheet(controller: controller),
);

class _SettingsSheet extends StatelessWidget {
  const _SettingsSheet({required this.controller});

  final SettingsController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final settings = controller.settings;
        final palette = TermxPalette.of(context);
        final appBrightness = Theme.of(context).brightness;
        final isDark = appBrightness == Brightness.dark;
        final activeTermTheme = settings.terminalPalette.resolve(appBrightness);
        final maxHeight = MediaQuery.sizeOf(context).height * 0.88;

        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 12),
                const SheetDragHandle(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 14, 20, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '设置',
                          style: TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                      Tooltip(
                        message: '关闭',
                        child: Material(
                          color: palette.lavenderSoft,
                          shape: const CircleBorder(),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => Navigator.pop(context),
                            child: SizedBox(
                              width: 34,
                              height: 34,
                              child: Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: isDark
                                    ? palette.textPrimary
                                    : palette.obsidian,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(top: 14, bottom: 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const _SectionLabel('外观'),
                              const SizedBox(height: 10),
                              _PillSegmentedControl<ThemeMode>(
                                value: settings.themeMode,
                                options: const [
                                  (ThemeMode.system, '跟随系统'),
                                  (ThemeMode.light, '浅色'),
                                  (ThemeMode.dark, '深色'),
                                ],
                                onChanged: controller.setThemeMode,
                              ),
                              const SizedBox(height: 24),
                              const _SectionLabel('终端配色'),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 94,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            itemCount: TerminalPaletteId.values.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 10),
                            itemBuilder: (context, index) {
                              final preset = TerminalPaletteId.values[index];
                              return _PalettePreviewCard(
                                preset: preset,
                                appBrightness: appBrightness,
                                selected: settings.terminalPalette == preset,
                                onTap: () =>
                                    controller.setTerminalPalette(preset),
                              );
                            },
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  const Expanded(child: _SectionLabel('字号')),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: palette.lavenderSoft,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '${settings.fontSize.toStringAsFixed(1)} pt',
                                      style: termxMonoStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: isDark
                                            ? palette.lavender
                                            : palette.obsidian,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  overlayShape: const RoundSliderOverlayShape(
                                    overlayRadius: 16,
                                  ),
                                ),
                                child: Slider(
                                  value: settings.fontSize,
                                  min: AppSettings.minFontSize,
                                  max: AppSettings.maxFontSize,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 8,
                                  ),
                                  onChanged: controller.setFontSize,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 11,
                                ),
                                decoration: BoxDecoration(
                                  color: activeTermTheme.background,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Text.rich(
                                  TextSpan(
                                    style: termxMonoStyle(
                                      fontSize: settings.fontSize,
                                      height: 1.3,
                                      color: activeTermTheme.foreground,
                                    ),
                                    children: [
                                      TextSpan(
                                        text: 'root@prod',
                                        style: TextStyle(
                                          color: activeTermTheme.green,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const TextSpan(text: ':'),
                                      TextSpan(
                                        text: '~/app',
                                        style: TextStyle(
                                          color: activeTermTheme.magenta,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const TextSpan(text: r'$ '),
                                      const TextSpan(text: 'tmux ls'),
                                    ],
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(height: 24),
                              const _SectionLabel('偏好'),
                              const SizedBox(height: 10),
                              Material(
                                color: isDark
                                    ? palette.surfaceSubtle
                                    : palette.canvas,
                                borderRadius: BorderRadius.circular(20),
                                clipBehavior: Clip.antiAlias,
                                child: Column(
                                  children: [
                                    SwitchListTile(
                                      title: const Text('扩展按键栏'),
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 16,
                                            vertical: 2,
                                          ),
                                      value: settings.showExtraKeys,
                                      onChanged: controller.setShowExtraKeys,
                                    ),
                                    Divider(
                                      height: 1,
                                      indent: 16,
                                      endIndent: 16,
                                      color: palette.border.withValues(
                                        alpha: 0.7,
                                      ),
                                    ),
                                    SwitchListTile(
                                      title: const Text('按键震动'),
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 16,
                                            vertical: 2,
                                          ),
                                      value: settings.hapticFeedback,
                                      onChanged: controller.setHapticFeedback,
                                    ),
                                    Divider(
                                      height: 1,
                                      indent: 16,
                                      endIndent: 16,
                                      color: palette.border.withValues(
                                        alpha: 0.7,
                                      ),
                                    ),
                                    SwitchListTile(
                                      title: const Text('允许远端写入剪贴板'),
                                      subtitle: const Text('仅当前有焦点的终端可写入'),
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 16,
                                            vertical: 2,
                                          ),
                                      value: settings.allowRemoteClipboard,
                                      onChanged:
                                          controller.setAllowRemoteClipboard,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 16),
                              const _AppVersion(),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _AppVersion extends StatefulWidget {
  const _AppVersion();

  @override
  State<_AppVersion> createState() => _AppVersionState();
}

class _AppVersionState extends State<_AppVersion> {
  final _packageInfo = PackageInfo.fromPlatform();

  @override
  Widget build(BuildContext context) => FutureBuilder<PackageInfo>(
    future: _packageInfo,
    builder: (context, snapshot) {
      final info = snapshot.data;
      final String version;
      if (info != null && info.version.isNotEmpty) {
        version = info.buildNumber.isEmpty
            ? info.version
            : '${info.version}（构建 ${info.buildNumber}）';
      } else {
        version = snapshot.connectionState == ConnectionState.done
            ? '无法读取'
            : '读取中…';
      }
      return ListTile(
        title: const Text('应用版本'),
        subtitle: Text(version),
      );
    },
  );
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return Text(
      title,
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.2,
        color: palette.textSecondary,
      ),
    );
  }
}

class _PillSegmentedControl<T> extends StatelessWidget {
  const _PillSegmentedControl({
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: palette.surfaceSubtle,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        children: [
          for (final (optionValue, label) in options)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(optionValue),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: value == optionValue
                        ? (isDark ? palette.lavender : palette.obsidian)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: value == optionValue
                          ? FontWeight.w700
                          : FontWeight.w600,
                      color: value == optionValue
                          ? (isDark ? palette.inkOnPastel : Colors.white)
                          : palette.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PalettePreviewCard extends StatelessWidget {
  const _PalettePreviewCard({
    required this.preset,
    required this.appBrightness,
    required this.selected,
    required this.onTap,
  });

  final TerminalPaletteId preset;
  final Brightness appBrightness;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final isDark = appBrightness == Brightness.dark;
    final term = preset.resolve(appBrightness);

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 112,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: isDark ? palette.surfaceSubtle : palette.canvas,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? (isDark ? palette.lavender : palette.obsidian)
                : Colors.transparent,
            width: 2,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: preset.isAdaptive
                    ? _AdaptiveSplitPreview()
                    : _SolidTermPreview(term: term),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    preset.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: palette.textPrimary,
                    ),
                  ),
                ),
                if (selected)
                  Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: isDark ? palette.lavender : palette.obsidian,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.check_rounded,
                      size: 9.5,
                      color: isDark ? palette.inkOnPastel : Colors.white,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AdaptiveSplitPreview extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Container(
          color: const Color(0xFFF6F5F9),
          padding: const EdgeInsets.all(6),
          alignment: Alignment.topLeft,
          child: Text(
            r'$_',
            style: termxMonoStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF18171D),
            ),
          ),
        ),
      ),
      Expanded(
        child: Container(
          color: const Color(0xFF18171D),
          padding: const EdgeInsets.all(6),
          alignment: Alignment.bottomRight,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: const [
              _MiniDot(Color(0xFFA6D5C2)),
              SizedBox(width: 2.5),
              _MiniDot(Color(0xFFB4A3E9)),
              SizedBox(width: 2.5),
              _MiniDot(Color(0xFFD8ED78)),
            ],
          ),
        ),
      ),
    ],
  );
}

class _SolidTermPreview extends StatelessWidget {
  const _SolidTermPreview({required this.term});

  final TerminalTheme term;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(7),
    color: term.background,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            _MiniDot(term.red),
            const SizedBox(width: 3.5),
            _MiniDot(term.yellow),
            const SizedBox(width: 3.5),
            _MiniDot(term.green),
          ],
        ),
        Text.rich(
          TextSpan(
            style: termxMonoStyle(fontSize: 9.5, color: term.foreground),
            children: [
              TextSpan(
                text: r'$ ',
                style: TextStyle(
                  color: term.green,
                  fontWeight: FontWeight.w700,
                ),
              ),
              TextSpan(
                text: 'ssh',
                style: TextStyle(color: term.magenta),
              ),
              const TextSpan(text: ' prod'),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.clip,
        ),
      ],
    ),
  );
}

class _MiniDot extends StatelessWidget {
  const _MiniDot(this.color);

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 5,
    height: 5,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}
