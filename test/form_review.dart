part of 'terminal_workspace_test.dart';

extension _FormChecks on _PageReview {
  Finder get fields => find.byType(TextField);
  TextField field(int index) => tester.widget<TextField>(fields.at(index));
  Future<void> type(int index, String text) async {
    await tester.enterText(fields.at(index), text);
    await settle();
  }

  Future<void> action(TextInputAction action) async {
    await tester.testTextInput.receiveAction(action);
    await settle();
  }

  void expectFocus(int index) {
    expect(
      field(index).focusNode!.hasPrimaryFocus,
      isTrue,
      reason: 'Field $index',
    );
  }

  void aboveKeyboard(Finder finder, {bool errorText = false}) {
    final view = tester.view;
    final bottom =
        (view.physicalSize.height - view.viewInsets.bottom) /
        view.devicePixelRatio;
    final rect = tester.getRect(finder);
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(bottom));
    // The cursor handle has an invisible touch target below the caret.
    // Check the start of a validation message and the center of controls.
    final point = errorText ? const Alignment(-.92, 0) : Alignment.center;
    expect(finder.hitTestable(at: point), findsOneWidget);
  }
}

Future<void> _reviewFormKeyboard(_PageReview r) async {
  await r.stage(const SizedBox.expand());
  final result = showHostEditorSheet(r.context, defaultUseTmux: true);
  await r.settle();
  r.tester.view.physicalSize = const Size(640, 1136);
  r.tester.view.viewInsets = const FakeViewPadding(bottom: 480);
  await r.settle();
  await r.type(0, 'deploy@edge.example');
  for (var i = 1; i <= 3; i++) {
    await r.action(TextInputAction.next);
    r.expectFocus(i);
    r.aboveKeyboard(r.fields.at(i));
    r.aboveKeyboard(find.text('保存'));
    if (i == 2) {
      await r.check('107-窄屏密码与键盘避让', r.fields.at(i));
      await r.tip('显示密码');
      expect(r.field(i).obscureText, isFalse);
      expect(r.field(i).enableIMEPersonalizedLearning, isFalse);
      expect(r.field(i).enableSuggestions, isFalse);
      await r.tip('隐藏密码');
    }
  }
  await r.type(3, 'build:bad');
  await r.label('保存');
  await r.text('108-默认会话校验', '会话名不能包含 . 或 :');
  r.aboveKeyboard(find.text('会话名不能包含 . 或 :'), errorText: true);
  await r.type(0, 'bad');
  await r.label('保存');
  r.expectFocus(0);
  r.aboveKeyboard(find.text('请输入 user@host 或 user@host:port'), errorText: true);
  await r.text('109-多个错误定位首项', '请输入 user@host 或 user@host:port');
  await r.type(0, 'deploy@edge.example');
  await r.type(3, 'build');
  await r.action(TextInputAction.done);
  expect((await result)!.profile.defaultTmuxSession, 'build');
  final quick = showHostEditorSheet(r.context, quickConnect: true);
  await r.settle();
  await r.type(0, 'dev@edge.example');
  await r.action(TextInputAction.next);
  r.expectFocus(1);
  await r.action(TextInputAction.done);
  expect((await quick)!.connectAfterSave, isTrue);
}

Future<void> _reviewNarrowForms(_PageReview r) async {
  r.tester.view.physicalSize = const Size(640, 1136);
  r.tester.platformDispatcher.textScaleFactorTestValue = 1.3;
  addTearDown(r.tester.platformDispatcher.clearTextScaleFactorTestValue);
  await r.stage(const SizedBox.expand(), locale: const Locale('en'));
  const name =
      'production-eu-central-deployment-2026-readonly-configuration-key';
  final result = showHostEditorSheet(
    r.context,
    vaultKeys: [
      StoredKeyProfile(
        id: 'shared',
        name: name,
        keyType: 'OpenSSH',
        encrypted: false,
        createdAt: DateTime(2026),
      ),
    ],
  );
  await r.settle();
  await r.type(0, 'ops@host.example');
  await r.label('Key');
  await r.tester.ensureVisible(find.text('Auth'));
  await r.text('110-英文长密钥与大字体', name);
  expect(r.field(1).textInputAction, TextInputAction.done);
  await r.type(1, 'Edge');
  await r.action(TextInputAction.done);
  expect((await result)!.profile.keyId, 'shared');
  unawaited(
    showHostEditorSheet(r.context, host: _host('node'), hasSavedPassword: true),
  );
  await r.settle();
  await r.tester.ensureVisible(find.text('Replace'));
  await r.text('111-英文已保存密码', 'Replace');
  await r.label('Replace');
  await r.type(2, '');
  r.tester.view.physicalSize = const Size(1136, 640);
  r.tester.view.viewInsets = const FakeViewPadding(bottom: 300);
  await r.settle();
  r.expectFocus(2);
  await r.tester.ensureVisible(r.fields.at(2));
  await r.check('112-横屏键盘避让', r.fields.at(2));
  r.aboveKeyboard(r.fields.at(2));
  await r.tester.ensureVisible(find.byType(TermxPrimaryButton));
  await r.settle();
  r.aboveKeyboard(find.byType(TermxPrimaryButton));
}

