import 'package:material_ui/material_ui.dart';

import 'host_store.dart';
import 'l10n/termx_l10n.dart';
import 'theme/termx_theme.dart';
import 'ui/common_widgets.dart';

class HostEditorResult {
  const HostEditorResult({
    required this.profile,
    this.saveToList = true,
    this.connectAfterSave = false,
    this.passwordToSave,
    this.privateKeyToSave,
    this.forgetSavedPrivateKey = false,
  });

  final HostProfile profile;
  final bool saveToList;
  final bool connectAfterSave;
  final String? passwordToSave;
  final String? privateKeyToSave;
  final bool forgetSavedPrivateKey;
}

/// Unified sculpted bottom sheet for New Connection, Quick Connect, and Edit Host.
Future<HostEditorResult?> showHostEditorSheet(
  BuildContext context, {
  HostProfile? host,
  bool hasSavedPrivateKey = false,
  bool hasSavedPassword = false,
  bool defaultUseTmux = true,
  bool initialSaveToList = true,
}) => showTermxSheet<HostEditorResult>(
  context,
  builder: (_) => HostEditorSheet(
    host: host,
    hasSavedPrivateKey: hasSavedPrivateKey,
    hasSavedPassword: hasSavedPassword,
    defaultUseTmux: defaultUseTmux,
    initialSaveToList: initialSaveToList,
  ),
);

class HostEditorSheet extends StatefulWidget {
  const HostEditorSheet({
    super.key,
    this.host,
    this.hasSavedPrivateKey = false,
    this.hasSavedPassword = false,
    this.defaultUseTmux = true,
    this.initialSaveToList = true,
  });

  final HostProfile? host;
  final bool hasSavedPrivateKey;
  final bool hasSavedPassword;
  final bool defaultUseTmux;
  final bool initialSaveToList;

  @override
  State<HostEditorSheet> createState() => _HostEditorSheetState();
}

class _HostEditorSheetState extends State<HostEditorSheet> {
  late final _address = TextEditingController(text: widget.host?.address ?? '');
  late final _name = TextEditingController(text: widget.host?.name ?? '');
  late final _note = TextEditingController(text: widget.host?.note ?? '');
  late final _tmuxSession = TextEditingController(
    text: widget.host?.effectiveTmuxSession ?? 'termx',
  );
  final _password = TextEditingController();
  final _privateKey = TextEditingController();

  late AuthMethod _auth = widget.host?.authMethod ?? AuthMethod.password;
  late bool _useTmux = widget.host?.useTmuxByDefault ?? widget.defaultUseTmux;
  late bool _saveToList = widget.initialSaveToList;
  late bool _pinned = widget.host?.pinned ?? false;
  late bool _hasSavedKey = widget.hasSavedPrivateKey;
  late bool _showKeyInput = !widget.hasSavedPrivateKey;

  bool _forgetSavedKey = false;
  bool _keyValid = false;
  bool _keyEncrypted = false;
  bool _keyTooLong = false;

  String? _addressError;
  String? _tmuxError;
  String? _keyError;

  bool get _isEdit => widget.host != null;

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
    final parsed = parseSshTarget(_address.text);
    final tmuxName = _tmuxSession.text.trim();
    final tmuxErr = _useTmux
        ? validateTmuxSessionName(tmuxName, l10n: l10n)
        : null;
    final pem = _privateKey.text.trim().replaceAll('\r\n', '\n');
    final badKey =
        _auth == AuthMethod.privateKey &&
        _showKeyInput &&
        pem.isNotEmpty &&
        !_keyValid;

    if (parsed == null || tmuxErr != null || badKey) {
      setState(() {
        _addressError = parsed == null ? l10n.quickConnectInvalid : null;
        _tmuxError = tmuxErr;
        _keyError = badKey ? l10n.keyIncompleteToast : null;
      });
      return;
    }

    final save = _isEdit || _saveToList;
    final id = _isEdit
        ? widget.host!.id
        : (save ? HostProfile.newId() : 'quick-${HostProfile.newId()}');
    final trimmedName = _name.text.trim();
    final trimmedNote = _note.text.trim();
    final profile = HostProfile(
      id: id,
      name: trimmedName.isEmpty ? parsed.host : trimmedName,
      host: parsed.host,
      port: parsed.port ?? 22,
      username: parsed.username,
      authMethod: _auth,
      useTmuxByDefault: _useTmux,
      defaultTmuxSession: tmuxName.isEmpty ? 'termx' : tmuxName,
      pinned: _pinned,
      lastConnectedAt: widget.host?.lastConnectedAt,
      note: trimmedNote.isEmpty ? null : trimmedNote,
    );

