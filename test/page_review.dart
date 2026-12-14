part of 'terminal_workspace_test.dart';

// Run with --name "page review". Set TERMX_SCREENSHOTS to a directory to export
// PNGs. TERMX_CJK_FONT may point to a local Chinese font for exported images.
class _PageReview {
  _PageReview(this.tester, this.mode);
  final WidgetTester tester;
  final ThemeMode mode;
  final boundary = GlobalKey();
  final navigator = GlobalKey<NavigatorState>();
  final host = _host('edge-01', useTmux: true);
  late final settings = SettingsController(
    initial: AppSettings(
      language: TermxLanguage.zh,
      themeMode: mode,
      gestureTipDismissed: true,
    ),
    persist: false,
  );
  final vault = _InMemoryKeyVault();

  Future<void> setup() async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(780, 1688);
    addTearDown(tester.view.reset);
    addTearDown(settings.dispose);
    if (Platform.environment['TERMX_SCREENSHOTS'] != null) {
      await tester.runAsync(_loadReviewFonts);
    }
  }

  Future<void> pump(Widget child) async {
    await tester.pumpWidget(RepaintBoundary(key: boundary, child: child));
    await settle();
  }

  Future<void> settle() async {
    await tester.pump();
    // FutureBuilder can start an AnimatedSize on the frame after a modal
    // enters. Advance intermediate frames before measuring or tapping rows.
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
    await tester.pump();
  }

  Future<void> home(List<HostProfile> hosts) => pump(
    MainApp(
      key: UniqueKey(),
      store: _HostStore(hosts),
      settingsController: settings,
      keyVault: vault,
    ),
  );

  Future<void> stage(Widget body, {Locale locale = const Locale('zh')}) => pump(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      navigatorKey: navigator,
      themeMode: mode,
      theme: TermxTheme.light(),
      darkTheme: TermxTheme.dark(),
      locale: locale,
      supportedLocales: TermxL10n.supportedLocales,
      localizationsDelegates: TermxL10n.localizationsDelegates,
      home: body is HostList ? body : Scaffold(body: body),
    ),
  );

  BuildContext get context => navigator.currentState!.overlay!.context;

  Future<void> tap(Finder finder) async {
    if (finder.hitTestable().evaluate().isEmpty) {
      await tester.ensureVisible(finder);
      await settle();
      expect(finder.hitTestable(), findsWidgets);
    }
    await tester.tap(finder);
    await settle();
  }

  Future<void> label(String value) => tap(find.text(value).last);
  Future<void> tip(String value) => tap(find.byTooltip(value).last);
  Future<void> close() => tip('关闭');
  Future<void> back() async {
    await tester.binding.handlePopRoute();
    await settle();
  }

  Future<void> check(String name, Finder anchor) async {
    await settle();
    expect(tester.takeException(), isNull, reason: name);
    expect(anchor, findsWidgets, reason: name);
    final rect = tester.getRect(anchor.last);
    expect(
      rect.overlaps(
        Offset.zero & (tester.view.physicalSize / tester.view.devicePixelRatio),
      ),
      isTrue,
      reason: name,
    );
    final out = Platform.environment['TERMX_SCREENSHOTS'];
    if (out == null) return;
    final render =
        boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final written = await tester.runAsync(() async {
      final dir = await Directory('$out/${mode.name}').create(recursive: true);
      final image = await render.toImage(pixelRatio: 2);
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('${dir.path}/$name.png')
            .writeAsBytes(data!.buffer.asUint8List());
        return true;
      } finally {
        image.dispose();
      }
    });
    expect(written, isTrue, reason: name);
  }

  Future<void> text(String name, String anchor) =>
      check(name, find.text(anchor));
}

Future<void>? _reviewFonts;
Future<void> _loadReviewFonts() => _reviewFonts ??= _loadReviewFontFiles();
Future<void> _loadReviewFontFiles() async {
  final engine = File(Platform.resolvedExecutable).parent.parent;
  final root = Platform.environment['FLUTTER_ROOT'];
  final sdkFonts = root == null
      ? '${engine.parent.path}/material_fonts'
      : '$root/bin/cache/artifacts/material_fonts';
  final cjk =
      Platform.environment['TERMX_CJK_FONT'] ??
      '/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc';
  for (final group in {
    'Roboto': [
      for (final weight in ['Regular', 'Medium', 'Bold'])
        '$sdkFonts/Roboto-$weight.ttf',
    ],
    'Noto Sans SC': [
      cjk,
      for (final weight in ['Medium', 'Bold'])
        if (File(cjk.replaceFirst('-Regular.', '-$weight.')).existsSync() &&
            cjk.contains('-Regular.'))
          cjk.replaceFirst('-Regular.', '-$weight.'),
    ],
    'MaterialIcons': ['$sdkFonts/MaterialIcons-Regular.otf'],
    'Geist': ['assets/fonts/Geist.ttf'],
    'JetBrainsMono': [
      'assets/fonts/JetBrainsMono-Regular.ttf',
      'assets/fonts/JetBrainsMono-Medium.ttf',
      'assets/fonts/JetBrainsMono-SemiBold.ttf',
      'assets/fonts/JetBrainsMono-Bold.ttf',
    ],
  }.entries) {
    final loader = FontLoader(group.key);
    for (final path in group.value) {
      loader.addFont(File(path).readAsBytes().then(ByteData.sublistView));
    }
    await loader.load();
  }
}

