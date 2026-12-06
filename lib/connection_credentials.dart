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
  }) : keys = null,
       pemToRemember = null;

  const ConnectionCredentials.key(this.keys, this.pemToRemember)
    : password = null,
      rememberPassword = false;

  final String? password;
  final bool rememberPassword;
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
  bool _needsPassphrase = false;
  bool _remember = false;
  bool _obscureSecret = true;
  bool _busy = false;
  bool _savedKeyInvalid = false;

  bool get _usesPassword => widget.host.authMethod == AuthMethod.password;

  @override
  void initState() {
    super.initState();
    _error = widget.initialError;
    if (_usesPassword) {
      final savedPw = widget.savedPassword;
      if (savedPw != null && savedPw.isNotEmpty) {
        _secret.text = savedPw;
        _remember = widget.allowRemember;
      }
      return;
    }
    final saved = widget.savedPrivateKey;
    if (saved == null) return;
    _inspectKey(saved);
    _usingSavedKey = _pem != null;
    if (!_usingSavedKey) _savedKeyInvalid = true;
  }

  void _inspectKey(String input) {
    final res = TermxPemKeyField.inspect(input);
    _pem = res.pem;
    _needsPassphrase = res.encrypted;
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
        setState(() => _error = l10n.enterPassword);
        return;
      }
      Navigator.pop(
        context,
        ConnectionCredentials.password(
          _secret.text,
          rememberPassword: widget.allowRemember && _remember,
        ),
      );
      return;
    }
    final pem = _pem;
    if (pem == null || (_needsPassphrase && _secret.text.isEmpty)) {
      setState(() {
        _error = pem != null
            ? l10n.enterPassphrase
            : _keyText.text.trim().isEmpty
            ? l10n.enterKey
            : l10n.keyInvalid;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final keys = await decodePrivateKeyPem(
        pem,
        _needsPassphrase ? _secret.text : null,
      );
      if (keys.isEmpty) throw const FormatException('No private keys');
      if (mounted) {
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
        setState(() {
          _error = _needsPassphrase
              ? l10n.invalidKeyOrPassphrase
              : l10n.keyInvalid;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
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

    return TermxSheetFrame(
      title: _usesPassword ? l10n.passwordLogin : l10n.keyLogin,
      subtitle: widget.host.address,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!_usesPassword) ...[
            if (_usingSavedKey) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: TermxSpacing.s3,
                  vertical: TermxSpacing.s2,
                ),
                decoration: BoxDecoration(
                  color: palette.accentSoft,
                  borderRadius: TermxRadius.brMd,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.verified_user_outlined,
                      size: TermxSizes.iconMd,
                      color: palette.accent,
                    ),
                    const SizedBox(width: TermxSpacing.s2),
                    Expanded(
                      child: Text(
                        l10n.savedKeyPassphrase,
                        style: TermxTypography.sub(
                          palette.ink,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _busy ? null : () => _changeKeyText(''),
                      child: Text(l10n.replace),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: TermxSpacing.stackGap),
            ] else ...[
              TermxPemKeyField(
                controller: _keyText,
                enabled: !_busy,
                onChanged: _changeKeyText,
                isValid: _pem != null,
                statusMessage: _pem == null
                    ? null
                    : (_needsPassphrase
                          ? l10n.keyValidEncrypted
                          : l10n.keyValidPlain),
              ),
              if (widget.allowRemember) ...[
                const SizedBox(height: TermxSpacing.stackGap),
                TermxSettingsGroup(
                  children: [
                    TermxSettingsRow(
                      label: l10n.rememberKey,
                      onTap: _busy
                          ? null
                          : () => setState(() => _remember = !_remember),
                      trailing: TermxSpringSwitch(
                        value: _remember,
                        onChanged: _busy
                            ? null
                            : (value) => setState(() => _remember = value),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ],
          if (_usesPassword || _needsPassphrase) ...[
            if (!_usesPassword) const SizedBox(height: TermxSpacing.stackGap),
            TextField(
              controller: _secret,
              enabled: !_busy,
              autofocus: true,
              obscureText: _obscureSecret,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: _usesPassword ? l10n.password : l10n.passphrase,
                prefixIcon: const Icon(
                  Icons.lock_outline_rounded,
                  size: TermxSizes.iconMd,
                ),
                suffixIcon: IconButton(
                  onPressed: () =>
                      setState(() => _obscureSecret = !_obscureSecret),
                  icon: Icon(
                    _obscureSecret
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: TermxSizes.iconMd,
                  ),
                ),
              ),
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
            ),
            if (_usesPassword && widget.allowRemember) ...[
              const SizedBox(height: TermxSpacing.stackGap),
              TermxSettingsGroup(
                children: [
                  TermxSettingsRow(
                    label: l10n.rememberPassword,
                    onTap: _busy
                        ? null
                        : () => setState(() => _remember = !_remember),
                    trailing: TermxSpringSwitch(
                      value: _remember,
                      onChanged: _busy
                          ? null
                          : (value) => setState(() => _remember = value),
                    ),
                  ),
                ],
              ),
            ],
          ],
          if (_busy) ...[
            const SizedBox(height: TermxSpacing.stackGap),
            const LinearProgressIndicator(),
          ],
          if (error != null)
            Container(
              margin: const EdgeInsets.only(top: TermxSpacing.stackGap),
              padding: const EdgeInsets.symmetric(
                horizontal: TermxSpacing.s3,
                vertical: TermxSpacing.s25,
              ),
              decoration: BoxDecoration(
                color: palette.dangerSoft,
                borderRadius: TermxRadius.brSm,
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    size: TermxSizes.iconMd,
                    color: palette.danger,
                  ),
                  const SizedBox(width: TermxSpacing.s2),
                  Expanded(
                    child: Text(
                      error,
                      style: TermxTypography.sub(palette.danger),
                    ),
                  ),
                ],
              ),
            ),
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
                flex: 2,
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
