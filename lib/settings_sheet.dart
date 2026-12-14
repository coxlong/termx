import 'dart:async';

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
          final stacked =
              constraints.maxWidth < 322 ||
              MediaQuery.textScalerOf(context).scale(13) > 14;
          final segW = (constraints.maxWidth - (l10n.isEnglish ? 135 : 118))
              .clamp(184.0, TermxSizes.segW);

          Widget choice({required String label, required Widget trailing}) {
            if (!stacked) {
              return TermxSettingsRow(label: label, trailing: trailing);
            }
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(label, style: TermxTypography.body(palette.ink)),
                  const SizedBox(height: 8),
                  trailing,
                ],
              ),
            );
          }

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
                  choice(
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
                  choice(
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
                ],
              ),
              const SizedBox(height: TermxSpacing.stackGap),
              TermxSettingsGroup(
                children: [
                  _PaletteDisclosure(
                    settings: settings,
                    appBrightness: appBrightness,
                    onSelect: controller.setTerminalPalette,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                l10n.fontSize,
                                style: TermxTypography.body(palette.ink),
                              ),
                            ),
                            _FontStepper(
                              value: settings.fontSize,
                              onChanged: controller.setFontSize,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        _LiveFontPreview(
                          chrome: activeChrome,
                          fontSize: settings.fontSize,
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
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.colorway, style: TermxTypography.body(palette.ink)),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final narrow =
                  (context.l10n.isEnglish && constraints.maxWidth < 305) ||
                  MediaQuery.textScalerOf(context).scale(13) > 16;
              final samples = [
                for (final mode in [Brightness.light, Brightness.dark])
                  for (final family in TermxColorway.values)
                    TermxPalette.resolve(mode, family),
              ];
              final columns = narrow ? 2 : 3;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final sample in samples)
                    SizedBox(
                      width:
                          (constraints.maxWidth - 8 * (columns - 1)) / columns,
                      child: _tile(context, sample),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, TermxPalette sample) {
    final p = TermxPalette.of(context);
    final active =
        selected == sample.colorway && brightness == sample.brightness;
    final label = context.l10n.colorwayLabel(
      sample.colorway,
      sample.brightness,
    );
    return Semantics(
      button: true,
      selected: active,
      child: Material(
        color: active ? p.accentSoft : p.cardIdle,
        shape: RoundedRectangleBorder(
          borderRadius: TermxRadius.brSm,
          side: active
              ? BorderSide(color: p.accent, width: 1.25)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            TermxFeedback.selection(context);
            onSelect(sample.colorway, sample.brightness);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 11),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 19,
                  height: 19,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [sample.bg, sample.accent],
                      stops: const [.53, .54],
                    ),
                    border: Border.all(color: p.ink.withValues(alpha: .12)),
                  ),
                ),
                const SizedBox(width: 7),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      style: TermxTypography.sub(
                        active ? p.accent : p.ink,
                        weight: active ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PaletteDisclosure extends StatefulWidget {
  const _PaletteDisclosure({
    required this.settings,
    required this.appBrightness,
    required this.onSelect,
  });

  final AppSettings settings;
  final Brightness appBrightness;
  final ValueChanged<TerminalPaletteId> onSelect;

  @override
  State<_PaletteDisclosure> createState() => _PaletteDisclosureState();
}

class _PaletteDisclosureState extends State<_PaletteDisclosure> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final p = TermxPalette.of(context);
    final l10n = context.l10n;
    final settings = widget.settings;
    return Column(
      children: [
        Semantics(
          expanded: _expanded,
          child: TermxSettingsRow(
            label: l10n.terminalPalette,
            onTap: () => setState(() => _expanded = !_expanded),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.paletteLabel(settings.terminalPalette),
                  style: TermxTypography.sub(p.accent, weight: FontWeight.w600),
                ),
                const SizedBox(width: 6),
                AnimatedRotation(
                  duration: TermxMotion.of(context, TermxMotion.fast),
                  turns: _expanded ? .5 : 0,
                  child: Icon(
                    Icons.expand_more_rounded,
                    size: 18,
                    color: p.ink3,
                  ),
                ),
              ],
            ),
          ),
        ),
        TermxAnimatedReveal(
          visible: _expanded,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: _PaletteGrid(
              selected: settings.terminalPalette,
              appBrightness: widget.appBrightness,
              colorway: settings.colorway,
              onSelect: widget.onSelect,
            ),
          ),
        ),
      ],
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
    return LayoutBuilder(
      builder: (context, bounds) {
        final items = TerminalPaletteId.values;
        const gap = TermxSpacing.s2;
        final labelWidth = MediaQuery.textScalerOf(context).scale(54);
        final tileWidth = labelWidth < 54 ? 54.0 : labelWidth;
        final columns = ((bounds.maxWidth + gap) / (tileWidth + gap))
            .floor()
            .clamp(1, 5);
        final rows = <List<TerminalPaletteId>>[];
        // Balance short rows so the last preset never expands to a whole row.
        for (var i = 0; i < items.length;) {
          final left = items.length - i;
          final count = (left / (left / columns).ceil()).ceil();
          rows.add(items.sublist(i, i + count));
          i += count;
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
      },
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
                    color: selected ? palette.accent : palette.hairline,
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
                textAlign: TextAlign.center,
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
    decoration: BoxDecoration(color: color, borderRadius: TermxRadius.brPill),
  );
}

