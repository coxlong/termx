import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'host_store.dart';
import 'l10n/termx_l10n.dart';
import 'theme/termx_theme.dart';
import 'ui/common_widgets.dart';

class ConnectionCredentials {
  const ConnectionCredentials.password(
    this.password, {
    this.rememberPassword = false,
    this.forgetSavedPassword = false,
  }) : keys = null,
       pemToRemember = null;

  const ConnectionCredentials.key(this.keys, this.pemToRemember)
    : password = null,
      rememberPassword = false,
      forgetSavedPassword = false;

  final String? password;
  final bool rememberPassword;
  final bool forgetSavedPassword;
  final List<SSHKeyPair>? keys;
  final String? pemToRemember;
}

List<SSHKeyPair> _decodeKeys((String, String?) input) =>
    SSHKeyPair.fromPem(input.$1, input.$2);

Future<List<SSHKeyPair>> decodePrivateKeyPem(
  String pem, [
  String? passphrase,
]) => compute(_decodeKeys, (pem, passphrase));

Future<ConnectionCredentials?> showCredentialsSheet(
  BuildContext context, {
  required HostProfile host,
  String? savedPrivateKey,
  String? savedPassword,
  String? initialError,
  bool allowRemember = true,
}) => showTermxSheet<ConnectionCredentials>(
  context,
  builder: (_) => CredentialsDialog(
    host: host,
    savedPrivateKey: savedPrivateKey,
    savedPassword: savedPassword,
    initialError: initialError,
    allowRemember: allowRemember,
  ),
);

enum _KeySource { saved, other }

class CredentialsDialog extends StatefulWidget {
  const CredentialsDialog({
    super.key,
    required this.host,
    this.savedPrivateKey,
    this.savedPassword,
    this.initialError,
    this.allowRemember = true,
  });

  final HostProfile host;
  final String? savedPrivateKey;
  final String? savedPassword;
  final String? initialError;
  final bool allowRemember;

  @override
  State<CredentialsDialog> createState() => _CredentialsDialogState();
}

class _CredentialsDialogState extends State<CredentialsDialog> {
  final _secret = TextEditingController();
  final _keyText = TextEditingController();
  String? _pem;
  String? _error;
  bool _usingSavedKey = false;
  bool _hasValidSavedKey = false;
  bool _needsPassphrase = false;
  bool _remember = false;
  bool _obscureSecret = true;
  bool _busy = false;
  bool _savedKeyInvalid = false;
  bool _keyTooLong = false;
  bool _hadSavedPassword = false;
  bool _editedPassword = false;
  int _errorShake = 0;

  bool get _usesPassword => widget.host.authMethod == AuthMethod.password;

  @override
  void initState() {
    super.initState();
    _error = widget.initialError;
    if (_usesPassword) {
      final savedPw = widget.savedPassword;
      _hadSavedPassword = savedPw != null && savedPw.isNotEmpty;
      if (_hadSavedPassword && widget.initialError == null) {
        _secret.text = savedPw!;
        _remember = widget.allowRemember;
      }
      return;
    }
    final saved = widget.savedPrivateKey;
    if (saved == null) return;
    _inspectKey(saved);
    _hasValidSavedKey = _pem != null;
    _usingSavedKey = _hasValidSavedKey;
    if (!_usingSavedKey) _savedKeyInvalid = true;
  }

  void _inspectKey(String input) {
    final res = TermxPemKeyField.inspect(input);
    _pem = res.pem;
    _needsPassphrase = res.encrypted;
    _keyTooLong = res.tooLong;
  }

  void _selectKeySource(_KeySource source) {
    if (_busy) return;
    _secret.clear();
    setState(() {
      _error = null;
      _savedKeyInvalid = false;
      if (source == _KeySource.saved && widget.savedPrivateKey != null) {
        _inspectKey(widget.savedPrivateKey!);
        _usingSavedKey = _pem != null;
      } else {
        _usingSavedKey = false;
        _inspectKey(_keyText.text);
      }
    });
  }

