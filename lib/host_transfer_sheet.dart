import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'host_store.dart';
import 'host_transfer.dart';
import 'l10n/termx_l10n.dart';
import 'sftp/sftp_service.dart';
import 'theme/termx_theme.dart';
import 'ui/common_widgets.dart';

enum _TransferTab { importTab, exportTab }

enum _ExportFormat { sshConfig, json }

/// Opens the Host Import & Export bottom sheet (`~/.ssh/config` & TermX JSON).
Future<void> showHostTransferSheet(
  BuildContext context, {
  required List<HostProfile> hosts,
  required Future<void> Function(List<HostProfile> added) onImportHosts,
  Future<PickedLocalFile?> Function()? pickLocalFileOverride,
  Future<String> Function(File tempFile, String fileName)?
  saveExportFileOverride,
  Brightness? brightnessOverride,
}) => showTermxSheet<void>(
  context,
  brightnessOverride: brightnessOverride,
  builder: (_) => _HostTransferSheet(
    hosts: hosts,
    onImportHosts: onImportHosts,
    pickLocalFileOverride: pickLocalFileOverride,
    saveExportFileOverride: saveExportFileOverride,
  ),
);

class _HostTransferSheet extends StatefulWidget {
  const _HostTransferSheet({
    required this.hosts,
    required this.onImportHosts,
    this.pickLocalFileOverride,
    this.saveExportFileOverride,
  });

  final List<HostProfile> hosts;
  final Future<void> Function(List<HostProfile> added) onImportHosts;
  final Future<PickedLocalFile?> Function()? pickLocalFileOverride;
  final Future<String> Function(File tempFile, String fileName)?
  saveExportFileOverride;

  @override
  State<_HostTransferSheet> createState() => _HostTransferSheetState();
}

class _HostTransferSheetState extends State<_HostTransferSheet> {
  final _input = TextEditingController();
  _TransferTab _tab = _TransferTab.importTab;
  _ExportFormat _format = _ExportFormat.sshConfig;
  HostImportPreview _preview = const HostImportPreview(
    added: [],
    skippedDuplicates: 0,
    skippedInvalid: 0,
  );
  bool _busy = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _reparse(String raw) {
    setState(() {
      _preview = parseImportedHosts(raw, existing: widget.hosts);
    });
  }

