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
    this.forgetSavedPassword = false,
  });

  final HostProfile profile;
  final bool saveToList;
  final bool connectAfterSave;
  final String? passwordToSave;
  final String? privateKeyToSave;
  final bool forgetSavedPrivateKey;
  final bool forgetSavedPassword;
}

/// Unified sculpted bottom sheet for Add Host, Edit Host, and Quick Connect.
Future<HostEditorResult?> showHostEditorSheet(
  BuildContext context, {
  HostProfile? host,
  bool hasSavedPrivateKey = false,
  bool hasSavedPassword = false,
  bool defaultUseTmux = true,
  bool quickConnect = false,
}) => showTermxSheet<HostEditorResult>(
  context,
  builder: (_) => HostEditorSheet(
    host: host,
    hasSavedPrivateKey: hasSavedPrivateKey,
    hasSavedPassword: hasSavedPassword,
    defaultUseTmux: defaultUseTmux,
    quickConnect: quickConnect,
  ),
);

class HostEditorSheet extends StatefulWidget {
  const HostEditorSheet({
    super.key,
    this.host,
    this.hasSavedPrivateKey = false,
    this.hasSavedPassword = false,
    this.defaultUseTmux = true,
    this.quickConnect = false,
  });

  final HostProfile? host;
  final bool hasSavedPrivateKey;
  final bool hasSavedPassword;
  final bool defaultUseTmux;
  final bool quickConnect;

  @override
  State<HostEditorSheet> createState() => _HostEditorSheetState();
}

class _HostEditorSheetState extends State<HostEditorSheet> {
  late final _address = TextEditingController(text: widget.host?.address ?? '');
  late final _name = TextEditingController(text: widget.host?.name ?? '');
  late final _tmuxSession = TextEditingController(
    text: widget.host != null ? widget.host!.effectiveTmuxSession : '',
  );
  final _password = TextEditingController();
  final _privateKey = TextEditingController();

  late AuthMethod _auth = widget.host?.authMethod ?? AuthMethod.password;
  late bool _useTmux = widget.host?.useTmuxByDefault ?? widget.defaultUseTmux;
  late bool _pinned = widget.host?.pinned ?? false;
  late bool _hasSavedKey = widget.hasSavedPrivateKey;
  late bool _hasSavedPassword = widget.hasSavedPassword;
  late bool _showKeyInput = !widget.hasSavedPrivateKey;

  bool _forgetSavedKey = false;
  bool _forgetSavedPassword = false;
  bool _obscurePassword = true;
  bool _keyValid = false;
  bool _keyEncrypted = false;
  bool _keyTooLong = false;

  String? _addressError;
  String? _tmuxError;
  String? _keyError;

  bool get _isEdit => widget.host != null;
  bool get _isQuick => !_isEdit && widget.quickConnect;

  bool get _targetChanged {
    final prev = widget.host;
    if (prev == null) return false;
    final parsed = parseSshTarget(_address.text);
    if (parsed == null) return true;
    return parsed.username != prev.username ||
        parsed.host != prev.host ||
        (parsed.port ?? 22) != prev.port ||
        _auth != prev.authMethod;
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
    final parsed = parseSshTarget(_address.text);
    final tmuxName = _tmuxSession.text.trim();
    final tmuxErr = _useTmux
        ? validateTmuxSessionName(tmuxName, l10n: l10n)
        : null;
    final pem = _privateKey.text.trim().replaceAll('\r\n', '\n');
    final badKey =
        _auth == AuthMethod.privateKey &&
        (_showKeyInput || _targetChanged) &&
        pem.isNotEmpty &&
        !_keyValid;

    if (parsed == null || tmuxErr != null || badKey) {
      setState(() {
        _addressError = parsed == null ? l10n.quickConnectInvalid : null;
        _tmuxError = tmuxErr;
        _keyError = badKey
            ? (_keyTooLong ? l10n.keyTooLong : l10n.keyIncompleteToast)
            : null;
      });
      return;
    }

    final save = !_isQuick;
    final id = _isEdit
        ? widget.host!.id
        : (save ? HostProfile.newId() : 'quick-${HostProfile.newId()}');
    final trimmedName = _name.text.trim();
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
      note: widget.host?.note,
    );

