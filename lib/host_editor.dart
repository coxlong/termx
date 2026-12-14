import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'host_store.dart';
import 'key_vault.dart';
import 'l10n/termx_l10n.dart';
import 'platform/terminal_platform.dart';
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
    this.forgetFingerprint = false,
  });

  final HostProfile profile;
  final bool saveToList;
  final bool connectAfterSave;
  final String? passwordToSave;
  final String? privateKeyToSave;
  final bool forgetSavedPrivateKey;
  final bool forgetSavedPassword;
  final bool forgetFingerprint;
}

/// Unified sculpted bottom sheet for Add Host, Edit Host, and Quick Connect.
Future<HostEditorResult?> showHostEditorSheet(
  BuildContext context, {
  HostProfile? host,
  bool hasFingerprint = false,
  bool hasMemoryCredentials = false,
  bool hasSavedPrivateKey = false,
  bool hasSavedPassword = false,
  bool defaultUseTmux = false,
  bool quickConnect = false,
  List<StoredKeyProfile> vaultKeys = const [],
}) => showTermxSheet<HostEditorResult>(
  context,
  builder: (_) => HostEditorSheet(
    host: host,
    hasFingerprint: hasFingerprint,
    hasMemoryCredentials: hasMemoryCredentials,
    hasSavedPrivateKey: hasSavedPrivateKey,
    hasSavedPassword: hasSavedPassword,
    defaultUseTmux: defaultUseTmux,
    quickConnect: quickConnect,
    vaultKeys: vaultKeys,
  ),
);

class HostEditorSheet extends StatefulWidget {
  const HostEditorSheet({
    super.key,
    this.host,
    this.hasFingerprint = false,
    this.hasMemoryCredentials = false,
    this.hasSavedPrivateKey = false,
    this.hasSavedPassword = false,
    this.defaultUseTmux = false,
    this.quickConnect = false,
    this.vaultKeys = const [],
  });

  final HostProfile? host;
  final bool hasFingerprint;
  final bool hasMemoryCredentials;
  final bool hasSavedPrivateKey;
  final bool hasSavedPassword;
  final bool defaultUseTmux;
  final bool quickConnect;
  final List<StoredKeyProfile> vaultKeys;

  @override
  State<HostEditorSheet> createState() => _HostEditorSheetState();
}

class _HostEditorSheetState extends State<HostEditorSheet> {
  late final _address = TextEditingController(text: widget.host?.address ?? '');
  late final _name = TextEditingController(text: widget.host?.name ?? '');
  late final _tmuxSession = TextEditingController(
    text: widget.host != null ? widget.host!.effectiveTmuxSession : '',
  );
  final _addressFocus = FocusNode();
  final _nameFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _keyFocus = FocusNode();
  final _tmuxFocus = FocusNode();
  final _password = TextEditingController();
  final _privateKey = TextEditingController();

  late AuthMethod _auth = widget.host?.authMethod ?? AuthMethod.password;
  late bool _useTmux = widget.host?.useTmuxByDefault ?? widget.defaultUseTmux;
  late bool _remoteNotifications = widget.host?.remoteNotifications ?? false;
  late bool _hasSavedKey = widget.hasSavedPrivateKey;
  late bool _hasSavedPassword = widget.hasSavedPassword;
  late bool _showKeyInput = !widget.hasSavedPrivateKey;
  late String? _selectedVaultKeyId = _initialVaultKeyId();
  late bool _useVaultKey =
      _selectedVaultKeyId != null ||
      (widget.host == null && widget.vaultKeys.isNotEmpty);

  String? _initialVaultKeyId() {
    final existingId = widget.host?.keyId;
    if (existingId != null && widget.vaultKeys.any((k) => k.id == existingId)) {
      return existingId;
    }
    return null;
  }

  bool _forgetSavedKey = false;
  bool _forgetSavedPassword = false;
  bool _forgetFingerprint = false;
  bool _obscurePassword = true;
  bool _keyValid = false;
  bool _keyEncrypted = false;
  bool _keyTooLong = false;

  String? _addressError;
  String? _tmuxError;
  String? _keyError;

  int _addressShake = 0;
  int _keyShake = 0;
  int _tmuxShake = 0;

  bool get _isEdit => widget.host != null;
  bool get _isQuick => !_isEdit && widget.quickConnect;

