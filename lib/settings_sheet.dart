import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'settings_store.dart';
import 'theme/terminal_palettes.dart';
import 'theme/termx_theme.dart';
import 'ui/common_widgets.dart';

Future<void> showSettingsSheet(
  BuildContext context, {
  required SettingsController controller,
}) => showTermxSheet<void>(
  context,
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
        final activeChrome = settings.terminalPalette.resolveChrome(
          appBrightness,
          settings.colorway,
        );

        return TermxSheetFrame(
          title: '设置',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TermxSettingsGroup(
                children: [
                  TermxSettingsRow(
                    label: '外观',
                    trailing: TermxPillSegmentedControl<ThemeMode>(
                      width: 196,
                      value: settings.themeMode,
                      options: const [
                        (ThemeMode.system, '跟随系统', null),
                        (ThemeMode.light, '浅色', null),
                        (ThemeMode.dark, '深色', null),
                      ],
                      onChanged: controller.setThemeMode,
                    ),
                  ),
                  TermxSettingsRow(
                    label: '主题色',
                    trailing: TermxPillSegmentedControl<TermxColorway>(
                      width: 196,
                      value: settings.colorway,
                      options: [
                        for (final c in TermxColorway.values)
                          (c, c.label, c.swatch),
                      ],
                      onChanged: controller.setColorway,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      TermxSpacing.cardP,
                      TermxSpacing.s3,
                      TermxSpacing.cardP,
                      TermxSpacing.cardP,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('终端配色', style: TermxTypography.body(palette.ink)),
                        const SizedBox(height: TermxSpacing.s3),
                        _PaletteGrid(
                          selected: settings.terminalPalette,
                          appBrightness: appBrightness,
                          colorway: settings.colorway,
                          onSelect: controller.setTerminalPalette,
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      TermxSpacing.cardP,
                      TermxSpacing.s3,
                      TermxSpacing.cardP,
                      TermxSpacing.cardP,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '字号',
                              style: TermxTypography.body(palette.ink),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: palette.accentSoft,
                                borderRadius: TermxRadius.brPill,
                              ),
                              child: Text(
                                '${settings.fontSize.toStringAsFixed(1)} pt',
                                style: TermxTypography.mono(
                                  fontSize: TermxTypography.subSize,
                                  fontWeight: FontWeight.w600,
                                  color: palette.accent,
                                  tabular: true,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: TermxSpacing.s2),
                        _LiveFontPreview(
                          chrome: activeChrome,
                          fontSize: settings.fontSize,
                        ),
                        const SizedBox(height: TermxSpacing.s2),
                        _PrecisionFontRuler(
                          value: settings.fontSize,
                          hapticsEnabled: settings.hapticFeedback,
                          onChanged: controller.setFontSize,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: TermxSpacing.stackGap),
              TermxSettingsGroup(
                children: [
                  TermxSettingsRow(
                    label: '扩展按键栏',
                    onTap: () =>
                        controller.setShowExtraKeys(!settings.showExtraKeys),
                    trailing: TermxSpringSwitch(
                      value: settings.showExtraKeys,
                      onChanged: controller.setShowExtraKeys,
                    ),
                  ),
                  TermxSettingsRow(
                    label: '按键震动',
                    onTap: () =>
                        controller.setHapticFeedback(!settings.hapticFeedback),
                    trailing: TermxSpringSwitch(
                      value: settings.hapticFeedback,
                      onChanged: controller.setHapticFeedback,
                    ),
                  ),
                  TermxSettingsRow(
                    label: '允许远端写入剪贴板',
                    subtitle: '仅当前有焦点的终端可写入',
                    onTap: () => controller.setAllowRemoteClipboard(
                      !settings.allowRemoteClipboard,
                    ),
                    trailing: TermxSpringSwitch(
                      value: settings.allowRemoteClipboard,
                      onChanged: controller.setAllowRemoteClipboard,
                    ),
                  ),
                  TermxSettingsRow(
                    label: '新建主机默认开启 tmux',
                    subtitle: '断网重连可无损恢复会话',
                    onTap: () =>
                        controller.setDefaultTmux(!settings.defaultTmux),
                    trailing: TermxSpringSwitch(
                      value: settings.defaultTmux,
                      onChanged: controller.setDefaultTmux,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: TermxSpacing.stackGap),
              const _AppVersionFooter(),
            ],
          ),
        );
      },
    );
  }
}

class _PaletteGrid extends StatelessWidget {
  const _PaletteGrid({
    required this.selected,
    required this.appBrightness,
    required this.colorway,
    required this.onSelect,
  });

  final TerminalPaletteId selected;
  final Brightness appBrightness;
  final TermxColorway colorway;
  final ValueChanged<TerminalPaletteId> onSelect;

  @override
  Widget build(BuildContext context) {
    final items = TerminalPaletteId.values;
    final rows = <List<TerminalPaletteId>>[];
    for (var i = 0; i < items.length; i += 5) {
      rows.add(items.sublist(i, (i + 5).clamp(0, items.length)));
    }
    return Column(
      children: [
        for (var r = 0; r < rows.length; r++) ...[
          if (r > 0) const SizedBox(height: TermxSpacing.s2),
          Row(
            children: [
              for (var c = 0; c < rows[r].length; c++) ...[
                if (c > 0) const SizedBox(width: TermxSpacing.s2),
                Expanded(
                  child: _PaletteTile(
                    preset: rows[r][c],
                    appBrightness: appBrightness,
                    colorway: colorway,
                    selected: selected == rows[r][c],
                    onTap: () => onSelect(rows[r][c]),
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _PaletteTile extends StatelessWidget {
  const _PaletteTile({
    required this.preset,
    required this.appBrightness,
    required this.colorway,
    required this.selected,
    required this.onTap,
  });

  final TerminalPaletteId preset;
  final Brightness appBrightness;
  final TermxColorway colorway;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final chrome = preset.resolveChrome(appBrightness, colorway);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: TermxMotion.fast,
            curve: TermxMotion.spring,
            height: 40,
            decoration: BoxDecoration(
              borderRadius: TermxRadius.brSm,
              border: Border.all(
                color: selected ? palette.accent : palette.outline,
                width: selected ? 2 : 1,
              ),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: palette.accent.withValues(alpha: 0.28),
                        blurRadius: 8,
                        spreadRadius: -2,
                      ),
                    ]
                  : null,
            ),
            child: ClipRRect(
              borderRadius: TermxRadius.brXs,
              child: preset.isAdaptive
                  ? _AdaptiveSplitSwatch(palette: palette)
                  : _SolidTermSwatch(chrome: chrome),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            preset.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TermxTypography.meta(
              selected ? palette.ink : palette.ink3,
              weight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _AdaptiveSplitSwatch extends StatelessWidget {
  const _AdaptiveSplitSwatch({required this.palette});

  final TermxPalette palette;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Container(
          color: palette.palLtBg,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _MiniBar(color: palette.palLtUser, width: 12),
              const SizedBox(height: 4),
              _MiniBar(color: palette.palLtAccent, width: 16),
            ],
          ),
        ),
      ),
      Container(width: 1, color: palette.palSplitDivider),
      Expanded(
        child: Container(
          color: palette.palDkBg,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _MiniBar(color: palette.palDkUser, width: 12),
              const SizedBox(height: 4),
              _MiniBar(color: palette.palDkAccent, width: 16),
            ],
          ),
        ),
      ),
    ],
  );
}

class _SolidTermSwatch extends StatelessWidget {
  const _SolidTermSwatch({required this.chrome});

  final TermxTerminalChrome chrome;

  @override
  Widget build(BuildContext context) => Container(
    color: chrome.bg,
    padding: const EdgeInsets.all(6),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _MiniBar(color: chrome.user, width: 10),
            const SizedBox(width: 3),
            _MiniBar(color: chrome.path, width: 14),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            _MiniBar(color: chrome.ink.withValues(alpha: 0.72), width: 20),
            const SizedBox(width: 3),
            _MiniBar(color: chrome.accent, width: 8),
          ],
        ),
      ],
    ),
  );
}

class _MiniBar extends StatelessWidget {
  const _MiniBar({required this.color, required this.width});

  final Color color;
  final double width;

  @override
  Widget build(BuildContext context) => Container(
    height: 3,
    width: width,
    decoration: BoxDecoration(
      color: color,
      borderRadius: TermxRadius.brPill,
    ),
  );
}

class _LiveFontPreview extends StatelessWidget {
  const _LiveFontPreview({required this.chrome, required this.fontSize});

  final TermxTerminalChrome chrome;
  final double fontSize;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: TermxMotion.fast,
    curve: TermxMotion.ease,
    height: 40,
    padding: const EdgeInsets.symmetric(horizontal: 14),
    alignment: Alignment.centerLeft,
    decoration: BoxDecoration(
      color: chrome.bg,
      borderRadius: TermxRadius.brMd,
      border: Border.all(color: chrome.line),
    ),
    child: Text.rich(
      TextSpan(
        style: TermxTypography.mono(
          fontSize: fontSize,
          height: 1.25,
          color: chrome.ink,
        ),
        children: [
          TextSpan(
            text: 'root@prod',
            style: TextStyle(color: chrome.user, fontWeight: FontWeight.w500),
          ),
          TextSpan(
            text: ':',
            style: TextStyle(color: chrome.muted),
          ),
          TextSpan(
            text: '~',
            style: TextStyle(color: chrome.path, fontWeight: FontWeight.w500),
          ),
          TextSpan(
            text: '# ',
            style: TextStyle(color: chrome.muted),
          ),
          const TextSpan(text: 'docker ps'),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
  );
}

/// Scrollable precision font-size ruler (9.0 – 24.0 pt, step 0.5 pt).
class _PrecisionFontRuler extends StatefulWidget {
  const _PrecisionFontRuler({
    required this.value,
    required this.hapticsEnabled,
    required this.onChanged,
  });

  final double value;
  final bool hapticsEnabled;
  final ValueChanged<double> onChanged;

  @override
  State<_PrecisionFontRuler> createState() => _PrecisionFontRulerState();
}

class _PrecisionFontRulerState extends State<_PrecisionFontRuler> {
  late final ScrollController _scroll = ScrollController(
    initialScrollOffset: _offsetFor(widget.value),
  );
  bool _programmaticScroll = false;

  static const int _tickCount = 31; // (24.0 - 9.0) / 0.5 + 1

  double _offsetFor(double val) {
    final idx = ((val - AppSettings.minFontSize) / AppSettings.fontSizeStep)
        .round()
        .clamp(0, _tickCount - 1);
    return idx * TermxSizes.rulerTickWidth;
  }

  double _valueForOffset(double offset) {
    final idx = (offset / TermxSizes.rulerTickWidth).round().clamp(
      0,
      _tickCount - 1,
    );
    return AppSettings.minFontSize + idx * AppSettings.fontSizeStep;
  }

  @override
  void didUpdateWidget(covariant _PrecisionFontRuler oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.value - widget.value).abs() > 0.01 && _scroll.hasClients) {
      final target = _offsetFor(widget.value);
      if ((_scroll.offset - target).abs() > TermxSizes.rulerTickWidth * 0.45) {
        _programmaticScroll = true;
        _scroll.jumpTo(target.clamp(0, _scroll.position.maxScrollExtent));
        _programmaticScroll = false;
      }
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_programmaticScroll || !_scroll.hasClients) return;
    final next = _valueForOffset(_scroll.offset);
    if ((next - widget.value).abs() > 0.01) {
      if (widget.hapticsEnabled) {
        HapticFeedback.selectionClick();
      }
      widget.onChanged(next);
    }
  }

  void _selectIndex(int idx) {
    final next = AppSettings.minFontSize + idx * AppSettings.fontSizeStep;
    if (widget.hapticsEnabled) {
      HapticFeedback.selectionClick();
    }
    widget.onChanged(next);
    if (_scroll.hasClients) {
      _scroll.animateTo(
        idx * TermxSizes.rulerTickWidth,
        duration: TermxMotion.fast,
        curve: TermxMotion.ease,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final sidePad =
            (constraints.maxWidth / 2 - TermxSizes.rulerTickWidth / 2).clamp(
              0.0,
              double.infinity,
            );
        return Container(
          height: TermxSizes.rulerHeight,
          decoration: BoxDecoration(
            color: palette.sheetInput,
            borderRadius: TermxRadius.brPill,
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  if (notification is ScrollUpdateNotification) {
                    _onScroll();
                  }
                  return false;
                },
                child: ListView.builder(
                  controller: _scroll,
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.symmetric(horizontal: sidePad),
                  itemCount: _tickCount,
                  itemBuilder: (context, index) {
                    final val =
                        AppSettings.minFontSize +
                        index * AppSettings.fontSizeStep;
                    final isMajor = (val * 10).round() % 20 == 0;
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _selectIndex(index),
                      child: SizedBox(
                        width: TermxSizes.rulerTickWidth,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.start,
                          children: [
                            const SizedBox(height: 8),
                            Container(
                              width: 1.5,
                              height: isMajor ? 13 : 7,
                              decoration: BoxDecoration(
                                color: palette.ink3.withValues(
                                  alpha: isMajor ? 0.85 : 0.4,
                                ),
                                borderRadius: TermxRadius.brPill,
                              ),
                            ),
                            if (isMajor) ...[
                              const SizedBox(height: 4),
                              SizedBox(
                                height: 13,
                                child: OverflowBox(
                                  minWidth: 0,
                                  maxWidth: 32,
                                  child: Text(
                                    val.toInt().toString(),
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.visible,
                                    style: TermxTypography.mono(
                                      fontSize: TermxTypography.metaSize,
                                      height: 1.0,
                                      color: palette.ink3,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 24,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [
                          palette.sheetInput,
                          palette.sheetInput.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: 24,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerRight,
                        end: Alignment.centerLeft,
                        colors: [
                          palette.sheetInput,
                          palette.sheetInput.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Align(
                alignment: Alignment.topCenter,
                child: IgnorePointer(
                  child: Container(
                    margin: const EdgeInsets.only(top: 7),
                    width: 3,
                    height: 20,
                    decoration: BoxDecoration(
                      color: palette.accent,
                      borderRadius: TermxRadius.brPill,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _AppVersionFooter extends StatefulWidget {
  const _AppVersionFooter();

  @override
  State<_AppVersionFooter> createState() => _AppVersionFooterState();
}

class _AppVersionFooterState extends State<_AppVersionFooter> {
  final _packageInfo = PackageInfo.fromPlatform();

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return FutureBuilder<PackageInfo>(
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
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: TermxSpacing.s2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const TermxLogoMark(size: TermxSizes.logoFooter),
              const SizedBox(width: TermxSpacing.s2),
              Text(
                '应用版本',
                style: TermxTypography.meta(palette.ink3),
              ),
              const SizedBox(width: TermxSpacing.s1),
              Text(
                version,
                style: TermxTypography.mono(
                  fontSize: TermxTypography.metaSize,
                  color: palette.ink3,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