  Future<void> _pasteInput() async {
    TermxFeedback.tap(context);
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.trim().isEmpty) {
      if (mounted) showTermxToast(context, context.l10n.clipboardEmpty);
      return;
    }
    _input.text = text;
    _reparse(text);
  }

  Future<void> _pickImportFile() async {
    TermxFeedback.tap(context);
    final picker =
        widget.pickLocalFileOverride ?? DeviceFileTransfer.pickLocalFile;
    PickedLocalFile? picked;
    try {
      picked = await picker();
      if (picked == null || !mounted) return;
      final size = await picked.file.length();
      if (size > 1024 * 1024) {
        if (mounted) showTermxToast(context, context.l10n.pasteTooLarge);
        return;
      }
      final bytes = await picked.file.readAsBytes();
      final text = utf8.decode(bytes, allowMalformed: true);
      if (!mounted) return;
      _input.text = text;
      _reparse(text);
    } catch (_) {
      if (mounted) showTermxToast(context, context.l10n.sftpPickFailed);
    } finally {
      if (picked != null && widget.pickLocalFileOverride == null) {
        try {
          if (await picked.file.exists()) await picked.file.delete();
        } catch (_) {}
      }
    }
  }

  Future<void> _confirmImport() async {
    if (_busy || _preview.added.isEmpty) return;
    setState(() => _busy = true);
    try {
      final toAdd = List<HostProfile>.of(_preview.added);
      await widget.onImportHosts(toAdd);
      if (!mounted) return;
      showTermxToast(context, context.l10n.importedHosts(toAdd.length));
      Navigator.pop(context);
    } catch (_) {
      if (mounted) showTermxToast(context, context.l10n.saveFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _exportText => _format == _ExportFormat.sshConfig
      ? exportHostsToSshConfig(widget.hosts)
      : exportHostsToJson(widget.hosts);

  Future<void> _copyExport() async {
    final text = _exportText;
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) showTermxToast(context, context.l10n.copied);
  }

  Future<void> _saveExportFile() async {
    if (_busy) return;
    final text = _exportText;
    if (text.isEmpty) return;
    setState(() => _busy = true);
    final fileName = _format == _ExportFormat.sshConfig
        ? 'termx-ssh-config.conf'
        : 'termx-hosts.json';
    final tempFile = File(
      '${Directory.systemTemp.path}/termx_export_${DateTime.now().microsecondsSinceEpoch}_$fileName',
    );
    try {
      await tempFile.writeAsString(text);
      final saver =
          widget.saveExportFileOverride ??
          DeviceFileTransfer.saveDownloadedFile;
      final location = await saver(tempFile, fileName);
      if (mounted) {
        showTermxToast(context, context.l10n.exportSaved(location));
      }
    } catch (_) {
      try {
        if (await tempFile.exists()) await tempFile.delete();
      } catch (_) {}
      if (mounted) showTermxToast(context, context.l10n.saveFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    final savedHosts = widget.hosts
        .where((h) => !h.isTemporary)
        .toList(growable: false);

    return TermxSheetFrame(
      title: l10n.hostTransfer,
      subtitle: l10n.hostTransferSubtitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          TermxPillSegmentedControl<_TransferTab>(
            value: _tab,
            options: [
              (_TransferTab.importTab, l10n.tabImport),
              (_TransferTab.exportTab, l10n.tabExport),
            ],
            onChanged: (next) => setState(() => _tab = next),
          ),
          const SizedBox(height: TermxSpacing.stackGap),
          if (_tab == _TransferTab.importTab)
            _buildImportBody(palette, l10n)
          else
            _buildExportBody(palette, l10n, savedHosts),
        ],
      ),
    );
  }

  Widget _buildImportBody(TermxPalette palette, TermxL10n l10n) {
    final hasInput = _input.text.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TermxSettingsGroup(
          children: [
            TermxFormField(
              label: '${l10n.formatSshConfig} / ${l10n.formatJson}',
              controller: _input,
              mono: true,
              minLines: 4,
              maxLines: 7,
              hintText: l10n.importPasteHint,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              onChanged: _reparse,
              labelTrailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _MiniPillButton(
                    label: l10n.importFromFile,
                    bg: palette.chipBg,
                    fg: palette.ink2,
                    onTap: _busy ? null : _pickImportFile,
                  ),
                  const SizedBox(width: TermxSpacing.s15),
                  _MiniPillButton(
                    label: l10n.paste,
                    bg: palette.accentSoft,
                    fg: palette.accent,
                    onTap: _busy ? null : _pasteInput,
                  ),
                ],
              ),
            ),
          ],
        ),
        if (hasInput) ...[
          const SizedBox(height: TermxSpacing.stackGap),
          Container(
            padding: TermxSpacing.compactCardPadding,
            decoration: BoxDecoration(
              color: _preview.added.isNotEmpty
                  ? palette.liveSoft
                  : palette.sheetGroup,
              borderRadius: TermxRadius.brMd,
              border: palette.hairlineBorder,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _preview.added.isNotEmpty
                      ? l10n.importPreviewSummary(
                          _preview.added.length,
                          _preview.skippedDuplicates,
                        )
                      : l10n.importNothingNew,
                  style: TermxTypography.sub(
                    _preview.added.isNotEmpty ? palette.okInk : palette.ink2,
                    weight: FontWeight.w600,
                  ),
                ),
                if (_preview.added.isNotEmpty) ...[
                  const SizedBox(height: TermxSpacing.s15),
                  for (final item in _preview.added.take(4))
                    Padding(
                      padding: const EdgeInsets.only(top: TermxSpacing.s05),
                      child: Text(
                        '${item.name} · ${item.address}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TermxTypography.mono(
                          fontSize: TermxTypography.metaSize,
                          color: palette.ink2,
                        ),
                      ),
                    ),
                  if (_preview.added.length > 4)
                    Padding(
                      padding: const EdgeInsets.only(top: TermxSpacing.s05),
                      child: Text(
                        '+${_preview.added.length - 4}',
                        style: TermxTypography.meta(palette.ink3),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: TermxSpacing.s4),
        TermxPrimaryButton(
          label: _preview.added.isNotEmpty
              ? l10n.importConfirm(_preview.added.length)
              : l10n.tabImport,
          onPressed: (!_busy && _preview.added.isNotEmpty)
              ? _confirmImport
              : null,
        ),
      ],
    );
  }

  Widget _buildExportBody(
    TermxPalette palette,
    TermxL10n l10n,
    List<HostProfile> savedHosts,
  ) {
    if (savedHosts.isEmpty) {
      return TermxCard(
        color: palette.sheetGroup,
        padding: TermxSpacing.cardPadding,
        child: Text(
          l10n.exportEmpty,
          textAlign: TextAlign.center,
          style: TermxTypography.sub(palette.ink3),
        ),
      );
    }
    final text = _exportText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TermxSettingsGroup(
          children: [
            TermxSettingsRow(
              label: l10n.tabExport,
              trailing: TermxPillSegmentedControl<_ExportFormat>(
                width: TermxSizes.segCompactW,
                value: _format,
                options: [
                  (_ExportFormat.sshConfig, l10n.formatSshConfig),
                  (_ExportFormat.json, l10n.formatJson),
                ],
                onChanged: (next) => setState(() => _format = next),
              ),
            ),
          ],
        ),
        const SizedBox(height: TermxSpacing.stackGap),
        Container(
          constraints: const BoxConstraints(maxHeight: 200),
          padding: TermxSpacing.compactCardPadding,
          decoration: BoxDecoration(
            color: palette.sheetInput,
            borderRadius: TermxRadius.brMd,
            border: palette.hairlineBorder,
          ),
          child: SingleChildScrollView(
            child: SelectableText(
              text,
              style: TermxTypography.mono(
                fontSize: TermxTypography.metaSize,
                height: TermxTypography.lhProse,
                color: palette.ink,
              ),
            ),
          ),
        ),
        const SizedBox(height: TermxSpacing.s2),
        Text(
          l10n.exportSafeNote,
          style: TermxTypography.meta(palette.ink3),
        ),
        const SizedBox(height: TermxSpacing.s4),
        Row(
          children: [
            Expanded(
              child: TermxSecondaryButton(
                label: l10n.exportSaveFile,
                icon: Icons.download_rounded,
                onPressed: _busy ? null : _saveExportFile,
              ),
            ),
            const SizedBox(width: TermxSpacing.itemGap),
            Expanded(
              child: TermxPrimaryButton(
                label: l10n.exportCopyAll,
                icon: Icons.content_copy_rounded,
                onPressed: _busy ? null : _copyExport,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _MiniPillButton extends StatelessWidget {
  const _MiniPillButton({
    required this.label,
    required this.bg,
    required this.fg,
    required this.onTap,
  });

  final String label;
  final Color bg;
  final Color fg;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => TermxPressable(
    enabled: onTap != null,
    pressedScale: 0.93,
    child: Material(
      color: bg,
      borderRadius: TermxRadius.brPill,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: TermxSizes.chip,
          padding: const EdgeInsets.symmetric(horizontal: TermxSpacing.s25),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TermxTypography.caption(fg, weight: FontWeight.w600),
          ),
        ),
      ),
    ),
  );
}
