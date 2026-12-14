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

  bool get _useStoredPassword =>
      _usesPassword &&
      _hadSavedPassword &&
      !_editedPassword &&
      widget.initialError == null;

  bool get _usesPassword => widget.host.authMethod == AuthMethod.password;

  @override
  void initState() {
    super.initState();
    _error = widget.initialError;
    if (_usesPassword) {
      final savedPw = widget.savedPassword;
      _hadSavedPassword = savedPw != null && savedPw.isNotEmpty;
      if (_hadSavedPassword && widget.initialError == null) {
        // Keep stored credentials out of the editable buffer.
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
      _obscureSecret = true;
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
      _obscureSecret = true;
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
      final password = _useStoredPassword
          ? widget.savedPassword!
          : _secret.text;
      if (password.isEmpty) {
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
          password,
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

    final canRevealSecret = !_useStoredPassword;
    final visibilityToggle = !canRevealSecret
        ? null
        : TermxSecretToggle(
            obscured: _obscureSecret,
            onPressed: _busy
                ? null
                : () => setState(() => _obscureSecret = !_obscureSecret),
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

    return PopScope(
      canPop: !_busy,
      child: TermxSheetFrame(
        closeEnabled: !_busy,
        title: l10n.authRequiredTitle,
        expandHeading: true,
        subtitle: '${widget.host.name} · ${widget.host.address}',
        footer: TermxActionPair(
          first: TermxSecondaryButton(
            label: l10n.cancel,
            onPressed: _busy ? null : () => Navigator.pop(context),
          ),
          second: TermxPrimaryButton(
            label: l10n.connect,
            onPressed: _busy ? null : _submit,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            TermxFormGroup(
              children: [
                if (!_usesPassword && _hasValidSavedKey)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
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
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: [
                        Icon(
                          keyError != null
                              ? Icons.error_outline_rounded
                              : Icons.key_rounded,
                          size: 18,
                          color: keyError != null
                              ? palette.danger
                              : palette.ink2,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              keyError ?? l10n.usingSavedKeyHint,
                              style: TermxTypography.sub(
                                keyError != null
                                    ? palette.danger
                                    : palette.ink2,
                              ),
                            ),
                          ),
                        ),
                      ],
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
                      label: _usesPassword
                          ? l10n.passwordLogin
                          : l10n.passphrase,
                      controller: _secret,
                      sensitive: true,
                      hintText: _useStoredPassword
                          ? l10n.savedPasswordBanner
                          : _usesPassword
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
                    inForm: true,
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
          ],
        ),
      ),
    );
  }
}