void _pageReviewTests() {
  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    void review(String group, Future<void> Function(_PageReview) steps) {
      testWidgets('page review ${mode.name} $group', (tester) async {
        final r = _PageReview(tester, mode);
        await r.setup();
        final shadows = debugDisableShadows;
        try {
          if (Platform.environment['TERMX_SCREENSHOTS'] != null) {
            debugDisableShadows = false;
          }
          await steps(r);
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 4));
          expect(tester.takeException(), isNull);
        } finally {
          debugDisableShadows = shadows;
        }
      });
    }

    review('additional terminal controls', _reviewTerminalRecovery);
    review('additional monitor retry', _reviewMonitorRecovery);
    review('additional wide screens', _reviewWideScreens);
    review('additional home and credentials', _reviewHomeDetails);
    review('additional settings and palettes', _reviewSettingsDetails);
    review('additional vault and transfer states', _reviewVaultRecovery);
    review('additional host verification', _reviewTrustDetails);
    review('additional tmux recovery', _reviewTmuxRecovery);
    review('additional SFTP directory actions', _reviewDirectoryDetails);
    review('additional SFTP preview states', _reviewPreviewDetails);
    review('additional SFTP editor and retry', _reviewEditorRecovery);
    review('additional log states', _reviewLogStates);
    review('form keyboard navigation', _reviewFormKeyboard);
    review('form narrow screens', _reviewNarrowForms);
    review('form credentials and vault', _reviewCredentialForms);
    review('form import validation', _reviewImportForm);
    review('form SFTP validation', _reviewSftpForms);
    review('form tmux validation', _reviewTmuxForms);
    review('workspace and host management', (r) async {
      await r.home([]);
      await r.text('01-空工作区', '从第一台主机开始');
      expect(find.byTooltip('添加主机'), findsNothing);
      await r.label('添加主机');
      await r.text('02-添加主机', '地址');
      await r.label('保存');
      await r.text('03-地址校验', '请输入 user@host 或 user@host:port');
      await r.close();
      await r.label('临时连接');
      await r.text('04-临时连接', '地址');
      await r.label('私钥');
      await r.check('05-私钥连接', find.byType(TermxPemKeyField));
      await r.close();
      await r.home([r.host, _host('build-02'), _host('lab-03')]);
      await r.text('06-工作区', '主机');
      await r.tester.longPress(find.text('edge-01'));
      await r.text('07-主机操作', '资源监控');
      expect(find.text('复制 SSH 命令'), findsNothing);
      await r.label('编辑');
      await r.text('08-编辑主机', '名称');
      await r.close();
      await r.tester.longPress(find.text('edge-01'));
      await r.settle();
      await r.label('删除');
      await r.text('09-删除主机确认', '删除主机？');
      expect(find.text('${r.host.name} · ${r.host.address}'), findsOneWidget);
      await r.label('取消');
      expect(find.text('edge-01'), findsOneWidget);
    });

    review('workspace search and compact screens', (r) async {
      r.tester.view.physicalSize = const Size(640, 1136);
      const longName = 'build-production-with-a-very-long-hostname';
      await r.home([r.host, _host(longName), _host('backup')]);
      await r.text('71-窄屏主机', longName);
      expect(find.byTooltip('搜索主机或会话'), findsNothing);
      await r.home([
        r.host,
        _host(longName),
        _host('backup'),
        for (var i = 0; i < 9; i++) _host('web-0$i'),
      ]);
      await r.tip('搜索主机或会话');
      final input = find.byType(TextField);
      await r.tester.enterText(input, 'USER@Edge');
      await r.text('72-查找主机', 'edge-01');
      expect(find.text('backup'), findsNothing);
      await r.tester.enterText(input, 'missing');
      await r.text('73-未找到主机', '没有匹配的主机或会话');
      await r.tip('清空搜索');
      expect(find.text('backup'), findsOneWidget);
      expect(r.tester.widget<TextField>(input).focusNode!.hasFocus, isTrue);
      await r.tester.binding.handlePopRoute();
      await r.settle();
      expect(input, findsNothing);
      await r.label('edge-01');
      await r.label('取消');
      await r.tip('返回主机');
      await r.tip('搜索主机或会话');
      await r.tester.enterText(input, 'termx');
      await r.text('74-查找会话', 'termx');
      expect(find.text('主机'), findsNothing);
      await r.label('termx');
      await r.tip('返回主机');
      expect(input, findsOneWidget);
      expect(find.text('backup'), findsNothing);
      await r.label('取消');
      expect(find.text('backup'), findsOneWidget);
      await r.tip('设置');
      await r.label('English');
      await r.tester.drag(find.text('Language'), const Offset(0, 450));
      await r.text('75-英文设置', 'Appearance');
      final appearance = r.tester.getRect(find.text('Appearance'));
      expect(
        appearance.bottom,
        lessThanOrEqualTo(r.tester.getRect(find.text('System').first).top),
      );
      await r.tip('Close');
      await r.tip('New Session');
      await r.label('Add Host');
      await r.check('76-英文表单', find.byType(TextField).first);
    });

    review('active session preview across theme families', (r) async {
      await r.home([
        r.host,
        _host('build-02'),
        _host('api-prod', pinned: true),
        _host('postgres'),
        _host('nas-home'),
      ]);
      await r.label('edge-01');
      await r.label('取消');
      final pane = r.tester.widget<TerminalPane>(find.byType(TerminalPane));
      pane.onStatusChanged(TerminalPaneStatus.connected);
      final terminal = r.tester.widget<TerminalView>(find.byType(TerminalView));
      terminal.terminal.write('09:40:56  DONE  Ready in 5.2s\r\n');
      await r.settle();
      await r.tip('返回主机');
      for (final family in TermxColorway.values) {
        r.settings.setColorway(family);
        await r.text('70-${family.name}', 'termx');
        expect(find.text('09:40:56  DONE  Ready in 5.2s'), findsNothing);
        final palette = TermxPalette.of(
          r.tester.element(find.byType(TermxLogoMark)),
        );
        expect(palette.colorway, family);
        expect(
          palette.brightness,
          mode == ThemeMode.dark ? Brightness.dark : Brightness.light,
        );
      }
    });

    review('settings, guide, vault and transfer', (r) async {
      await r.home([r.host]);
      await r.tip('设置');
      await r.text('10-设置外观', '外观');
      expect(find.text('Tokyo'), findsNothing);
      await r.label('终端配色');
      await r.text('77-终端调色板', 'Tokyo');
      await r.label('Tokyo');
      expect(r.settings.settings.terminalPalette, TerminalPaletteId.tokyoNight);
      await r.label('终端配色');
      await r.tip('增大字号');
      await r.text('78-终端字号预览', '14.0 pt');
      await r.tip('减小字号');
      expect(r.settings.settings.fontSize, 13.5);
      await r.tester.ensureVisible(find.text('手势与操作速查'));
      await r.text('11-设置工具', '手势与操作速查');
      await r.label('手势与操作速查');
      await r.text('12-手势指南', '主机行左滑');
      await r.tester.ensureVisible(find.text('长按文件或目录'));
      await r.text('13-文件手势', '长按文件或目录');
      await r.close();
      await r.label('全局密钥库');
      await r.text('14-空密钥库', '暂无共享密钥，添加后可跨主机一键复用');
      await r.label('添加密钥');
      await r.check('15-添加密钥', find.byType(TextField).first);
      await r.tester.enterText(find.byType(TextField).first, '发布密钥');
      await r.tester.enterText(
        find.byType(TextField).last,
        '-----BEGIN RSA PRIVATE KEY-----\n${base64Encode(List.filled(24, 0))}\n-----END RSA PRIVATE KEY-----',
      );
      await r.label('保存');
      await r.tester.pump(TermxMotion.toast + TermxMotion.fast);
      await r.text('16-密钥库', '发布密钥');
      await r.label('发布密钥');
      await r.check('17-重命名密钥', find.byType(TextField));
      await r.tester.enterText(find.byType(TextField), '部署密钥');
      await r.label('保存');
      expect(find.text('部署密钥'), findsOneWidget);
      await r.tester.pump(TermxMotion.toast + TermxMotion.fast);
      await r.tip('删除');
      await r.text('18-删除密钥确认', '删除密钥？');
      expect(find.text('部署密钥').hitTestable(), findsOneWidget);
      await r.label('取消');
      await r.close();
      await r.label('主机导入与导出');
      await r.check('19-主机导入', find.byType(TextField));
      await r.tester.enterText(
        find.byType(TextField),
        'Host worker\n  HostName worker.example\n  User ops',
      );
      await r.settle();
      await r.tester.ensureVisible(find.text('可导入 1 台新主机'));
      await r.text('20-导入预览', '可导入 1 台新主机');
      await r.label('导出');
      await r.text('21-主机导出', 'SSH Config');
      final formatLabel = r.tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.text('SSH Config'),
          matching: find.byType(RichText),
        ),
      );
      expect(formatLabel.didExceedMaxLines, isFalse);
      await r.label('JSON');
      await r.check('22-JSON导出', find.byType(SelectableText));
      expect(
        jsonDecode(
          r.tester.widget<SelectableText>(find.byType(SelectableText)).data!,
        ),
        isNotNull,
      );
    });

    review('terminal routes', (r) async {
      await r.home([r.host, _host('build-02')]);
      await r.label('edge-01');
      await r.text('23-登录凭据', '需要认证');
      await r.label('取消');
      await r.text('24-终端断开', '已断开');
      expect(find.byType(ConnectionFailedOverlay), findsNothing);
      await r.label('立即重连');
      expect(find.text('需要认证'), findsOneWidget);
      await r.label('取消');
      await r.tip('更多');
      await r.text('25-会话菜单', '在其他主机上新建');
      await r.close();
      await r.label('termx');
      await r.text('26-切换会话', '切换会话');
      await r.close();
      await r.tester.longPress(find.text('termx'));
      await r.text('27-会话操作', '会话操作');
      await r.close();
      await r.tester.longPress(find.byTooltip('新建 SSH'));
      await r.text('28-新建会话', 'tmux');
      await r.close();
      await r.tip('新建 SSH');
      await r.label('取消');
      await r.check('29-普通SSH会话', find.text('SSH'));
      await r.tip('返回主机');
      await r.text('64-多会话工作区', 'SSH');
      expect(find.text('edge-01'), findsOneWidget);
      expect(find.text('termx'), findsOneWidget);
      final rowY = r.tester.getCenter(find.text('build-02')).dy;
      await r.tester.dragFrom(Offset(255, rowY), const Offset(-185, 0));
      await r.check('65-主机滑动操作', find.text('资源').hitTestable());
    });

    review('trust, tmux and monitoring', (r) async {
      await r.stage(const SizedBox.expand());
      unawaited(
        showHostKeyVerifySheet(
          r.context,
          endpoint: r.host.endpoint,
          algorithm: 'ED25519',
          fingerprint: 'SHA256:jpQkRtXosYF3bP2AxZ6gVmfL1aC0XowRD9T',
        ),
      );
      await r.text('30-首次核对指纹', '核对主机指纹');
      await r.label('取消');
      unawaited(
        showHostKeyMismatchSheet(
          r.context,
          endpoint: r.host.endpoint,
          savedFingerprint: 'SHA256:abcd1234',
          receivedFingerprint: 'SHA256:efgh5678',
          algorithm: 'ED25519',
        ),
      );
      await r.text('31-指纹变更', '指纹与上次不一致');
      await r.label('断开连接');
      unawaited(
        showRenameSessionSheet(
          r.context,
          hostName: r.host.name,
          currentName: 'deploy',
        ),
      );
      await r.text('32-会话重命名', '重命名会话');
      await r.close();
      unawaited(
        showTmuxSessionSheet(
          r.context,
          hostLabel: r.host.name,
          localNames: {'termx'},
          loadSessions: () async => [
            const TmuxSessionInfo(id: r'$1', name: 'deploy'),
          ],
          onKillSession: (_) async {},
        ),
      );
      await r.text('33-tmux远端会话', 'deploy');
      await r.tip('结束远端 tmux');
      await r.text('34-结束tmux确认', '结束远端 tmux？');
      expect(find.text('edge-01 · deploy'), findsOneWidget);
      await r.label('取消');
      await r.close();
      unawaited(
        showServerMonitorSheet(
          r.context,
          host: r.host,
          initialTelemetry: const ServerTelemetry(
            osName: 'Debian Linux',
            uptimeLabel: '12d 4h',
            loadAverage: '0.24, 0.31, 0.28',
            loadHistory: [
              .09,
              .1,
              .11,
              .14,
              .11,
              .15,
              .16,
              .15,
              .20,
              .34,
              .29,
              .24,
              .19,
              .22,
              .20,
              .15,
              .16,
              .14,
              .18,
              .31,
              .26,
              .29,
              .24,
              .14,
              .13,
              .14,
              .17,
              .31,
              .45,
              .40,
              .38,
              .33,
              .30,
              .24,
              .22,
              .25,
              .21,
              .24,
            ],
            cpuPercent: 21,
            cpuHistory: [10, 15, 13, 24, 21],
            coresLabel: '8 cores',
            memPercent: 42,
            memSubLabel: '3.4 / 8 GB',
            diskPercent: 31,
            diskSubLabel: '31 / 100 GB',
            netDownMbps: 2.4,
            netUpMbps: 1.1,
            netHistory: [1, 2, 1.3, 3.2, 2.4],
            netSubLabel: 'eth0',
          ),
        ),
      );
      await r.text('35-服务器监控', 'CPU');
      await r.tap(find.byType(ExpansionTile));
      await r.tester.ensureVisible(find.text('网络 ↓↑'));
      await r.text('149-监控展开详情', 'eth0');
      expect(find.text('3.4 / 8 GB'), findsOneWidget);
      await r.close();
      unawaited(
        showServerMonitorSheet(
          r.context,
          host: r.host,
          connections: HostConnections(
            store: _UnavailableStore([r.host]),
            prompt: <T>(show) => show(),
          ),
        ),
      );
      await r.check('36-监控离线', find.text('重连'));
    });

    review('direct session launch and resume', _reviewQuickLaunch);
    review('host and file action shortcuts', _reviewShortcuts);
    review('mixed workspace', _reviewMixedWorkspace);
    review('mixed workspace transfer guard', _reviewActiveTransfer);
    review('new session picks another host', _reviewCrossHost);
    review('file manager and preview', _reviewFilePages);
    review('long document and directory position', _reviewLongDocument);
    review('narrow English file preview', (r) async {
      r.tester.view.physicalSize = const Size(640, 1136);
      final entry = _reviewEntry('production-service-worker-2026.log');
      final backend = _FakeSftpBackend(
        {
          '/srv/app': [entry],
        },
        contents: {
          entry.fullPath: 'INFO  Started worker pool\nWARN  First request exceeded the configured timeout of 5 seconds\nINFO  Retry succeeded',
        },
      );
      await r.stage(
        SftpPane(
          host: r.host,
          lease: null,
          backendOverride: backend,
          onBack: () {},
          onFollowLog: (_) {},
        ),
        locale: const Locale('en'),
      );
      await r.label(entry.name);
      await r.check('85-英文日志预览', find.byTooltip('Follow Log'));
      await r.tip('Find in file');
      await r.tester.enterText(find.byType(TextField).first, 'worker');
      await r.text('86-窄屏查找', '1/1');
      await r.back();
      await r.back();
      expect(find.text(entry.name), findsOneWidget);
    });
    review('connection and transfer states', _reviewAsyncPages);
    review('load recovery and image preview', _reviewRecoveryPages);
  }
}