Future<void> _reviewCredentialForms(_PageReview r) async {
  await r.stage(const SizedBox.expand());
  final saved = showCredentialsSheet(
    r.context,
    host: r.host,
    savedPassword: 'placeholder',
  );
  await r.settle();
  expect(r.field(0).controller!.text, isEmpty);
  expect(find.byTooltip('显示密码'), findsNothing);
  await r.text('113-复用已保存密码', '已保存密码');
  await r.label('连接');
  expect((await saved)!.password, 'placeholder');
  unawaited(showCredentialsSheet(r.context, host: r.host));
  await r.settle();
  await r.label('连接');
  expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
  await r.check('114-认证密码为空', r.fields);
  await r.label('取消');
  unawaited(showKeyVaultSheet(r.context, vault: r.vault));
  await r.settle();
  await r.label('添加密钥');
  await r.label('保存');
  await r.text('115-密钥双项校验', '请输入密钥名称');
  r.expectFocus(0);
  await r.type(0, '发布密钥');
  await r.action(TextInputAction.next);
  r.expectFocus(1);
  expect(r.field(1).enableIMEPersonalizedLearning, isFalse);
  await r.type(1, 'invalid input');
  await r.label('保存');
  await r.text('116-密钥格式提示', '私钥格式无效');
  await r.close();
  await r.close();
  unawaited(showHostEditorSheet(r.context, quickConnect: true));
  await r.settle();
  await r.type(0, 'dev@edge.example');
  await r.label('私钥');
  await r.type(1, 'invalid input');
  await r.label('连接');
  r.expectFocus(1);
  await r.text('117-临时连接私钥校验', '私钥格式不完整');
  await r.label('密码');
  expect(r.field(1).obscureText, isTrue);
  await r.close();
  // Synthetic metadata exercises the passphrase form without storing a real key.
  final keyHost = r.host.copyWith(authMethod: AuthMethod.privateKey);
  final data = base64Encode(List<int>.filled(16, 0));
  final encrypted =
      '-----BEGIN RSA PRIVATE KEY-----\nProc-Type: 4,ENCRYPTED\nDEK-Info: AES-128-CBC,00000000000000000000000000000000\n\n$data\n-----END RSA PRIVATE KEY-----';
  unawaited(
    showCredentialsSheet(r.context, host: keyHost, savedPrivateKey: encrypted),
  );
  await r.settle();
  await r.action(TextInputAction.done);
  await r.check('127-已保存密钥口令', find.text('私钥口令'));
  expect(find.text('请输入口令'), findsOneWidget);
  r.expectFocus(0);
  expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
  await r.tip('显示密码');
  await r.label('其他私钥');
  await r.label('连接');
  await r.text('128-更换认证密钥', '请输入私钥');
  await r.label('已保存私钥');
  expect(r.field(0).obscureText, isTrue);
  await r.close();
  unawaited(
    showHostEditorSheet(
      r.context,
      host: keyHost,
      hasSavedPrivateKey: true,
      hasFingerprint: true,
    ),
  );
  await r.settle();
  await r.text('129-编辑主机安全选项', '已保存私钥');
  await r.label('更换');
  await r.type(1, 'edge-01');
  await r.action(TextInputAction.next);
  r.expectFocus(2);
  expect(r.field(2).keyboardType, TextInputType.multiline);
}

