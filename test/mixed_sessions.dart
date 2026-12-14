part of 'terminal_workspace_test.dart';

class _UnavailableStore extends _HostStore {
  _UnavailableStore(super.hosts);
  @override
  Future<String?> readPassword(HostProfile host) async =>
      throw StateError('Unavailable');
}

class _SessionStore extends _HostStore {
  _SessionStore(super.hosts);
  @override
  Future<String?> readPassword(HostProfile host) async => 'test-only';
}

class _SessionClient extends _FakeSshClient {
  int shells = 0;
  int probes = 0;
  int attached = 0;
  final browsers = <_Browser>[];

  @override
  Future<SftpClient> sftp() async {
    final browser = _Browser();
    browsers.add(browser);
    return browser;
  }

  @override
  Future<SSHSession> shell({
    SSHPtyConfig? pty = const SSHPtyConfig(),
    SSHX11Config? x11,
    Map<String, String>? environment,
  }) async {
    shells++;
    return _ReviewSession();
  }

  @override
  Future<SSHSession> execute(
    String command, {
    SSHPtyConfig? pty,
    SSHX11Config? x11,
    Map<String, String>? environment,
  }) async {
    if (pty != null) {
      expect(command, contains('tmux new-session'));
      attached++;
      return _ReviewSession();
    }
    if (command.contains('tmux list-sessions')) {
      return _FakeSshSession(
        SSHRunResult(
          output: Uint8List(0),
          stdout: Uint8List(0),
          stderr: Uint8List(0),
          exitCode: 0,
          exitSignal: null,
        ),
      );
    }
    expect(command, contains('===LOAD==='));
    probes++;
    final out = utf8.encode(
      '===OS===\nDebian\n===LOAD===\n0.10 0.36 0.21\n===UPTIME===\n1024\n'
      '===CPU===\ncpu  ${1000 + 12 * probes} 0 500 ${8500 + 88 * probes} 0 0 0 0\n'
      '===CORES===\n4\n'
      '===MEM===\nMemTotal: 8388608\nMemAvailable: 5242880\n'
      '===DISK===\n/dev/vda1 83886080 20971520 62914560 25% /\n'
      '===NET===\neth0 ${10485760 + 32768 * probes} ${2097152 + 8192 * probes}\n',
    );
    return _FakeSshSession(
      SSHRunResult(
        output: out,
        stdout: out,
        stderr: Uint8List(0),
        exitCode: 0,
        exitSignal: null,
      ),
    );
  }
}

