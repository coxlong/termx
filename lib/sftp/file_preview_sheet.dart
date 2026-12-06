import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../theme/termx_theme.dart';
import '../ui/common_widgets.dart';
import 'sftp_service.dart';

Future<void> showSftpFilePreviewSheet(
  BuildContext context, {
  required SftpEntry entry,
  required SftpBackend backend,
  required Future<void> Function(SftpEntry entry) onDownload,
  required Future<void> Function(SftpEntry entry, Uint8List bytes) onSaveEdited,
  void Function(SftpEntry entry)? onTailInTerminal,
}) => showTermxSheet<void>(
  context,
  builder: (_) => _SftpFilePreviewSheet(
    entry: entry,
    backend: backend,
    onDownload: onDownload,
    onSaveEdited: onSaveEdited,
    onTailInTerminal: onTailInTerminal,
  ),
);

class _SftpFilePreviewSheet extends StatefulWidget {
  const _SftpFilePreviewSheet({
    required this.entry,
    required this.backend,
    required this.onDownload,
    required this.onSaveEdited,
    this.onTailInTerminal,
  });

  final SftpEntry entry;
  final SftpBackend backend;
  final Future<void> Function(SftpEntry entry) onDownload;
  final Future<void> Function(SftpEntry entry, Uint8List bytes) onSaveEdited;
  final void Function(SftpEntry entry)? onTailInTerminal;

  @override
  State<_SftpFilePreviewSheet> createState() => _SftpFilePreviewSheetState();
}

