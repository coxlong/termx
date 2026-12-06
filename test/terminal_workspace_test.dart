import 'dart:async';
import 'dart:convert';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:termx/connection_credentials.dart';
import 'package:termx/host_list.dart';
import 'package:termx/host_store.dart';
import 'package:termx/main.dart';
import 'package:termx/monitor/server_monitor_service.dart';
import 'package:termx/monitor/server_monitor_sheet.dart';
import 'package:termx/settings_store.dart';
import 'package:termx/sftp/sftp_pane.dart';
import 'package:termx/sftp/sftp_service.dart';
import 'package:termx/ssh_connection.dart';
import 'package:termx/terminal/extra_keys_bar.dart';
import 'package:termx/terminal/virtual_keyboard.dart';
import 'package:termx/theme/terminal_palettes.dart';
import 'package:termx/theme/termx_theme.dart';
import 'package:termx/tmux_session_dialog.dart';
import 'package:xterm3/xterm.dart';

class _HostStore implements HostStore {
  _HostStore(this.hosts);

  List<HostProfile> hosts;
  final forgotKeys = <String>[];
  final forgotPasswords = <String>[];
  bool failToForgetPassword = false;

  @override
  Future<List<HostProfile>> loadHosts() async => hosts;

  @override
  Future<void> saveHosts(List<HostProfile> hosts) async => this.hosts = hosts;

  @override
  Future<String?> readPrivateKey(HostProfile host) async => null;

  @override
  Future<String?> readPassword(HostProfile host) async => null;

  @override
  Future<void> forgetPrivateKey(HostProfile host) async =>
      forgotKeys.add(host.id);