class _LiveFontPreview extends StatelessWidget {
  const _LiveFontPreview({required this.chrome, required this.fontSize});

  final TermxTerminalChrome chrome;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final compact =
        MediaQuery.textScalerOf(context).scale(fontSize) * 14 >
        MediaQuery.sizeOf(context).width - 96;
    final style = TermxTypography.mono(
      fontSize: fontSize,
      color: chrome.ink,
      height: 1.52,
    );
    return AnimatedContainer(
      duration: TermxMotion.of(context, TermxMotion.fast),
      curve: TermxMotion.ease,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: chrome.bg,
        borderRadius: TermxRadius.brSm,
        border: Border.all(color: chrome.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              style: style,
              children: [
                TextSpan(
                  text: compact ? 'ops' : 'ops@edge',
                  style: TextStyle(color: chrome.user),
                ),
                TextSpan(
                  text: compact ? ':~' : ':~/app',
                  style: TextStyle(color: chrome.path),
                ),
                const TextSpan(text: r'$ ls'),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.fade,
            softWrap: false,
          ),
          Text.rich(
            TextSpan(
              style: style,
              children: [
                TextSpan(
                  text: 'bin/  ',
                  style: TextStyle(
                    color: chrome.path,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (!compact) const TextSpan(text: 'config.yml  '),
                TextSpan(
                  text: 'logs/',
                  style: TextStyle(
                    color: chrome.path,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.fade,
            softWrap: false,
          ),
        ],
      ),
    );
  }
}

class _FontStepper extends StatelessWidget {
  const _FontStepper({required this.value, required this.onChanged});

  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = TermxPalette.of(context);
    Widget step(bool increase) {
      final enabled = increase
          ? value < AppSettings.maxFontSize
          : value > AppSettings.minFontSize;
      return IconButton(
        tooltip: increase
            ? context.l10n.increaseFont
            : context.l10n.decreaseFont,
        style: IconButton.styleFrom(
          minimumSize: const Size.square(44),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          foregroundColor: p.accent,
        ),
        icon: Icon(
          increase ? Icons.add_rounded : Icons.remove_rounded,
          size: 19,
        ),
        onPressed: !enabled
            ? null
            : () {
                TermxFeedback.selection(context);
                onChanged(
                  value + (increase ? 1 : -1) * AppSettings.fontSizeStep,
                );
              },
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        step(false),
        Text(
          '${value.toStringAsFixed(1)} pt',
          style: TermxTypography.mono(
            color: p.ink,
            fontSize: TermxTypography.subSize,
            fontWeight: FontWeight.w600,
            tabular: true,
          ),
        ),
        step(true),
      ],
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
        if (info == null || info.version.isEmpty) {
          return const SizedBox.shrink();
        }
        final version = info.buildNumber.isEmpty
            ? info.version
            : '${info.version} (${info.buildNumber})';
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