  void _changeKeyText(String value) {
    _secret.clear();
    setState(() {
      _error = null;
      _savedKeyInvalid = false;
      _usingSavedKey = false;
      _inspectKey(value);
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    final l10n = context.l10n;
    if (_usesPassword) {
      if (_secret.text.isEmpty) {
        TermxFeedback.destructive(context);
        setState(() {
          _error = l10n.enterPassword;
          _errorShake++;
        });
        return;
      }
      Navigator.pop(
        context,
        ConnectionCredentials.password(
          _secret.text,
          rememberPassword: widget.allowRemember && _remember,
          forgetSavedPassword:
              widget.allowRemember && _hadSavedPassword && !_remember,
        ),
      );
      return;
    }
    final pem = _pem;
    if (pem == null || (_needsPassphrase && _secret.text.isEmpty)) {
      TermxFeedback.destructive(context);
      setState(() {
        _error = _keyTooLong
            ? l10n.keyTooLong
            : pem != null
            ? l10n.enterPassphrase
            : _keyText.text.trim().isEmpty
            ? l10n.enterKey
            : l10n.keyInvalid;
        _errorShake++;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    var popped = false;
    try {
      final keys = await decodePrivateKeyPem(
        pem,
        _needsPassphrase ? _secret.text : null,
      );
      if (keys.isEmpty) throw const FormatException('No private keys');
      if (mounted) {
        popped = true;
        Navigator.pop(
          context,
          ConnectionCredentials.key(
            keys,
            widget.allowRemember && !_usingSavedKey && _remember ? pem : null,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        TermxFeedback.destructive(context);
        setState(() {
          _error = _needsPassphrase
              ? l10n.invalidKeyOrPassphrase
              : l10n.keyInvalid;
          _errorShake++;
        });
      }
    } finally {
      if (mounted && !popped) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _secret.dispose();
    _keyText.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    final error = _error ?? (_savedKeyInvalid ? l10n.keyInvalid : null);
    final showSecretRow = _usesPassword || _needsPassphrase;
    final secretError = showSecretRow ? error : null;
    final keyError = !showSecretRow ? error : null;

    final canRevealSecret =
        !_usesPassword || !_hadSavedPassword || _editedPassword ||
        widget.initialError != null;
    final visibilityToggle = !canRevealSecret
        ? null
        : Tooltip(
            message: _obscureSecret ? l10n.showPassword : l10n.hidePassword,
            child: TermxPressable(
              enabled: !_busy,
              pressedScale: 0.90,
              child: Material(
                color: Colors.transparent,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _busy
                      ? null
                      : () {
                          TermxFeedback.selection(context);
                          setState(() => _obscureSecret = !_obscureSecret);
                        },
                  child: SizedBox(
                    width: TermxSizes.touchMin,
                    height: TermxSizes.touchMin,
                    child: Icon(
                      _obscureSecret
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

    final rawKey = _keyText.text.trim();
    final String? keyStatus = _keyTooLong
        ? l10n.keyTooLong
        : rawKey.isEmpty
        ? null
        : _pem != null
        ? (_needsPassphrase ? l10n.keyValidEncrypted : l10n.keyValidPlain)
        : l10n.keyInvalid;
    final showSavedUnencryptedBanner =
        !_usesPassword && _usingSavedKey && !_needsPassphrase;

    return TermxSheetFrame(
      title: l10n.authRequiredTitle,
      subtitle: '${widget.host.name} · ${widget.host.address}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          TermxSettingsGroup(
            children: [
              if (!_usesPassword && _hasValidSavedKey)
                Padding(
                  padding: const EdgeInsets.all(TermxSpacing.s3),
                  child: TermxPillSegmentedControl<_KeySource>(
                    value: _usingSavedKey
                        ? _KeySource.saved
                        : _KeySource.other,
                    options: [
                      (_KeySource.saved, l10n.useSavedKey),
                      (_KeySource.other, l10n.useOtherKey),
                    ],
                    onChanged: _selectKeySource,
                  ),
                ),
              if (showSavedUnencryptedBanner)
                TermxSettingsRow(
                  label: l10n.savedKeyBanner,
                  subtitle: keyError ?? l10n.usingSavedKeyHint,
                  destructive: keyError != null,
                  leading: Icon(
                    keyError != null
                        ? Icons.error_outline_rounded
                        : Icons.vpn_key_rounded,
                    size: TermxSizes.iconMd,
                    color: keyError != null ? palette.danger : palette.accent,
                  ),
                ),
              if (!_usesPassword && !_usingSavedKey)
                TermxShake(
                  trigger: _errorShake,
                  child: TermxPemKeyField(
                    controller: _keyText,
                    enabled: !_busy,
                    onChanged: _changeKeyText,
                    isValid: _pem != null,
                    statusMessage: keyStatus,
                    errorMessage: keyError,
                  ),
                ),
              if (showSecretRow)
                TermxShake(
                  trigger: _errorShake,
                  child: TermxFormField(
                    label: _usesPassword ? l10n.passwordLogin : l10n.passphrase,
                    controller: _secret,
                    hintText: _usesPassword
                        ? l10n.enterPassword
                        : l10n.enterPassphrase,
                    errorText: secretError,
                    obscureText: _obscureSecret,
                    autofocus: true,
                    enabled: !_busy,
                    textInputAction: TextInputAction.done,
                    trailing: visibilityToggle,
                    onChanged: (_) {
                      if (_error != null || !_editedPassword) {
                        setState(() {
                          _error = null;
                          _editedPassword = true;
                        });
                      }
                    },
                    onSubmitted: (_) => _submit(),
                  ),
                ),
              if (widget.allowRemember && (_usesPassword || !_usingSavedKey))
                TermxSettingsRow(
                  label: _usesPassword
                      ? l10n.rememberPassword
                      : l10n.rememberKey,
                  onTap: _busy
                      ? null
                      : () {
                          TermxFeedback.selection(context);
                          setState(() => _remember = !_remember);
                        },
                  trailing: TermxSpringSwitch(
                    value: _remember,
                    onChanged: _busy
                        ? null
                        : (value) => setState(() => _remember = value),
                  ),
                ),
            ],
          ),
          if (_busy) ...[
            const SizedBox(height: TermxSpacing.stackGap),
            ClipRRect(
              borderRadius: TermxRadius.brPill,
              child: LinearProgressIndicator(
                color: palette.accent,
                backgroundColor: palette.chipBg,
              ),
            ),
          ],
          const SizedBox(height: TermxSpacing.s4),
          Row(
            children: [
              Expanded(
                child: TermxSecondaryButton(
                  label: l10n.cancel,
                  onPressed: () => Navigator.pop(context),
                ),
              ),
              const SizedBox(width: TermxSpacing.itemGap),
              Expanded(
                child: TermxPrimaryButton(
                  label: l10n.connect,
                  onPressed: _busy ? null : _submit,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
