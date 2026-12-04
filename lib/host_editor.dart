import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'host_store.dart';
import 'theme/termx_theme.dart';

class HostEditorResult {
  const HostEditorResult({
    required this.profile,
    this.privateKeyToSave,
    this.forgetSavedPrivateKey = false,
  });

  final HostProfile profile;
  final String? privateKeyToSave;
  final bool forgetSavedPrivateKey;
}

class HostEditorPage extends StatefulWidget {
  const HostEditorPage({
    super.key,
    this.host,
    this.hasSavedPrivateKey = false,
  });

  final HostProfile? host;
  final bool hasSavedPrivateKey;

  @override
  State<HostEditorPage> createState() => _HostEditorPageState();
}

class _HostEditorPageState extends State<HostEditorPage> {
  static const _maxKeyLength = 64 * 1024;

  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.host?.name);
  late final _host = TextEditingController(text: widget.host?.host);
  late final _port = TextEditingController(text: '${widget.host?.port ?? 22}');
  late final _username = TextEditingController(text: widget.host?.username);
  late final _note = TextEditingController(text: widget.host?.note);
  late final _tmuxSession = TextEditingController(
    text: widget.host?.effectiveTmuxSession ?? 'termx',
  );
  final _privateKey = TextEditingController();

  late AuthMethod _auth = widget.host?.authMethod ?? AuthMethod.privateKey;
  late bool _useTmux = widget.host?.useTmuxByDefault ?? false;
  late bool _pinned = widget.host?.pinned ?? false;
  late bool _hasSavedKey = widget.hasSavedPrivateKey;
  bool _showKeyInput = false;
  bool _forgetSavedKey = false;
  String? _keyHint;
  bool _keyValid = false;

  /// Smartly splits pasted `user@host:port` into fields when convenient.
  void _onHostChanged(String raw) {
    if (!raw.contains('@')) return;
    final parsed = parseSshTarget(raw);
    if (parsed == null) return;
    setState(() {
      _host.text = parsed.host;
      if (_username.text.trim().isEmpty) {
        _username.text = parsed.username;
      }
      if (parsed.port != null) {
        _port.text = '${parsed.port}';
      }
    });
  }

  void _inspectKey(String raw) {
    if (raw.length > _maxKeyLength) {
      setState(() {
        _keyValid = false;
        _keyHint = '私钥内容过长，请检查是否粘贴了多余文本';
      });
      return;
    }
    final pem = raw.trim().replaceAll('\r\n', '\n');
    if (pem.isEmpty) {
      setState(() {
        _keyValid = false;
        _keyHint = null;
      });
      return;
    }
    try {
      final encrypted = SSHKeyPair.isEncryptedPem(pem);
      setState(() {
        _keyValid = true;
        _keyHint = encrypted ? '已识别有效私钥 · 已加密（连接时需输入口令）' : '已识别有效私钥 · 无口令（支持直连）';
      });
    } catch (_) {
      setState(() {
        _keyValid = false;
        _keyHint = '尚未识别为完整 PEM/OpenSSH 私钥';
      });
    }
  }

  Future<void> _pasteKeyFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.trim().isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('剪贴板中没有文本内容')));
      return;
    }
    _privateKey.text = text.trim();
    _inspectKey(text);
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    final host = normalizeHostAddress(_host.text)!;
    final pem = _privateKey.text.trim().replaceAll('\r\n', '\n');
    if (_auth == AuthMethod.privateKey && _showKeyInput && pem.isNotEmpty) {
      if (!_keyValid) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('私钥格式不完整，请检查或清空后再保存')),
        );
        return;
      }
    }
    final tmuxName = _tmuxSession.text.trim();
    final profile = HostProfile(
      id: widget.host?.id ?? HostProfile.newId(),
      name: _name.text.trim().isEmpty ? host : _name.text.trim(),
      host: host,
      port: int.parse(_port.text.trim()),
      username: _username.text.trim(),
      authMethod: _auth,
      useTmuxByDefault: _useTmux,
      defaultTmuxSession: tmuxName.isEmpty ? 'termx' : tmuxName,
      pinned: _pinned,
      lastConnectedAt: widget.host?.lastConnectedAt,
      note: _note.text.trim().isEmpty ? null : _note.text.trim(),
    );
    Navigator.pop(
      context,
      HostEditorResult(
        profile: profile,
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
    _name.dispose();
    _host.dispose();
    _port.dispose();
    _username.dispose();
    _note.dispose();
    _tmuxSession.dispose();
    _privateKey.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final isEdit = widget.host != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(isEdit ? '编辑主机' : '添加主机'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton(
              onPressed: _submit,
              child: const Text('保存'),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 36),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
              _EditorSection(
                title: '连接目标',
                child: Column(
                  children: [
                    TextFormField(
                      controller: _name,
                      decoration: const InputDecoration(
                        labelText: '名称（选填）',
                        hintText: '如：生产节点 · 新加坡',
                        prefixIcon: Icon(Icons.label_outline_rounded, size: 20),
                      ),
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 5,
                          child: TextFormField(
                            controller: _host,
                            style: termxMonoStyle(
                              fontSize: 14,
                              color: palette.textPrimary,
                            ),
                            decoration: const InputDecoration(
                              labelText: '主机名或 IP 地址',
                              hintText: '10.0.0.1 或 user@host:22',
                            ),
                            keyboardType: TextInputType.url,
                            autocorrect: false,
                            textInputAction: TextInputAction.next,
                            onChanged: _onHostChanged,
                            validator: (value) =>
                                normalizeHostAddress(value ?? '') == null
                                ? '请输入有效的主机名或 IP 地址'
                                : null,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: TextFormField(
                            controller: _port,
                            style: termxMonoStyle(
                              fontSize: 14,
                              color: palette.textPrimary,
                            ),
                            decoration: const InputDecoration(labelText: '端口'),
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.next,
                            validator: (value) {
                              final port = int.tryParse(
                                value?.trim() ?? '',
                                radix: 10,
                              );
                              return port == null || port < 1 || port > 65535
                                  ? '1-65535'
                                  : null;
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _username,
                      style: termxMonoStyle(
                        fontSize: 14,
                        color: palette.textPrimary,
                      ),
                      decoration: const InputDecoration(
                        labelText: '用户名',
                        hintText: 'root / ubuntu',
                        prefixIcon: Icon(
                          Icons.person_outline_rounded,
                          size: 20,
                        ),
                      ),
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      validator: validateSshUsername,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _note,
                      decoration: const InputDecoration(
                        labelText: '备注（选填）',
                        hintText: '环境、用途或集群说明',
                        prefixIcon: Icon(Icons.notes_rounded, size: 20),
                      ),
                      textInputAction: TextInputAction.done,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _EditorSection(
                title: '认证与凭据',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SegmentedButton<AuthMethod>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(
                          value: AuthMethod.privateKey,
                          icon: Icon(Icons.key_rounded, size: 17),
                          label: Text('SSH 私钥'),
                        ),
                        ButtonSegment(
                          value: AuthMethod.password,
                          icon: Icon(Icons.password_rounded, size: 17),
                          label: Text('密码'),
                        ),
                      ],
                      selected: {_auth},
                      onSelectionChanged: (selection) =>
                          setState(() => _auth = selection.first),
                    ),
                    if (_auth == AuthMethod.privateKey) ...[
                      const SizedBox(height: 12),
                      if (_hasSavedKey && !_forgetSavedKey && !_showKeyInput)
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
                                color: Theme.of(context).brightness ==
                                        Brightness.dark
                                    ? palette.lavender
                                    : palette.obsidian,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '本机已保存此主机的私钥',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: palette.textPrimary,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: () => setState(() {
                                  _showKeyInput = true;
                                }),
                                child: const Text('更换'),
                              ),
                              TextButton(
                                onPressed: () => setState(() {
                                  _forgetSavedKey = true;
                                  _hasSavedKey = false;
                                }),
                                child: Text(
                                  '移除',
                                  style: TextStyle(
                                    color: palette.disconnected,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      else if (!_showKeyInput)
                        OutlinedButton.icon(
                          onPressed: () => setState(() => _showKeyInput = true),
                          icon: const Icon(Icons.vpn_key_outlined, size: 18),
                          label: const Text('现在配置私钥（可选，也可在连接时输入）'),
                        )
                      else ...[
                        Row(
                          children: [
                            Text(
                              '私钥内容（PEM / OpenSSH）',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: palette.textSecondary,
                              ),
                            ),
                            const Spacer(),
                            TextButton.icon(
                              onPressed: _pasteKeyFromClipboard,
                              icon: const Icon(
                                Icons.content_paste_rounded,
                                size: 16,
                              ),
                              label: const Text('从剪贴板粘贴'),
                            ),
                          ],
                        ),
                        TextField(
                          controller: _privateKey,
                          minLines: 4,
                          maxLines: 6,
                          style: termxMonoStyle(
                            fontSize: 12,
                            color: palette.textPrimary,
                          ),
                          keyboardType: TextInputType.multiline,
                          autocorrect: false,
                          enableSuggestions: false,
                          enableIMEPersonalizedLearning: false,
                          decoration: const InputDecoration(
                            hintText: '-----BEGIN OPENSSH PRIVATE KEY-----',
                            alignLabelWithHint: true,
                          ),
                          onChanged: _inspectKey,
                        ),
                        if (_keyHint != null) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Icon(
                                _keyValid
                                    ? Icons.check_circle_rounded
                                    : Icons.info_outline_rounded,
                                size: 15,
                                color: _keyValid
                                    ? palette.connected
                                    : palette.connecting,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  _keyHint!,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: _keyValid
                                        ? palette.connected
                                        : palette.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _EditorSection(
                title: '会话与标识',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('默认开启 tmux'),
                      subtitle: const Text('连接时自动附加或新建 tmux 持久会话'),
                      value: _useTmux,
                      onChanged: (value) => setState(() => _useTmux = value),
                    ),
                    if (_useTmux) ...[
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _tmuxSession,
                        style: termxMonoStyle(
                          fontSize: 14,
                          color: palette.textPrimary,
                        ),
                        autocorrect: false,
                        decoration: const InputDecoration(
                          labelText: '默认 tmux 会话名',
                          hintText: 'termx',
                          prefixIcon: Icon(Icons.layers_outlined, size: 20),
                        ),
                        validator: validateTmuxSessionName,
                      ),
                    ],
                    const SizedBox(height: 8),
                    const Divider(height: 1),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('置顶此主机'),
                      subtitle: const Text('在主机列表顶部优先显示'),
                      value: _pinned,
                      onChanged: (value) => setState(() => _pinned = value),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.check_rounded, size: 19),
                label: const Text('保存主机'),
              ),
            ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EditorSection extends StatelessWidget {
  const _EditorSection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        boxShadow: isDark ? null : palette.softShadow,
      ),
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: palette.textSecondary,
                  letterSpacing: 0.2,
                ),
              ),
              const SizedBox(height: 14),
              child,
            ],
          ),
        ),
      ),
    );
  }
}