    final pwd = _password.text;
    Navigator.pop(
      context,
      HostEditorResult(
        profile: profile,
        saveToList: save,
        connectAfterSave: _isQuick,
        passwordToSave:
            _auth == AuthMethod.password && pwd.isNotEmpty ? pwd : null,
        privateKeyToSave:
            _auth == AuthMethod.privateKey &&
                (_showKeyInput || _targetChanged) &&
                pem.isNotEmpty
            ? pem
            : null,
        forgetSavedPrivateKey: _forgetSavedKey,
        forgetSavedPassword: _forgetSavedPassword,
      ),
    );
  }

  @override
  void dispose() {
    _address.dispose();
    _name.dispose();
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
        : (_isQuick ? l10n.quickConnect : l10n.addHost);

    final rawKey = _privateKey.text.trim();
    final String? keyStatus = _keyTooLong
        ? l10n.keyTooLong
        : rawKey.isEmpty
        ? null
        : _keyValid
        ? (_keyEncrypted ? l10n.keyValidEncrypted : l10n.keyValidPlain)
        : l10n.keyInvalid;

    final targetChanged = _targetChanged;
    final effectiveHasSavedKey =
        _hasSavedKey && !_forgetSavedKey && !targetChanged;
    final effectiveHasSavedPassword =
        _hasSavedPassword && !_forgetSavedPassword && !targetChanged;
    final showKeyBanner = effectiveHasSavedKey && !_showKeyInput;
    final hasNextAfterName =
        _auth == AuthMethod.password || !showKeyBanner || _useTmux;

    final passwordToggle = Tooltip(
      message: _obscurePassword ? l10n.showPassword : l10n.hidePassword,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => setState(() => _obscurePassword = !_obscurePassword),
          child: SizedBox(
            width: TermxSizes.touchMin,
            height: TermxSizes.touchMin,
            child: Icon(
              _obscurePassword
                  ? Icons.visibility_rounded
                  : Icons.visibility_off_rounded,
              size: TermxSizes.iconSm,
              color: palette.ink3,
            ),
          ),
        ),
      ),
    );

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
                labelMinWidth: 56,
                controller: _address,
                hintText: 'user@host:22',
                errorText: _addressError,
                mono: true,
                autofocus: !_isEdit,
                keyboardType: TextInputType.url,
                textInputAction: (!_isQuick || hasNextAfterName)
                    ? TextInputAction.next
                    : TextInputAction.done,
                onChanged: (_) => setState(() {
                  _addressError = null;
                }),
                onSubmitted: (!_isQuick || hasNextAfterName)
                    ? null
                    : (_) => _submit(),
              ),
              if (!_isQuick)
                TermxInlineInputRow(
                  label: l10n.fieldName,
                  labelMinWidth: 56,
                  controller: _name,
                  hintText: l10n.fieldOptional,
                  textInputAction: hasNextAfterName
                      ? TextInputAction.next
                      : TextInputAction.done,
                  onSubmitted: hasNextAfterName ? null : (_) => _submit(),
                ),
              if (_isEdit)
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
          TermxSettingsGroup(
            children: [
              TermxSettingsRow(
                label: l10n.authMethod,
                trailing: TermxPillSegmentedControl<AuthMethod>(
                  width: TermxSizes.segCompactW,
                  value: _auth,
                  options: [
                    (AuthMethod.password, l10n.authPassword),
                    (AuthMethod.privateKey, l10n.authPrivateKey),
                  ],
                  onChanged: (v) => setState(() {
                    _auth = v;
                    _keyError = null;
                  }),
                ),
              ),
              if (_isEdit &&
                  targetChanged &&
                  (_hasSavedKey || _hasSavedPassword))
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    TermxSpacing.cardP,
                    TermxSpacing.s2,
                    TermxSpacing.cardP,
                    TermxSpacing.s1,
                  ),
                  child: Text(
                    l10n.targetChangedCredNotice,
                    style: TermxTypography.caption(palette.warn),
                  ),
                ),
              if (_auth == AuthMethod.password && effectiveHasSavedPassword)
                TermxSettingsRow(
                  label: l10n.savedPasswordBanner,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Material(
                        color: palette.accentSoft,
                        borderRadius: TermxRadius.brPill,
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => setState(() {
                            _hasSavedPassword = false;
                          }),
                          child: Container(
                            height: TermxSizes.compactBtn,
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
                      const SizedBox(width: TermxSpacing.s2),
                      Material(
                        color: palette.dangerSoft,
                        borderRadius: TermxRadius.brPill,
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => setState(() {
                            _forgetSavedPassword = true;
                            _hasSavedPassword = false;
                          }),
                          child: Container(
                            height: TermxSizes.compactBtn,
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
              else if (_auth == AuthMethod.password)
                TermxInlineInputRow(
                  label: l10n.authPassword,
                  labelMinWidth: 56,
                  controller: _password,
                  hintText: l10n.passwordOptionalHint,
                  obscureText: _obscurePassword,
                  trailing: passwordToggle,
                  textInputAction: _useTmux
                      ? TextInputAction.next
                      : TextInputAction.done,
                  onSubmitted: _useTmux ? null : (_) => _submit(),
                )
              else if (showKeyBanner)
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
                            height: TermxSizes.compactBtn,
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
                      const SizedBox(width: TermxSpacing.s2),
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
                            height: TermxSizes.compactBtn,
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
                  label: _isQuick
                      ? l10n.quickSessionName
                      : l10n.defaultTmuxSession,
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
            ],
          ),
          const SizedBox(height: TermxSpacing.stackGap),
          TermxPrimaryButton(
            label: _isQuick ? l10n.connectNow : l10n.saveHost,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}