SftpEntry _reviewEntry(String name) => SftpEntry(
  name: name,
  fullPath: '/srv/app/$name',
  kind: name == 'logs' ? SftpEntryKind.dir : classifyFileKind(name),
  sizeBytes: name == 'logs' ? 0 : 128,
  permissions: name == 'logs' ? 'drwxr-xr-x' : '-rw-r--r--',
  modifiedAt: DateTime(2026, 11, 30, 15, 24),
);

Future<void> _reviewFilePages(_PageReview r) async {
  final backend = _FakeSftpBackend(
    {
      '/srv/app': [
        'logs',
        '.env',
        'app.conf',
        'deploy.log',
        'bundle.zip',
        'large.txt',
        'data.bin',
      ].map(_reviewEntry).toList(),
    },
    contents: {
      '/srv/app/app.conf':
          '[server]\nhost = 127.0.0.1\nport = 8080\nworkers = 4',
      '/srv/app/deploy.log':
          '15:24:01  Release started\n15:24:03  Health check passed',
      '/srv/app/large.txt': 'Service event history',
      '/srv/app/data.bin': 'ELF\x00',
    },
    truncatedPaths: {'/srv/app/large.txt'},
  );
  final pane = GlobalKey<SftpPaneState>();
  await r.stage(
    SftpPane(
      key: pane,
      host: r.host,
      lease: null,
      backendOverride: backend,
      onBack: () {},
      onFollowLog: (path) => unawaited(
        openLogTail(
          r.context,
          lease: null,
          hostName: r.host.name,
          path: path,
          initialLines: const [
            '15:24:01  Release started',
            '15:24:01  Loading /srv/app/app.conf',
            '15:24:01  Worker pool ready (4)',
            '15:24:02  Listening on :8080',
            '15:24:02  GET /healthz  200  2ms',
            '15:24:03  Health check passed',
            '15:24:03  Route switched to web-02',
            '15:24:04  GET /api/v1/projects  200  12ms',
            '15:24:05  Release complete',
          ],
        ),
      ),
    ),
  );
  await r.text('37-SFTP目录', 'app.conf');
  expect(find.text('.env'), findsNothing);
  await r.tip('隐藏文件');
  await r.text('38-隐藏文件', '.env');
  await r.tip('前往目录');
  await r.check('39-目录地址栏', find.byType(TextField));
  await r.tester.enterText(find.byType(TextField), 'logs');
  await r.tester.testTextInput.receiveAction(TextInputAction.go);
  await r.text('40-空目录', '目录为空');
  expect(pane.currentState!.backInDirectoryHistory(), isTrue);
  await r.settle();
  await r.tip('新建');
  await r.text('41-新建菜单', '新建目录');
  await r.label('新建目录');
  await r.check('42-创建目录', find.byType(TextField));
  await r.close();
  await r.tip('新建');
  await r.label('新建文本文件');
  await r.check('43-创建文件', find.byType(TextField).last);
  expect(find.byType(TermxSheetFrame), findsNothing);
  await r.back();
  Future<void> actions() async {
    await r.tester.longPress(find.text('app.conf'));
    await r.settle();
  }

  await actions();
  await r.text('44-文件操作', '复制路径');
  await r.label('重命名');
  await r.check('45-文件重命名', find.byType(TextField));
  await r.close();
  await actions();
  await r.label('删除');
  await r.text('46-删除文件确认', '删除文件？');
  expect(find.text('edge-01 · /srv/app/app.conf'), findsOneWidget);
  await r.label('取消');
  await r.label('app.conf');
  await r.text('47-文本预览', '编辑');
  expect(find.byType(TermxSheetFrame), findsNothing);
  await r.tip('在文件中查找');
  await r.tester.enterText(find.byType(TextField).first, 'port');
  await r.text('81-文件查找', '1/1');
  await r.back();
  await r.tip('更多');
  await r.text('82-文件详情', '复制内容');
  await r.back();
  await r.label('编辑');
  await r.tester.enterText(find.byType(TextField), '[server]\nport = 8081');
  await r.check('48-编辑文件', find.byType(TextField));
  await r.back();
  await r.text('49-放弃草稿确认', '放弃未保存的修改？');
  await r.label('取消');
  expect(
    r.tester.widget<TextField>(find.byType(TextField)).controller!.text,
    contains('8081'),
  );
  await r.back();
  await r.label('放弃');
  await r.back();
  await r.label('large.txt');
  await r.check('50-截断只读预览', find.textContaining('仅显示前'));
  expect(find.text('编辑'), findsNothing);
  await r.back();
  await r.label('data.bin');
  await r.check('51-二进制预览', find.textContaining('二进制文件'));
  await r.back();
  await r.label('bundle.zip');
  await r.text('52-归档预览', '下载到本地');
  await r.back();
  await r.label('deploy.log');
  await r.text('53-日志文件预览', '追踪日志');
  await r.label('追踪日志');
  await r.check('54-实时日志', find.textContaining('Health check passed'));
  await r.back();
  expect(find.text('追踪日志'), findsOneWidget);
  await r.back();
  expect(find.text('.env'), findsOneWidget);
  await r.tester.longPress(find.text('deploy.log'));
  await r.settle();
  await r.label('追踪日志');
  expect(find.byType(LogPage), findsOneWidget);
  await r.back();
  expect(find.text('.env'), findsOneWidget);
}

