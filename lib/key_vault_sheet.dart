import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'key_vault.dart';
import 'l10n/termx_l10n.dart';
import 'theme/termx_theme.dart';
import 'ui/common_widgets.dart';

/// Opens the Global SSH Key Vault management bottom sheet.
Future<void> showKeyVaultSheet(
  BuildContext context, {
  required KeyVault vault,
  VoidCallback? onChanged,
  Brightness? brightnessOverride,
}) => showTermxSheet<void>(
  context,
  brightnessOverride: brightnessOverride,
  builder: (_) => _KeyVaultSheet(vault: vault, onChanged: onChanged),
);

class _KeyVaultSheet extends StatefulWidget {
  const _KeyVaultSheet({required this.vault, this.onChanged});

  final KeyVault vault;
  final VoidCallback? onChanged;

  @override
  State<_KeyVaultSheet> createState() => _KeyVaultSheetState();
}

class _KeyVaultSheetState extends State<_KeyVaultSheet> {
  List<StoredKeyProfile>? _keys;
  bool _busy = false;
  bool _loadFailed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _loadFailed = false);
    try {
      final list = await widget.vault.loadKeys();
      if (mounted) setState(() => _keys = list);
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  Future<void> _addKey() async {
    final result = await showTermxSheet<({String name, String pem})>(
      context,
      builder: (_) => const _AddVaultKeySheet(),
    );
    if (result == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final added = await widget.vault.addKey(
        name: result.name,
        pem: result.pem,
      );
      final updated = await widget.vault.loadKeys();
      if (!mounted) return;
      setState(() => _keys = updated);
      widget.onChanged?.call();
      showTermxToast(context, context.l10n.keySaved(added.name));
    } catch (_) {
      if (mounted) showTermxToast(context, context.l10n.saveFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _renameKey(StoredKeyProfile item) async {
    final nextName = await showTermxSheet<String>(
      context,
      builder: (_) => _RenameVaultKeySheet(initialName: item.name),
    );
    if (nextName == null || nextName == item.name || !mounted) return;
    setState(() => _busy = true);
    try {
      final updated = await widget.vault.renameKey(item.id, nextName);
      if (!mounted) return;
      setState(() => _keys = updated);
      widget.onChanged?.call();
      showTermxToast(context, context.l10n.renamed(nextName));
    } catch (_) {
      if (mounted) showTermxToast(context, context.l10n.saveFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteKey(StoredKeyProfile item) async {
    final l10n = context.l10n;
    final confirmed = await showTermxConfirmSheet(
      context,
      title: l10n.confirmDeleteKeyTitle,
      subtitle: item.name,
      message: l10n.confirmDeleteKeyBody,
      confirmLabel: l10n.delete,
      destructiveIcon: Icons.delete_outline_rounded,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      final updated = await widget.vault.deleteKey(item.id);
      if (!mounted) return;
      setState(() => _keys = updated);
      widget.onChanged?.call();
      showTermxToast(context, l10n.keyDeleted(item.name));
    } catch (_) {
      if (mounted) showTermxToast(context, l10n.saveFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    final keys = _keys;

    return TermxSheetFrame(
      title: l10n.keyVault,
      subtitle: keys != null ? l10n.keyVaultSubtitle(keys.length) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_loadFailed || keys == null)
            TermxListState(
              message: _loadFailed ? l10n.keyVaultLoadFailed : l10n.loading,
              icon: _loadFailed ? Icons.key_off_rounded : null,
              onRetry: _loadFailed ? _load : null,
            )
          else if (keys.isEmpty)
            TermxCard(
              color: palette.sheetGroup,
              padding: TermxSpacing.cardPadding,
              child: Column(
                children: [
                  Icon(Icons.key_rounded, size: 30, color: palette.accent),
                  const SizedBox(height: 10),
                  Text(
                    l10n.keyVaultEmpty,
                    textAlign: TextAlign.center,
                    style: TermxTypography.sub(palette.ink2),
                  ),
                ],
              ),
            )
          else
            TermxSettingsGroup(
              children: [
                for (final item in keys)
                  TermxSettingsRow(
                    label: item.name,
                    subtitle:
                        '${item.keyType} · ${item.encrypted ? l10n.keyEncryptedTag : l10n.keyPlainTag}',
                    leading: Container(
                      width: TermxSizes.compactBtn,
                      height: TermxSizes.compactBtn,
                      decoration: BoxDecoration(
                        color: palette.accentSoft,
                        borderRadius: TermxRadius.brXs,
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.key_outlined,
                        size: TermxSizes.iconSm,
                        color: palette.accent,
                      ),
                    ),
                    onTap: _busy ? null : () => _renameKey(item),
                    trailing: Tooltip(
                      message: l10n.delete,
                      child: TermxPressable(
                        enabled: !_busy,
                        pressedScale: 0.90,
                        child: Material(
                          color: palette.dangerSoft,
                          shape: const CircleBorder(),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: _busy
                                ? null
                                : () {
                                    TermxFeedback.destructive(context);
                                    unawaited(_deleteKey(item));
                                  },
                            child: SizedBox(
                              width: TermxSizes.touchMin,
                              height: TermxSizes.touchMin,
                              child: Icon(
                                Icons.delete_outline_rounded,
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
          if (keys != null && !_loadFailed) ...[
            const SizedBox(height: TermxSpacing.s4),
            TermxPrimaryButton(
              label: l10n.addKey,
              icon: Icons.add_rounded,
              onPressed: _busy ? null : _addKey,
            ),
          ],
        ],
      ),
    );
  }
}

class _AddVaultKeySheet extends StatefulWidget {
  const _AddVaultKeySheet();

  @override
  State<_AddVaultKeySheet> createState() => _AddVaultKeySheetState();
}

class _AddVaultKeySheetState extends State<_AddVaultKeySheet> {
  final _name = TextEditingController();
  final _nameFocus = FocusNode();
  final _pemFocus = FocusNode();
  final _pem = TextEditingController();
  bool _keyValid = false;
  bool _keyEncrypted = false;
  bool _keyTooLong = false;
  String? _nameError;
  String? _keyError;
  int _nameShake = 0;
  int _keyShake = 0;

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    _pemFocus.dispose();
    _pem.dispose();
    super.dispose();
  }

  void _onKeyChanged(String raw) {
    final res = TermxPemKeyField.inspect(raw);
    setState(() {
      _keyError = null;
      _keyValid = res.pem != null;
      _keyEncrypted = res.encrypted;
      _keyTooLong = res.tooLong;
    });
  }

  void _submit() {
    final l10n = context.l10n;
    final name = _name.text.trim();
    final pem = _pem.text.trim().replaceAll('\r\n', '\n');
    final missingName = name.isEmpty;
    final invalidKey = pem.isEmpty || !_keyValid;
    if (missingName || invalidKey) {
      TermxFeedback.destructive(context);
      setState(() {
        _nameError = missingName ? l10n.validateKeyNameEmpty : null;
        _keyError = invalidKey
            ? (_keyTooLong
                  ? l10n.keyTooLong
                  : pem.isEmpty
                  ? l10n.enterKey
                  : l10n.keyInvalid)
            : null;
        if (missingName) _nameShake++;
        if (invalidKey) _keyShake++;
      });
      (missingName ? _nameFocus : _pemFocus).requestFocus();
      return;
    }
    Navigator.pop(context, (name: name, pem: pem));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final raw = _pem.text.trim();
    final String? status = _keyTooLong
        ? l10n.keyTooLong
        : raw.isEmpty
        ? null
        : _keyValid
        ? (_keyEncrypted ? l10n.keyValidEncrypted : l10n.keyValidPlain)
        : l10n.keyInvalid;

    return TermxSheetFrame(
      title: l10n.addKey,
      footer: TermxPrimaryButton(label: l10n.save, onPressed: _submit),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          TermxFormGroup(
            children: [
              TermxShake(
                trigger: _nameShake,
                child: TermxFormField(
                  label: l10n.keyName,
                  controller: _name,
                  focusNode: _nameFocus,
                  nextFocusNode: _pemFocus,
                  hintText: l10n.keyNameHint,
                  errorText: _nameError,
                  autofocus: true,
                  hero: true,
                  onChanged: (_) {
                    if (_nameError != null) setState(() => _nameError = null);
                  },
                ),
              ),
              TermxShake(
                trigger: _keyShake,
                child: TermxPemKeyField(
                  controller: _pem,
                  focusNode: _pemFocus,
                  onChanged: _onKeyChanged,
                  isValid: _keyValid,
                  statusMessage: status,
                  errorMessage: _keyError,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RenameVaultKeySheet extends StatefulWidget {
  const _RenameVaultKeySheet({required this.initialName});

  final String initialName;

  @override
  State<_RenameVaultKeySheet> createState() => _RenameVaultKeySheetState();
}

class _RenameVaultKeySheetState extends State<_RenameVaultKeySheet> {
  late final _name = TextEditingController(text: widget.initialName)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initialName.length,
    );
  String? _error;
  int _shake = 0;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final next = _name.text.trim();
    if (next.isEmpty) {
      TermxFeedback.destructive(context);
      setState(() {
        _error = context.l10n.validateKeyNameEmpty;
        _shake++;
      });
      return;
    }
    Navigator.pop(context, next);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return TermxSheetFrame(
      title: l10n.renameKey,
      footer: TermxPrimaryButton(label: l10n.save, onPressed: _submit),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          TermxFormGroup(
            children: [
              TermxShake(
                trigger: _shake,
                child: TermxFormField(
                  label: l10n.keyName,
                  controller: _name,
                  autofocus: true,
                  hero: true,
                  errorText: _error,
                  textInputAction: TextInputAction.done,
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  onSubmitted: (_) => _submit(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
