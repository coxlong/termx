import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'gesture_guide_sheet.dart';
import 'host_store.dart';
import 'host_transfer_sheet.dart';
import 'key_vault.dart';
import 'key_vault_sheet.dart';
import 'l10n/termx_l10n.dart';
import 'settings_store.dart';
import 'theme/terminal_palettes.dart';
import 'theme/termx_theme.dart';
import 'ui/common_widgets.dart';

Future<void> showSettingsSheet(
  BuildContext context, {
  required SettingsController controller,
  bool adaptToTerminal = false,
  KeyVault? keyVault,
  int? vaultKeyCount,
  VoidCallback? onVaultChanged,
  List<HostProfile> Function()? getHosts,
  Future<void> Function(List<HostProfile> added)? onImportHosts,
  Brightness? brightnessOverride,
}) => showTermxSheet<void>(
  context,
  brightnessOverride: brightnessOverride,
  builder: (_) => _SettingsSheet(
    controller: controller,
    adaptToTerminal: adaptToTerminal,
    keyVault: keyVault,
    vaultKeyCount: vaultKeyCount,
    onVaultChanged: onVaultChanged,
    getHosts: getHosts,
    onImportHosts: onImportHosts,
  ),
);

class _SettingsSheet extends StatelessWidget {
  const _SettingsSheet({
    required this.controller,
    this.adaptToTerminal = false,
    this.keyVault,
    this.vaultKeyCount,
    this.onVaultChanged,
    this.getHosts,
    this.onImportHosts,
  });

