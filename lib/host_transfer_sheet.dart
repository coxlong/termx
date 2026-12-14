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
  bool _importFailed = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  static const _maxImportBytes = 1024 * 1024;
  bool _tooLarge = false;

  void _reparse(String raw) {
    setState(() {
      _importFailed = false;
      _tooLarge =
          raw.length > _maxImportBytes ||
          utf8.encode(raw).length > _maxImportBytes;
      _preview = parseImportedHosts(
        _tooLarge ? '' : raw,
        existing: widget.hosts,
      );
    });
  }

  Future<void> _pasteInput() async {
    TermxFeedback.tap(context);
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      if (!mounted || _busy) return;
      final text = data?.text;
      if (text == null || text.trim().isEmpty) {
        showTermxToast(context, context.l10n.clipboardEmpty);
        return;
      }
      if (text.length > _maxImportBytes ||
          utf8.encode(text).length > _maxImportBytes) {
        showTermxToast(context, context.l10n.importTooLarge);
        return;
      }
      _input.text = text;
      _reparse(text);
    } on PlatformException {
      if (mounted) showTermxToast(context, context.l10n.pasteFailed);
    }
  }

  Future<void> _pickImportFile() async {
    TermxFeedback.tap(context);
    final picker =
        widget.pickLocalFileOverride ?? DeviceFileTransfer.pickLocalFile;
    final ownsPickedFile = widget.pickLocalFileOverride == null;
    PickedLocalFile? picked;
    try {
      picked = await picker();
      if (picked == null || !mounted) return;
      final size = await picked.file.length();
      if (size > _maxImportBytes) {
        if (mounted) showTermxToast(context, context.l10n.importTooLarge);
        return;
      }
      final bytes = await picked.file.readAsBytes();
      final text = utf8.decode(bytes, allowMalformed: true);
      if (!mounted || _busy) return;
      _input.text = text;
      _reparse(text);
    } catch (_) {
      if (mounted) showTermxToast(context, context.l10n.sftpPickFailed);
    } finally {
      if (picked != null && ownsPickedFile) {
        try {
          if (await picked.file.exists()) await picked.file.delete();
        } catch (_) {}
      }
    }
  }

  Future<void> _confirmImport() async {
    if (_busy || _preview.added.isEmpty) return;
    setState(() {
      _busy = true;
      _importFailed = false;
    });
    try {
      final toAdd = List<HostProfile>.of(_preview.added);
      await widget.onImportHosts(toAdd);
      if (!mounted) return;
      showTermxToast(context, context.l10n.importedHosts(toAdd.length));
      Navigator.pop(context);
    } catch (_) {
      if (mounted) setState(() => _importFailed = true);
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
    await copyTermxText(context, text);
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

    return PopScope(
      canPop: !_busy,
      child: TermxSheetFrame(
        closeEnabled: !_busy,
        title: l10n.hostTransfer,
        expandHeading: true,
        subtitle: l10n.hostTransferSubtitle,
        footer: _tab == _TransferTab.importTab
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_importFailed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          l10n.saveFailed,
                          style: TermxTypography.sub(palette.danger),
                        ),
                      ),
                    ),
                  TermxPrimaryButton(
                    label: _preview.added.isNotEmpty
                        ? l10n.importConfirm(_preview.added.length)
                        : l10n.tabImport,
                    onPressed: (!_busy && _preview.added.isNotEmpty)
                        ? _confirmImport
                        : null,
                  ),
                ],
              )
            : null,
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
              onChanged: (next) {
                if (!_busy) setState(() => _tab = next);
              },
            ),
            if (_busy)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: LinearProgressIndicator(minHeight: 2),
              ),
            const SizedBox(height: TermxSpacing.stackGap),
            if (_tab == _TransferTab.importTab)
              _buildImportBody(palette, l10n)
            else
              _buildExportBody(palette, l10n, savedHosts),
          ],
        ),
      ),
    );
  }

  Widget _buildImportBody(TermxPalette palette, TermxL10n l10n) {
    final hasInput = _input.text.trim().isNotEmpty;
    final hasPreview =
        _preview.added.isNotEmpty || _preview.skippedDuplicates > 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TermxFormGroup(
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
              enabled: !_busy,
              sensitive: true,
              errorText: _tooLarge
                  ? l10n.importTooLarge
                  : hasInput && !hasPreview
                  ? l10n.importInvalid
                  : null,
              labelTrailing: TermxImportActions(
                onImport: _busy ? null : _pickImportFile,
                onPaste: _busy ? null : _pasteInput,
              ),
            ),
          ],
        ),
        if (hasPreview) ...[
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
                      : l10n.importDuplicates(_preview.skippedDuplicates),
                  style: TermxTypography.sub(
                    _preview.added.isNotEmpty ? palette.okInk : palette.ink2,
                    weight: FontWeight.w600,
                  ),
                ),
                if (_preview.skippedInvalid > 0)
                  Text(
                    l10n.importInvalidCount(_preview.skippedInvalid),
                    style: TermxTypography.sub(palette.ink2),
                  ),
                if (_preview.added.isNotEmpty) ...[
                  const SizedBox(height: TermxSpacing.s15),
                  for (final item in _preview.added.take(4))
                    Padding(
                      padding: const EdgeInsets.only(top: TermxSpacing.s05),
                      child: Text(
                        item.name == item.host
                            ? item.address
                            : '${item.name} · ${item.address}',
                        maxLines: 2,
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
        TermxPillSegmentedControl<_ExportFormat>(
          value: _format,
          options: [
            (_ExportFormat.sshConfig, l10n.formatSshConfig),
            (_ExportFormat.json, l10n.formatJson),
          ],
          onChanged: (next) => setState(() => _format = next),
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
        Text(l10n.exportSafeNote, style: TermxTypography.meta(palette.ink3)),
        const SizedBox(height: TermxSpacing.s4),
        TermxActionPair(
          first: TermxSecondaryButton(
            label: l10n.exportSaveFile,
            icon: Icons.download_rounded,
            onPressed: _busy ? null : _saveExportFile,
          ),
          second: TermxPrimaryButton(
            label: l10n.exportCopyAll,
            icon: Icons.content_copy_rounded,
            onPressed: _busy ? null : _copyExport,
          ),
        ),
      ],
    );
  }
}