Future<void> _reviewImportForm(_PageReview r) async {
  r.tester.view.physicalSize = const Size(640, 1136);
  await r.stage(const SizedBox.expand());
  final imported = <HostProfile>[];
  unawaited(
    showHostTransferSheet(
      r.context,
      hosts: [r.host],
      onImportHosts: (hosts) async {
        imported.addAll(hosts);
      },
    ),
  );
  await r.settle();
  await r.type(0, '{"hosts":[{');
  await r.text('118-导入格式错误', '未找到有效主机，请检查 SSH 配置或 JSON 格式');
  expect(
    r.tester
        .widget<TermxPrimaryButton>(find.byType(TermxPrimaryButton))
        .onPressed,
    isNull,
  );
  await r.type(0, exportHostsToJson([r.host]));
  await r.text('119-导入重复主机', '1 台主机已存在');
  await r.type(
    0,
    '[{"host":42},{"host":"edge-01.example","username":"user"},{"host":"valid.example","username":"deploy"}]',
  );
  await r.text('120-部分有效的导入', '已跳过 1 条无效记录');
  await r.label('导入 1 台主机');
  expect(imported.single.host, 'valid.example');
  await r.tester.pump(TermxMotion.toast + TermxMotion.fast);
}

Future<void> _reviewSftpForms(_PageReview r) async {
  final backend = _FakeSftpBackend(
    {
      '/srv/app': [_reviewEntry('app.conf')],
    },
    contents: {'/srv/app/app.conf': 'original'},
  );
  await r.stage(
    SftpPane(
      host: r.host,
      lease: null,
      backendOverride: backend,
      onBack: () {},
    ),
  );
  await r.tip('前往目录');
  await r.type(0, '');
  await r.action(TextInputAction.go);
  await r.text('121-目录路径校验', '请输入有效的目录路径');
  expect(backend.listedDirectories, ['/srv/app']);
  await r.tip('取消');
  await r.tip('新建');
  await r.label('新建目录');
  await r.type(0, '../bad');
  await r.label('创建');
  r.expectFocus(0);
  await r.text('122-新建目录校验', r.context.l10n.invalidName('../bad'));
  await r.close();
  await r.tester.longPress(find.text('app.conf'));
  await r.settle();
  await r.label('重命名');
  final controller = r.field(0).controller!;
  expect(controller.selection.textInside(controller.text), 'app');
  await r.label('保存');
  expect(backend.renamed, isEmpty);
  await r.tip('新建');
  await r.label('新建文本文件');
  await r.type(0, 'app.conf');
  await r.action(TextInputAction.next);
  await r.type(1, 'draft');
  await r.label('创建');
  await r.text('123-文件重名保留草稿', '已存在同名项目：app.conf');
  expect(backend.contents['/srv/app/app.conf'], 'original');
  r.expectFocus(0);
  expect(r.field(1).controller!.text, 'draft');
  await r.type(0, 'next.conf');
  await r.label('创建');
  expect(backend.contents['/srv/app/next.conf'], 'draft');
  await r.tester.pump(TermxMotion.toast + TermxMotion.fast);
}

Future<void> _reviewTmuxForms(_PageReview r) async {
  await r.stage(const SizedBox.expand());
  unawaited(showTmuxSessionSheet(r.context, localNames: {}));
  await r.settle();
  await r.type(0, 'build.bad');
  await r.label('创建并进入');
  await r.text('124-新建会话校验', '会话名不能包含 . 或 :');
  await r.close();
  final result = showRenameSessionSheet(
    r.context,
    hostName: r.host.name,
    currentName: 'build',
  );
  await r.settle();
  final controller = r.field(0).controller!;
  expect(controller.selection.textInside(controller.text), 'build');
  await r.type(0, '');
  await r.action(TextInputAction.done);
  await r.text('125-重命名会话校验', '请输入会话名');
  r.expectFocus(0);
  await r.type(0, 'deploy');
  await r.action(TextInputAction.done);
  expect(await result, 'deploy');
  final session = showTermxSheet<SessionActionResult>(
    r.context,
    floating: true,
    builder: (_) => SessionActionsSheet(
      hostName: r.host.name,
      sessionLabel: 'deploy',
      tmuxSession: 'deploy',
      isConnected: true,
    ),
  );
  await r.settle();
  await r.type(0, 'deploy.bad');
  await r.label('保存名称');
  await r.text('126-已连接会话操作', '会话名不能包含 . 或 :');
  await r.type(0, 'deploy-2');
  await r.action(TextInputAction.done);
  expect(await session, (kind: SessionActionKind.rename, newName: 'deploy-2'));
}
