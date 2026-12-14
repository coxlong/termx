part of 'terminal_workspace_test.dart';

// Exercise states that only appear after navigating, failing or retrying.
extension _SecondaryReview on _PageReview {
  void compact({double scale = 1.35}) {
    tester.view.physicalSize = const Size(640, 1136);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  void expectUncut(String label) {
    final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(
        of: find.text(label).last,
        matching: find.byType(RichText),
      ),
    );
    expect(paragraph.didExceedMaxLines, isFalse, reason: label);
  }

  Future<void> see(Finder finder) async {
    await tester.ensureVisible(finder.last);
    await settle();
  }

  Future<void> dismissToast() async {
    await tester.pump(TermxMotion.toast + TermxMotion.fast);
    await settle();
  }
}

class _ReviewTrustedStore extends _HostStore {
  _ReviewTrustedStore(super.hosts);
  final cleared = <String>[];
  @override
  Future<String?> readFingerprint(HostProfile host) async => 'test';
  @override
  Future<void> forgetFingerprint(HostProfile host) async =>
      cleared.add(host.id);
}

Future<void> _reviewHomeDetails(_PageReview r) async {
  final store = _ReviewTrustedStore([r.host, _host('archive')]);
  r.settings.setGestureTipDismissed(false);
  await r.pump(
    MainApp(store: store, settingsController: r.settings, keyVault: r.vault),
  );
  await r.check('130-首次手势提示', find.byTooltip('不再提示'));
  await r.label('左滑主机查看负载，左滑会话可关闭');
  await r.close();
  await r.tip('不再提示');
  expect(r.settings.settings.gestureTipDismissed, isTrue);
  await r.tap(find.byTooltip('更多').last);
  await r.label('置顶主机');
  await r.text('131-置顶主机', 'archive');
  expect(store.hosts.last.pinned, isTrue);
  expect(
    r.tester.getTopLeft(find.text('archive')).dy,
    lessThan(r.tester.getTopLeft(find.text('edge-01')).dy),
  );
  await r.tester.longPress(find.text('edge-01'));
  await r.settle();
  await r.label('编辑');
  await r.label('清除主机指纹');
  await r.label('保存');
  await r.text('132-清除指纹确认', '清除主机指纹？');
  await r.label('取消');
  expect(store.cleared, isEmpty);

  await r.stage(const SizedBox.expand());
  final result = showHostEditorSheet(
    r.context,
    host: r.host,
    hasMemoryCredentials: true,
  );
  await r.settle();
  await r.label('清除密码');
  await r.text('133-清除会话缓存凭据', '清除密码');
  await r.label('保存');
  expect((await result)!.forgetSavedPassword, isTrue);

  unawaited(
    showHostEditorSheet(r.context, host: r.host, hasSavedPassword: true),
  );
  await r.settle();
  await r.type(0, 'dev@other.example');
  await r.text('134-变更目标主机', r.context.l10n.targetChangedCredNotice);
  expect(find.text('已保存密码'), findsNothing);
  await r.close();

  unawaited(
    showHostEditorSheet(
      r.context,
      host: r.host.copyWith(
        authMethod: AuthMethod.privateKey,
        keyId: 'missing',
      ),
    ),
  );
  await r.settle();
  await r.text('135-关联密钥已删除', r.context.l10n.vaultKeyMissing);
  expect(find.byType(TermxPemKeyField), findsOneWidget);
  await r.close();
  final auth = showCredentialsSheet(
    r.context,
    host: r.host,
    savedPassword: 'placeholder',
    initialError: '认证失败',
  );
  await r.settle();
  await r.text('136-认证失败重试', '认证失败');
  expect(r.field(0).controller!.text, isEmpty);
  await r.type(0, 'replacement');
  await r.action(TextInputAction.done);
  expect((await auth)!.password, 'replacement');
}