  @override
  Future<void> forgetPassword(HostProfile host) async {
    forgotPasswords.add(host.id);
    if (failToForgetPassword) throw StateError('Secure storage unavailable');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSshClient implements SSHClient {
  Future<void> Function()? onPing;
  SSHRunResult Function(String command)? onRun;
  bool _closed = false;
  int closeCount = 0;

  @override
  bool get isClosed => _closed;

  @override
  Future<void> close() async {
    closeCount++;
    _closed = true;
  }

  @override
  Future<void> ping() async {
    if (onPing != null) {
      await onPing!();
    }
  }

  @override
  Future<SSHSession> shell({
    SSHPtyConfig? pty = const SSHPtyConfig(),
    SSHX11Config? x11,
    Map<String, String>? environment,
  }) async => _FakeSshSession();

  @override
  Future<SSHRunResult> runWithResult(
    String command, {
    bool runInPty = false,
    bool stdout = true,
    bool stderr = true,
    Map<String, String>? environment,
  }) async => onRun!(command);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSshSession implements SSHSession {
  @override
  void close() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSftpBackend implements SftpBackend {
  _FakeSftpBackend(this.tree, {this.contents = const {}});

  final Map<String, List<SftpEntry>> tree;
  final Map<String, String> contents;

  @override
  Future<String> resolveInitialPath() async => '/srv/app';

  @override
  Future<List<SftpEntry>> listDirectory(String path) async =>
      tree[path] ?? const [];

  @override
  Future<Uint8List> readFileBytes(
    String path, {
    int maxBytes = 512 * 1024,
    void Function(double progress)? onProgress,
  }) async {
    onProgress?.call(1.0);
    return Uint8List.fromList(utf8.encode(contents[path] ?? ''));
  }

  @override
  Future<void> writeFileBytes(
    String path,
    Uint8List bytes, {
    void Function(double progress)? onProgress,
  }) async {
    onProgress?.call(1.0);
  }

  @override
  Future<void> makeDirectory(String path) async {}

  @override
  Future<void> close() async {}
}

HostProfile _host(
  String name, {
  bool useTmux = false,
  bool pinned = false,
  String? note,
}) => HostProfile(
  id: name,
  name: name,
  host: '$name.example',
  port: 22,
  username: 'user',
  authMethod: AuthMethod.password,
  useTmuxByDefault: useTmux,
  pinned: pinned,
  note: note,
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  test('existing profiles default to SSH and new values round trip', () {
    final data = _host('alpha', useTmux: true, pinned: true, note: 'prod')
        .toJson();
    final parsed = HostProfile.fromJson(data);
    expect(parsed.useTmuxByDefault, isTrue);
    expect(parsed.pinned, isTrue);
    expect(parsed.note, 'prod');
    expect(parsed.effectiveTmuxSession, 'termx');

    data.remove('useTmuxByDefault');
    data.remove('defaultTmuxSession');
    data.remove('accentColorIndex');
    data.remove('pinned');
    data.remove('note');
    final legacy = HostProfile.fromJson(data);
    expect(legacy.useTmuxByDefault, isFalse);
    expect(legacy.effectiveTmuxSession, 'termx');
    expect(legacy.pinned, isFalse);
    expect(legacy.note, isNull);
  });

  test('virtual keyboard handles one-shot and locked Ctrl/Alt modifiers', () {
    final controller = VirtualKeyboardController();
    final handler = VirtualKeyboardInputHandler(controller);
    final terminal = Terminal(inputHandler: handler);

    controller.cycleCtrl();
    expect(controller.ctrl, ModifierState.armed);
    expect(controller.transformOutput('c'), '\x03');
    expect(controller.ctrl, ModifierState.off);

    controller.lockCtrl();
    expect(controller.ctrl, ModifierState.locked);
    expect(controller.transformOutput('a'), '\x01');
    expect(controller.transformOutput('d'), '\x04');
    expect(controller.ctrl, ModifierState.locked);
    controller.resetAll();

    String? emitted;
    terminal.onOutput = (data) => emitted = data;
    controller.cycleAlt();
    expect(terminal.keyInput(TerminalKey.keyX), isTrue);
    expect(emitted, '\x1bx');
    expect(controller.alt, ModifierState.off);

    emitted = null;
    controller.cycleCtrl();
    expect(
      handler(
        TerminalKeyboardEvent(
          key: TerminalKey.keyC,
          shift: false,
          ctrl: false,
          alt: false,
          state: terminal,
          altBuffer: false,
          platform: TerminalTargetPlatform.android,
          type: TerminalKeyEventType.release,
        ),
      ),
      isNull,
    );
    expect(controller.ctrl, ModifierState.armed);
    expect(emitted, isNull);
  });

  test('xterm3 emits standard SGR 64/65 mouse wheel codes and tmux command', () {
    final outputs = <String>[];
    final terminal = Terminal()..onOutput = outputs.add;
    terminal.write('\x1b[?1000h\x1b[?1006h');

    expect(
      terminal.mouseInput(
        TerminalMouseButton.wheelUp,
        TerminalMouseButtonState.down,
        const CellOffset(4, 2),
      ),
      isTrue,
    );
    expect(
      terminal.mouseInput(
        TerminalMouseButton.wheelDown,
        TerminalMouseButtonState.down,
        const CellOffset(4, 2),
      ),
      isTrue,
    );
    expect(outputs, ['\x1b[<64;5;3M', '\x1b[<65;5;3M']);

    expect(
      buildTmuxCommand('termx', enableMouse: true),
      "exec tmux new-session -A -s 'termx' ';' set-option -q mouse on",
    );
    expect(
      buildTmuxCommand('termx', enableMouse: false),
      "exec tmux new-session -A -s 'termx'",
    );
    expect(
      buildTmuxCommand("a'b;", enableMouse: true),
      "exec tmux new-session -A -s 'a'\"'\"'b\\;' ';' set-option -q mouse on",
    );
  });

  test('adaptive terminal palette follows brightness and colorway tokens', () {
    final lightIris = TerminalPaletteId.adaptive.resolve(
      Brightness.light,
      TermxColorway.iris,
    );
    final darkIris = TerminalPaletteId.adaptive.resolve(
      Brightness.dark,
      TermxColorway.iris,
    );
    final lightSky = TerminalPaletteId.adaptive.resolveChrome(
      Brightness.light,
      TermxColorway.sky,
    );
    final darkMint = TerminalPaletteId.adaptive.resolveChrome(
      Brightness.dark,
      TermxColorway.mint,
    );
    expect(TerminalPaletteId.values.length, 10);
    expect(
      TerminalPaletteId.adaptive.resolvedBrightness(Brightness.light),
      Brightness.light,
    );
    expect(
      TerminalPaletteId.adaptive.resolvedBrightness(Brightness.dark),
      Brightness.dark,
    );
    expect(lightIris.background.computeLuminance(), greaterThan(0.8));
    expect(darkIris.background.computeLuminance(), lessThan(0.1));
    expect(lightSky.accent, const Color(0xFF1B6EC6));
    expect(darkMint.accent, const Color(0xFF7CE4B6));
  });

  testWidgets('the host editor persists the tmux default', (tester) async {
    final store = _HostStore([_host('alpha')]);
    await tester.pumpWidget(MaterialApp(home: HostList(store: store)));
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('主机选项'));
    await _tap(tester, find.text('编辑'));
    await _tap(tester, find.text('默认开启 tmux'));
    await _tap(tester, find.text('保存主机'));
    expect(store.hosts.single.useTmuxByDefault, isTrue);
  });

  testWidgets('switching hosts and closing tabs preserves other terminals', (
    tester,
  ) async {
    final store = _HostStore([_host('alpha', useTmux: true), _host('beta')]);
    await tester.pumpWidget(MaterialApp(home: HostList(store: store)));
    await tester.pumpAndSettle();

    await _tap(tester, find.text('alpha'));
    await _tap(tester, find.text('取消'));
    final firstView = tester.widget<TerminalView>(find.byType(TerminalView));
    expect(firstView.keyboardType, TextInputType.visiblePassword);
    final first = firstView.terminal;
    expect(find.byTooltip('切换主机与会话'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byTooltip('切换主机与会话'),
        matching: find.text('termx'),
      ),
      findsOneWidget,
    );

    // Open a second tmux session via the Switcher sheet.
    await _tap(tester, find.byTooltip('切换主机与会话'));
    await _tap(tester, find.byTooltip('打开会话'));
    expect(
      tester.widget<TextFormField>(find.byType(TextFormField)),
      isNotNull,
    );
    await _tap(tester, find.text('打开'));
    await _tap(tester, find.text('取消'));
    expect(
      find.descendant(
        of: find.byTooltip('切换主机与会话'),
        matching: find.text('termx-2'),
      ),
      findsOneWidget,
    );

    await _tap(tester, find.byTooltip('返回主机列表'));
    // Living Terminal Jewel Hero updates reactively on Home.
    expect(find.byTooltip('已打开的会话'), findsOneWidget);

    await _tap(tester, find.text('beta'));
    await _tap(tester, find.text('取消'));
    expect(
      find.descendant(
        of: find.byTooltip('切换主机与会话'),
        matching: find.text('SSH'),
      ),
      findsOneWidget,
    );

    // Switch back to alpha / termx via Switcher and verify original Terminal instance preserved.
    await _tap(tester, find.byTooltip('切换主机与会话'));
    await _tap(tester, find.text('termx').last);
    expect(
      tester.widget<TerminalView>(find.byType(TerminalView)).terminal,
      first,
    );

    // Close alpha / termx-2 from Switcher; beta / SSH and alpha / termx remain.
    await _tap(tester, find.byTooltip('切换主机与会话'));
    final closeButtons = find.byTooltip('关闭标签');
    expect(closeButtons, findsNWidgets(3));
    await _tap(tester, closeButtons.at(1));
    expect(find.text('termx-2'), findsNothing);
    expect(find.text('SSH'), findsOneWidget);
    await _tap(tester, find.byTooltip('关闭'));
    expect(
      tester.widget<TerminalView>(find.byType(TerminalView)).terminal,
      first,
    );
  });

  testWidgets(
    'supports light, dark, system themes and iris/sky/mint colorways live',
    (tester) async {
      final store = _HostStore([_host('prod-sg', useTmux: true)]);
      final settings = SettingsController(persist: false);

      await tester.pumpWidget(
        MainApp(store: store, settingsController: settings),
      );
      await tester.pumpAndSettle();

      expect(settings.settings.themeMode, ThemeMode.system);
      expect(settings.settings.colorway, TermxColorway.iris);

      await _tap(tester, find.byTooltip('外观与设置'));
      expect(find.text('跟随系统'), findsOneWidget);
      expect(find.text('浅色'), findsOneWidget);
      expect(find.text('深色'), findsOneWidget);
      expect(find.text('薰衣草'), findsOneWidget);
      expect(find.text('晴空'), findsOneWidget);
      expect(find.text('青柠'), findsOneWidget);

      await _tap(tester, find.text('浅色'));
      expect(settings.settings.themeMode, ThemeMode.light);
      var scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
      expect(
        Theme.of(tester.element(find.byWidget(scaffold))).brightness,
        Brightness.light,
      );
      expect(
        TermxPalette.of(tester.element(find.byWidget(scaffold))).bg,
        TermxPalette.lightIris.bg,
      );

      await _tap(tester, find.text('晴空'));
      expect(settings.settings.colorway, TermxColorway.sky);
      scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
      expect(
        TermxPalette.of(tester.element(find.byWidget(scaffold))).accent,
        TermxPalette.lightSky.accent,
      );

      await _tap(tester, find.text('深色'));
      await _tap(tester, find.text('青柠'));
      expect(settings.settings.themeMode, ThemeMode.dark);
      expect(settings.settings.colorway, TermxColorway.mint);
      scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
      expect(
        TermxPalette.of(tester.element(find.byWidget(scaffold))).bg,
        TermxPalette.darkMint.bg,
      );
      expect(
        TermxPalette.of(tester.element(find.byWidget(scaffold))).accent,
        TermxPalette.darkMint.accent,
      );

      await _tap(tester, find.text('跟随系统'));
      expect(settings.settings.themeMode, ThemeMode.system);
    },
  );

  testWidgets('dual-mode ExtraKeysBar supports Browse pill and 18-key Typing bar', (
    tester,
  ) async {
    final controller = VirtualKeyboardController();
    final sentKeys = <TerminalKey>[];
    final sentText = <String>[];
    var keyboardToggled = false;
    var monitorOpened = false;
    var sftpOpened = false;

    // 1. Browse Mode (40px floating pill)
    await tester.pumpWidget(
      MaterialApp(
        theme: TermxTheme.dark(),
        home: Scaffold(
          body: ExtraKeysBar(
            controller: controller,
            enabled: true,
            hapticsEnabled: false,
            keyboardUp: false,
            onOpenMonitor: () => monitorOpened = true,
            onOpenSftp: () => sftpOpened = true,
            onSendKey: sentKeys.add,
            onSendText: sentText.add,
            onToggleKeyboard: () => keyboardToggled = true,
          ),
        ),
      ),
    );

    expect(find.text('KEYS'), findsNothing);
    expect(find.text('TMUX'), findsNothing);
    expect(find.byTooltip('粘贴剪贴板'), findsNothing);
    expect(find.byTooltip('服务器状态'), findsOneWidget);
    expect(find.byTooltip('文件管理'), findsOneWidget);

    await _tap(tester, find.text('ESC'));
    await _tap(tester, find.byTooltip('上方向键'));
    await _tap(tester, find.byTooltip('回车'));
    expect(sentKeys, [
      TerminalKey.escape,
      TerminalKey.arrowUp,
      TerminalKey.enter,
    ]);
    await _tap(tester, find.text('^C'));
    expect(sentText, ['\x03']);
    await _tap(tester, find.byTooltip('服务器状态'));
    await _tap(tester, find.byTooltip('文件管理'));
    await _tap(tester, find.byTooltip('切换软键盘'));
    expect(monitorOpened, isTrue);
    expect(sftpOpened, isTrue);
    expect(keyboardToggled, isTrue);

    // 2. Typing Mode (keyboardUp: true -> 18 keys, hides Monitor & SFTP)
    await tester.pumpWidget(
      MaterialApp(
        theme: TermxTheme.dark(),
        home: Scaffold(
          body: ExtraKeysBar(
            controller: controller,
            enabled: true,
            hapticsEnabled: false,
            keyboardUp: true,
            onOpenMonitor: () {},
            onOpenSftp: () {},
            onSendKey: sentKeys.add,
            onSendText: sentText.add,
            onToggleKeyboard: () {},
          ),
        ),
      ),
    );
    expect(find.byTooltip('服务器状态'), findsNothing);
    expect(find.byTooltip('文件管理'), findsNothing);

    await _tap(tester, find.text('CTRL'));
    expect(controller.ctrl, ModifierState.armed);
    await _tap(tester, find.text('CTRL'));
    expect(controller.ctrl, ModifierState.locked);
  });

  testWidgets(
    'home renders sculpted host sheet, quick pill, and 1:1 left-swipe actions',
    (tester) async {
      final store = _HostStore([
        _host('prod-api-01', useTmux: true, pinned: true),
        _host('gpu-train-box', useTmux: true),
        _host('staging-db'),
      ]);
      await tester.pumpWidget(
        MainApp(
          store: store,
          settingsController: SettingsController(persist: false),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsNothing);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.byTooltip('添加主机'), findsOneWidget);
      expect(find.text('临时连接'), findsOneWidget);
      expect(find.text('prod-api-01'), findsOneWidget);
      expect(find.text('gpu-train-box'), findsOneWidget);
      expect(find.text('staging-db'), findsOneWidget);

      // Left-swipe inside safe zone reveals `资源` and `文件` action tiles.
      final rowCenter = tester.getCenter(find.text('prod-api-01'));
      await tester.dragFrom(
        Offset(rowCenter.dx + 120, rowCenter.dy),
        const Offset(-140, 0),
      );
      await tester.pumpAndSettle();
      expect(find.text('资源').hitTestable(), findsOneWidget);
      expect(find.text('文件').hitTestable(), findsOneWidget);
    },
  );

  test('ServerMonitorParser parses real Linux /proc sections & delta rates', () {
    final parser = ServerMonitorParser();
    const sample1 = '''
===OS===
Ubuntu 24.04.1 LTS
===UPTIME===
3607200.12 7200000.00
===LOAD===
0.14 0.19 0.20 1/210 12345
===CPU===
cpu  1000 0 500 8500 0 0 0 0
===CORES===
8
===TEMP===
42000
===MEM===
MemTotal: 16777216
MemAvailable: 6039797
===DISK===
/dev/nvme0n1p1 167772160 53687091 107374182 32% /
===NET===
eth0 10485760 2097152
''';
    const sample2 = '''
===OS===
Ubuntu 24.04.1 LTS
===UPTIME===
3607202.12 7200000.00
===LOAD===
0.14 0.19 0.20 1/210 12345
===CPU===
cpu  1200 0 600 9200 0 0 0 0
===CORES===
8
===TEMP===
42000
===MEM===
MemTotal: 16777216
MemAvailable: 6039797
===DISK===
/dev/nvme0n1p1 167772160 53687091 107374182 32% /
===NET===
eth0 14680064 4194304
''';
    final t0 = DateTime(2026, 12, 6, 10, 0, 0);
    final first = parser.parse(sample1, rttMs: 14, now: t0);
    expect(first.osName, 'Ubuntu 24.04.1');
    expect(first.uptimeLabel, '41d 18h');
    expect(first.loadAverage, '0.14 0.19 0.20');
    expect(first.coresLabel, '8 vCPU · 42°C');
    expect(first.memPercent, 64);
    expect(first.diskPercent, 32);

    final second = parser.parse(
      sample2,
      rttMs: 12,
      now: t0.add(const Duration(seconds: 2)),
    );
    // CPU delta: totalDiff = 1000, idleDiff = 700 -> 30%
    expect(second.cpuPercent, 30);
    // Net delta over 2s: rx +4MB -> 2.0 MB/s, tx +2MB -> 1.0 MB/s
    expect(second.netDownMbps, closeTo(2.0, 0.05));
    expect(second.netUpMbps, closeTo(1.0, 0.05));
    expect(second.netSubLabel, contains('12ms RTT'));
  });

  testWidgets('ServerMonitorSheet renders 2x2 Bento metrics with zero htop button', (
    tester,
  ) async {
    const telemetry = ServerTelemetry(
      osName: 'Ubuntu 24.04',
      uptimeLabel: '41d 18h',
      loadAverage: '0.14 0.19 0.20',
      cpuPercent: 18,
      cpuHistory: [12, 16, 18, 15, 18],
      coresLabel: '8 vCPU · 42°C',
      memPercent: 64,
      memSubLabel: '10.2 GB / 16.0 GB',
      diskPercent: 32,
      diskSubLabel: '51.2 GB / 160 GB · nvme0n1',
      netDownMbps: 2.4,
      netUpMbps: 0.8,
      netHistory: [1.5, 2.0, 2.4],
      netSubLabel: '↑ 0.8 MB/s · eth0 · 14ms RTT',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: TermxTheme.light(),
        home: Scaffold(
          body: ServerMonitorSheet(
            host: _host('prod-sg'),
            getLease: () => null,
            initialTelemetry: telemetry,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('运行健康'), findsOneWidget);
    expect(find.text('CPU'), findsOneWidget);
    expect(find.text('18%'), findsOneWidget);
    expect(find.text('内存'), findsOneWidget);
    expect(find.text('64%'), findsOneWidget);
    expect(find.text('磁盘'), findsOneWidget);
    expect(find.text('32%'), findsOneWidget);
    expect(find.text('网络'), findsOneWidget);
    expect(find.textContaining('htop'), findsNothing);
  });

  testWidgets(
    'SftpPane renders unified list without search bar and hides dotfiles until Eye tapped',
    (tester) async {
      final now = DateTime.now();
      final backend = _FakeSftpBackend({
        '/srv/app': [
          SftpEntry(
            name: 'config',
            fullPath: '/srv/app/config',
            kind: SftpEntryKind.dir,
            sizeBytes: 0,
            permissions: 'drwxr-xr-x',
            modifiedAt: now,
          ),
          SftpEntry(
            name: '.git',
            fullPath: '/srv/app/.git',
            kind: SftpEntryKind.dir,
            sizeBytes: 0,
            permissions: 'drwxr-xr-x',
            modifiedAt: now,
          ),
          SftpEntry(
            name: 'docker-compose.yml',
            fullPath: '/srv/app/docker-compose.yml',
            kind: SftpEntryKind.code,
            sizeBytes: 2480,
            permissions: '-rw-r--r--',
            modifiedAt: now,
          ),
          SftpEntry(
            name: '.env.production',
            fullPath: '/srv/app/.env.production',
            kind: SftpEntryKind.code,
            sizeBytes: 512,
            permissions: '-rw-------',
            modifiedAt: now,
          ),
        ],
        '/srv/app/.git': [
          SftpEntry(
            name: 'HEAD',
            fullPath: '/srv/app/.git/HEAD',
            kind: SftpEntryKind.code,
            sizeBytes: 23,
            permissions: '-rw-r--r--',
            modifiedAt: now,
          ),
        ],
      }, contents: const {'/srv/app/.git/HEAD': 'ref: refs/heads/main\n'});

      await tester.pumpWidget(
        MaterialApp(
          theme: TermxTheme.light(),
          home: Scaffold(
            body: SftpPane(
              host: _host('prod'),
              isConnected: true,
              getLease: () => null,
              onBackToTerminal: () {},
              backendOverride: backend,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Zero search box
      expect(find.byType(TextField), findsNothing);
      // Hidden dotfiles excluded by default
      expect(find.text('2 项'), findsOneWidget);
      expect(find.text('config/'), findsOneWidget);
      expect(find.text('docker-compose.yml'), findsOneWidget);
      expect(find.text('.git/'), findsNothing);
      expect(find.text('.env.production'), findsNothing);

      // Directories appear above files in the unified card
      expect(
        tester.getTopLeft(find.text('config/')).dy,
        lessThan(tester.getTopLeft(find.text('docker-compose.yml')).dy),
      );

      // Tap Eye toggle -> reveals .git/ and .env.production and updates count
      await _tap(tester, find.byTooltip('显示隐藏文件'));
      expect(find.text('4 项'), findsOneWidget);
      expect(find.text('.git/'), findsOneWidget);
      expect(find.text('.env.production'), findsOneWidget);

      // Enter .git/ directory and return via ..
      await _tap(tester, find.text('.git/'));
      expect(find.text('HEAD'), findsOneWidget);
      expect(find.text('..'), findsOneWidget);
      await _tap(tester, find.text('..'));
      expect(find.text('docker-compose.yml'), findsOneWidget);
    },
  );

  test('computeSha256Hex matches standard NIST vector', () {
    expect(
      computeSha256Hex(Uint8List.fromList(utf8.encode('abc'))),
      'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
    );
  });

  test('SshClientLease manages refcounts, markDead, and checkAlive', () async {
    final client = _FakeSshClient();
    final lease = SshClientLease(client, target: _host('alpha').sshTarget);

    expect(lease.isAlive, isTrue);
    expect(lease.retain(), isTrue);
    await lease.release();
    expect(lease.isAlive, isTrue);
    expect(client.closeCount, 0);
    expect(await lease.checkAlive(), isTrue);

    client.onPing = () => Future<void>.error(TimeoutException('timeout'));
    expect(await lease.checkAlive(), isFalse);
    expect(lease.isAlive, isFalse);
    expect(lease.retain(), isFalse);
    expect(client.closeCount, 1);

    await lease.release();
    expect(client.closeCount, 1);
  });

  test('SshConnection send and resize are safe no-ops when closed', () async {
    final connection = SshConnection();
    expect(() => connection.send('ls\n'), returnsNormally);
    expect(() => connection.resize(80, 24, 0, 0), returnsNormally);
    await connection.close();
    expect(() => connection.send('ls\n'), returnsNormally);
    expect(() => connection.resize(80, 24, 0, 0), returnsNormally);
  });

  test('host address, target parser, and validators handle edge cases', () {
    expect(normalizeHostAddress('10.0.0.1'), '10.0.0.1');
    expect(normalizeHostAddress('[2001:db8::1]'), '2001:db8::1');
    expect(normalizeHostAddress('Prod.Example.COM.'), 'prod.example.com');
    expect(normalizeHostAddress('bad..host'), isNull);
    expect(normalizeHostAddress('has space'), isNull);

    final parsed = parseSshTarget('deploy@[2001:db8::1]:2222');
    expect(parsed, isNotNull);
    expect(parsed!.username, 'deploy');
    expect(parsed.host, '2001:db8::1');
    expect(parsed.port, 2222);
    expect(parseSshTarget('root@server:70000'), isNull);
    expect(parseSshTarget('not-a-target'), isNull);

    expect(validateSshUsername('root'), isNull);
    expect(validateSshUsername(''), isNotNull);
    expect(validateSshUsername('bad user'), isNotNull);
    expect(validateSshUsername('a@b'), isNotNull);

    expect(validateTmuxSessionName('work-1'), isNull);
    expect(validateTmuxSessionName('bad.name'), isNotNull);
    expect(validateTmuxSessionName('bad:name'), isNotNull);
  });

  test(
    'SettingsController serializes coalesced saves and protects local edits from slow load',
    () async {
      final loadCompleter = Completer<AppSettings?>();
      final saveGate = Completer<void>();
      var inFlight = 0;
      var maxInFlight = 0;
      final savedFontSizes = <double>[];

      final controller = SettingsController(
        persist: false,
        loader: () => loadCompleter.future,
        saver: (value) async {
          inFlight++;
          if (inFlight > maxInFlight) maxInFlight = inFlight;
          if (savedFontSizes.isEmpty) {
            await saveGate.future;
          }
          savedFontSizes.add(value.fontSize);
          inFlight--;
        },
      );

      final loadFuture = controller.load();
      controller.setThemeMode(ThemeMode.dark);
      controller.setColorway(TermxColorway.sky);
      controller.setFontSize(15.0);
      controller.setFontSize(17.0);
      controller.setFontSize(19.0);

      loadCompleter.complete(
        const AppSettings(themeMode: ThemeMode.light, fontSize: 11.0),
      );
      await loadFuture;
      expect(controller.settings.themeMode, ThemeMode.dark);
      expect(controller.settings.colorway, TermxColorway.sky);
      expect(controller.settings.fontSize, 19.0);

      saveGate.complete();
      await controller.flush();
      expect(maxInFlight, 1);
      expect(savedFontSizes.last, 19.0);
      controller.dispose();
    },
  );

  testWidgets('quick connect credentials sheet hides remember checkboxes', (
    tester,
  ) async {
    final quickHost = HostProfile(
      id: 'quick-temp-1',
      name: '10.0.0.1',
      host: '10.0.0.1',
      port: 22,
      username: 'root',
      authMethod: AuthMethod.password,
    );
    expect(quickHost.isTemporary, isTrue);

    await tester.pumpWidget(
      MaterialApp(
        theme: TermxTheme.light(),
        home: Scaffold(
          body: CredentialsDialog(host: quickHost, allowRemember: false),
        ),
      ),
    );
    expect(find.text('在此设备安全记住密码'), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        theme: TermxTheme.light(),
        home: Scaffold(
          body: CredentialsDialog(host: _host('saved'), allowRemember: true),
        ),
      ),
    );
    expect(find.text('在此设备安全记住密码'), findsOneWidget);
  });

  testWidgets('editing updates open tab and deleting closes open tabs', (
    tester,
  ) async {
    final store = _HostStore([_host('alpha', useTmux: true)]);
    await tester.pumpWidget(MaterialApp(home: HostList(store: store)));
    await tester.pumpAndSettle();

    await _tap(tester, find.text('alpha'));
    await _tap(tester, find.text('取消'));
    expect(
      find.descendant(
        of: find.byTooltip('切换主机与会话'),
        matching: find.text('alpha'),
      ),
      findsOneWidget,
    );

    await _tap(tester, find.byTooltip('返回主机列表'));
    expect(find.byTooltip('已打开的会话'), findsOneWidget);

    await _tap(tester, find.byTooltip('主机选项'));
    await _tap(tester, find.text('编辑'));
    await tester.enterText(find.byType(TextFormField).first, 'alpha-v2');
    await _tap(tester, find.text('保存主机'));

    await _tap(tester, find.byTooltip('已打开的会话'));
    expect(
      find.descendant(
        of: find.byTooltip('切换主机与会话'),
        matching: find.text('alpha-v2'),
      ),
      findsOneWidget,
    );

    await _tap(tester, find.byTooltip('返回主机列表'));
    await _tap(tester, find.byTooltip('主机选项'));
    await _tap(tester, find.text('删除'));
    await _tap(tester, find.text('确认'));

    expect(store.hosts, isEmpty);
    expect(store.forgotKeys, ['alpha']);
    expect(store.forgotPasswords, ['alpha']);
    expect(find.byTooltip('已打开的会话'), findsNothing);
  });

  test('saved credentials are scoped to the connection target', () async {
    final host = _host('alpha');
    FlutterSecureStorage.setMockInitialValues({
      'termx.password.${host.id}': 'legacy-password',
      'termx.private-key.${host.id}': 'legacy-key',
    });
    final store = HostStore();
    expect(await store.readPassword(host), isNull);
    final keyHost = host.copyWith(authMethod: AuthMethod.privateKey);
    expect(await store.readPrivateKey(keyHost), isNull);

    await store.rememberPassword(host, 'stored-password');
    await store.rememberPrivateKey(keyHost, 'stored-key');
    expect(
      await store.readPassword(host.copyWith(name: 'Renamed')),
      'stored-password',
    );
    expect(
      await store.readPrivateKey(keyHost.copyWith(name: 'Renamed')),
      'stored-key',
    );
    for (final differentTarget in [
      host.copyWith(host: 'other.example'),
      host.copyWith(port: 2222),
      host.copyWith(username: 'other'),
      keyHost,
    ]) {
      expect(await store.readPassword(differentTarget), isNull);
    }
    expect(await store.readPrivateKey(keyHost.copyWith(port: 2222)), isNull);
    await store.forgetPassword(host);
    expect(await store.readPassword(host), isNull);
    expect(
      await const FlutterSecureStorage().read(key: 'termx.password.${host.id}'),
      isNull,
    );
  });

  test('SSH command quotes each argument and puts options first', () {
    final host = _host('alpha')
        .copyWith(host: '2001:db8::1', port: 2222, username: "qa'user");
    expect(host.sshCommand, "ssh -p 2222 -l 'qa'\"'\"'user' -- '2001:db8::1'");
  });

  testWidgets(
    'editing the SSH target disconnects the open tab and reports cleanup failures',
    (tester) async {
      final store = _HostStore([_host('alpha')])..failToForgetPassword = true;
      await tester.pumpWidget(MaterialApp(home: HostList(store: store)));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('alpha'));
      await _tap(tester, find.text('取消'));
      await _tap(tester, find.byTooltip('返回主机列表'));
      await _tap(tester, find.byTooltip('主机选项'));
      await _tap(tester, find.text('编辑'));
      await tester.enterText(
        find.widgetWithText(TextFormField, '用户名'),
        'other',
      );
      await _tap(tester, find.text('保存主机'));
      expect(store.hosts.single.username, 'other');
      expect(store.forgotPasswords, ['alpha']);
      expect(find.text('主机已更新，但无法清除旧连接的凭据。'), findsOneWidget);

      await _tap(tester, find.byTooltip('已打开的会话'));
      expect(find.text('连接配置已变更，请重新连接。'), findsOneWidget);
    },
  );

  testWidgets(
    'remote clipboard writes require opt-in and the foreground terminal focus',
    (tester) async {
      final settings = SettingsController(persist: false);
      addTearDown(settings.dispose);
      final writes = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          writes.add(call.arguments['text'] as String);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(
        MaterialApp(
          home: HostList(
            store: _HostStore([_host('alpha'), _host('bravo')]),
            settingsController: settings,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.text('alpha'));
      await _tap(tester, find.text('取消'));
      final alpha = tester.widget<TerminalView>(find.byType(TerminalView));
      alpha.focusNode!.requestFocus();
      await tester.pump();
      alpha.terminal.onClipboardStore!('c', 'default off');
      expect(writes, isEmpty);

      settings.setAllowRemoteClipboard(true);
      await tester.pump();
      expect(alpha.focusNode!.hasPrimaryFocus, isTrue);
      alpha.terminal.onClipboardStore!('c', 'focused');
      expect(writes, ['focused']);

      await _tap(tester, find.byTooltip('返回主机列表'));
      alpha.terminal.onClipboardStore!('c', 'host list');
      await _tap(tester, find.text('bravo'));
      await _tap(tester, find.text('取消'));
      alpha.terminal.onClipboardStore!('c', 'hidden tab');
      final bravo = tester
          .widgetList<TerminalView>(find.byType(TerminalView))
          .last;
      bravo.focusNode!.requestFocus();
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      bravo.terminal.onClipboardStore!('c', 'background app');
      expect(writes, ['focused']);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    },
  );

  test(
    'SSH leases reject other targets and tmux termination checks the result',
    () async {
      final target = _host('alpha').sshTarget;
      final client = _FakeSshClient();
      final lease = SshClientLease(client, target: target);
      final connection = SshConnection();
      await expectLater(
        connection.openOnLease(
          lease: lease,
          target: _host('bravo').sshTarget,
          pty: const SSHPtyConfig(),
        ),
        throwsStateError,
      );
      await connection.openOnLease(
        lease: lease,
        target: target,
        pty: const SSHPtyConfig(),
      );
      client.onRun = (command) {
        expect(command, contains('#{session_id}'));
        final stdout = utf8.encode('\$3\t2\t0\twork\n');
        return SSHRunResult(
          output: stdout,
          stdout: stdout,
          stderr: Uint8List(0),
          exitCode: 0,
          exitSignal: null,
        );
      };
      final session = (await connection.listTmuxSessions()).single;
      expect(session.name, 'work');
      expect(session.id, r'$3');
      client.onRun = (command) {
        expect(command, r"exec tmux kill-session -t '$3'");
        return SSHRunResult(
          output: Uint8List(0),
          stdout: Uint8List(0),
          stderr: Uint8List(0),
          exitCode: 1,
          exitSignal: null,
        );
      };
      await expectLater(
        connection.killTmuxSession(session.id),
        throwsStateError,
      );
      await connection.close();
      await expectLater(
        connection.killTmuxSession(session.id),
        throwsStateError,
      );
      await lease.release();
    },
  );

  testWidgets('tmux dialog keeps failed sessions and refreshes after success', (
    tester,
  ) async {
    var loads = 0;
    final killed = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TmuxSessionDialog(
            useTmux: true,
            localNames: const {},
            loadSessions: () async => ++loads == 1
                ? [const TmuxSessionInfo(id: r'$3', name: 'work')]
                : [],
            onKillSession: (id) async {
              killed.add(id);
              if (killed.length == 1) throw StateError('Remote command failed');
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('终止此 tmux 会话'));
    expect(find.text('work'), findsOneWidget);
    expect(find.text('无法终止 tmux 会话 work'), findsOneWidget);
    expect(loads, 1);
    await _tap(tester, find.byTooltip('终止此 tmux 会话'));
    expect(find.text('work'), findsNothing);
    expect(loads, 2);
    expect(killed, [r'$3', r'$3']);
  });

  testWidgets('settings show the installed version and build number', (
    tester,
  ) async {
    PackageInfo.setMockInitialValues(
      appName: 'TermX',
      packageName: 'io.github.coxlong.termx',
      version: '2.7.3',
      buildNumber: '42',
      buildSignature: '',
    );
    await tester.pumpWidget(MaterialApp(home: HostList(store: _HostStore([]))));
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('外观与设置'));

    final version = find.text('2.7.3（构建 42）');
    await tester.ensureVisible(version);
    await tester.pumpAndSettle();
    expect(find.text('应用版本').hitTestable(), findsOneWidget);
    expect(version.hitTestable(), findsOneWidget);
  });

  testWidgets(
    '375x812 phone viewport renders Home, Settings, Monitor, SFTP, and safe-zone swipe with zero overflow',
    (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final store = _HostStore([
        _host('prod-sg-primary', useTmux: true, pinned: true, note: '核心 API'),
        _host('dev-workstation', useTmux: true),
      ]);
      final settings = SettingsController(persist: false);
      addTearDown(settings.dispose);

      await tester.pumpWidget(
        MainApp(store: store, settingsController: settings),
      );
      await tester.pumpAndSettle();

      // Drag starting inside the 28px right edge safe-zone must NOT open swipe actions.
      final rowY = tester.getCenter(find.text('prod-sg-primary')).dy;
      await tester.dragFrom(Offset(365, rowY), const Offset(-140, 0));
      await tester.pumpAndSettle();
      expect(find.text('资源').hitTestable(), findsNothing);

      // Drag starting inside safe content area opens swipe actions cleanly.
      await tester.dragFrom(Offset(260, rowY), const Offset(-140, 0));
      await tester.pumpAndSettle();
      expect(find.text('资源').hitTestable(), findsOneWidget);
      expect(find.text('文件').hitTestable(), findsOneWidget);

      // Open Settings on narrow 375px phone (checks segmented controls, 5x2 palette grid & ruler).
      await _tap(tester, find.byTooltip('外观与设置'));
      expect(find.text('终端配色'), findsOneWidget);
      expect(find.text('13.5 pt'), findsOneWidget);
      await _tap(tester, find.byTooltip('关闭'));

      // Open host -> Terminal workspace -> Topbar & Workspace More menu render cleanly.
      await _tap(tester, find.text('prod-sg-primary'));
      await _tap(tester, find.text('取消'));
      await _tap(tester, find.byTooltip('终端选项'));
      expect(find.text('纯净阅读模式'), findsOneWidget);
      expect(find.text('28px 边缘安全区提示'), findsOneWidget);
    },
  );
}