  void _clearMemoryCredentials(bool value) {
    setState(() {
      _forgetSavedKey = value && _auth == AuthMethod.privateKey;
      _forgetSavedPassword = value && _auth == AuthMethod.password;
    });
  }

  void _setRemoteNotifications(bool enabled) {
    setState(() => _remoteNotifications = enabled);
    if (enabled) TerminalPlatform.requestNotificationPermission();
  }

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
    final usingVaultKey =
        _auth == AuthMethod.privateKey &&
        widget.vaultKeys.isNotEmpty &&
        _useVaultKey;
    final badKey =
        _auth == AuthMethod.privateKey &&
        !usingVaultKey &&
        (_showKeyInput || _targetChanged) &&
        pem.isNotEmpty &&
        !_keyValid;

    if (parsed == null || tmuxErr != null || badKey) {
      TermxFeedback.destructive(context);
      setState(() {
        _addressError = parsed == null ? l10n.quickConnectInvalid : null;
        _tmuxError = tmuxErr;
        _keyError = badKey
            ? (_keyTooLong ? l10n.keyTooLong : l10n.keyIncompleteToast)
            : null;
        if (parsed == null) _addressShake++;
        if (badKey) _keyShake++;
        if (tmuxErr != null) _tmuxShake++;
      });
      (parsed == null
              ? _addressFocus
              : badKey
              ? _keyFocus
              : _tmuxFocus)
          .requestFocus();
      return;
    }

    final save = !_isQuick;
    final id = _isEdit
        ? widget.host!.id
        : (save ? HostProfile.newId() : 'quick-${HostProfile.newId()}');
    final trimmedName = _name.text.trim();
    final resolvedVaultKeyId = usingVaultKey
        ? (_selectedVaultKeyId ?? widget.vaultKeys.first.id)
        : null;
    final profile = HostProfile(
      id: id,
      name: trimmedName.isEmpty ? parsed.host : trimmedName,
      host: parsed.host,
      port: parsed.port ?? 22,
      username: parsed.username,
      authMethod: _auth,
      useTmuxByDefault: _useTmux,
      defaultTmuxSession: tmuxName.isEmpty ? 'termx' : tmuxName,
      pinned: widget.host?.pinned ?? false,
      lastConnectedAt: widget.host?.lastConnectedAt,
      note: widget.host?.note,
      keyId: resolvedVaultKeyId,
      remoteNotifications: _remoteNotifications,
    );