Future<void> _reviewSettingsDetails(_PageReview r) async {
  var fail = true;
  final settings = SettingsController(
    initial: r.settings.settings,
    persist: false,
    saver: (value) async {
      if (fail) throw StateError('unavailable');
    },
  );
  addTearDown(settings.dispose);
  await r.pump(
    MainApp(
      store: _HostStore([r.host]),
      settingsController: settings,
      keyVault: r.vault,
    ),
  );
  await r.tip('设置');
  await r.label('按键震动');
  await r.see(find.text('保存失败，请重试'));
  await r.text('137-设置保存失败', '保存失败，请重试');
  fail = false;
  await r.tip('重试');
  expect(settings.saveFailed, isFalse);
  r.compact();
  await r.settle();
  await r.label('终端配色');
  await r.see(find.text('终端配色'));
  await r.text('138-窄屏大字调色板', 'Solarized');
  for (final preset in TerminalPaletteId.values) {
    final label = TermxL10n.of(r.tester.element(find.byType(TermxSheetFrame)))
        .paletteLabel(preset);
    r.expectUncut(label);
    await r.tap(find.text(label).last);
    expect(settings.settings.terminalPalette, preset);
  }
  // A fixed terminal palette also overrides the terminal's sheet brightness.
  await r.label('跟随外观');
  expect(settings.settings.terminalPalette, TerminalPaletteId.adaptive);
  await r.label('终端配色');
  await r.label('English');
  await r.see(find.text('Font Size'));
  await r.tip('Increase font size');
  await r.text('139-窄屏英文设置', '14.0 pt');
  await r.tip('Close');
  await r.label('edge-01');
  await r.text('140-窄屏英文认证', 'SSH Password');
  final brightness = r.mode == ThemeMode.dark
      ? Brightness.dark
      : Brightness.light;
  expect(
    Theme.of(r.tester.element(find.text('Connect'))).brightness,
    brightness,
  );
  r.expectUncut('Connect');
  await r.label('Cancel');
  final title = find.byType(SessionTitle);
  final hostLabel = find.descendant(of: title, matching: find.text('edge-01'));
  final sessionLabel = find.descendant(of: title, matching: find.text('termx'));
  expect(
    r.tester.getBottomLeft(hostLabel).dy,
    lessThanOrEqualTo(r.tester.getTopLeft(sessionLabel).dy),
  );
  expect(r.tester.getSize(title).height, lessThanOrEqualTo(TermxSizes.topBar));
  await r.tip('More');
  await r.text('141-窄屏英文会话菜单', 'New on another host');
  expect(
    Theme.of(r.tester.element(find.text('New on another host'))).brightness,
    brightness,
  );
}

class _ReviewVault extends _InMemoryKeyVault {
  final first = Completer<List<StoredKeyProfile>>();
  int attempts = 0;
  @override
  Future<List<StoredKeyProfile>> loadKeys() =>
      attempts++ == 0 ? first.future : super.loadKeys();
}

Future<void> _reviewVaultRecovery(_PageReview r) async {
  await r.stage(const SizedBox.expand());
  final vault = _ReviewVault();
  unawaited(showKeyVaultSheet(r.context, vault: vault));
  await r.check('142-密钥库读取中', find.byType(CircularProgressIndicator));
  vault.first.completeError(StateError('unavailable'));
  await r.text('143-密钥库读取失败', '无法读取密钥库');
  expect(find.text('添加密钥'), findsNothing);
  await r.label('重试');
  expect(find.text('添加密钥'), findsOneWidget);
  await r.close();
  unawaited(
    showHostTransferSheet(r.context, hosts: [], onImportHosts: (_) async {}),
  );
  await r.settle();
  await r.label('导出');
  await r.text('144-无主机可导出', r.context.l10n.exportEmpty);
  expect(find.text('保存文件'), findsNothing);
  await r.close();
  var fail = true;
  unawaited(
    showHostTransferSheet(
      r.context,
      hosts: [r.host],
      onImportHosts: (items) async {
        if (fail) throw StateError('unavailable');
      },
    ),
  );
  await r.settle();
  const input = 'Host server\n  HostName server.example\n  User ops';
  await r.type(0, input);
  await r.label('导入 1 台主机');
  await r.text('145-导入失败保留输入', '保存失败，请重试');
  expect(find.text('导入 1 台主机').hitTestable(), findsOneWidget);
  expect(r.field(0).controller!.text, input);
  fail = false;
  await r.label('导入 1 台主机');
  expect(r.fields, findsNothing);
  await r.dismissToast();
}

