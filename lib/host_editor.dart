import 'package:material_ui/material_ui.dart';

import 'host_store.dart';
import 'l10n/termx_l10n.dart';
import 'theme/termx_theme.dart';
import 'ui/common_widgets.dart';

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
    this.defaultUseTmux = true,
  });

  final HostProfile? host;
  final bool hasSavedPrivateKey;
  final bool defaultUseTmux;

  @override
  State<HostEditorPage> createState() => _HostEditorPageState();
}

class _HostEditorPageState extends State<HostEditorPage> {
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
  late bool _useTmux =
      widget.host?.useTmuxByDefault ?? widget.defaultUseTmux;
  late bool _pinned = widget.host?.pinned ?? false;
  late bool _hasSavedKey = widget.hasSavedPrivateKey;
  bool _showKeyInput = false;
  bool _forgetSavedKey = false;
  bool _keyValid = false;
  bool _keyEncrypted = false;
  bool _keyTooLong = false;

  void _onHostChanged(String raw) {
    if (!raw.contains('@')) return;
    final parsed = parseSshTarget(raw);
    if (parsed == null) return;
    setState(() {
      _host.text = parsed.host;
      if (_username.text.trim().isEmpty) _username.text = parsed.username;
      if (parsed.port != null) _port.text = '${parsed.port}';
    });
  }