class _ReviewTransfer extends _FakeSftpBackend {
  _ReviewTransfer()
    : super({
        '/srv/app': [_reviewEntry('app.conf')],
      });
  Completer<void>? firstListing = Completer<void>();
  bool wasCancelled = false;
  @override
  Future<List<SftpEntry>> listDirectory(String path) async {
    final first = firstListing;
    if (first != null) {
      firstListing = null;
      await first.future;
    }
    return super.listDirectory(path);
  }

  @override
  Future<void> uploadFromFile(
    File source,
    String remotePath, {
    bool allowOverwrite = false,
    void Function(double)? onProgress,
    SftpCancelToken? cancelToken,
  }) async {
    if (!allowOverwrite) throw const SftpDestinationExists();
    onProgress!(0.45);
    final cancel = Completer<void>();
    cancelToken!.addListener(cancel.complete);
    await cancel.future;
    wasCancelled = cancelToken.isCancelled;
    throw const SftpTransferCancelled();
  }
}

class _ReviewSession extends _FakeSshSession {
  final output = StreamController<Uint8List>();
  @override
  Stream<Uint8List> get stdout => output.stream;
  @override
  Stream<Uint8List> get stderr => const Stream.empty();
  @override
  void resizeTerminal(
    int width,
    int height, [
    int pixelWidth = 0,
    int pixelHeight = 0,
  ]) {}
  @override
  void close() {
    unawaited(output.close());
  }
}