Future<void> _reviewTrustDetails(_PageReview r) async {
  r.compact();
  await r.stage(const SizedBox.expand(), locale: const Locale('en'));
  const endpoint = 'production-db-01.eu1.internal.example.com:2222';
  const fingerprint = 'SHA256:9MSr7+81Xa52wJRxZb/uAQp9istHs4d6gACpcR2tD0s';
  final verify = showHostKeyVerifySheet(
    r.context,
    endpoint: endpoint,
    algorithm: 'ssh-ed25519',
    fingerprint: fingerprint,
  );
  await r.settle();
  await r.see(find.text('Trust & Connect'));
  await r.text('146-英文长地址核对指纹', 'Trust & Connect');
  r.expectUncut(r.context.l10n.firstConnectSubtitle(endpoint));
  r.expectUncut('Trust & Connect');
  await r.label('Cancel');
  expect(await verify, isFalse);
  final mismatch = showHostKeyMismatchSheet(
    r.context,
    endpoint: endpoint,
    savedFingerprint: fingerprint,
    receivedFingerprint: 'SHA256:6uPWRvrEbn1vt9txkwB4Aa7Z0Aex2+6WHLp3FqP7ExI',
    algorithm: 'ssh-ed25519',
  );
  await r.settle();
  await r.see(find.text('Trust Anyway'));
  await r.text('147-窄屏指纹变更确认', 'Trust Anyway');
  r.expectUncut('Trust Anyway');
  r.expectUncut('Disconnect');
  await r.label('Disconnect');
  expect(await mismatch, isFalse);
  unawaited(
    showHostTransferSheet(
      r.context,
      hosts: [r.host],
      onImportHosts: (_) async {},
    ),
  );
  await r.settle();
  await r.label('Export');
  await r.see(find.text('Copy All'));
  await r.text('148-英文导出操作', 'Copy All');
  r.expectUncut('Save File');
  r.expectUncut('Copy All');
}

Future<void> _reviewTmuxRecovery(_PageReview r) async {
  r.compact();
  await r.stage(const SizedBox.expand());
  final listing = Completer<List<TmuxSessionInfo>>();
  var tries = 0;
  const session = 'production-worker-reload-2026-12-14-node-05';
  final result = showTmuxSessionSheet(
    r.context,
    localNames: {'work'},
    hostLabel: 'edge-01',
    loadSessions: () async {
      if (tries++ == 0) return listing.future;
      return [const TmuxSessionInfo(id: r'$3', name: session)];
    },
    onKillSession: (_) async =>
        fail('Cancelled action must not kill a session'),
  );
  await r.check('150-tmux正在获取列表', find.byType(LinearProgressIndicator));
  await r.type(0, 'my-task');
  listing.completeError(StateError('failed'));
  await r.text('151-tmux列表失败重试', '无法获取会话列表');
  await r.label('重试');
  expect(r.field(0).controller!.text, 'my-task');
  await r.tip('结束远端 tmux');
  await r.text('152-长会话名结束确认', '结束远端 tmux');
  r.expectUncut(r.context.l10n.confirmKillRemoteTmuxTitle);
  r.expectUncut('edge-01 · $session');
  r.expectUncut('结束远端 tmux');
  await r.label('取消');
  await r.label('创建并进入');
  expect(await result, 'my-task');
}