  void _onKeyChanged(String raw) {
    final res = TermxPemKeyField.inspect(raw);
    setState(() {
      _keyValid = res.pem != null;
      _keyEncrypted = res.encrypted;
      _keyTooLong = res.tooLong;
    });
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    final l10n = context.l10n;
    final host = normalizeHostAddress(_host.text)!;
    final pem = _privateKey.text.trim().replaceAll('\r\n', '\n');
    if (_auth == AuthMethod.privateKey &&
        _showKeyInput &&
        pem.isNotEmpty &&
        !_keyValid) {
      showTermxToast(context, l10n.keyIncompleteToast);
      return;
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
    final l10n = context.l10n;
    final isEdit = widget.host != null;
    final rawKey = _privateKey.text.trim();
    final String? keyStatus = _keyTooLong
        ? l10n.keyTooLong
        : rawKey.isEmpty
        ? null
        : _keyValid
        ? (_keyEncrypted ? l10n.keyValidEncrypted : l10n.keyValidPlain)
        : l10n.keyInvalid;

    return Scaffold(
      backgroundColor: palette.bg,
      appBar: AppBar(
        title: Text(isEdit ? l10n.editHost : l10n.addHost),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: TermxSpacing.s3),
            child: TextButton(onPressed: _submit, child: Text(l10n.save)),
          ),
        ],
      ),
      body: TermxCanvasBackground(
        child: SafeArea(
          child: Form(
            key: _form,
            child: SingleChildScrollView(
              padding: TermxSpacing.editorScrollPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TermxCard(
                    color: palette.sheetGroup,
                    padding: TermxSpacing.cardPadding,
                    child: Column(
                      children: [
                        TextFormField(
                          controller: _name,
                          decoration: InputDecoration(
                            labelText: l10n.fieldName,
                            prefixIcon: const Icon(
                              Icons.label_outline_rounded,
                              size: TermxSizes.iconMd,
                            ),
                          ),
                          textInputAction: TextInputAction.next,
                        ),
                        const SizedBox(height: TermxSpacing.stackGap),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 5,
                              child: TextFormField(
                                controller: _host,
                                style: TermxTypography.mono(
                                  fontSize: TermxTypography.subSize,
                                  color: palette.ink,
                                ),
                                decoration: InputDecoration(
                                  labelText: l10n.fieldHost,
                                  hintText: '10.0.0.1',
                                ),
                                keyboardType: TextInputType.url,
                                autocorrect: false,
                                textInputAction: TextInputAction.next,
                                onChanged: _onHostChanged,
                                validator: (value) =>
                                    normalizeHostAddress(value ?? '') == null
                                    ? l10n.fieldHostInvalid
                                    : null,
                              ),
                            ),
                            const SizedBox(width: TermxSpacing.itemGap),
                            Expanded(
                              flex: 2,
                              child: TextFormField(
                                controller: _port,
                                style: TermxTypography.mono(
                                  fontSize: TermxTypography.subSize,
                                  color: palette.ink,
                                ),
                                decoration: InputDecoration(
                                  labelText: l10n.fieldPort,
                                ),
                                keyboardType: TextInputType.number,
                                textInputAction: TextInputAction.next,
                                validator: (value) {
                                  final port = int.tryParse(
                                    value?.trim() ?? '',
                                    radix: 10,
                                  );
                                  return port == null ||
                                          port < 1 ||
                                          port > 65535
                                      ? '1-65535'
                                      : null;
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: TermxSpacing.stackGap),
                        TextFormField(
                          controller: _username,
                          style: TermxTypography.mono(
                            fontSize: TermxTypography.subSize,
                            color: palette.ink,
                          ),
                          decoration: InputDecoration(
                            labelText: l10n.fieldUsername,
                            prefixIcon: const Icon(
                              Icons.person_outline_rounded,
                              size: TermxSizes.iconMd,
                            ),
                          ),
                          textInputAction: TextInputAction.next,
                          autocorrect: false,
                          validator: (v) =>
                              validateSshUsername(v, l10n: l10n),
                        ),
                        const SizedBox(height: TermxSpacing.stackGap),
                        TextFormField(
                          controller: _note,
                          decoration: InputDecoration(
                            labelText: l10n.fieldNote,
                            prefixIcon: const Icon(
                              Icons.notes_rounded,
                              size: TermxSizes.iconMd,
                            ),
                          ),
                          textInputAction: TextInputAction.done,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: TermxSpacing.s4),
                  TermxCard(
                    color: palette.sheetGroup,
                    padding: TermxSpacing.cardPadding,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TermxPillSegmentedControl<AuthMethod>(
                          value: _auth,
                          options: [
                            (AuthMethod.privateKey, l10n.authPrivateKey, null),
                            (AuthMethod.password, l10n.authPassword, null),
                          ],
                          onChanged: (v) => setState(() => _auth = v),
                        ),
                        if (_auth == AuthMethod.privateKey) ...[
                          const SizedBox(height: TermxSpacing.stackGap),
                          if (_hasSavedKey &&
                              !_forgetSavedKey &&
                              !_showKeyInput)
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
                                      l10n.savedKeyBanner,
                                      style: TermxTypography.sub(
                                        palette.ink,
                                        weight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () =>
                                        setState(() => _showKeyInput = true),
                                    child: Text(l10n.replace),
                                  ),
                                  TextButton(
                                    onPressed: () => setState(() {
                                      _forgetSavedKey = true;
                                      _hasSavedKey = false;
                                    }),
                                    child: Text(
                                      l10n.remove,
                                      style: TermxTypography.sub(
                                        palette.danger,
                                        weight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else if (!_showKeyInput)
                            TermxSecondaryButton(
                              label: l10n.configureKey,
                              icon: Icons.vpn_key_outlined,
                              onPressed: () =>
                                  setState(() => _showKeyInput = true),
                            )
                          else
                            TermxPemKeyField(
                              controller: _privateKey,
                              onChanged: _onKeyChanged,
                              isValid: _keyValid,
                              statusMessage: keyStatus,
                            ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: TermxSpacing.s4),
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
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            TermxSpacing.cardP,
                            TermxSpacing.s2,
                            TermxSpacing.cardP,
                            TermxSpacing.s3,
                          ),
                          child: TextFormField(
                            controller: _tmuxSession,
                            style: TermxTypography.mono(
                              fontSize: TermxTypography.subSize,
                              color: palette.ink,
                            ),
                            autocorrect: false,
                            decoration: InputDecoration(
                              labelText: l10n.defaultTmuxSession,
                              hintText: 'termx',
                              prefixIcon: const Icon(
                                Icons.layers_outlined,
                                size: TermxSizes.iconMd,
                              ),
                            ),
                            validator: (v) =>
                                validateTmuxSessionName(v, l10n: l10n),
                          ),
                        ),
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
                  const SizedBox(height: TermxSpacing.s6),
                  TermxPrimaryButton(
                    label: l10n.saveHost,
                    icon: Icons.check_rounded,
                    onPressed: _submit,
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