class _ReviewClient extends _FakeSshClient {
  final channel = Completer<SSHSession>();
  @override
  Future<SSHSession> shell({
    SSHPtyConfig? pty = const SSHPtyConfig(),
    SSHX11Config? x11,
    Map<String, String>? environment,
  }) => channel.future;
}

Future<void> _reviewAsyncPages(_PageReview r) async {
  var reconnects = 0;
  Future<void> files({bool connecting = false, _ReviewTransfer? backend}) =>
      r.stage(
        SftpPane(
          key: UniqueKey(),
          host: r.host,
          lease: null,
          onBack: () {},
          isConnecting: connecting,
          backendOverride: backend,
          onReconnect: () => reconnects++,
          pickLocalFileOverride: () async => PickedLocalFile(
            name: 'app.conf',
            file: File('app.conf'),
            sizeBytes: 128,
          ),
        ),
      );
  await files();
  await r.text('55-SFTP离线', '主机未连接');
  await r.label('重连');
  expect(reconnects, 1);
  await files(connecting: true);
  await r.text('56-SFTP连接中', '正在连接主机…');
  final backend = _ReviewTransfer();
  final listing = backend.firstListing!;
  await files(backend: backend);
  await r.check('57-目录加载中', find.byType(CircularProgressIndicator));
  listing.completeError(StateError('Permission denied'));
  await r.text('58-目录读取失败', '无法打开 SFTP');
  await r.label('重试');
  expect(find.text('app.conf'), findsOneWidget);
  await r.tip('上传本地文件');
  await r.text('59-覆盖上传确认', '覆盖远端文件？');
  expect(find.text('edge-01 · /srv/app/app.conf'), findsOneWidget);
  await r.label('覆盖');
  await r.text('60-上传进度', '45%');
  await r.tip('取消');
  expect(backend.wasCancelled, isTrue);
  await r.tester.pump(TermxMotion.toast + TermxMotion.fast);
  expect(find.text('45%'), findsNothing);
  final client = _ReviewClient();
  final lease = SshClientLease(client, target: r.host.sshTarget);
  final session = _ReviewSession();
  TerminalPaneStatus? status;
  final connection = ValueNotifier(TerminalPaneStatus.preparing);
  addTearDown(connection.dispose);
  await r.stage(
    Column(
      children: [
        ValueListenableBuilder(
          valueListenable: connection,
          builder: (context, status, _) => TerminalTopBar(
            hostName: r.host.name,
            sessionLabel: 'SSH',
            status: status,
            chrome: TerminalPaletteId.adaptive.resolveChrome(
              Theme.of(context).brightness,
            ),
            onBack: () {},
            onFiles: () {},
            onMenu: () {},
            onNewSession: () {},
            onSessionActions: () {},
            onSwitch: () {},
            onCycle: (_) {},
          ),
        ),
        Expanded(
          child: TerminalPane(
            host: r.host,
            connections: _TestConnections(lease, _HostStore([r.host])),
            settingsController: r.settings,
            tmuxSession: null,
            isVisible: true,
            keepConnectionActive: true,
            onStatusChanged: (value) {
              status = value;
              connection.value = value;
            },
            onCloseTab: () {},
          ),
        ),
      ],
    ),
  );
  await r.check('61-终端连接中', find.byType(ConnectingStateOverlay));
  client.channel.complete(session);
  session.output.add(
    Uint8List.fromList(
      utf8.encode(
        '\x1b[32mops@edge-01\x1b[0m:\x1b[34m~\x1b[0m\$ uptime\r\n'
        ' 15:24:03 up 12 days, 4:06, 2 users\r\n'
        ' load average: 0.24, 0.31, 0.28\r\n'
        '\x1b[32mops@edge-01\x1b[0m:\x1b[34m~\x1b[0m\$ cd /srv/app\r\n'
        '\x1b[32mops@edge-01\x1b[0m:\x1b[34m/srv/app\x1b[0m\$ ls\r\n'
        'app.conf  deploy.log  \x1b[34mlogs/\x1b[0m\r\n'
        '\x1b[32mops@edge-01\x1b[0m:\x1b[34m/srv/app\x1b[0m\$ tail deploy.log\r\n'
        '\x1b[90m15:23:58\x1b[0m  Starting worker pool\r\n'
        '\x1b[90m15:24:00\x1b[0m  Listening on :8080\r\n'
        '\x1b[90m15:24:01\x1b[0m  Health check \x1b[32mpassed\x1b[0m\r\n'
        '\x1b[90m15:24:03\x1b[0m  Ready in 5.2s\r\n'
        '\x1b[32mops@edge-01\x1b[0m:\x1b[34m/srv/app\x1b[0m\$ ',
      ),
    ),
  );
  await r.check('62-已连接终端', find.byType(TerminalView));
  expect(status, TerminalPaneStatus.connected);
  await r.label('Ctrl');
  await r.text('79-快捷键', 'Ctrl');
  r.settings.setShowExtraKeys(false);
  await r.check('80-隐藏快捷键', find.byType(TerminalView));
  expect(find.byType(ExtraKeysBar), findsNothing);
  expect(
    r.tester
        .widget<TerminalView>(find.byType(TerminalView))
        .terminal
        .buffer
        .getText(),
    contains('deploy.log'),
  );
  var retry = false;
  await r.stage(
    ConnectionFailedOverlay(
      message: '连接超时',
      chrome: TerminalPaletteId.adaptive.resolveChrome(
        r.mode == ThemeMode.dark ? Brightness.dark : Brightness.light,
      ),
      onRetry: () => retry = true,
      onChangeCredentials: () {},
      onClose: () {},
    ),
  );
  await r.text('63-终端连接失败', '连接超时');
  await r.label('重试');
  expect(retry, isTrue);
}