class _ReviewFiles extends _FakeSftpBackend {
  _ReviewFiles()
    : super(
        {
          '/srv/app': [
            _reviewEntry('logs'),
            _reviewEntry('app.conf'),
            _reviewEntry('empty.txt'),
            _reviewEntry('legacy.txt'),
            _file('original.conf', symlink: true),
            _file('print.pipe', special: true),
            _file('wallpaper.png', size: 12 * 1024 * 1024),
          ],
          '/srv/app/logs': [_reviewEntry('.config')],
        },
        contents: {
          '/srv/app/app.conf': 'port = 8080\nmode = auto',
          '/srv/app/original.conf': 'port = 443',
        },
        unavailableDirectories: {'/srv/app/private'},
      );
  static SftpEntry _file(
    String name, {
    bool symlink = false,
    bool special = false,
    int size = 100,
  }) => SftpEntry(
    name: name,
    fullPath: '/srv/app/$name',
    kind: classifyFileKind(name),
    sizeBytes: size,
    permissions: symlink
        ? 'lrwxrwxrwx'
        : special
        ? 'prw-------'
        : '-rw-r--r--',
    isSymlink: symlink,
    isSpecialFile: special,
  );
  final read = Completer<SftpReadResult>();
  final save = Completer<void>();
  var firstSave = true;
  @override
  Future<SftpReadResult> readFilePreview(
    String path, {
    int maxBytes = 512 * 1024,
    void Function(double)? onProgress,
  }) {
    if (path.endsWith('legacy.txt')) return read.future;
    if (path.endsWith('print.pipe') || path.endsWith('wallpaper.png')) {
      fail('Special files and oversized images must never be fetched');
    }
    return super.readFilePreview(path);
  }

  @override
  Future<void> writeFileBytes(
    String path,
    Uint8List bytes, {
    void Function(double)? onProgress,
    SftpFileVersion? expectedVersion,
  }) async {
    if (firstSave) {
      firstSave = false;
      await save.future;
    }
    await super.writeFileBytes(
      path,
      bytes,
      onProgress: onProgress,
      expectedVersion: expectedVersion,
    );
  }
}

Future<void> _reviewDirectoryDetails(_PageReview r) async {
  final backend = _ReviewFiles();
  await r.stage(
    SftpPane(
      host: r.host,
      lease: null,
      backendOverride: backend,
      onBack: () {},
    ),
  );
  await r.tip('按大小');
  await r.text('153-目录按大小排序', '大小');
  expect(
    r.tester.getTopLeft(find.text('wallpaper.png')).dy,
    lessThan(r.tester.getTopLeft(find.text('app.conf')).dy),
  );
  await r.tester.longPress(find.text('logs'));
  await r.text('154-目录长按操作', '复制路径');
  expect(find.text('下载'), findsNothing);
  await r.label('重命名');
  await r.text('155-目录重命名', '目录名');
  expect(r.field(0).controller!.selection.textInside('logs'), 'logs');
  await r.close();
  await r.label('logs');
  await r.text('156-目录只有隐藏文件', '显示隐藏文件');
  await r.label('显示隐藏文件');
  expect(find.text('.config'), findsOneWidget);
  await r.label('app');
  await r.tip('前往目录');
  await r.type(0, 'private');
  await r.action(TextInputAction.go);
  await r.text('157-目录访问失败', '无法访问 /srv/app/private');
  expect(r.field(0).controller!.text, 'private');
  await r.dismissToast();
  await r.type(0, 'logs');
  await r.action(TextInputAction.go);
  expect(find.text('.config'), findsOneWidget);
  await r.label('app');
  await r.tester.longPress(find.text('print.pipe'));
  await r.text('158-特殊文件操作', '复制路径');
  expect(find.text('下载'), findsNothing);
  await r.close();

  for (final (name, title) in [
    ('logs', '删除目录？'),
    ('original.conf', '删除符号链接？'),
  ]) {
    await r.tester.longPress(find.text(name));
    await r.settle();
    await r.label('删除');
    expect(find.text(title), findsOneWidget);
    r.expectUncut('edge-01 · /srv/app/$name');
    await r.label('取消');
  }
  expect(backend.removed, isEmpty);
}