    final pwd = _password.text;
    Navigator.pop(
      context,
      HostEditorResult(
        profile: profile,
        saveToList: save,
        connectAfterSave: _isQuick,
        passwordToSave: _auth == AuthMethod.password && pwd.isNotEmpty
            ? pwd
            : null,
        privateKeyToSave:
            _auth == AuthMethod.privateKey &&
                !usingVaultKey &&
                (_showKeyInput || _targetChanged) &&
                pem.isNotEmpty
            ? pem
            : null,
        forgetSavedPrivateKey: _forgetSavedKey,
        forgetSavedPassword: _forgetSavedPassword,
        forgetFingerprint: _forgetFingerprint && !_targetChanged,
      ),
    );
  }

  @override
  void dispose() {
    _address.dispose();
    _name.dispose();
    _tmuxSession.dispose();
    _addressFocus.dispose();
    _nameFocus.dispose();
    _passwordFocus.dispose();
    _keyFocus.dispose();
    _tmuxFocus.dispose();
    _password.dispose();
    _privateKey.dispose();
    super.dispose();
  }

  Widget _choice<T>({
    required String label,
    required T value,
    required List<(T, String)> options,
    required ValueChanged<T> onChanged,
  }) {
    final palette = TermxPalette.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final scale = scaler.scale(13) / 13;
    final width = (context.l10n.isEnglish ? 170 : 146) * scale + 6;
    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked =
            constraints.maxWidth <
            width + (context.l10n.isEnglish ? 98 : 78) * scale;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(label, style: TermxTypography.body(palette.ink)),
              TermxPillSegmentedControl<T>(
                width: stacked ? constraints.maxWidth : width,
                value: value,
                options: options,
                onChanged: onChanged,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _savedCredentials({
    required String label,
    required VoidCallback onReplace,
    required VoidCallback onRemove,
  }) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    return Wrap(
      key: ValueKey(label),
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(label, style: TermxTypography.body(palette.ink)),
        ),
        Wrap(
          children: [
            TextButton(
              onPressed: onReplace,
              style: TextButton.styleFrom(foregroundColor: palette.ink2),
              child: Text(l10n.replace),
            ),
            TextButton(
              onPressed: onRemove,
              style: TextButton.styleFrom(foregroundColor: palette.danger),
              child: Text(l10n.remove),
            ),
          ],
        ),
      ],
    );
  }

  // Animate only when inserting/removing the field. Validation must immediately
  // contribute its full height to the sheet's scroll extent.
  static Widget _expandField(Widget child, Animation<double> animation) =>
      SizeTransition(sizeFactor: animation, child: child);

  void _setTmux(bool value) {
    setState(() {
      _useTmux = value;
      _tmuxError = null;
    });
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
    final canClear =
        widget.hasMemoryCredentials &&
        !widget.hasSavedPassword &&
        !widget.hasSavedPrivateKey &&
        widget.host?.keyId == null;
    final effectiveHasSavedKey =
        _hasSavedKey && !_forgetSavedKey && !targetChanged;
    final effectiveHasSavedPassword =
        _hasSavedPassword && !_forgetSavedPassword && !targetChanged;
    final showKeyBanner = effectiveHasSavedKey && !_showKeyInput;
    final passwordToggle = TermxSecretToggle(
      obscured: _obscurePassword,
      onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
    );
    final hasVaultKeys = widget.vaultKeys.isNotEmpty;
    final usingVaultKey =
        _auth == AuthMethod.privateKey && hasVaultKeys && _useVaultKey;
    final linkedVaultKeyMissing =
        _auth == AuthMethod.privateKey &&
        widget.host?.keyId != null &&
        _selectedVaultKeyId == null &&
        !usingVaultKey;

    final afterName = _auth == AuthMethod.password && !effectiveHasSavedPassword
        ? _passwordFocus
        : _auth == AuthMethod.privateKey && !usingVaultKey && !showKeyBanner
        ? _keyFocus
        : _useTmux
        ? _tmuxFocus
        : null;
    final hasNextAfterName = afterName != null;
    final Widget authBody;
    if (_auth == AuthMethod.password && effectiveHasSavedPassword) {
      authBody = _savedCredentials(
        label: l10n.savedPasswordBanner,
        onReplace: () => setState(() => _hasSavedPassword = false),
        onRemove: () => setState(() {
          _forgetSavedPassword = true;
          _hasSavedPassword = false;
        }),
      );
    } else if (_auth == AuthMethod.password) {
      authBody = TermxFormField(
        key: const ValueKey('pw-input'),
        label: l10n.authPassword,
        controller: _password,
        focusNode: _passwordFocus,
        nextFocusNode: _useTmux ? _tmuxFocus : null,
        showLabel: false,
        sensitive: true,
        hintText:
            widget.hasSavedPassword && !_forgetSavedPassword && !targetChanged
            ? l10n.passwordSavedHint
            : l10n.passwordOptionalHint,
        obscureText: _obscurePassword,
        trailing: passwordToggle,
        textInputAction: _useTmux ? TextInputAction.next : TextInputAction.done,
        onSubmitted: _useTmux ? null : (_) => _submit(),
      );
    } else if (usingVaultKey) {
      final activeId = _selectedVaultKeyId ?? widget.vaultKeys.first.id;
      authBody = Padding(
        key: const ValueKey('vault-key-picker'),
        padding: const EdgeInsets.only(bottom: 7),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: TermxSpacing.s15,
              runSpacing: TermxSpacing.s15,
              children: [
                for (final key in widget.vaultKeys)
                  _VaultKeyChip(
                    profile: key,
                    selected: activeId == key.id,
                    onTap: () {
                      TermxFeedback.selection(context);
                      setState(() => _selectedVaultKeyId = key.id);
                    },
                  ),
              ],
            ),
          ],
        ),
      );
    } else if (showKeyBanner) {
      authBody = _savedCredentials(
        label: l10n.savedKeyBanner,
        onReplace: () => setState(() => _showKeyInput = true),
        onRemove: () => setState(() {
          _forgetSavedKey = true;
          _hasSavedKey = false;
          _showKeyInput = true;
        }),
      );
    } else {
      authBody = Column(
        key: const ValueKey('key-input'),
        mainAxisSize: MainAxisSize.min,
        children: [
          TermxShake(
            trigger: _keyShake,
            child: TermxPemKeyField(
              label: "PEM / OpenSSH",
              controller: _privateKey,
              focusNode: _keyFocus,
              onChanged: _onKeyChanged,
              isValid: _keyValid,
              statusMessage: keyStatus,
              errorMessage: _keyError,
            ),
          ),
        ],
      );
    }

    return TermxSheetFrame(
      title: title,
      footer: TermxPrimaryButton(
        label: _isQuick ? l10n.connectNow : l10n.saveHost,
        onPressed: _submit,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          TermxFormGroup(
            children: [
              TermxShake(
                trigger: _addressShake,
                child: TermxFormField(
                  label: l10n.quickConnectAddress,
                  controller: _address,
                  focusNode: _addressFocus,
                  nextFocusNode: _isQuick ? afterName : _nameFocus,
                  hintText: 'user@host:22',
                  errorText: _addressError,
                  mono: true,
                  hero: true,
                  autofocus: !_isEdit,
                  keyboardType: TextInputType.url,
                  textInputAction: (!_isQuick || hasNextAfterName)
                      ? TextInputAction.next
                      : TextInputAction.done,
                  onChanged: (_) {
                    if (_addressError != null || _isEdit) {
                      setState(() {
                        _addressError = null;
                        final previous = widget.host;
                        final next = parseSshTarget(_address.text);
                        if (previous != null &&
                            (next?.host != previous.host ||
                                next?.username != previous.username ||
                                (next?.port ?? 22) != previous.port)) {
                          _remoteNotifications = false;
                        }
                      });
                    }
                  },
                  onSubmitted: (!_isQuick || hasNextAfterName)
                      ? null
                      : (_) => _submit(),
                ),
              ),
              if (!_isQuick)
                TermxFormField(
                  label: l10n.fieldName,
                  controller: _name,
                  focusNode: _nameFocus,
                  nextFocusNode: afterName,
                  hintText: l10n.fieldOptional,
                  textInputAction: hasNextAfterName
                      ? TextInputAction.next
                      : TextInputAction.done,
                  onSubmitted: hasNextAfterName ? null : (_) => _submit(),
                ),
            ],
          ),
          Divider(height: 16, thickness: 0.75, color: palette.hairline),
          TermxFormGroup(
            children: [
              _choice<AuthMethod>(
                label: l10n.authMethod,
                value: _auth,
                options: [
                  (AuthMethod.password, l10n.authPassword),
                  (AuthMethod.privateKey, l10n.authPrivateKey),
                ],
                onChanged: (v) => setState(() {
                  _auth = v;
                  _obscurePassword = true;
                  _keyError = null;
                  if (v == AuthMethod.privateKey &&
                      hasVaultKeys &&
                      _useVaultKey) {
                    _selectedVaultKeyId ??= widget.vaultKeys.first.id;
                  }
                }),
              ),
              if (_auth == AuthMethod.privateKey && hasVaultKeys)
                _choice<bool>(
                  label: l10n.selectVaultKey,
                  value: usingVaultKey,
                  options: [
                    (true, l10n.keySourceVault),
                    (false, l10n.keySourceCustom),
                  ],
                  onChanged: (v) => setState(() {
                    _useVaultKey = v;
                    if (v) _selectedVaultKeyId ??= widget.vaultKeys.first.id;
                  }),
                ),
              TermxAnimatedReveal(
                visible: linkedVaultKeyMissing,
                showTopDivider: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 0,
                    vertical: TermxSpacing.s25,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        size: TermxSizes.iconSm,
                        color: palette.warn,
                      ),
                      const SizedBox(width: TermxSpacing.s2),
                      Expanded(
                        child: Text(
                          l10n.vaultKeyMissing,
                          style: TermxTypography.caption(
                            palette.warn,
                            weight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              TermxAnimatedReveal(
                visible:
                    _isEdit &&
                    targetChanged &&
                    (_hasSavedKey || _hasSavedPassword),
                showTopDivider: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 0,
                    vertical: TermxSpacing.s25,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: TermxSizes.iconSm,
                        color: palette.warn,
                      ),
                      const SizedBox(width: TermxSpacing.s2),
                      Expanded(
                        child: Text(
                          l10n.targetChangedCredNotice,
                          style: TermxTypography.caption(
                            palette.warn,
                            weight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              AnimatedSwitcher(
                duration: TermxMotion.of(context, TermxMotion.fast),
                switchInCurve: TermxMotion.ease,
                switchOutCurve: TermxMotion.ease,
                child: authBody,
              ),
            ],
          ),
          Divider(height: 16, thickness: 0.75, color: palette.hairline),
          TermxFormGroup(
            children: [
              if (defaultTargetPlatform == TargetPlatform.android)
                TermxSettingsRow(
                  inForm: true,
                  label: l10n.remoteTaskNotifications,
                  subtitle: l10n.remoteTaskNotificationsHint,
                  onTap: () => _setRemoteNotifications(!_remoteNotifications),
                  trailing: TermxSpringSwitch(
                    value: _remoteNotifications,
                    onChanged: _setRemoteNotifications,
                  ),
                ),
              TermxSettingsRow(
                inForm: true,
                label: l10n.defaultTmux,
                onTap: () {
                  TermxFeedback.selection(context);
                  _setTmux(!_useTmux);
                },
                trailing: TermxSpringSwitch(
                  value: _useTmux,
                  onChanged: _setTmux,
                ),
              ),
              AnimatedSwitcher(
                duration: TermxMotion.of(context, TermxMotion.med),
                transitionBuilder: _expandField,
                child: !_useTmux
                    ? null
                    : TermxShake(
                        trigger: _tmuxShake,
                        child: TermxFormField(
                          label: _isQuick
                              ? l10n.quickSessionName
                              : l10n.defaultTmuxSession,
                          controller: _tmuxSession,
                          focusNode: _tmuxFocus,
                          hintText: 'termx',
                          errorText: _tmuxError,
                          mono: true,
                          textInputAction: TextInputAction.done,
                          onChanged: (_) {
                            if (_tmuxError != null) {
                              setState(() => _tmuxError = null);
                            }
                          },
                          onSubmitted: (_) => _submit(),
                        ),
                      ),
              ),
            ],
          ),
          if (_isEdit &&
              !targetChanged &&
              (widget.hasFingerprint || canClear)) ...[
            const SizedBox(height: TermxSpacing.stackGap),
            TermxFormGroup(
              header: l10n.security,
              children: [
                if (canClear)
                  TermxSettingsRow(
                    inForm: true,
                    label: _auth == AuthMethod.password
                        ? l10n.hostActionForgetPassword
                        : l10n.hostActionForgetKey,
                    leading: const Icon(Icons.lock_reset_rounded, size: 18),
                    onTap: () => _clearMemoryCredentials(
                      !(_forgetSavedKey || _forgetSavedPassword),
                    ),
                    trailing: TermxSpringSwitch(
                      value: _forgetSavedKey || _forgetSavedPassword,
                      onChanged: _clearMemoryCredentials,
                    ),
                  ),
                if (widget.hasFingerprint)
                  TermxSettingsRow(
                    inForm: true,
                    label: l10n.hostActionForgetFingerprint,
                    subtitle: l10n.forgetFingerprintDisconnects,
                    leading: const Icon(Icons.fingerprint_rounded, size: 18),
                    onTap: () => setState(
                      () => _forgetFingerprint = !_forgetFingerprint,
                    ),
                    trailing: TermxSpringSwitch(
                      value: _forgetFingerprint,
                      onChanged: (value) =>
                          setState(() => _forgetFingerprint = value),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _VaultKeyChip extends StatelessWidget {
  const _VaultKeyChip({
    required this.profile,
    required this.selected,
    required this.onTap,
  });

  final StoredKeyProfile profile;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return Semantics(
      selected: selected,
      button: true,
      child: Tooltip(
        message: profile.name,
        child: Material(
          color: selected ? palette.btnPrimaryBg : palette.cardIdle,
          borderRadius: BorderRadius.circular(11),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      selected ? Icons.check_rounded : Icons.key_rounded,
                      size: 16,
                      color: selected ? palette.btnPrimaryInk : palette.ink2,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        profile.name,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TermxTypography.sub(
                          selected ? palette.btnPrimaryInk : palette.ink,
                          weight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