class _ReviewHostStore extends _HostStore {
  _ReviewHostStore(super.hosts);
  final firstRead = Completer<List<HostProfile>>();
  var reads = 0;
  @override
  Future<List<HostProfile>> loadHosts() =>
      reads++ == 0 ? firstRead.future : super.loadHosts();
}

class _ReviewImageBackend extends _FakeSftpBackend {
  _ReviewImageBackend(this.png)
    : super({
        '/srv/app': [_reviewEntry('icon.png')],
      });
  final Uint8List png;
  bool failRead = true;
  @override
  Future<SftpReadResult> readFilePreview(
    String path, {
    int maxBytes = 512 * 1024,
    void Function(double)? onProgress,
  }) async {
    if (failRead) throw StateError('Permission denied');
    return SftpReadResult(bytes: png, totalBytes: png.length, truncated: false);
  }
}

Future<void> _reviewRecoveryPages(_PageReview r) async {
  final store = _ReviewHostStore([r.host]);
  await r.pump(
    MainApp(store: store, settingsController: r.settings, keyVault: r.vault),
  );
  await r.check('66-工作区加载中', find.byType(CircularProgressIndicator));
  store.firstRead.completeError(StateError('Storage unavailable'));
  await r.text('67-主机读取失败', '读取主机失败');
  await r.label('重试');
  expect(find.text('edge-01'), findsOneWidget);

  final png = File('android/app/src/main/res/mipmap-hdpi/ic_launcher.png')
      .readAsBytesSync();
  final backend = _ReviewImageBackend(png);
  await r.stage(
    SftpPane(
      host: r.host,
      lease: null,
      backendOverride: backend,
      onBack: () {},
    ),
  );
  await r.label('icon.png');
  await r.text('68-文件读取失败', '无法读取文件');
  backend.failRead = false;
  // Warm the same resized provider used by the preview, so the native decoder
  // finishes before the test frame is captured.
  await r.tester.runAsync(() => precacheImage(previewImage(png), r.context));
  await r.label('重试');
  final image = find.descendant(
    of: find.byType(Image),
    matching: find.byType(RawImage),
  );
  await r.check('69-图片预览', image);
  expect(r.tester.widget<RawImage>(image).image, isNotNull);
}