  final SettingsController controller;
  final bool adaptToTerminal;
  final KeyVault? keyVault;
  final int? vaultKeyCount;
  final VoidCallback? onVaultChanged;
  final List<HostProfile> Function()? getHosts;
  final Future<void> Function(List<HostProfile> added)? onImportHosts;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final settings = controller.settings;
        final platformBrightness = MediaQuery.platformBrightnessOf(context);
        final effectiveAppBrightness = switch (settings.themeMode) {
          ThemeMode.light => Brightness.light,
          ThemeMode.dark => Brightness.dark,
          ThemeMode.system => platformBrightness,
        };
        if (adaptToTerminal) {
          final sheetBrightness = settings.terminalPalette.resolvedBrightness(
            effectiveAppBrightness,
          );
          final sheetTheme = sheetBrightness == Brightness.dark
              ? TermxTheme.dark(settings.colorway)
              : TermxTheme.light(settings.colorway);
          return Theme(
            data: sheetTheme,
            child: Builder(
              builder: (themedCtx) => _buildSheet(
                themedCtx,
                settings: settings,
                appBrightness: effectiveAppBrightness,
              ),
            ),
          );
        }
        return _buildSheet(
          context,
          settings: settings,
          appBrightness: Theme.of(context).brightness,
        );
      },
    );
  }

  Widget _buildSheet(
    BuildContext context, {
    required AppSettings settings,
    required Brightness appBrightness,
  }) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    final activeChrome = settings.terminalPalette.resolveChrome(
      appBrightness,
      settings.colorway,
    );
    final sheetBrightness = adaptToTerminal
        ? settings.terminalPalette.resolvedBrightness(appBrightness)
        : null;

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
                      _AppearancePicker(
                        selected: settings.colorway,
                        brightness: appBrightness,
                        onSelect: (family, brightness) {
                          controller.update(
                            (value) => value.copyWith(
                              colorway: family,
                              themeMode: brightness == Brightness.dark
                                  ? ThemeMode.dark
                                  : ThemeMode.light,
                            ),
                          );
                        },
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
                                color: palette.chipBg,
                                borderRadius: TermxRadius.brPill,
                              ),
                              child: Text(
                                '${settings.fontSize.toStringAsFixed(1)} pt',
                                style: TermxTypography.mono(
                                  fontSize: TermxTypography.subSize,
                                  fontWeight: FontWeight.w600,
                                  color: palette.ink2,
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
                  TermxSettingsRow(
                    label: l10n.keepScreenOn,
                    subtitle: l10n.keepScreenOnSubtitle,
                    onTap: () =>
                        controller.setKeepScreenOn(!settings.keepScreenOn),
                    trailing: TermxSpringSwitch(
                      value: settings.keepScreenOn,
                      onChanged: controller.setKeepScreenOn,
                    ),
                  ),
                  TermxSettingsRow(
                    label: l10n.backgroundKeepAlive,
                    subtitle: l10n.backgroundKeepAliveSubtitle,
                    onTap: () => controller.setBackgroundKeepAlive(
                      !settings.backgroundKeepAlive,
                    ),
                    trailing: TermxSpringSwitch(
                      value: settings.backgroundKeepAlive,
                      onChanged: controller.setBackgroundKeepAlive,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: TermxSpacing.stackGap),
              TermxSettingsGroup(
                children: [
                  if (keyVault != null)
                    _KeyVaultSettingsRow(
                      vault: keyVault!,
                      initialCount: vaultKeyCount,
                      onVaultChanged: onVaultChanged,
                      brightnessOverride: sheetBrightness,
                    ),
                  if (getHosts != null && onImportHosts != null)
                    TermxSettingsRow(
                      label: l10n.hostTransfer,
                      subtitle: l10n.hostTransferSubtitle,
                      leading: Icon(
                        Icons.import_export_rounded,
                        size: TermxSizes.iconMd,
                        color: palette.ink2,
                      ),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        size: TermxSizes.iconMd,
                        color: palette.ink3,
                      ),
                      onTap: () => unawaited(
                        showHostTransferSheet(
                          context,
                          hosts: getHosts!(),
                          onImportHosts: onImportHosts!,
                          brightnessOverride: sheetBrightness,
                        ),
                      ),
                    ),
                  TermxSettingsRow(
                    label: l10n.gestureGuide,
                    subtitle: l10n.gestureGuideSubtitle,
                    leading: Icon(
                      Icons.touch_app_rounded,
                      size: TermxSizes.iconMd,
                      color: palette.ink2,
                    ),
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      size: TermxSizes.iconMd,
                      color: palette.ink3,
                    ),
                    onTap: () => unawaited(
                      showGestureGuideSheet(
                        context,
                        brightnessOverride: sheetBrightness,
                      ),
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
  }
}

class _KeyVaultSettingsRow extends StatefulWidget {
  const _KeyVaultSettingsRow({
    required this.vault,
    required this.initialCount,
    this.onVaultChanged,
    this.brightnessOverride,
  });

  final KeyVault vault;
  final int? initialCount;
  final VoidCallback? onVaultChanged;
  final Brightness? brightnessOverride;

  @override
  State<_KeyVaultSettingsRow> createState() => _KeyVaultSettingsRowState();
}

class _KeyVaultSettingsRowState extends State<_KeyVaultSettingsRow> {
  late int? _count = widget.initialCount;

  Future<void> _refreshCount() async {
    try {
      final list = await widget.vault.loadKeys();
      if (mounted) setState(() => _count = list.length);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    return TermxSettingsRow(
      label: l10n.keyVault,
      subtitle: _count != null ? l10n.keyVaultSubtitle(_count!) : null,
      leading: Icon(
        Icons.vpn_key_rounded,
        size: TermxSizes.iconMd,
        color: palette.ink2,
      ),
      trailing: Icon(
        Icons.chevron_right_rounded,
        size: TermxSizes.iconMd,
        color: palette.ink3,
      ),
      onTap: () => unawaited(
        showKeyVaultSheet(
          context,
          vault: widget.vault,
          onChanged: () {
            widget.onVaultChanged?.call();
            unawaited(_refreshCount());
          },
          brightnessOverride: widget.brightnessOverride,
        ),
      ),
    );
  }
}

class _AppearancePicker extends StatelessWidget {
  const _AppearancePicker({
    required this.selected,
    required this.brightness,
    required this.onSelect,
  });

  final TermxColorway selected;
  final Brightness brightness;
  final void Function(TermxColorway, Brightness) onSelect;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return Padding(
      padding: TermxSpacing.cardPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.colorway, style: TermxTypography.body(palette.ink)),
          for (final mode in Brightness.values) ...[
            const SizedBox(height: 10),
            Row(
              spacing: 8,
              children: [
                for (final family in TermxColorway.values)
                  Expanded(
                    child: _tile(context, TermxPalette.resolve(mode, family)),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, TermxPalette sample) {
    final active =
        selected == sample.colorway && brightness == sample.brightness;
    final label = context.l10n.colorwayLabel(
      sample.colorway,
      sample.brightness,
    );
    return Semantics(
      selected: active,
      button: true,
      child: Material(
        color: sample.bg,
        shape: RoundedRectangleBorder(
          borderRadius: TermxRadius.brSm,
          side: BorderSide(
            color: active ? TermxPalette.of(context).accent : sample.hairline,
            width: active ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onSelect(sample.colorway, sample.brightness),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: sample.accent,
                    ),
                    Container(width: 12, height: 3, color: sample.path),
                    const Spacer(),
                    if (active)
                      Icon(Icons.check_rounded, size: 16, color: sample.ink),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TermxTypography.caption(sample.ink),
                ),
              ],
            ),
          ),
        ),
      ),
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

  TermxPalette get light =>
      TermxPalette.resolve(Brightness.light, palette.colorway);
  TermxPalette get dark =>
      TermxPalette.resolve(Brightness.dark, palette.colorway);

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Container(
          color: light.bg,
          padding: const EdgeInsets.symmetric(
            horizontal: TermxSpacing.s1,
            vertical: TermxSpacing.s15,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _MiniBar(color: light.live, width: TermxSpacing.s3),
              const SizedBox(height: TermxSpacing.s1),
              _MiniBar(color: light.accent, width: TermxSpacing.s4),
            ],
          ),
        ),
      ),
      Container(width: 1, color: palette.palSplitDivider),
      Expanded(
        child: Container(
          color: dark.bg,
          padding: const EdgeInsets.symmetric(
            horizontal: TermxSpacing.s1,
            vertical: TermxSpacing.s15,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _MiniBar(color: dark.live, width: TermxSpacing.s3),
              const SizedBox(height: TermxSpacing.s1),
              _MiniBar(color: dark.accent, width: TermxSpacing.s4),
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