class _Browser implements SftpClient {
  bool closed = false;
  final opening = Completer<SftpFile>();
  @override
  Future<SftpFile> open(
    String path, {
    SftpFileOpenMode mode = SftpFileOpenMode.read,
  }) => opening.future;
  @override
  Future<SftpHandsake> get handshake async => SftpHandsake(3, {});
  @override
  Future<String> absolute(String path) async => '/srv/app';
  @override
  Future<List<SftpName>> listdir(String path) async => [
    if (path == '/srv/app')
      SftpName(
        filename: 'logs',
        longname: 'logs',
        attr: SftpFileAttrs(mode: const SftpFileMode.value(0x41ed)),
      ),
    for (final file
        in path.endsWith('/logs')
            ? ['access.log', 'error.log']
            : ['app.conf', 'README.md'])
      SftpName(
        filename: file,
        longname: file,
        attr: SftpFileAttrs(size: 762, mode: const SftpFileMode.value(0x81a4)),
      ),
  ];
  @override
  Future<void> close() async => closed = true;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// Keep the real connection manager, SSH channel ownership and SFTP backend.
// Replace only the socket handshake and the data returned by the test server.
class _SessionConnection extends SshConnection {
  _SessionConnection(this.open);
  final _SessionClient Function() open;
  @override
  Future<void> authenticate({
    required HostProfile host,
    required Future<bool> Function(String, String) verifyHost,
    String? password,
    List<SSHKeyPair>? keys,
    ValueChanged<SshConnectStage>? onStage,
  }) async {
    expect(password, 'test-only');
    final lease = SshClientLease(open(), target: host.sshTarget);
    share(lease, host.sshTarget);
    await lease.release();
  }
}

class _WorkspaceFixture {
  final host = _host('edge-01');
  final other = _host('build-02');
  final clients = <_SessionClient>[];
  late final store = _SessionStore([host, other]);
  late final pool = HostConnections(
    store: store,
    prompt: <T>(show) => show(),
    create: () => _SessionConnection(() {
      final client = _SessionClient();
      clients.add(client);
      return client;
    }),
  );
  HostList home(SettingsController settings) =>
      HostList(store: store, settingsController: settings, connections: pool);
}

Future<void> _reviewMixedWorkspace(_PageReview r) async {
  final f = _WorkspaceFixture();
  final t = r.tester;
  await r.stage(f.home(r.settings));
  final ws = t.state<TerminalWorkspaceState>(
    find.byType(TerminalWorkspace, skipOffstage: false),
  );
  await r.tap(find.byTooltip('文件管理').first);
  await r.text('87-独立文件会话', 'app.conf');
  expect(ws.tabSnapshots.single.isFile, isTrue);
  final client = f.clients.single;
  expect(client.shells, 0);
  expect(client.probes, 0);
  expect(find.byType(TerminalPane, skipOffstage: false), findsNothing);
  await r.label('logs');
  await r.tap(find.byType(SessionHeader));
  await r.tip('新建会话');
  await r.text('88-新建文件会话', '当前');
  await r.tap(find.bySemanticsLabel('edge-01 · 新建 SFTP'));
  expect(client.browsers, hasLength(2));
  expect(ws.tabSnapshots.map((tab) => tab.sessionLabel), [
    '/srv/app/logs',
    '/srv/app/logs',
  ]);
  expect(client.shells, 0);
  await r.back();
  await r.label('edge-01');
  expect(client.shells, 1);
  expect(f.clients, hasLength(1));
  final terminal = t.widget<TerminalView>(find.byType(TerminalView)).terminal;
  terminal.write('ops@edge-01:~\$ uptime\r\n 12:04:15 up 18 days, 3 users\r\n');
  await r.check('89-终端会话计数', find.byType(TerminalView));
  await r.tap(find.byType(SessionHeader));
  expect(find.text('build-02'), findsNothing);
  await r.text('90-统一会话切换', '/srv/app/logs');
  await r.tap(find.text('/srv/app/logs').first);
  expect(find.text('access.log'), findsOneWidget);
  await t.drag(find.byType(SessionHeader), const Offset(-96, 0));
  await r.settle();
  await r.label('app');
  expect(find.text('app.conf'), findsOneWidget);
  await r.tip('新建');
  await r.label('新建文本文件');
  await t.enterText(find.byType(TextField).first, 'server.conf');
  await t.enterText(find.byType(TextField).last, 'port = 443');
  await r.check('91-文件会话草稿', find.byType(SessionHeader));
  await r.tap(find.byType(SessionHeader));
  await r.label('SSH');
  expect(
    t.widget<TerminalView>(find.byType(TerminalView)).terminal,
    same(terminal),
  );
  await r.tip('文件管理');
  expect(find.text('port = 443'), findsOneWidget);
  await r.tap(find.byType(SessionHeader));
  final second = find.widgetWithText(SessionListRow, '/srv/app');
  await r.tap(find.descendant(of: second, matching: find.byTooltip('关闭会话')));
  await r.text('92-关闭草稿保护', '放弃未保存的修改？');
  await r.label('取消');
  await r.close();
  expect(find.text('port = 443'), findsOneWidget);
  await r.back();
  await r.label('放弃');
  await r.back();
  expect(find.text('access.log'), findsOneWidget);
  await r.back();
  expect(find.byType(TerminalView), findsOneWidget);
  await r.tip('返回主机');
  await r.text('93-多类型会话首页', '/srv/app/logs');
  final term = find.text('SSH');
  final offset = t.getCenter(term);
  await t.dragFrom(Offset(250, offset.dy), const Offset(-120, 0));
  await r.check('94-左滑关闭会话', find.text('关闭').hitTestable());
  await r.tap(find.text('关闭').hitTestable());
  expect(ws.tabSnapshots, hasLength(2));
  expect(client.isClosed, isFalse);
  await r.tap(find.byTooltip('文件管理').first);
  expect(ws.tabSnapshots, hasLength(2));
  await r.tap(find.byType(SessionHeader));
  await r.tap(find.byTooltip('关闭会话').first);
  expect(find.byType(WorkspaceSwitcherSheet), findsOneWidget);
  expect(client.browsers.first.closed, isTrue);
  expect(client.isClosed, isFalse);
  await r.tip('关闭会话');
  expect(ws.tabSnapshots, isEmpty);
  expect(client.closeCount, 1);
  expect(find.text('主机'), findsOneWidget);
}

Future<void> _reviewCrossHost(_PageReview r) async {
  final f = _WorkspaceFixture();
  final t = r.tester;
  t.view.physicalSize = const Size(640, 1136);
  await r.stage(f.home(r.settings));
  final ws = t.state<TerminalWorkspaceState>(
    find.byType(TerminalWorkspace, skipOffstage: false),
  );
  await r.label('edge-01');
  await t.longPress(find.byTooltip('新建 SSH'));
  await r.text('95-选择目标主机', 'build-02');
  expect(ws.tabSnapshots, hasLength(1));
  expect(f.clients.single.shells, 1);
  await r.tap(find.bySemanticsLabel('build-02 · 新建 SFTP'));
  expect(f.clients, hasLength(2));
  expect(f.clients.last.shells, 0);
  expect(ws.tabSnapshots.first.host.id, 'build-02');
  await r.tap(find.byType(SessionHeader));
  await r.check('96-跨主机会话', find.widgetWithText(SessionListRow, '/srv/app'));
  await r.label('SSH');
  await r.tip('新建 SSH');
  expect(f.clients.first.shells, 2);
  expect(f.clients, hasLength(2));
  expect(ws.tabSnapshots.first.sessionLabel, 'SSH 2');
  await t.drag(find.byType(SessionHeader), const Offset(100, 0));
  await r.settle();
  expect(ws.tabSnapshots.first.host.id, 'build-02');
  await t.longPress(find.byType(SessionHeader));
  await r.settle();
  await r.label('关闭会话');
  expect(ws.tabSnapshots.first.sessionLabel, 'SSH 2');
  expect(f.clients.last.isClosed, isTrue);
  expect(f.clients.first.isClosed, isFalse);
  await r.tip('返回主机');
  final y = t.getCenter(find.text('SSH 2')).dy;
  await t.dragFrom(Offset(260, y), const Offset(-216, 0));
  await r.settle();
  expect(ws.tabSnapshots.single.sessionLabel, 'SSH');
  await t.dragFrom(
    Offset(240, t.getCenter(find.text('edge-01')).dy),
    const Offset(-120, 0),
  );
  await r.settle();
  await r.tap(find.text('资源').hitTestable());
  await t.pump(const Duration(milliseconds: 700));
  await r.text('97-首页直达监控', '12%');
  expect(find.text('25%'), findsOneWidget);
  expect(f.clients, hasLength(2));
  expect(f.clients.first.probes, greaterThan(0));
  await r.close();
  expect(f.clients.first.isClosed, isFalse);
  expect(ws.tabSnapshots.single.sessionLabel, 'SSH');
}

Future<void> _reviewActiveTransfer(_PageReview r) async {
  final f = _WorkspaceFixture();
  final t = r.tester;
  await r.stage(f.home(r.settings));
  await r.tap(find.byTooltip('文件管理').first);
  await t.longPress(find.text('app.conf'));
  await r.settle();
  await r.label('下载');
  final browser = f.clients.single.browsers.single;
  await r.back();
  await r.label('edge-01');
  await r.tap(find.byType(SessionHeader));
  final row = find.widgetWithText(SessionListRow, '/srv/app');
  await r.tap(find.descendant(of: row, matching: find.byTooltip('关闭会话')));
  await r.text('98-关闭传输保护', '中止传输并关闭会话？');
  await r.label('取消');
  expect(browser.closed, isFalse);
  await r.tap(find.descendant(of: row, matching: find.byTooltip('关闭会话')));
  await r.label('关闭会话');
  expect(browser.closed, isTrue);
  expect(f.clients.single.isClosed, isFalse);
  browser.opening.completeError(StateError('Channel closed'));
  await r.settle();
  await r.close();
  expect(find.byType(TerminalView), findsOneWidget);
}

void _mixedSessionTests() {
  testWidgets('compact launcher dismisses cleanly with an open keyboard', (
    tester,
  ) async {
    final r = _PageReview(tester, ThemeMode.dark);
    await r.setup();
    tester.view.physicalSize = const Size(1136, 640);
    final f = _WorkspaceFixture();
    await r.stage(f.home(r.settings));
    await r.tip('新建会话');
    await r.tap(find.bySemanticsLabel('edge-01 · 选择或新建 tmux'));
    tester.view.viewInsets = const FakeViewPadding(bottom: 350);
    await r.settle();
    expect(find.text('会话名'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.enterText(find.byType(TextField), 'invalid.name');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await r.settle();
    expect(find.text('会话名不能包含 . 或 :'), findsOneWidget);
    expect(f.clients, isEmpty);
    await r.back();
    tester.view.resetViewInsets();
    await r.settle();
    expect(find.text('主机'), findsOneWidget);
    expect(f.clients, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'closing a transfer from the file menu never bypasses confirmation',
    (tester) async {
      final r = _PageReview(tester, ThemeMode.light);
      await r.setup();
      final f = _WorkspaceFixture();
      await r.stage(f.home(r.settings));
      await r.tap(find.byTooltip('文件管理').first);
      await tester.longPress(find.text('app.conf'));
      await r.settle();
      await r.label('下载');
      final browser = f.clients.single.browsers.single;
      await r.tip('更多');
      await r.label('关闭会话');
      expect(find.text('中止传输并关闭会话？'), findsOneWidget);
      await r.label('取消');
      expect(browser.closed, isFalse);
      await r.tip('更多');
      await r.label('关闭会话');
      await r.label('关闭会话');
      expect(browser.closed, isTrue);
      browser.opening.completeError(StateError('Channel closed'));
      await r.settle();
      expect(find.text('主机'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'session pool serializes opens, isolates targets, and releases transports',
    (tester) async {
      final f = _WorkspaceFixture();
      await tester.pumpWidget(_app(const Scaffold()));
      final context = tester.element(find.byType(Scaffold));
      final pool = f.pool;
      final first = pool.create(),
          second = pool.create(),
          changed = pool.create();
      await Future.wait([
        pool.connect(context, f.host, first),
        pool.connect(context, f.host, second),
      ]);
      expect(f.clients, hasLength(1));
      expect(first.lease, same(second.lease));
      expect(first.isConnected, isFalse);
      if (!context.mounted) return;
      await pool.connect(context, f.host.copyWith(port: 2202), changed);
      expect(f.clients, hasLength(2));
      expect(changed.lease, isNot(same(first.lease)));
      await first.close();
      expect(second.lease?.isAlive, isTrue);
      await second.close();
      expect(f.clients.first.closeCount, 1);
      expect(changed.lease?.isAlive, isTrue);
      await changed.close();
      expect(f.clients.last.closeCount, 1);
    },
  );
  testWidgets(
    'monitor probes never spawn a terminal and release the last lease on dismissal',
    (tester) async {
      final r = _PageReview(tester, ThemeMode.light);
      await r.setup();
      final f = _WorkspaceFixture();
      await r.stage(f.home(r.settings));
      await r.tip('更多');
      await r.label('资源监控');
      final client = f.clients.single;
      expect(client.probes, greaterThan(0));
      expect(find.text('CPU'), findsOneWidget);
      expect(client.shells, 0);
      expect(find.byType(TerminalPane, skipOffstage: false), findsNothing);
      await r.close();
      expect(client.closeCount, 1);
      final samples = client.probes;
      await tester.pump(const Duration(seconds: 5));
      expect(client.probes, samples);
      expect(find.text('主机'), findsOneWidget);
    },
  );

  testWidgets(
    'cancel files or monitor authentication without creating a shell or leaving a tab',
    (tester) async {
      final r = _PageReview(tester, ThemeMode.light);
      await r.setup();
      await r.home([r.host]);
      await r.tip('文件管理');
      expect(find.byType(TerminalPane, skipOffstage: false), findsNothing);
      await r.label('取消');
      expect(find.text('主机'), findsOneWidget);
      await r.tip('更多');
      await r.label('资源监控');
      await r.label('取消');
      expect(find.text('主机'), findsOneWidget);
      final ws = tester.state<TerminalWorkspaceState>(
        find.byType(TerminalWorkspace, skipOffstage: false),
      );
      expect(ws.tabSnapshots, isEmpty);
      expect(find.byType(ServerMonitorSheet), findsNothing);
    },
  );
}

// Exercise the shipped controls with the same collection of hosts as the
// interactive study, including two transports and three separate channels.
Future<void> _reviewQuickLaunch(_PageReview r) async {
  final t = r.tester;
  final f = _WorkspaceFixture();
  f.store.hosts = [
    f.host.copyWith(
      host: '10.0.1.12',
      username: 'ops',
      useTmuxByDefault: true,
      defaultTmuxSession: 'deploy',
    ),
    f.other.copyWith(host: '10.0.1.24', username: 'ci'),
    _host('postgres').copyWith(host: '10.0.2.20', username: 'db'),
    _host('dev-box').copyWith(host: '192.168.1.14', username: 'alex'),
    _host('nas-home').copyWith(host: '192.168.1.20', username: 'alex'),
  ];
  await r.stage(f.home(r.settings));
  final ws = t.state<TerminalWorkspaceState>(
    find.byType(TerminalWorkspace, skipOffstage: false),
  );
  await r.tip('新建会话');
  await r.text('99-首页新建会话', '添加主机');
  expect(find.text('当前'), findsNothing);
  await r.tap(find.bySemanticsLabel('build-02 · 新建 SSH'));
  expect(f.clients.single.shells, 1);
  Terminal current() =>
      t.widget<TerminalView>(find.byType(TerminalView)).terminal;
  current().write('\x1b]7;file://10.0.1.24/srv/build\x07');
  await r.settle();
  expect(ws.tabSnapshots.single.sessionLabel, '/srv/build');
  await r.tip('返回主机');
  await r.label('edge-01');
  final client = f.clients.last;
  expect(client.attached, 1);
  expect(client.shells, 0);
  final deploy = current();
  deploy.write(
    '\x1b]7;file://10.0.1.12/srv/app\x07'
    '\x1b[32mops@edge-01\x1b[0m \x1b[34m/srv/app\x1b[0m\r\n'
    '\x1b[33m❯\x1b[0m ls -lh\r\n'
    'total 24K\r\n'
    'drwxr-xr-x  4.0K  Jun 12  \x1b[34mlogs/\x1b[0m\r\n'
    'drwxr-xr-x  4.0K  Jun 12  \x1b[34mpublic/\x1b[0m\r\n'
    '-rw-r--r--  762B  Jun 12  app.conf\r\n'
    '-rw-r--r--  1.1K  Jun 12  compose.yml\r\n'
    '-rw-r--r--   12K  Jun 12  deploy.log\r\n'
    '-rw-r--r--  1.4K  Jun 12  README.md\r\n\r\n'
    '\x1b[32mops@edge-01\x1b[0m \x1b[34m/srv/app\x1b[0m\r\n'
    '\x1b[33m❯\x1b[0m docker compose ps\r\n'
    'NAME       IMAGE            STATUS\r\n'
    'api        api:2.8.1        \x1b[32mUp 12m\x1b[0m\r\n'
    'worker     jobs:2.8.1       \x1b[32mUp 12m\x1b[0m\r\n'
    'redis      redis:7.4        \x1b[32mUp 3d\x1b[0m\r\n\r\n'
    '\x1b[32mops@edge-01\x1b[0m \x1b[34m/srv/app\x1b[0m\r\n'
    '\x1b[33m❯\x1b[0m tail -4 deploy.log\r\n'
    '09:40:51  \x1b[34mINFO\x1b[0m  Pulling api:2.8.1\r\n'
    '09:40:52  \x1b[34mINFO\x1b[0m  Running migrations\r\n'
    '09:40:53  \x1b[34mINFO\x1b[0m  Starting worker\r\n'
    '09:40:56  \x1b[32mOK\x1b[0m    Ready in 5.2s\r\n\r\n'
    '\x1b[32mops@edge-01\x1b[0m \x1b[34m/srv/app\x1b[0m\r\n\x1b[33m❯\x1b[0m ',
  );
  await r.tip('文件管理');
  expect(client.browsers, hasLength(1));
  expect(ws.tabSnapshots.first.sessionLabel, '/srv/app');
  await r.back();
  expect(current(), same(deploy));
  await r.check('100-终端工作区', find.byType(TerminalView));
  await t.longPress(find.byTooltip('新建 SSH'));
  await r.text('101-长按加号', '当前');
  await r.close();
  expect(ws.tabSnapshots, hasLength(3));
  expect(client.shells, 0);
  await r.tip('新建 SSH');
  expect(client.shells, 1);
  expect(client.attached, 1);
  expect(ws.tabSnapshots.first.tmuxSession, isNull);
  expect(find.byType(TmuxSessionDialog), findsNothing);
  await r.tap(find.byType(SessionHeader));
  await r.tap(
    find.descendant(
      of: find.byKey(ValueKey(ws.tabSnapshots.first.tabId)),
      matching: find.byTooltip('关闭会话'),
    ),
  );
  await r.close();
  expect(current(), same(deploy));
  await r.tip('更多');
  await r.label('tmux');
  await r.text('102-命名或恢复tmux', 'deploy-2');
  await r.label('deploy');
  expect(current(), same(deploy));
  expect(client.attached, 1);
  await r.tip('返回主机');
  await r.text('103-主机会话树', '其他主机');
  await r.label('会话');
  await r.text('104-首页切换会话', '切换会话');
  await r.label('/srv/build');
  expect(ws.tabSnapshots.first.host.id, f.other.id);
  await r.tip('返回主机');
  await r.tap(find.byTooltip('关闭会话').first);
  expect(ws.tabSnapshots, hasLength(2));
  expect(f.clients.first.isClosed, isTrue);
  expect(client.isClosed, isFalse);
}

Future<void> _reviewShortcuts(_PageReview r) async {
  final t = r.tester;
  final f = _WorkspaceFixture();
  await r.stage(f.home(r.settings));
  final ws = t.state<TerminalWorkspaceState>(
    find.byType(TerminalWorkspace, skipOffstage: false),
  );
  await r.tap(find.byTooltip('更多').first);
  await r.text('105-主机快捷入口', '复制地址');
  await r.label('SFTP');
  expect(ws.tabSnapshots.single.isFile, isTrue);
  final client = f.clients.single;
  await r.label('logs');
  await r.tip('更多');
  await r.text('106-文件会话菜单', '在其他主机上新建');
  expect(find.text('底部快捷键栏'), findsNothing);
  await r.label('SFTP');
  expect(ws.tabSnapshots, hasLength(2));
  expect(ws.tabSnapshots.first.sessionLabel, '/srv/app/logs');
  expect(client.browsers, hasLength(2));
  expect(client.shells, 0);
  await r.tip('更多');
  await r.label('关闭会话');
  expect(ws.tabSnapshots.single.sessionLabel, '/srv/app/logs');
  await r.tip('更多');
  await r.label('在其他主机上新建');
  await r.tap(find.bySemanticsLabel('build-02 · 新建 SSH'));
  expect(ws.tabSnapshots.first.host.id, 'build-02');
  expect(f.clients.last.shells, 1);
  expect(client.shells, 0);
  await r.tip('更多');
  await r.label('在其他主机上新建');
  await r.label('临时连接');
  expect(find.text('地址'), findsOneWidget);
  await r.close();
  expect(ws.tabSnapshots, hasLength(2));
  expect(find.byType(TerminalView), findsOneWidget);
}