Future<void> _reviewLongDocument(_PageReview r) async {
  final content = [
    for (var i = 1; i <= 28; i++) ...[
      '[worker.$i]',
      '# Worker group $i',
      'name = web-$i',
      'host = 10.0.0.$i',
      'port = ${8100 + i}',
      'pool_size = 8',
      'enabled = true',
      'mode = ${i == 1 || i == 26 ? "standby" : "active"}',
      'timeout = 30',
      '',
    ],
  ].join('\n');
  final backend = _FakeSftpBackend(
    {
      '/srv/app': [
        for (var i = 0; i < 40; i++)
          _reviewEntry('config-${i.toString().padLeft(2, '0')}.conf'),
      ],
    },
    contents: {'/srv/app/config-26.conf': '\uFEFF$content'},
  );
  final tester = r.tester;
  await r.stage(
    SftpPane(
      host: r.host,
      lease: null,
      onBack: () {},
      backendOverride: backend,
    ),
  );
  final file = find.text('config-26.conf');
  await tester.scrollUntilVisible(
    file,
    320,
    scrollable: find.byType(Scrollable).first,
  );
  await r.settle();
  final before = tester.getRect(file);
  await r.tap(file);
  TextField editor() => tester.widget<TextField>(find.byType(TextField).last);
  expect(tester.getSize(find.byType(TextField)).height, greaterThan(700));
  expect(editor().readOnly, isTrue);
  expect(editor().controller!.text, content);
  expect(find.byType(TermxSheetFrame), findsNothing);
  await r.tip('在文件中查找');
  await tester.enterText(find.byType(TextField).first, 'STANDBY');
  await r.settle();
  expect(find.text('1/2'), findsOneWidget);
  await r.tip('上一个匹配项');
  await r.text('83-长文件定位', '2/2');
  final offset = editor().scrollController!.offset;
  expect(offset, greaterThan(4000));
  await r.tip('下一个匹配项');
  expect(find.text('1/2'), findsOneWidget);
  expect(editor().scrollController!.offset, lessThan(400));
  await r.tip('下一个匹配项');
  await r.back();
  expect(editor().scrollController!.offset, closeTo(offset, 1));
  await r.label('编辑');
  expect(editor().readOnly, isFalse);
  expect(
    editor().controller!.selection.extentOffset,
    content.lastIndexOf('standby'),
  );
  expect(editor().scrollController!.offset, greaterThan(4000));
  expect(tester.testTextInput.isVisible, isTrue);
  tester.view.viewInsets = const FakeViewPadding(bottom: 640);
  await r.settle();
  expect(tester.getRect(find.byType(TextField)).bottom, lessThanOrEqualTo(524));
  await tester.enterText(find.byType(TextField), '$content\n# updated');
  await r.text('84-长文件编辑', '保存上传');
  await r.label('保存上传');
  tester.view.resetViewInsets();
  await r.settle();
  expect(backend.lastWrite, utf8.encode('\uFEFF$content\n# updated'));
  expect(tester.getRect(file).top, closeTo(before.top, 1));
  expect(backend.listedDirectories, ['/srv/app', '/srv/app']);
}