Future<void> _reviewPreviewDetails(_PageReview r) async {
  final backend = _ReviewFiles();
  await r.stage(
    SftpPane(
      host: r.host,
      lease: null,
      backendOverride: backend,
      onBack: () {},
    ),
  );
  await r.label('legacy.txt');
  await r.text('159-文件预览读取中', '读取中…');
  final bytes = Uint8List.fromList([67, 97, 102, 233, 10]);
  backend.read.complete(
    SftpReadResult(bytes: bytes, totalBytes: bytes.length, truncated: false),
  );
  await r.text('160-非UTF8只读文件', r.context.l10n.previewNonUtf8ReadOnly);
  expect(find.text('编辑'), findsNothing);
  await r.back();
  await r.label('print.pipe');
  await r.text('161-系统特殊文件', r.context.l10n.previewSpecialFileHint);
  await r.tip('更多');
  expect(find.text('下载到本地'), findsNothing);
  await r.back();
  await r.back();
  await r.label('wallpaper.png');
  await r.text('162-超大图片提示', r.context.l10n.previewImageTooLarge);
  expect(find.text('下载到本地'), findsOneWidget);
  await r.back();
  await r.label('original.conf');
  await r.text('163-符号链接只读', r.context.l10n.previewSymlinkReadOnly);
  expect(r.field(0).readOnly, isTrue);
  expect(find.text('编辑'), findsNothing);
  await r.back();
  await r.label('empty.txt');
  await r.text('164-空文本文件', r.context.l10n.previewEmpty);
  await r.label('编辑');
  expect(r.field(0).readOnly, isFalse);
  r.expectFocus(0);
  expect(find.text(r.context.l10n.previewEmpty), findsNothing);
  await r.back();
  await r.back();
  await r.label('app.conf');
  await r.tip('在文件中查找');
  await r.type(0, 'missing');
  await r.text('165-文件查找无匹配', '0/0');
  expect(
    r.tester
        .widget<IconButton>(
          find.ancestor(
            of: find.byTooltip('下一个匹配项'),
            matching: find.byType(IconButton),
          ),
        )
        .onPressed,
    isNull,
  );
  await r.type(0, 'port');
  expect(find.text('1/1'), findsOneWidget);
}

Future<void> _reviewEditorRecovery(_PageReview r) async {
  final backend = _ReviewFiles();
  r.compact();
  await r.stage(
    SftpPane(
      host: r.host,
      lease: null,
      backendOverride: backend,
      onBack: () {},
    ),
    locale: const Locale('en'),
  );
  await r.label('app.conf');
  await r.tip('Edit');
  await r.type(0, 'port = 9090');
  r.tester.view.viewInsets = const FakeViewPadding(bottom: 480);
  await r.settle();
  await r.check('166-小屏编辑保存', r.fields);
  r.aboveKeyboard(r.fields);
  await r.label('Save');
  await r.check('167-保存上传中', find.byType(LinearProgressIndicator));
  expect(r.field(0).readOnly, isTrue);
  await r.back();
  expect(find.byType(LinearProgressIndicator), findsOneWidget);
  backend.save.completeError(const SftpSafeReplaceUnavailable());
  await r.text('168-安全保存失败保留草稿', r.context.l10n.sftpSafeReplaceUnavailable);
  expect(r.field(0).controller!.text, 'port = 9090');
  expect(r.field(0).readOnly, isFalse);
  await r.dismissToast();
  await r.label('Save');
  r.tester.view.resetViewInsets();
  await r.settle();
  expect(backend.contents['/srv/app/app.conf'], 'port = 9090');
  await r.dismissToast();

  await r.tip('New');
  await r.label('New Text File');
  await r.type(0, '../bad');
  r.tester.view.physicalSize = const Size(1136, 640);
  r.tester.view.viewInsets = const FakeViewPadding(bottom: 350);
  await r.settle();
  await r.action(TextInputAction.next);
  await r.text('169-横屏新建文件校验', r.context.l10n.invalidName('../bad'));
  r.expectFocus(0);
  await r.type(0, 'settings.ini');
  await r.action(TextInputAction.next);
  r.expectFocus(1);
  r.aboveKeyboard(r.fields.last);
  await r.type(1, 'debug = false');
  await r.check('170-横屏文件草稿', r.fields.last);
}

