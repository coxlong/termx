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
}) => showModalBottomSheet<ConnectionCredentials>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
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
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const SheetDragHandle(),
          const SizedBox(height: 16),
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: palette.lavenderSoft,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  _usesPassword ? Icons.password_rounded : Icons.key_rounded,
                  size: 20,
                  color: Theme.of(context).brightness == Brightness.dark
                      ? palette.lavender
                      : palette.obsidian,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _usesPassword ? '密码登录' : '密钥登录',
                      style: TextStyle(
                        fontSize: 17.5,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.host.address,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: termxMonoStyle(
                        fontSize: 12.5,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (!_usesPassword) ...[
            if (_usingSavedKey) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: palette.lavenderSoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.verified_user_outlined,
                      size: 18,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? palette.lavender
                          : palette.obsidian,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _needsPassphrase
                            ? '使用已保存的私钥（需要口令）'
                            : '使用已保存的私钥',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: palette.textPrimary,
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
              const SizedBox(height: 12),
            ] else ...[
              Row(
                children: [
                  Text(
                    'SSH 私钥内容',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: palette.textSecondary,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: _busy ? null : _pasteKey,
                    icon: const Icon(Icons.content_paste_rounded, size: 16),
                    label: const Text('粘贴'),
                  ),
                ],
              ),
              TextField(
                controller: _keyText,
                enabled: !_busy,
                minLines: 4,
                maxLines: 6,
                style: termxMonoStyle(fontSize: 12, color: palette.textPrimary),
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
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      size: 15,
                      color: palette.connected,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _needsPassphrase ? '私钥格式有效 · 已加密' : '私钥格式有效 · 无口令',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: palette.connected,
                      ),
                    ),
                  ],
                ),
              ],
              if (widget.allowRemember)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _remember,
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _remember = value ?? false),
                  title: const Text('在此设备安全记住私钥'),
                  controlAffinity: ListTileControlAffinity.leading,
                ),
            ],
          ],
          if (_usesPassword || _needsPassphrase) ...[
            TextField(
              controller: _secret,
              enabled: !_busy,
              autofocus: true,
              obscureText: _obscureSecret,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: _usesPassword ? 'SSH 登录密码' : '私钥口令',
                prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
                suffixIcon: IconButton(
                  tooltip: _obscureSecret ? '显示' : '隐藏',
                  onPressed: () =>
                      setState(() => _obscureSecret = !_obscureSecret),
                  icon: Icon(
                    _obscureSecret
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 20,
                  ),
                ),
              ),
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
            ),
            if (_usesPassword && widget.allowRemember)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _remember,
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _remember = value ?? false),
                title: const Text('在此设备安全记住密码'),
                controlAffinity: ListTileControlAffinity.leading,
              ),
          ],
          if (_busy) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(),
          ],
          if (error != null)
            Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: palette.disconnected.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: palette.disconnected.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    size: 18,
                    color: palette.disconnected,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      error,
                      style: TextStyle(
                        fontSize: 13,
                        color: palette.disconnected,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('取消'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: const Text('连接'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