class _SftpFilePreviewSheetState extends State<_SftpFilePreviewSheet> {
  final _editor = TextEditingController();
  bool _loading = true;
  bool _editing = false;
  bool _saving = false;
  String? _error;
  Uint8List? _bytes;
  String? _text;
  String? _sha256;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _editor.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final bytes = await widget.backend.readFileBytes(widget.entry.fullPath);
      if (!mounted) return;
      String? decoded;
      String? digest;
      if (widget.entry.kind == SftpEntryKind.code ||
          widget.entry.kind == SftpEntryKind.log ||
          widget.entry.kind == SftpEntryKind.file) {
        decoded = tryDecodeTextPreview(bytes);
      }
      if (decoded == null && widget.entry.kind != SftpEntryKind.image) {
        digest = computeSha256Hex(bytes);
      }
      setState(() {
        _bytes = bytes;
        _text = decoded;
        _sha256 = digest;
        _editor.text = decoded ?? '';
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '无法读取文件内容，请检查权限或连接状态。';
      });
    }
  }

  String _typeLabel(SftpEntryKind kind) => switch (kind) {
    SftpEntryKind.code => '配置 / 代码',
    SftpEntryKind.log => '日志',
    SftpEntryKind.image => '图片',
    SftpEntryKind.archive => '归档',
    SftpEntryKind.file => '文件',
    SftpEntryKind.dir => '目录',
  };

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final encoded = Uint8List.fromList(utf8.encode(_editor.text));
      await widget.onSaveEdited(widget.entry, encoded);
      if (!mounted) return;
      setState(() {
        _text = _editor.text;
        _bytes = encoded;
        _editing = false;
        _saving = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showTermxToast(context, '保存失败，请检查写入权限');
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final entry = widget.entry;

    return TermxSheetFrame(
      title: entry.name,
      subtitle: entry.fullPath,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _MetaBadge(_typeLabel(entry.kind)),
              _MetaBadge(entry.sizeLabel),
              _MetaBadge(entry.permissions),
              _MetaBadge(entry.modifiedLabel),
            ],
          ),
          const SizedBox(height: TermxSpacing.stackGap),
          _buildContent(palette),
          const SizedBox(height: TermxSpacing.stackGap),
          _buildActions(context),
        ],
      ),
    );
  }

  Widget _buildContent(TermxPalette palette) {
    if (_loading) {
      return Container(
        height: 140,
        decoration: BoxDecoration(
          color: palette.sheetGroup,
          borderRadius: TermxRadius.brLg,
          border: palette.cardBorder,
        ),
        alignment: Alignment.center,
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(
            strokeWidth: 2.4,
            color: palette.accent,
          ),
        ),
      );
    }
    if (_error != null) {
      return Container(
        padding: TermxSpacing.cardPadding,
        decoration: BoxDecoration(
          color: palette.dangerSoft,
          borderRadius: TermxRadius.brLg,
        ),
        child: Text(_error!, style: TermxTypography.sub(palette.danger)),
      );
    }

    if (widget.entry.kind == SftpEntryKind.image && _bytes != null) {
      final isSvg = widget.entry.name.toLowerCase().endsWith('.svg');
      return Container(
        padding: TermxSpacing.cardPadding,
        decoration: BoxDecoration(
          color: palette.sheetGroup,
          borderRadius: TermxRadius.brLg,
          border: palette.cardBorder,
          boxShadow: palette.cardShadow,
        ),
        child: Column(
          children: [
            if (isSvg)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: TermxSpacing.s4),
                child: Icon(
                  Icons.image_outlined,
                  size: 48,
                  color: palette.accent,
                ),
              )
            else
              ClipRRect(
                borderRadius: TermxRadius.brMd,
                child: Image.memory(
                  _bytes!,
                  height: 200,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => Padding(
                    padding: const EdgeInsets.all(TermxSpacing.s4),
                    child: Text(
                      '无法预览此图片格式',
                      style: TermxTypography.sub(palette.ink2),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: TermxSpacing.s2),
            Text(
              '${widget.entry.sizeLabel} · ${widget.entry.name.split('.').last.toUpperCase()}',
              style: TermxTypography.mono(
                fontSize: TermxTypography.metaSize,
                color: palette.ink3,
              ),
            ),
          ],
        ),
      );
    }

    if (_text != null) {
      if (_editing) {
        return Container(
          decoration: BoxDecoration(
            gradient: palette.heroGradient,
            borderRadius: TermxRadius.brLg,
            border: Border.all(color: palette.accent, width: 1.5),
          ),
          padding: const EdgeInsets.all(14),
          child: TextField(
            controller: _editor,
            maxLines: 12,
            minLines: 8,
            autocorrect: false,
            enableSuggestions: false,
            style: TermxTypography.mono(
              fontSize: 12,
              height: 1.6,
              color: palette.heroInk,
            ),
            decoration: const InputDecoration(
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              isDense: true,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        );
      }

      final lines = _text!.split('\n');
      final capped = lines.length > 200 ? lines.sublist(0, 200) : lines;
      return Container(
        constraints: const BoxConstraints(maxHeight: 280),
        decoration: BoxDecoration(
          gradient: palette.heroGradient,
          borderRadius: TermxRadius.brLg,
          border: Border.all(color: palette.heroRing),
          boxShadow: palette.heroShadow,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(14),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < capped.length; i++)
                  Text.rich(
                    TextSpan(
                      style: TermxTypography.mono(
                        fontSize: 12,
                        height: 1.6,
                        color: palette.heroInk,
                      ),
                      children: [
                        TextSpan(
                          text: '${(i + 1).toString().padLeft(2)}  ',
                          style: TextStyle(
                            color: palette.heroMuted.withValues(alpha: 0.6),
                          ),
                        ),
                        TextSpan(text: capped[i]),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: TermxSpacing.cardPadding,
          decoration: BoxDecoration(
            color: palette.sheetInput,
            borderRadius: TermxRadius.brLg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'SHA256',
                style: TermxTypography.meta(
                  palette.ink3,
                  weight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: TermxSpacing.s1),
              SelectableText(
                _sha256 ?? '—',
                style: TermxTypography.mono(
                  fontSize: 12,
                  height: TermxTypography.lhProse,
                  color: palette.ink,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: TermxSpacing.s2),
        Text(
          '二进制 / 归档文件不支持直接文本预览，可下载至本机或通过终端处理。',
          style: TermxTypography.sub(
            palette.ink2,
            height: TermxTypography.lhProse,
          ),
        ),
      ],
    );
  }

  Widget _buildActions(BuildContext context) {
    if (_editing) {
      return Row(
        children: [
          Expanded(
            child: TermxSecondaryButton(
              label: '放弃编辑',
              onPressed: _saving
                  ? null
                  : () => setState(() {
                      _editor.text = _text ?? '';
                      _editing = false;
                    }),
            ),
          ),
          const SizedBox(width: TermxSpacing.itemGap),
          Expanded(
            child: TermxPrimaryButton(
              label: _saving ? '保存中…' : '保存并上传',
              onPressed: _saving ? null : _save,
            ),
          ),
        ],
      );
    }

    final isLog = widget.entry.kind == SftpEntryKind.log;
    final canEdit = _text != null && !isLog;

    return Row(
      children: [
        Expanded(
          child: TermxSecondaryButton(
            label: '下载',
            onPressed: _loading
                ? null
                : () {
                    Navigator.of(context).pop();
                    widget.onDownload(widget.entry);
                  },
          ),
        ),
        if (canEdit) ...[
          const SizedBox(width: TermxSpacing.itemGap),
          Expanded(
            child: TermxPrimaryButton(
              label: '编辑',
              onPressed: _loading
                  ? null
                  : () => setState(() => _editing = true),
            ),
          ),
        ] else if (isLog && widget.onTailInTerminal != null) ...[
          const SizedBox(width: TermxSpacing.itemGap),
          Expanded(
            child: TermxPrimaryButton(
              label: '在终端 tail',
              onPressed: () {
                Navigator.of(context).pop();
                widget.onTailInTerminal!(widget.entry);
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _MetaBadge extends StatelessWidget {
  const _MetaBadge(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: palette.chipBg,
        borderRadius: TermxRadius.brPill,
      ),
      child: Text(
        text,
        style: TermxTypography.mono(
          fontSize: TermxTypography.metaSize,
          color: palette.ink2,
          tabular: true,
        ),
      ),
    );
  }
}