Future<void> _reviewLogStates(_PageReview r) async {
  await r.stage(const SizedBox.expand());
  void open(List<String>? lines) {
    unawaited(
      openLogTail(
        r.context,
        lease: null,
        hostName: 'edge-01',
        path: '/srv/app/worker.log',
        initialLines: lines,
      ),
    );
  }

  open([]);
  await r.text('171-等待实时日志', '等待新日志输出…');
  expect(find.byTooltip('复制'), findsNothing);
  await r.back();
  open([
    '12:05:30 INFO  Health check passed',
    '12:05:35 INFO  Health check passed',
  ]);
  await r.settle();
  await r.tip('暂停');
  await r.check('172-暂停日志', find.byTooltip('继续'));
  await r.tip('继续');
  expect(find.byTooltip('暂停'), findsOneWidget);
  await r.back();
  open(null);
  await r.text('173-日志连接中断', r.context.l10n.sftpTailFailed);
  expect(find.byTooltip('暂停'), findsNothing);
  expect(find.text('重试'), findsNothing);
  await r.back();

  final messenger = r.tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') {
      throw PlatformException(code: 'unavailable');
    }
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  open(['12:05:30 INFO  Health check passed']);
  await r.settle();
  await r.tip('复制');
  await r.text('174-复制失败反馈', r.context.l10n.copyFailed);
  expect(find.text(r.context.l10n.copied), findsNothing);
  await r.dismissToast();
}