    final pwd = _password.text;
    Navigator.pop(
      context,
      HostEditorResult(
        profile: profile,
        saveToList: save,
        connectAfterSave: !_isEdit,
        passwordToSave:
            _auth == AuthMethod.password && pwd.isNotEmpty ? pwd : null,
        privateKeyToSave:
            _auth == AuthMethod.privateKey && _showKeyInput && pem.isNotEmpty
            ? pem
            : null,
        forgetSavedPrivateKey: _forgetSavedKey,
      ),
    );
  }

  @override
  void dispose() {
    _address.dispose();
    _name.dispose();
    _note.dispose();
    _tmuxSession.dispose();
    _password.dispose();
    _privateKey.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    final title = _isEdit
        ? l10n.editHost
        : (_saveToList ? l10n.newConnection : l10n.quickConnect);

    final rawKey = _privateKey.text.trim();
    final String? keyStatus = _keyTooLong
        ? l10n.keyTooLong
        : rawKey.isEmpty
        ? null
        : _keyValid
        ? (_keyEncrypted ? l10n.keyValidEncrypted : l10n.keyValidPlain)
        : l10n.keyInvalid;

    return TermxSheetFrame(
      title: title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          TermxSettingsGroup(
            children: [
              TermxInlineInputRow(
                label: l10n.quickConnectAddress,
                controller: _address,
                hintText: 'root@10.0.0.1:22',
                errorText: _addressError,
                mono: true,
                autofocus: !_isEdit,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.next,
                onChanged: (_) {
                  if (_addressError != null) {
                    setState(() => _addressError = null);
                  }
                },
              ),
              TermxInlineInputRow(
                label: l10n.fieldName,
                controller: _name,
                hintText: l10n.fieldOptional,
                textInputAction: TextInputAction.next,
              ),
              TermxInlineInputRow(
                label: l10n.fieldNote,
                controller: _note,
                hintText: l10n.fieldOptional,
                textInputAction: TextInputAction.next,
              ),
            ],
          ),
          const SizedBox(height: TermxSpacing.stackGap),
          TermxSettingsGroup(
            children: [
              TermxSettingsRow(
                label: l10n.authMethod,
                trailing: TermxPillSegmentedControl<AuthMethod>(
                  width: TermxSizes.segCompactW,
                  value: _auth,
                  options: [
                    (AuthMethod.password, l10n.authPassword, null),
                    (AuthMethod.privateKey, l10n.authPrivateKey, null),
                  ],
                  onChanged: (v) => setState(() {
                    _auth = v;
                    _keyError = null;
                  }),
                ),
              ),
              if (_auth == AuthMethod.password)
                TermxInlineInputRow(
                  label: l10n.authPassword,
                  controller: _password,
                  hintText: widget.hasSavedPassword
                      ? l10n.passwordSavedHint
                      : l10n.passwordOptionalHint,
                  obscureText: true,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submit(),
                )
              else if (_hasSavedKey && !_forgetSavedKey && !_showKeyInput)
                TermxSettingsRow(
                  label: l10n.savedKeyBanner,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Material(
                        color: palette.accentSoft,
                        borderRadius: TermxRadius.brPill,
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => setState(() => _showKeyInput = true),
                          child: Container(
                            height: TermxSizes.chip,
                            padding: const EdgeInsets.symmetric(
                              horizontal: TermxSpacing.s3,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              l10n.replace,
                              style: TermxTypography.sub(
                                palette.accent,
                                weight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: TermxSpacing.s15),
                      Material(
                        color: palette.dangerSoft,
                        borderRadius: TermxRadius.brPill,
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => setState(() {
                            _forgetSavedKey = true;
                            _hasSavedKey = false;
                            _showKeyInput = true;
                          }),
                          child: Container(
                            height: TermxSizes.chip,
                            padding: const EdgeInsets.symmetric(
                              horizontal: TermxSpacing.s3,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              l10n.remove,
                              style: TermxTypography.sub(
                                palette.danger,
                                weight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else
                TermxPemKeyField(
                  controller: _privateKey,
                  onChanged: _onKeyChanged,
                  isValid: _keyValid,
                  statusMessage: keyStatus,
                  errorMessage: _keyError,
                ),
            ],
          ),
          const SizedBox(height: TermxSpacing.stackGap),
          TermxSettingsGroup(
            children: [
              TermxSettingsRow(
                label: l10n.defaultTmux,
                onTap: () => setState(() => _useTmux = !_useTmux),
                trailing: TermxSpringSwitch(
                  value: _useTmux,
                  onChanged: (v) => setState(() => _useTmux = v),
                ),
              ),
              if (_useTmux)
                TermxInlineInputRow(
                  label: l10n.defaultTmuxSession,
                  controller: _tmuxSession,
                  hintText: 'termx',
                  errorText: _tmuxError,
                  mono: true,
                  textInputAction: TextInputAction.done,
                  onChanged: (_) {
                    if (_tmuxError != null) setState(() => _tmuxError = null);
                  },
                  onSubmitted: (_) => _submit(),
                ),
              if (!_isEdit)
                TermxSettingsRow(
                  label: l10n.saveToHostList,
                  onTap: () => setState(() => _saveToList = !_saveToList),
                  trailing: TermxSpringSwitch(
                    value: _saveToList,
                    onChanged: (v) => setState(() => _saveToList = v),
                  ),
                )
              else
                TermxSettingsRow(
                  label: l10n.pinHost,
                  onTap: () => setState(() => _pinned = !_pinned),
                  trailing: TermxSpringSwitch(
                    value: _pinned,
                    onChanged: (v) => setState(() => _pinned = v),
                  ),
                ),
            ],
          ),
          const SizedBox(height: TermxSpacing.stackGap),
          TermxPrimaryButton(
            label: _isEdit ? l10n.saveHost : l10n.connectNow,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}
