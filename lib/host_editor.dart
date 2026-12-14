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
    _password.dispose();
    _privateKey.dispose();
    super.dispose();
  }

  Widget _buildSavedCredActions({
    required TermxPalette palette,
    required TermxL10n l10n,
    required VoidCallback onReplace,
    required VoidCallback onRemove,
  }) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      TermxPressable(
        pressedScale: 0.93,
        child: Material(
          color: palette.chipBg,
          borderRadius: TermxRadius.brPill,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              TermxFeedback.tap(context);
              onReplace();
            },
            child: Container(
              height: TermxSizes.chip,
              padding: const EdgeInsets.symmetric(horizontal: TermxSpacing.s3),
              alignment: Alignment.center,
              child: Text(
                l10n.replace,
                style: TermxTypography.caption(
                  palette.ink2,
                  weight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(width: TermxSpacing.s2),
      TermxPressable(
        pressedScale: 0.93,
        child: Material(
          color: palette.dangerSoft,
          borderRadius: TermxRadius.brPill,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              TermxFeedback.destructive(context);
              onRemove();
            },
            child: Container(
              height: TermxSizes.chip,
              padding: const EdgeInsets.symmetric(horizontal: TermxSpacing.s3),
              alignment: Alignment.center,
              child: Text(
                l10n.remove,
                style: TermxTypography.caption(
                  palette.danger,
                  weight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );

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
    final hasNextAfterName =
        _auth == AuthMethod.password || !showKeyBanner || _useTmux;

    final passwordToggle = Tooltip(
      message: _obscurePassword ? l10n.showPassword : l10n.hidePassword,
      child: TermxPressable(
        pressedScale: 0.90,
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              TermxFeedback.selection(context);
              setState(() => _obscurePassword = !_obscurePassword);
            },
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
      ),
    );

    final hasVaultKeys = widget.vaultKeys.isNotEmpty;
    final usingVaultKey =
        _auth == AuthMethod.privateKey && hasVaultKeys && _useVaultKey;
    final linkedVaultKeyMissing =
        _auth == AuthMethod.privateKey &&
        widget.host?.keyId != null &&
        _selectedVaultKeyId == null &&
        !usingVaultKey;

    final Widget authBody;
    if (_auth == AuthMethod.password && effectiveHasSavedPassword) {
      authBody = TermxSettingsRow(
        key: const ValueKey('saved-pw'),
        label: l10n.savedPasswordBanner,
        trailing: _buildSavedCredActions(
          palette: palette,
          l10n: l10n,
          onReplace: () => setState(() => _hasSavedPassword = false),
          onRemove: () => setState(() {
            _forgetSavedPassword = true;
            _hasSavedPassword = false;
          }),
        ),
      );
    } else if (_auth == AuthMethod.password) {
      authBody = TermxFormField(
        key: const ValueKey('pw-input'),
        label: l10n.authPassword,
        controller: _password,
        hintText: l10n.passwordOptionalHint,
        obscureText: _obscurePassword,
        trailing: passwordToggle,
        textInputAction: _useTmux ? TextInputAction.next : TextInputAction.done,
        onSubmitted: _useTmux ? null : (_) => _submit(),
      );
    } else if (usingVaultKey) {
      final activeId = _selectedVaultKeyId ?? widget.vaultKeys.first.id;
      authBody = Padding(
        key: const ValueKey('vault-key-picker'),
        padding: const EdgeInsets.fromLTRB(
          TermxSpacing.cardP,
          TermxSpacing.s25,
          TermxSpacing.cardP,
          TermxSpacing.s3,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.selectVaultKey,
                    style: TermxTypography.caption(
                      palette.ink3,
                      weight: FontWeight.w500,
                    ),
                  ),
                ),
                TermxPillSegmentedControl<bool>(
                  width: TermxSizes.segCompactW,
                  value: true,
                  options: [
                    (true, l10n.keySourceVault),
                    (false, l10n.keySourceCustom),
                  ],
                  onChanged: (v) => setState(() => _useVaultKey = v),
                ),
              ],
            ),
            const SizedBox(height: TermxSpacing.s25),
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
      authBody = Column(
        key: const ValueKey('saved-key'),
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasVaultKeys)
            TermxSettingsRow(
              label: l10n.privateKeyLabel,
              trailing: TermxPillSegmentedControl<bool>(
                width: TermxSizes.segCompactW,
                value: false,
                options: [
                  (true, l10n.keySourceVault),
                  (false, l10n.keySourceCustom),
                ],
                onChanged: (v) => setState(() {
                  _useVaultKey = v;
                  if (v) {
                    _selectedVaultKeyId ??= widget.vaultKeys.first.id;
                  }
                }),
              ),
            ),
          TermxSettingsRow(
            label: l10n.savedKeyBanner,
            trailing: _buildSavedCredActions(
              palette: palette,
              l10n: l10n,
              onReplace: () => setState(() => _showKeyInput = true),
              onRemove: () => setState(() {
                _forgetSavedKey = true;
                _hasSavedKey = false;
                _showKeyInput = true;
              }),
            ),
          ),
        ],
      );
    } else {
      authBody = Column(
        key: const ValueKey('key-input'),
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasVaultKeys)
            TermxSettingsRow(
              label: l10n.privateKeyLabel,
              trailing: TermxPillSegmentedControl<bool>(
                width: TermxSizes.segCompactW,
                value: false,
                options: [
                  (true, l10n.keySourceVault),
                  (false, l10n.keySourceCustom),
                ],
                onChanged: (v) => setState(() {
                  _useVaultKey = v;
                  if (v) {
                    _selectedVaultKeyId ??= widget.vaultKeys.first.id;
                  }
                }),
              ),
            ),
          TermxShake(
            trigger: _keyShake,
            child: TermxPemKeyField(
              controller: _privateKey,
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
          TermxSettingsGroup(
            children: [
              TermxShake(
                trigger: _addressShake,
                child: TermxFormField(
                  label: l10n.quickConnectAddress,
                  controller: _address,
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
                  hintText: l10n.fieldOptional,
                  textInputAction: hasNextAfterName
                      ? TextInputAction.next
                      : TextInputAction.done,
                  onSubmitted: hasNextAfterName ? null : (_) => _submit(),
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
                    if (v == AuthMethod.privateKey &&
                        widget.vaultKeys.isNotEmpty &&
                        _useVaultKey &&
                        _selectedVaultKeyId == null) {
                      _selectedVaultKeyId = widget.vaultKeys.first.id;
                    }
                  }),
                ),
              ),
              TermxAnimatedReveal(
                visible: linkedVaultKeyMissing,
                showTopDivider: true,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: TermxSpacing.cardP,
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
                showTopDivider: true,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: TermxSpacing.cardP,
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
              AnimatedSize(
                duration: TermxMotion.med,
                curve: TermxMotion.ease,
                alignment: Alignment.topCenter,
                child: AnimatedSwitcher(
                  duration: TermxMotion.fast,
                  switchInCurve: TermxMotion.ease,
                  switchOutCurve: TermxMotion.ease,
                  child: authBody,
                ),
              ),
            ],
          ),
          const SizedBox(height: TermxSpacing.stackGap),
          TermxSettingsGroup(
            children: [
              if (defaultTargetPlatform == TargetPlatform.android)
                TermxSettingsRow(
                  label: l10n.remoteTaskNotifications,
                  subtitle: l10n.remoteTaskNotificationsHint,
                  onTap: () => _setRemoteNotifications(!_remoteNotifications),
                  trailing: TermxSpringSwitch(
                    value: _remoteNotifications,
                    onChanged: _setRemoteNotifications,
                  ),
                ),
              TermxSettingsRow(
                label: l10n.defaultTmux,
                onTap: () {
                  TermxFeedback.selection(context);
                  setState(() => _useTmux = !_useTmux);
                },
                trailing: TermxSpringSwitch(
                  value: _useTmux,
                  onChanged: (v) => setState(() => _useTmux = v),
                ),
              ),
              TermxAnimatedReveal(
                visible: _useTmux,
                showTopDivider: true,
                child: TermxShake(
                  trigger: _tmuxShake,
                  child: TermxFormField(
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
                ),
              ),
            ],
          ),
          if (_isEdit &&
              !targetChanged &&
              (widget.hasFingerprint || canClear)) ...[
            const SizedBox(height: TermxSpacing.stackGap),
            TermxSettingsGroup(
              header: l10n.security,
              children: [
                if (canClear)
                  TermxSettingsRow(
                    label: _auth == AuthMethod.password
                        ? l10n.hostActionForgetPassword
                        : l10n.hostActionForgetKey,
                    leading: const Icon(Icons.lock_reset_rounded, size: 18),
                    trailing: TermxSpringSwitch(
                      value: _forgetSavedKey || _forgetSavedPassword,
                      onChanged: (value) => setState(() {
                        _forgetSavedKey =
                            value && _auth == AuthMethod.privateKey;
                        _forgetSavedPassword =
                            value && _auth == AuthMethod.password;
                      }),
                    ),
                  ),
                if (widget.hasFingerprint)
                  TermxSettingsRow(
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
    return TermxPressable(
      pressedScale: 0.94,
      child: Material(
        color: selected ? palette.btnPrimaryBg : palette.chipBg,
        borderRadius: TermxRadius.brPill,
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            color: selected ? palette.btnPrimaryBg : palette.chipBg,
            borderRadius: TermxRadius.brPill,
          ),
          child: InkWell(
            onTap: onTap,
            child: Container(
              height: TermxSizes.ctrl,
              padding: const EdgeInsets.symmetric(horizontal: TermxSpacing.s3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.vpn_key_rounded,
                    size: TermxSizes.iconXs,
                    color: selected ? palette.btnPrimaryInk : palette.ink2,
                  ),
                  const SizedBox(width: TermxSpacing.s15),
                  Text(
                    profile.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TermxTypography.sub(
                      selected ? palette.btnPrimaryInk : palette.ink,
                      weight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