Future<void> _reviewTerminalRecovery(_PageReview r) async {
  final f = _WorkspaceFixture();
  await r.stage(f.home(r.settings));
  await r.label('edge-01');
  final view = r.tester.widget<TerminalView>(find.byType(TerminalView));
  final t = view.terminal;
  t.write(
    '\x1b[32mops@edge-01\x1b[0m:~\$ cat app.conf\r\nport = 8080\r\nworker = 4\r\n',
  );
  await r.settle();
  view.controller!.setSelection(
    t.buffer.createAnchor(0, 1),
    t.buffer.createAnchor(11, 1),
  );
  await r.text('175-终端选区操作', '复制');
  await r.tip('关闭');
  for (var n = 1; n <= 80; n++) {
    t.write('task $n    completed\r\n');
  }
  await r.settle();
  final scroll = view.scrollController!;
  expect(scroll.position.maxScrollExtent, greaterThan(0));
  scroll.jumpTo(0);
  await r.text('176-终端回到最新输出', '回到底部');
  await r.label('回到底部');
  expect(scroll.position.extentAfter, lessThan(1));
  await r.tester.longPress(find.text('Ctrl'));
  r.tester.view.viewInsets = const FakeViewPadding(bottom: 610);
  await r.check('177-键盘与锁定快捷键', find.byTooltip('隐藏键盘'));
  await r.tester.drag(find.byType(ExtraKeysBar), const Offset(-540, 0));
  await r.check('178-横向滚动快捷键', find.byType(ExtraKeysBar));
  r.aboveKeyboard(find.byType(ExtraKeysBar));
  await r.tip('隐藏键盘');
  r.tester.view.resetViewInsets();
  await r.settle();
  expect(find.byTooltip('显示键盘'), findsOneWidget);
  await r.tip('新建 SSH');
  final gesture = await r.tester.startGesture(const Offset(260, 365));
  await gesture.moveBy(const Offset(-35, 0));
  await r.tester.pump();
  await gesture.moveBy(const Offset(-110, 0));
  await r.check('179-滑动会话预览', find.byType(SessionPeekPill));
  await gesture.up();
  await r.settle();
  r.compact();
  var opened = false;
  final chrome = TerminalPaletteId.adaptive.resolveChrome(
    Theme.of(r.context).brightness,
  );
  await r.stage(
    ColoredBox(
      color: chrome.bg,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            width: double.infinity,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DisconnectedPill(
                  message: TermxL10n.forLocale(const Locale('en')).tmuxNotFound,
                  chrome: chrome,
                  onReconnect: () => fail('Should open a plain shell'),
                  onClose: () {},
                  onReconnectWithPrompt: () {},
                  onOpenPlainShell: () => opened = true,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
    locale: const Locale('en'),
  );
  await r.text('180-tmux不可用改用SSH', 'Open Plain SSH');
  r.expectUncut('Open Plain SSH');
  await r.label('Open Plain SSH');
  expect(opened, isTrue);
}

Future<void> _reviewMonitorRecovery(_PageReview r) async {
  await r.stage(const SizedBox.expand());
  final client = _FakeSshClient();
  final lease = SshClientLease(client, target: r.host.sshTarget);
  addTearDown(lease.release);
  final opening = Completer<SSHSession>();
  client.onExecute = () => opening.future;
  unawaited(
    showServerMonitorSheet(
      r.context,
      host: r.host,
      connections: _TestConnections(lease, _HostStore([r.host])),
    ),
  );
  await r.check('181-监控首次采样', find.byType(CircularProgressIndicator));
  opening.completeError(StateError('denied'));
  await r.text('182-监控采样失败', r.context.l10n.monitorLoadFailed);
  client.onExecute = null;
  final out = utf8.encode(
    '===OS===\nDebian\n===LOAD===\n0.10 0.36 0.21\n===UPTIME===\n120\n===CORES===\n4\n===MEM===\nMemTotal: 8388608\nMemAvailable: 5242880\n===DISK===\n/dev/vda1 83886080 20971520 62914560 25% /\n',
  );
  client.onRun = (_) => SSHRunResult(
    output: out,
    stdout: out,
    stderr: Uint8List(0),
    exitCode: 0,
    exitSignal: null,
  );
  await r.label('重试');
  await r.text('183-监控部分指标不可用', '25%');
  expect(find.text('—'), findsWidgets);
  client.onExecute = () async => throw StateError('temporarily unavailable');
  await r.tip('刷新');
  await r.text('184-刷新失败保留上一份数据', r.context.l10n.monitorRefreshFailed);
  expect(find.text('25%'), findsOneWidget);
  lease.markDead();
  await r.tester.pump(const Duration(seconds: 3));
  await r.text('185-监控中断与重连', '重连');
  expect(find.text('25%'), findsOneWidget);
  await r.close();
}

Future<void> _reviewWideScreens(_PageReview r) async {
  r.tester.view.physicalSize = const Size(2048, 1536);
  final f = _WorkspaceFixture();
  await r.stage(f.home(r.settings));
  await r.label('edge-01');
  await r.tip('文件管理');
  await r.text('186-平板独立文件会话', 'app.conf');
  await r.tap(find.byType(SessionHeader));
  await r.text('187-平板会话切换', '切换会话');
  await r.label('SSH');
  await r.tip('返回主机');
  await r.text('188-平板工作区', 'SSH');
  await r.tip('新建会话');
  await r.label('添加主机');
  await r.text('189-平板主机表单', '地址');
  expect(r.tester.getSize(r.fields.first).width, lessThan(600));
}
