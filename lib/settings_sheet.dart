import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'l10n/termx_l10n.dart';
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
        final l10n = context.l10n;
        final appBrightness = Theme.of(context).brightness;
        final activeChrome = settings.terminalPalette.resolveChrome(
          appBrightness,
          settings.colorway,
        );

        return TermxSheetFrame(
          title: l10n.settings,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final segW = (constraints.maxWidth - 144).clamp(
                168.0,
                TermxSizes.segW,
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (controller.saveFailed) ...[
                    TermxSettingsGroup(
                      children: [
                        TermxSettingsRow(
                          label: l10n.saveFailed,
                          destructive: true,
                          onTap: controller.retrySave,
                          trailing: Tooltip(
                            message: l10n.retry,
                            child: TermxPressable(
                              pressedScale: 0.90,
                              child: Material(
                                color: palette.dangerSoft,
                                shape: const CircleBorder(),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  onTap: () {
                                    TermxFeedback.tap(context);
                                    controller.retrySave();
                                  },
                                  child: SizedBox(
                                    width: TermxSizes.touchMin,
                                    height: TermxSizes.touchMin,
                                    child: Icon(
                                      Icons.refresh_rounded,
                                      size: TermxSizes.iconMd,
                                      color: palette.danger,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: TermxSpacing.stackGap),
                  ],
                  TermxSettingsGroup(
                    children: [
                      TermxSettingsRow(
                        label: l10n.appearance,
                        trailing: TermxPillSegmentedControl<ThemeMode>(
                          width: segW,
                          value: settings.themeMode,
                          options: [
                            (ThemeMode.system, l10n.themeSystem),
                            (ThemeMode.light, l10n.themeLight),
                            (ThemeMode.dark, l10n.themeDark),
                          ],
                          onChanged: controller.setThemeMode,
                        ),
                      ),
                      TermxSettingsRow(
                        label: l10n.colorway,
                        trailing: TermxPillSegmentedControl<TermxColorway>(
                          width: segW,
                          value: settings.colorway,
                          options: [
                            for (final c in TermxColorway.values)
                              (c, l10n.colorwayLabel(c)),
                          ],
                          onChanged: controller.setColorway,
                        ),
                      ),
                      TermxSettingsRow(
                        label: l10n.language,
                        trailing: TermxPillSegmentedControl<TermxLanguage>(
                          width: segW,
                          value: settings.language,
                          options: [
                            (TermxLanguage.system, l10n.languageSystem),
                            (TermxLanguage.zh, l10n.languageZh),
                            (TermxLanguage.en, l10n.languageEn),
                          ],
                          onChanged: controller.setLanguage,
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
                        Text(
                          l10n.terminalPalette,
                          style: TermxTypography.body(palette.ink),
                        ),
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
                              l10n.fontSize,
                              style: TermxTypography.body(palette.ink),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: TermxSpacing.s25,
                                vertical: TermxSpacing.s05,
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
                    label: l10n.extraKeysBar,
                    onTap: () =>
                        controller.setShowExtraKeys(!settings.showExtraKeys),
                    trailing: TermxSpringSwitch(
                      value: settings.showExtraKeys,
                      onChanged: controller.setShowExtraKeys,
                    ),
                  ),
                  TermxSettingsRow(
                    label: l10n.hapticFeedback,
                    onTap: () =>
                        controller.setHapticFeedback(!settings.hapticFeedback),
                    trailing: TermxSpringSwitch(
                      value: settings.hapticFeedback,
                      onChanged: controller.setHapticFeedback,
                    ),
                  ),
                  TermxSettingsRow(
                    label: l10n.allowRemoteClipboard,
                    onTap: () => controller.setAllowRemoteClipboard(
                      !settings.allowRemoteClipboard,
                    ),
                    trailing: TermxSpringSwitch(
                      value: settings.allowRemoteClipboard,
                      onChanged: controller.setAllowRemoteClipboard,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: TermxSpacing.stackGap),
              const _AppVersionFooter(),
            ],
          );
            },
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
    final l10n = context.l10n;
    final chrome = preset.resolveChrome(appBrightness, colorway);

    return Semantics(
      button: true,
      selected: selected,
      label: l10n.paletteLabel(preset),
      child: TermxPressable(
        pressedScale: 0.93,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (!selected) TermxFeedback.selection(context);
            onTap();
          },
          child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: TermxMotion.fast,
              curve: TermxMotion.ease,
              height: TermxSizes.swatchH,
              padding: EdgeInsets.all(selected ? TermxSpacing.s05 : 0),
              decoration: BoxDecoration(
                color: selected ? palette.sheetGroup : Colors.transparent,
                borderRadius: TermxRadius.brSm,
                border: Border.all(
                  color: selected ? palette.accent : palette.outline,
                  width: selected ? 2 : 1,
                ),
              ),
              child: ClipRRect(
                borderRadius: selected ? TermxRadius.brXs : TermxRadius.brSm,
                child: preset.isAdaptive
                    ? _AdaptiveSplitSwatch(palette: palette)
                    : _SolidTermSwatch(chrome: chrome),
              ),
            ),
            const SizedBox(height: TermxSpacing.s1),
            Text(
              l10n.paletteLabel(preset),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TermxTypography.meta(
                selected ? palette.ink : palette.ink3,
                weight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
        ),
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
          padding: const EdgeInsets.symmetric(
            horizontal: TermxSpacing.s1,
            vertical: TermxSpacing.s15,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _MiniBar(color: palette.palLtUser, width: TermxSpacing.s3),
              const SizedBox(height: TermxSpacing.s1),
              _MiniBar(color: palette.palLtAccent, width: TermxSpacing.s4),
            ],
          ),
        ),
      ),
      Container(width: 1, color: palette.palSplitDivider),
      Expanded(
        child: Container(
          color: palette.palDkBg,
          padding: const EdgeInsets.symmetric(
            horizontal: TermxSpacing.s1,
            vertical: TermxSpacing.s15,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _MiniBar(color: palette.palDkUser, width: TermxSpacing.s3),
              const SizedBox(height: TermxSpacing.s1),
              _MiniBar(color: palette.palDkAccent, width: TermxSpacing.s4),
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
    padding: const EdgeInsets.all(TermxSpacing.s15),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _MiniBar(color: chrome.user, width: TermxSpacing.s25),
            const SizedBox(width: TermxSpacing.s05),
            _MiniBar(color: chrome.path, width: TermxSpacing.s35),
          ],
        ),
        const SizedBox(height: TermxSpacing.s1),
        Row(
          children: [
            _MiniBar(color: chrome.inkSoft, width: TermxSpacing.s5),
            const SizedBox(width: TermxSpacing.s05),
            _MiniBar(color: chrome.accent, width: TermxSpacing.s2),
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
    height: TermxSpacing.s075,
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
    constraints: const BoxConstraints(minHeight: TermxSizes.swatchH),
    padding: const EdgeInsets.symmetric(
      horizontal: TermxSpacing.s35,
      vertical: TermxSpacing.s2,
    ),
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
          height: TermxTypography.lhTight,
          color: chrome.ink,
        ),
        children: [
          TextSpan(
            text: 'root@prod',
            style: TermxTypography.mono(
              fontSize: fontSize,
              fontWeight: FontWeight.w500,
              color: chrome.user,
            ),
          ),
          TextSpan(
            text: ':',
            style: TermxTypography.mono(
              fontSize: fontSize,
              color: chrome.muted,
            ),
          ),
          TextSpan(
            text: '~',
            style: TermxTypography.mono(
              fontSize: fontSize,
              fontWeight: FontWeight.w500,
              color: chrome.path,
            ),
          ),
          TextSpan(
            text: '# ',
            style: TermxTypography.mono(
              fontSize: fontSize,
              color: chrome.muted,
            ),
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

  static const int _tickCount = 31;

  double _offsetFor(double val) {
    final idx = ((val - AppSettings.minFontSize) / AppSettings.fontSizeStep)
        .round()
        .clamp(0, _tickCount - 1);
    return idx * TermxSizes.rulerTickW;
  }

  double _valueForOffset(double offset) {
    final idx = (offset / TermxSizes.rulerTickW).round().clamp(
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
      if ((_scroll.offset - target).abs() > TermxSizes.rulerTickW * 0.45) {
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
      if (widget.hapticsEnabled) HapticFeedback.selectionClick();
      widget.onChanged(next);
    }
  }

  void _selectIndex(int idx) {
    final next = AppSettings.minFontSize + idx * AppSettings.fontSizeStep;
    if (widget.hapticsEnabled) HapticFeedback.selectionClick();
    widget.onChanged(next);
    if (_scroll.hasClients) {
      _scroll.animateTo(
        idx * TermxSizes.rulerTickW,
        duration: TermxMotion.fast,
        curve: TermxMotion.ease,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    final currentIdx =
        ((widget.value - AppSettings.minFontSize) / AppSettings.fontSizeStep)
            .round()
            .clamp(0, _tickCount - 1);
    final incVal = currentIdx < _tickCount - 1
        ? '${(AppSettings.minFontSize + (currentIdx + 1) * AppSettings.fontSizeStep).toStringAsFixed(1)} pt'
        : null;
    final decVal = currentIdx > 0
        ? '${(AppSettings.minFontSize + (currentIdx - 1) * AppSettings.fontSizeStep).toStringAsFixed(1)} pt'
        : null;
    return Semantics(
      slider: true,
      label: l10n.fontSize,
      value: '${widget.value.toStringAsFixed(1)} pt',
      increasedValue: incVal,
      decreasedValue: decVal,
      onIncrease: currentIdx < _tickCount - 1
          ? () => _selectIndex(currentIdx + 1)
          : null,
      onDecrease: currentIdx > 0 ? () => _selectIndex(currentIdx - 1) : null,
      child: LayoutBuilder(
      builder: (context, constraints) {
        final sidePad =
            (constraints.maxWidth / 2 - TermxSizes.rulerTickW / 2).clamp(
              0.0,
              double.infinity,
            );
        return Container(
          height: TermxSizes.ruler,
          decoration: BoxDecoration(
            color: palette.sheetInput,
            borderRadius: TermxRadius.brPill,
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  if (notification is ScrollUpdateNotification) _onScroll();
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
                        width: TermxSizes.rulerTickW,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.start,
                          children: [
                            const SizedBox(height: TermxSpacing.s2),
                            Container(
                              width: 1.5,
                              height: isMajor
                                  ? TermxSpacing.s3
                                  : TermxSpacing.s15,
                              decoration: BoxDecoration(
                                color: palette.ink3.withValues(
                                  alpha: isMajor
                                      ? TermxOpacity.dim
                                      : TermxOpacity.subtle,
                                ),
                                borderRadius: TermxRadius.brPill,
                              ),
                            ),
                            if (isMajor) ...[
                              const SizedBox(height: TermxSpacing.s1),
                              SizedBox(
                                height: TermxSpacing.s35,
                                child: OverflowBox(
                                  minWidth: 0,
                                  maxWidth: TermxSpacing.s8,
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
              for (final isLeft in [true, false])
                Positioned(
                  left: isLeft ? 0 : null,
                  right: isLeft ? null : 0,
                  top: 0,
                  bottom: 0,
                  width: TermxSpacing.s6,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: isLeft
                              ? Alignment.centerLeft
                              : Alignment.centerRight,
                          end: isLeft
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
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
                    margin: const EdgeInsets.only(top: TermxSpacing.s15),
                    width: TermxSpacing.s075,
                    height: TermxSpacing.s5,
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
      ),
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
    final l10n = context.l10n;
    return FutureBuilder<PackageInfo>(
      future: _packageInfo,
      builder: (context, snapshot) {
        final info = snapshot.data;
        final String version;
        if (info != null && info.version.isNotEmpty) {
          version = info.buildNumber.isEmpty
              ? info.version
              : '${info.version} (${info.buildNumber})';
        } else {
          version = snapshot.connectionState == ConnectionState.done
              ? l10n.unavailable
              : l10n.loading;
        }
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: TermxSpacing.s2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const TermxLogoMark(size: TermxSizes.logoFooter),
              const SizedBox(width: TermxSpacing.s2),
              Text(
                'TermX $version',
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
