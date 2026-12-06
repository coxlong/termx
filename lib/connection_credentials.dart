import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'host_store.dart';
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
  static const _maxKeyLength = 64 * 1024;

  final _secret = TextEditingController();
  final _keyText = TextEditingController();
  String? _pem;
  String? _error;
  bool _usingSavedKey = false;
  bool _needsPassphrase = false;
  bool _remember = false;
  bool _obscureSecret = true;
  bool _busy = false;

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
    _readKeyText(saved);
    _usingSavedKey = _pem != null;
    if (!_usingSavedKey) _error = '已保存的私钥无法读取，请重新粘贴。';
  }

  void _readKeyText(String input) {
    _pem = null;
    _needsPassphrase = false;
    if (input.length > _maxKeyLength) return;
    final pem = input.trim().replaceAll('\r\n', '\n');
    if (pem.isEmpty) return;
    try {
      _needsPassphrase = SSHKeyPair.isEncryptedPem(pem);
      _pem = pem;
    } catch (_) {
      // A partially entered key is only reported as invalid on submit.
    }
  }

  void _changeKeyText(String value) {
    _secret.clear();
    setState(() {
      _error = null;
      _usingSavedKey = false;
      _readKeyText(value);
    });
  }

  Future<void> _pasteKey() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.trim().isEmpty) return;
    _keyText.text = text.trim();
    _changeKeyText(_keyText.text);
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_usesPassword) {
      if (_secret.text.isEmpty) {
        setState(() => _error = '请输入 SSH 登录密码。');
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
            ? '请输入私钥口令。'
            : _keyText.text.trim().isEmpty
            ? '请粘贴私钥内容。'
            : '无法解析私钥，请检查是否粘贴了完整内容。';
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
          _error = _needsPassphrase ? '无法解锁私钥，请核对口令和私钥。' : '无法解析私钥，请检查格式。';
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
    final error = _error;

    return TermxSheetFrame(
      title: _usesPassword ? '密码登录' : '密钥登录',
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
                      size: TermxSizes.iconStd,
                      color: palette.accent,
                    ),
                    const SizedBox(width: TermxSpacing.s2),
                    Expanded(
                      child: Text(
                        _needsPassphrase
                            ? '使用已保存的私钥（需要口令）'
                            : '使用已保存的私钥',
                        style: TermxTypography.sub(
                          palette.ink,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _busy ? null : () => _changeKeyText(''),
                      child: const Text('输入其他私钥'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: TermxSpacing.stackGap),
            ] else ...[
              Row(
                children: [
                  Text(
                    'SSH 私钥内容',
                    style: TermxTypography.sub(
                      palette.ink2,
                      weight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: _busy ? null : _pasteKey,
                    icon: const Icon(
                      Icons.content_paste_rounded,
                      size: TermxSizes.iconMd,
                    ),
                    label: const Text('粘贴'),
                  ),
                ],
              ),
              TextField(
                controller: _keyText,
                enabled: !_busy,
                minLines: 4,
                maxLines: 6,
                style: TermxTypography.mono(fontSize: 12, color: palette.ink),
                keyboardType: TextInputType.multiline,
                autocorrect: false,
                enableSuggestions: false,
                enableIMEPersonalizedLearning: false,
                decoration: const InputDecoration(
                  hintText: '粘贴完整私钥，包含 BEGIN 和 END 行',
                  alignLabelWithHint: true,
                ),
                onChanged: _changeKeyText,
              ),
              if (_pem != null) ...[
                const SizedBox(height: TermxSpacing.s2),
                Row(
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      size: TermxSizes.iconSm,
                      color: palette.okInk,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _needsPassphrase ? '私钥格式有效 · 已加密' : '私钥格式有效 · 无口令',
                      style: TermxTypography.meta(
                        palette.okInk,
                        weight: FontWeight.w600,
                      ).copyWith(fontSize: 12),
                    ),
                  ],
                ),
              ],
              if (widget.allowRemember) ...[
                const SizedBox(height: TermxSpacing.stackGap),
                TermxSettingsGroup(
                  children: [
                    TermxSettingsRow(
                      label: '在此设备安全记住私钥',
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
                labelText: _usesPassword ? 'SSH 登录密码' : '私钥口令',
                prefixIcon: const Icon(
                  Icons.lock_outline_rounded,
                  size: TermxSizes.iconStd,
                ),
                suffixIcon: IconButton(
                  tooltip: _obscureSecret ? '显示' : '隐藏',
                  onPressed: () =>
                      setState(() => _obscureSecret = !_obscureSecret),
                  icon: Icon(
                    _obscureSecret
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: TermxSizes.iconStd,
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
                    label: '在此设备安全记住密码',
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
                vertical: 10,
              ),
              decoration: BoxDecoration(
                color: palette.dangerSoft,
                borderRadius: TermxRadius.brSm,
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    size: TermxSizes.iconStd,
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
                  label: '取消',
                  onPressed: () => Navigator.pop(context),
                ),
              ),
              const SizedBox(width: TermxSpacing.itemGap),
              Expanded(
                flex: 2,
                child: TermxPrimaryButton(
                  label: '连接',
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
