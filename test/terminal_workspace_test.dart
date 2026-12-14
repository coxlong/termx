import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:termx/connection_credentials.dart';
import 'package:termx/host_editor.dart';
import 'package:termx/host_connections.dart';
import 'package:termx/host_list.dart';
import 'package:termx/host_store.dart';
import 'package:termx/host_transfer.dart';
import 'package:termx/host_transfer_sheet.dart';
import 'package:termx/key_vault.dart';
import 'package:termx/key_vault_sheet.dart';
import 'package:termx/l10n/termx_l10n.dart';
import 'package:termx/main.dart';
import 'package:termx/monitor/server_monitor_service.dart';
import 'package:termx/monitor/server_monitor_sheet.dart';
import 'package:termx/platform/session_keep_alive.dart';
import 'package:termx/platform/terminal_platform.dart';
import 'package:termx/settings_store.dart';
import 'package:termx/sftp/file_page.dart';
import 'package:termx/sftp/log_page.dart';
import 'package:termx/sftp/sftp_pane.dart';
import 'package:termx/sftp/sftp_service.dart';
import 'package:termx/ssh_connection.dart';
import 'package:termx/terminal/extra_keys_bar.dart';
import 'package:termx/terminal_page.dart';
import 'package:termx/ui/session_header.dart';
import 'package:termx/terminal/terminal_osc.dart';
import 'package:termx/terminal/terminal_pane.dart';
import 'package:termx/terminal/terminal_sheets.dart';
import 'package:termx/terminal/terminal_top_bar.dart';
import 'package:termx/terminal/terminal_overlays.dart';
import 'package:termx/terminal/virtual_keyboard.dart';
import 'package:termx/theme/terminal_palettes.dart';
import 'package:termx/theme/termx_theme.dart';
import 'package:termx/tmux_session_dialog.dart';
import 'package:termx/ui/common_widgets.dart';
import 'package:xterm3/xterm.dart';

part 'page_review.dart';
part 'form_review.dart';
part 'secondary_pages.dart';
part 'mixed_sessions.dart';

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

class _TestConnections extends HostConnections {
  _TestConnections(this.lease, HostStore store)
    : super(store: store, prompt: <T>(show) => show());
  final SshClientLease lease;

  @override
  Future<void> connect(
    BuildContext context,
    HostProfile host,
    SshConnection connection, {
    bool allowPrompt = true,
    bool forcePrompt = false,
    bool reuse = true,
    bool cacheCredentials = true,
    ValueChanged<SshConnectStage>? onStage,
  }) async {
    connection.share(lease, host.sshTarget);
  }
}

class _FakeSshClient implements SSHClient {
  Future<void> Function()? onPing;
  SSHRunResult Function(String command)? onRun;
  Future<SSHSession> Function()? onExecute;
  final _done = Completer<void>();
  @override
  Future<void> get done => _done.future;
  bool _closed = false;
  int closeCount = 0;

  @override
  bool get isClosed => _closed;

  @override
  Future<void> close() async {
    closeCount++;
    if (!_done.isCompleted) _done.complete();
    _closed = true;
  }

  @override
  Future<void> ping() async {
    if (onPing != null) await onPing!();
  }

  @override
  Future<SSHSession> shell({
    SSHPtyConfig? pty = const SSHPtyConfig(),
    SSHX11Config? x11,
    Map<String, String>? environment,
  }) async => _FakeSshSession();

  @override
  Future<SSHSession> execute(
    String command, {
    SSHPtyConfig? pty,
    SSHX11Config? x11,
    Map<String, String>? environment,
  }) async => onExecute != null ? await onExecute!() : _FakeSshSession(onRun!(command));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSshSession implements SSHSession {
  _FakeSshSession([this.result]);

  final SSHRunResult? result;
  int closes = 0;

  @override
  int? get exitCode => result?.exitCode;

  @override
  SSHSessionExitSignal? get exitSignal => result?.exitSignal;

  @override
  Stream<Uint8List> get stdout => Stream.value(result!.stdout);

  @override
  Stream<Uint8List> get stderr => Stream.value(result!.stderr);

  @override
  Future<void> get done async {}

  @override
  void close() => closes++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSftpBackend implements SftpBackend {
  _FakeSftpBackend(
    this.tree, {
    Map<String, String>? contents,
    this.truncatedPaths = const {},
    this.unavailableDirectories = const {},
  }) : contents = Map<String, String>.from(contents ?? const {});

  final Map<String, List<SftpEntry>> tree;
  final Map<String, String> contents;
  final Set<String> truncatedPaths;
  final Set<String> unavailableDirectories;
  final listedDirectories = <String>[];
  final renamed = <(String, String)>[];
  final removed = <String>[];
  final uploaded = <String>[];
  Uint8List? lastWrite;

  @override
  Future<String> resolveInitialPath() async => '/srv/app';

  @override
  Future<List<SftpEntry>> listDirectory(String path) async {
    listedDirectories.add(path);
    if (unavailableDirectories.contains(path)) {
      throw SftpStatusError(SftpStatusCode.noSuchFile, 'missing directory');
    }
    return List.of(tree[path] ?? const []);
  }

  @override
  Future<SftpReadResult> readFilePreview(
    String path, {
    int maxBytes = 512 * 1024,
    void Function(double progress)? onProgress,
  }) async {
    onProgress?.call(1.0);
    final raw = Uint8List.fromList(utf8.encode(contents[path] ?? ''));
    final trunc = truncatedPaths.contains(path);
    return SftpReadResult(
      bytes: raw,
      totalBytes: trunc ? maxBytes * 2 : raw.length,
      truncated: trunc,
    );
  }

  @override
  Future<void> downloadToFile(
    String remotePath,
    File destination, {
    void Function(double progress)? onProgress,
    SftpCancelToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled == true) throw const SftpTransferCancelled();
    onProgress?.call(1.0);
    destination.writeAsBytesSync(utf8.encode(contents[remotePath] ?? 'data'));
  }

  @override
  Future<void> createFileBytes(
    String path,
    Uint8List bytes, {
    void Function(double progress)? onProgress,
  }) async {
    if (contents.containsKey(path)) throw const SftpDestinationExists();
    await writeFileBytes(path, bytes, onProgress: onProgress);
  }

  @override
  Future<void> writeFileBytes(
    String path,
    Uint8List bytes, {
    void Function(double progress)? onProgress,
    SftpFileVersion? expectedVersion,
  }) async {
    onProgress?.call(1.0);
    lastWrite = bytes;
    contents[path] = utf8.decode(bytes);
    uploaded.add(path);
  }

  @override
  Future<void> uploadFromFile(
    File source,
    String remotePath, {
    void Function(double progress)? onProgress,
    bool allowOverwrite = false,
    SftpCancelToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled == true) throw const SftpTransferCancelled();
    onProgress?.call(1.0);
    uploaded.add(remotePath);
    final dir = parentRemotePath(remotePath);
    final name = remotePath.split('/').last;
    tree[dir] = [
      ...(tree[dir] ?? const []),
      SftpEntry(
        name: name,
        fullPath: remotePath,
        kind: classifyFileKind(name),
        sizeBytes: source.lengthSync(),
        permissions: '-rw-r--r--',
      ),
    ];
  }

  @override
  Future<void> makeDirectory(String path) async {}

  @override
  Future<void> rename(String oldPath, String newPath) async {
    renamed.add((oldPath, newPath));
    final dir = parentRemotePath(oldPath);
    final nextName = newPath.split('/').last;
    tree[dir] = [
      for (final e in tree[dir] ?? const <SftpEntry>[])
        if (e.fullPath == oldPath)
          SftpEntry(
            name: nextName,
            fullPath: newPath,
            kind: e.kind,
            sizeBytes: e.sizeBytes,
            permissions: e.permissions,
            modifiedAt: e.modifiedAt,
          )
        else
          e,
    ];
  }

  @override
  Future<void> remove(
    String path, {
    required bool isDirectory,
    bool isSymlink = false,
  }) async {
    removed.add(path);
    final dir = parentRemotePath(path);
    tree[dir] = [
      for (final e in tree[dir] ?? const <SftpEntry>[])
        if (e.fullPath != path) e,
    ];
  }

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

Widget _app(Widget child, {Locale locale = const Locale('zh')}) => MaterialApp(
  locale: locale,
  supportedLocales: TermxL10n.supportedLocales,
  localizationsDelegates: TermxL10n.localizationsDelegates,
  theme: TermxTheme.light(),
  darkTheme: TermxTheme.dark(),
  home: child,
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  _pageReviewTests();
  _mixedSessionTests();
  test('OSC metadata accepts remote paths and web links only', () {
    expect(terminalOscDirectory('file://server/srv/my%20app'), '/srv/my app');
    expect(terminalOscDirectory('/srv/my app'), '/srv/my app');
    expect(terminalOscDirectory('file://server/srv/%FF'), isNull);
    expect(terminalOscDirectory('file://server/srv/%00'), isNull);
    expect(terminalOscDirectory('https://server/srv/app'), isNull);
    expect(terminalOscLink('https://example.org/docs')?.host, 'example.org');
    expect(terminalOscLink('https://user@example.org/docs'), isNull);
    expect(terminalOscLink('file:///etc/passwd'), isNull);
    expect(terminalOscText('a\x00b\u202ec', limit: 4), 'a b ');
    final host = _host('alpha').copyWith(remoteNotifications: true);
    expect(HostProfile.fromJson(host.toJson()).remoteNotifications, isTrue);
    expect(
      HostProfile.fromJson(_host('beta').toJson()).remoteNotifications,
      isFalse,
    );
  });

  testWidgets(
    'OSC drives scoped terminal status, notifications and tap routing',
    (tester) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(TerminalPlatform.channel, (
        call,
      ) async {
        calls.add(call);
        return call.method == 'openLink' ? true : null;
      });
      addTearDown(
        () =>
            messenger.setMockMethodCallHandler(TerminalPlatform.channel, null),
      );

      final store = _HostStore([
        _host('alpha').copyWith(remoteNotifications: true),
        _host('beta'),
      ]);
      await tester.pumpWidget(_app(HostList(store: store)));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('alpha'));
      await _tap(tester, find.text('取消'));
      var view = tester.widget<TerminalView>(find.byType(TerminalView));
      final alpha = view.terminal;
      tester
          .widget<TerminalPane>(find.byType(TerminalPane))
          .onStatusChanged(TerminalPaneStatus.connected);
      alpha.write('\x1b]2;Backup job\x07\x1b]133;C\x07');
      alpha.write('\x1b]7;file://alpha/srv/my%20app\x07');
      expect(
        tester
            .state<TerminalPaneState>(find.byType(TerminalPane))
            .reportedDirectory,
        '/srv/my app',
      );
      alpha.write('\x1b]10;#ff0000\x07');
      expect(alpha.foregroundColorOverride, isNotNull);
      alpha.write('\x1b]110\x07');
      expect(alpha.foregroundColorOverride, isNull);
      await tester.pump();
      expect(find.text('Backup job'), findsOneWidget);
      expect(find.byTooltip('命令运行中'), findsOneWidget);
      alpha.write('\x1b]633;D;7\x07');
      await tester.pump();
      expect(find.byTooltip('上一条命令退出码 7'), findsOneWidget);

      alpha.write('\x1b]9;4;1;');
      alpha.write('65\x07');
      alpha.write('\x1b]777;notify;Backup;Done\x07');
      await tester.pump(const Duration(milliseconds: 600));
      final progress = calls.singleWhere(
        (call) => call.method == 'showProgress',
      );
      expect(progress.arguments['progress'], 65);
      expect(progress.arguments['title'], 'Backup job');
      final alert = calls.singleWhere((call) => call.method == 'showAlert');
      expect(alert.arguments['text'], 'Done');
      view.onHyperlinkTap!('file:///etc/passwd');
      view.onHyperlinkTap!('https://example.org/docs');
      await tester.pump();
      expect(
        calls.singleWhere((call) => call.method == 'openLink').arguments,
        'https://example.org/docs',
      );

      await _tap(tester, find.byTooltip('返回主机'));
      await _tap(tester, find.text('beta'));
      await _tap(tester, find.text('取消'));
      view = tester.widget<TerminalView>(find.byType(TerminalView));
      tester
          .widget<TerminalPane>(find.byType(TerminalPane))
          .onStatusChanged(TerminalPaneStatus.connected);
      view.terminal.write('\x1b]9;4;1;99\x07\x1b]9;Untrusted\x07');
      await tester.pump(const Duration(milliseconds: 600));
      expect(
        calls.where((call) => call.method == 'showProgress'),
        hasLength(1),
      );
      expect(calls.where((call) => call.method == 'showAlert'), hasLength(1));

      await messenger.handlePlatformMessage(
        TerminalPlatform.channel.name,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('openTab', progress.arguments['tabId']),
        ),
        null,
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<TerminalView>(find.byType(TerminalView)).terminal,
        same(alpha),
      );
      tester
          .widget<TerminalPane>(find.byType(TerminalPane))
          .onStatusChanged(TerminalPaneStatus.disconnected);
      await tester.pump();
      expect(
        calls.where((call) => call.method == 'clearProgress'),
        hasLength(1),
      );
      expect(find.text('Backup job'), findsNothing);
    },
  );

  testWidgets(
    'SFTP opens an OSC directory once and falls back if it vanished',
    (tester) async {
      final backend = _FakeSftpBackend({}, unavailableDirectories: {'/gone'});
      final host = _host('alpha');
      Future<void> open(String path, Object request) async {
        await tester.pumpWidget(
          _app(
            SftpPane(
              host: host,
              lease: null,
              onBack: () {},
              backendOverride: backend,
              requestedDirectory: (path: path, requestId: request),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      final request = Object();
      await open('/srv/project', request);
      await open('/srv/project', request);
      expect(backend.listedDirectories, ['/srv/project']);
      await open('/gone', Object());
      expect(backend.listedDirectories, ['/srv/project', '/gone', '/srv/app']);
    },
  );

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
      buildTmuxCommand('termx', enableOscPassthrough: true),
      "exec tmux new-session -A -s 'termx' ';' set-option -q mouse on "
      "';' set-option -qw allow-passthrough on",
    );
    expect(
      buildTmuxCommand(
        "a'b;",
        enableMouse: false,
        enableOscPassthrough: true,
      ),
      contains('new-session -A -s "\$s" ";" set-option -qw allow-passthrough on'),
    );
    final special = buildTmuxCommand("a'b;", enableMouse: true);
    expect(special, startsWith('exec sh -c '));
    expect(special, contains(base64Encode(utf8.encode("a'b\\;"))));
    expect(special, isNot(contains("a'b;")));
  });

  test('adaptive terminal palette follows brightness and colorway tokens', () {
    final sandstone = TerminalPaletteId.adaptive.resolve(
      Brightness.light,
      TermxColorway.earth,
    );
    final hojicha = TerminalPaletteId.adaptive.resolve(
      Brightness.dark,
      TermxColorway.earth,
    );
    final seaMist = TerminalPaletteId.adaptive.resolveChrome(
      Brightness.light,
      TermxColorway.marine,
    );
    final silver = TerminalPaletteId.adaptive.resolveChrome(
      Brightness.dark,
      TermxColorway.neutral,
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
    expect(sandstone.background.computeLuminance(), greaterThan(0.8));
    expect(hojicha.background.computeLuminance(), lessThan(0.1));
    expect(seaMist.accent, TermxPalette.resolve(Brightness.light, TermxColorway.marine).accent);
    expect(silver.accent, const Color(0xFFFF8959));
    expect(const AppSettings().colorway, TermxColorway.neutral);
    final light = TerminalPaletteId.adaptive.resolve(Brightness.light);
    final dark = TerminalPaletteId.adaptive.resolve(Brightness.dark);
    expect(light.cursor, const Color(0xFFBD4817));
    expect(dark.cursor, const Color(0xFFFF8959));
  });

  testWidgets('the host editor persists the tmux default', (tester) async {
    final store = _HostStore([_host('alpha')]);
    await tester.pumpWidget(_app(HostList(store: store)));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('alpha'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('编辑'));
    await _tap(tester, find.text('启用 tmux'));
    await _tap(tester, find.text('保存'));
    expect(store.hosts.single.useTmuxByDefault, isTrue);
  });

  testWidgets('switching hosts and closing tabs preserves other terminals', (
    tester,
  ) async {
    final store = _HostStore([_host('alpha', useTmux: true), _host('beta')]);
    await tester.pumpWidget(_app(HostList(store: store)));
    await tester.pumpAndSettle();

    await _tap(tester, find.text('alpha'));
    await _tap(tester, find.text('取消'));
    final firstView = tester.widget<TerminalView>(find.byType(TerminalView));
    expect(firstView.keyboardType, TextInputType.text);
    final first = firstView.terminal;
    expect(find.text('termx'), findsOneWidget);

    // A hold opens the host list. Only tmux asks for a session name.
    await tester.longPress(find.byTooltip('新建 SSH'));
    await tester.pumpAndSettle();
    await _tap(tester, find.bySemanticsLabel('alpha · 选择或新建 tmux'));
    expect(find.text('logs'), findsNothing);
    expect(find.text('build'), findsNothing);
    expect(find.text('monitor'), findsNothing);
    expect(find.text('shell'), findsNothing);
    await _tap(tester, find.text('创建并进入'));
    await _tap(tester, find.text('取消'));
    expect(find.text('termx-2'), findsOneWidget);

    await _tap(tester, find.byTooltip('返回主机'));
    expect(find.text('termx-2'), findsWidgets);

    await _tap(tester, find.text('beta'));
    await _tap(tester, find.text('取消'));
    expect(find.text('SSH'), findsOneWidget);

    // Switch back to alpha / termx via Switcher and verify original Terminal preserved.
    await _tap(tester, find.text('SSH'));
    await _tap(tester, find.text('termx').last);
    expect(
      tester.widget<TerminalView>(find.byType(TerminalView)).terminal,
      first,
    );

    // Close alpha / termx-2 from Switcher; alpha / termx and beta / SSH remain.
    await _tap(tester, find.text('termx'));
    final chip = find.widgetWithText(SessionListRow, 'termx-2');
    await _tap(
      tester,
      find.descendant(of: chip, matching: find.byTooltip('关闭会话')),
    );
    expect(find.text('termx-2'), findsNothing);
    expect(find.text('SSH'), findsOneWidget);
    await _tap(
      tester,
      find.descendant(
        of: find.byType(WorkspaceSwitcherSheet),
        matching: find.byTooltip('关闭'),
      ),
    );
    expect(
      tester.widget<TerminalView>(find.byType(TerminalView)).terminal,
      first,
    );
  });

  testWidgets(
    'supports themes, colorways, and live zh/en localization switching',
    (tester) async {
      final store = _HostStore([_host('prod-sg', useTmux: true)]);
      final settings = SettingsController(
        initial: const AppSettings(language: TermxLanguage.zh),
        persist: false,
      );

      await tester.pumpWidget(
        MainApp(store: store, settingsController: settings),
      );
      await tester.pumpAndSettle();

      await _tap(tester, find.byTooltip('设置'));
      expect(find.text('外观'), findsOneWidget);
      expect(find.text('应用主题'), findsOneWidget);
      expect(find.text('语言'), findsOneWidget);
      expect(find.text('焙茶'), findsOneWidget);
      expect(find.text('海雾'), findsOneWidget);
      expect(find.text('炭黑'), findsOneWidget);

      for (final (name, family, mode) in [
        ('暖白', TermxColorway.neutral, ThemeMode.light),
        ('焙茶', TermxColorway.earth, ThemeMode.dark),
        ('砂岩', TermxColorway.earth, ThemeMode.light),
        ('深潜', TermxColorway.marine, ThemeMode.dark),
      ]) {
        await _tap(tester, find.text(name));
        expect(settings.settings.colorway, family);
        expect(settings.settings.themeMode, mode);
      }
      // Switch to Sea mist
      await _tap(tester, find.text('浅色'));
      await _tap(tester, find.text('海雾'));
      expect(settings.settings.themeMode, ThemeMode.light);
      expect(settings.settings.colorway, TermxColorway.marine);
      var scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
      expect(
        TermxPalette.of(tester.element(find.byWidget(scaffold))).accent,
        TermxPalette.resolve(Brightness.light, TermxColorway.marine).accent,
      );

      // Switch to Silver
      await _tap(tester, find.text('深色'));
      await _tap(tester, find.text('炭黑'));
      expect(settings.settings.themeMode, ThemeMode.dark);
      expect(settings.settings.colorway, TermxColorway.neutral);
      scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
      expect(
        TermxPalette.of(tester.element(find.byWidget(scaffold))).bg,
        TermxPalette.resolve(Brightness.dark, TermxColorway.neutral).bg,
      );

      // Switch live to English
      await _tap(tester, find.text('English'));
      expect(settings.settings.language, TermxLanguage.en);
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Appearance'), findsOneWidget);
      expect(find.text('Hojicha'), findsOneWidget);
      expect(find.text('Sea mist'), findsOneWidget);
      expect(find.text('Graphite'), findsOneWidget);
      expect(find.text('Terminal Theme'), findsOneWidget);

      await _tap(tester, find.byTooltip('Close'));
      expect(find.text('Quick Connect'), findsOneWidget);
      expect(find.text('prod-sg'), findsOneWidget);
    },
  );

  testWidgets('docked ExtraKeysBar supports main-style keys, modifiers, Paste, and keyboard toggle', (
    tester,
  ) async {
    final controller = VirtualKeyboardController();
    final sentKeys = <TerminalKey>[];
    final sentText = <String>[];
    var keyboardToggled = false;
    var pasteCount = 0;

    await tester.pumpWidget(
      _app(
        Scaffold(
          body: ExtraKeysBar(
            controller: controller,
            enabled: true,
            hapticsEnabled: false,
            onPaste: () => pasteCount++,
            onToggleKeyboard: () => keyboardToggled = true,
            onSendKey: sentKeys.add,
            onSendText: sentText.add,
          ),
        ),
      ),
    );

    expect(find.byTooltip('显示键盘'), findsOneWidget);
    expect(find.byTooltip('收起快捷键'), findsNothing);

    await _tap(tester, find.text('Esc'));
    await _tap(tester, find.byTooltip('上'));
    await _tap(tester, find.text('Ctrl'));
    expect(controller.ctrl, ModifierState.armed);
    await _tap(tester, find.text('Ctrl'));
    expect(controller.ctrl, ModifierState.locked);

    await _tap(tester, find.text('^C'));
    await _tap(tester, find.byTooltip('粘贴'));
    await _tap(tester, find.byTooltip('显示键盘'));
    expect(sentKeys, [TerminalKey.escape, TerminalKey.arrowUp]);
    expect(sentText, ['\x03']);
    expect(pasteCount, 1);
    expect(keyboardToggled, isTrue);
  });

  testWidgets(
    'workspace renders host rows, Quick Connect, and 1:1 left-swipe actions',
    (tester) async {
      final store = _HostStore([
        _host('prod-api-01', useTmux: true, pinned: true),
        _host('gpu-train-box', useTmux: true),
        _host('staging-db'),
      ]);
      await tester.pumpWidget(
        MainApp(
          store: store,
          settingsController: SettingsController(
            initial: const AppSettings(language: TermxLanguage.zh),
            persist: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsNothing);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.byTooltip('新建会话'), findsOneWidget);
      expect(find.text('临时连接'), findsOneWidget);

      final rowCenter = tester.getCenter(find.text('prod-api-01'));
      await tester.dragFrom(
        Offset(rowCenter.dx + 120, rowCenter.dy),
        const Offset(-140, 0),
      );
      await tester.pumpAndSettle();
      expect(find.text('资源').hitTestable(), findsOneWidget);
      expect(find.text('文件').hitTestable(), findsNothing);
    },
  );

  test('ServerMonitorParser parses Linux /proc delta rates and marks missing non-Linux counters honestly', () {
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
    expect(first.hasCpu, isFalse);
    expect(first.hasNet, isFalse);
    expect(first.hasMem, isTrue);

    final second = parser.parse(
      sample2,
      rttMs: 12,
      now: t0.add(const Duration(seconds: 2)),
    );
    expect(second.hasCpu, isTrue);
    expect(second.hasNet, isTrue);
    expect(second.cpuPercent, 30);
    expect(first.loadHistory, [.14]);
    expect(second.loadHistory, [.14, .14]);
    expect(parentRemotePath('/srv/app/'), '/srv');
    expect(normalizeRemotePath('/srv/app/'), '/srv/app');
    expect(second.netDownMbps, closeTo(2.0, 0.05));
    expect(second.netUpMbps, closeTo(1.0, 0.05));
    expect(second.netSubLabel, contains('12ms RTT'));

    // Non-Linux host without /proc reports unavailable flags instead of fake zeros
    final bsdParser = ServerMonitorParser();
    final nonLinux = bsdParser.parse('''
===OS===
Darwin 24.1.0
===UPTIME===
===LOAD===
===CPU===
===CORES===
===MEM===
===DISK===
/dev/disk3s1 488245288 200000000 288245288 41% /
===NET===
''');
    expect(nonLinux.hasCpu, isFalse);
    expect(nonLinux.hasMem, isFalse);
    expect(nonLinux.hasNet, isFalse);
    expect(nonLinux.hasDisk, isTrue);
    expect(nonLinux.diskPercent, 41);
  });

  testWidgets('Server monitor shows load and compact resource metrics', (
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
      _app(
        Scaffold(
          body: ServerMonitorSheet(
            host: _host('prod-sg'),
            initialTelemetry: telemetry,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('CPU'), findsOneWidget);
    expect(find.text('0.14'), findsOneWidget);
    expect(find.text('18%'), findsOneWidget);
    expect(find.text('内存'), findsOneWidget);
    expect(find.text('64%'), findsOneWidget);
    expect(find.text('磁盘'), findsOneWidget);
    expect(find.text('32%'), findsOneWidget);
    expect(find.text('网络'), findsOneWidget);
    expect(find.text('运行健康'), findsNothing);
    expect(find.textContaining('htop'), findsNothing);
  });

  testWidgets(
    'SftpPane hides dotfiles by default, supports upload, download, rename, delete, and truncation-safe preview',
    (tester) async {
      final now = DateTime.now();
      final tempUpload = File(
        '${Directory.systemTemp.path}/termx_test_upload.txt',
      )..writeAsStringSync('hello upload');
      addTearDown(() async {
        if (await tempUpload.exists()) await tempUpload.delete();
      });

      final downloadedNames = <String>[];
      final backend = _FakeSftpBackend(
        {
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
              name: 'huge.json',
              fullPath: '/srv/app/huge.json',
              kind: SftpEntryKind.code,
              sizeBytes: 1024 * 1024,
              permissions: '-rw-r--r--',
              modifiedAt: now,
            ),
            SftpEntry(
              name: '.env',
              fullPath: '/srv/app/.env',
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
        },
        contents: const {
          '/srv/app/docker-compose.yml': 'services:\n  web: {}\n',
          '/srv/app/huge.json': '{"big": true}',
        },
        truncatedPaths: const {'/srv/app/huge.json'},
      );

      await tester.pumpWidget(
        _app(
          Scaffold(
            body: SftpPane(
              host: _host('prod'),
              lease: null,
              onBack: () {},
              backendOverride: backend,
              pickLocalFileOverride: () async => PickedLocalFile(
                name: 'local.txt',
                file: tempUpload,
                sizeBytes: 12,
              ),
              saveDownloadedFileOverride: (tempFile, name) async {
                downloadedNames.add(name);
                if (tempFile.existsSync()) tempFile.deleteSync();
                return 'Downloads/TermX';
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Zero search box; dotfiles hidden by default; opaque background
      expect(find.byType(TextField), findsNothing);
      final canvasBoxes = tester.widgetList<ColoredBox>(
        find.descendant(
          of: find.byType(TermxCanvasBackground),
          matching: find.byType(ColoredBox),
        ),
      );
      expect(canvasBoxes.first.color.a, 1.0);
      expect(find.text('3 项'), findsOneWidget);
      expect(find.text('config'), findsOneWidget);
      expect(find.text('docker-compose.yml'), findsOneWidget);
      expect(find.text('.git'), findsNothing);
      expect(find.text('.env'), findsNothing);

      // Eye toggle reveals dotfiles
      await _tap(tester, find.byTooltip('隐藏文件'));
      expect(find.text('5 项'), findsOneWidget);
      expect(find.text('.git'), findsOneWidget);
      expect(find.text('.env'), findsOneWidget);

      await _tap(tester, find.byTooltip('上传本地文件'));
      expect(backend.uploaded, contains('/srv/app/local.txt'));
      expect(find.text('local.txt'), findsOneWidget);

      // Truncated file preview disables Edit button to prevent data loss
      await _tap(tester, find.text('huge.json'));
      await _tap(tester, find.byTooltip('更多'));
      expect(find.text('下载到本地'), findsOneWidget);
      expect(find.text('编辑'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Download docker-compose.yml
      await _tap(tester, find.text('docker-compose.yml'));
      expect(find.text('编辑'), findsOneWidget);
      await _tap(tester, find.byTooltip('更多'));
      await _tap(tester, find.text('下载到本地'));
      expect(downloadedNames, ['docker-compose.yml']);

      // Rename local.txt -> renamed.txt via long-press action sheet
      await tester.longPress(find.text('local.txt'));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('重命名'));
      await tester.enterText(find.byType(TextField), 'renamed.txt');
      await _tap(tester, find.text('保存'));
      expect(backend.renamed, [('/srv/app/local.txt', '/srv/app/renamed.txt')]);
      expect(find.text('renamed.txt'), findsOneWidget);

      // Delete renamed.txt via long-press -> confirm sheet
      await tester.longPress(find.text('renamed.txt'));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('删除'));
      await _tap(tester, find.text('删除').last);
      expect(backend.removed, contains('/srv/app/renamed.txt'));
      expect(find.text('renamed.txt'), findsNothing);
    },
  );

  testWidgets('SFTP download preserves a long remote file name', (
    tester,
  ) async {
    final name = '${List.filled(82, '数').join()}.txt';
    final entry = SftpEntry(
      name: name,
      fullPath: '/srv/app/$name',
      kind: SftpEntryKind.code,
      sizeBytes: 4,
      permissions: '-rw-------',
    );
    final backend = _FakeSftpBackend(
      {
        '/srv/app': [entry],
      },
      contents: {entry.fullPath: 'data'},
    );
    String? savedName;
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: SftpPane(
            host: _host('prod'),
            lease: null,
            backendOverride: backend,
            onBack: () {},
            saveDownloadedFileOverride: (file, suggestedName) async {
              expect(file.readAsStringSync(), 'data');
              savedName = suggestedName;
              return 'Downloads/TermX';
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.text(name));
    await _tap(tester, find.byTooltip('更多'));
    await _tap(tester, find.text('下载到本地'));
    expect(savedName, name);
  });

  testWidgets('host form can scroll its save action above the keyboard', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.reset);
    HostEditorResult? saved;
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => saved = await showHostEditorSheet(context),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await _tap(tester, find.text('Open'));
    await tester.enterText(find.byType(TextField).first, 'ops@build.example');
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();
    final save = find.text('保存');
    expect(save.hitTestable(), findsOneWidget);
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    expect(tester.getRect(save).bottom, lessThanOrEqualTo(360));
    await _tap(tester, save);
    expect(saved?.profile.host, 'build.example');
    expect(tester.takeException(), isNull);
  });

  testWidgets('SFTP confirms before discarding a new text file draft', (
    tester,
  ) async {
    final backend = _FakeSftpBackend({});
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: SftpPane(
            host: _host('prod'),
            lease: null,
            backendOverride: backend,
            onBack: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('新建'));
    await _tap(tester, find.text('新建文本文件'));
    await tester.enterText(find.byType(TextField).first, 'notes.txt');
    await tester.enterText(find.byType(TextField).last, 'release notes');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('放弃未保存的修改？'), findsOneWidget);
    await _tap(tester, find.text('取消'));
    expect(
      tester.widget<TextField>(find.byType(TextField).last).controller!.text,
      'release notes',
    );
    await _tap(tester, find.byTooltip('返回').last);
    await _tap(tester, find.text('放弃'));
    expect(find.byType(TextField), findsNothing);
    expect(backend.contents, isEmpty);
  });

  testWidgets('SFTP path entry, back and failed navigation keep the last directory usable', (tester) async {
    const item = SftpEntry(name: 'visible.txt', fullPath: '/srv/app/visible.txt',
      kind: SftpEntryKind.file, sizeBytes: 1, permissions: '');
    final backend = _FakeSftpBackend({'/srv/app':[item]}, unavailableDirectories: {'/missing'});
    final key = GlobalKey<SftpPaneState>();
    await tester.pumpWidget(_app(Scaffold(body: SftpPane(key: key, host: _host('alpha'), lease:null,
      onBack: () {}, backendOverride: backend))));
    await tester.pumpAndSettle();
    Future<void> go(String path) async {
      await _tap(tester, find.byTooltip('前往目录'));
      await tester.enterText(find.byType(TextField), path);
      await tester.testTextInput.receiveAction(TextInputAction.go);
      await tester.pumpAndSettle();
    }
    await go('../logs/');
    expect(backend.listedDirectories.last, '/srv/logs');
    expect(key.currentState!.backInDirectoryHistory(), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('visible.txt'), findsOneWidget);
    await go('/missing');
    expect(find.text('visible.txt'), findsOneWidget);
    expect(key.currentState!.backInDirectoryHistory(), isTrue); // close the path editor
    await tester.pumpAndSettle();
    expect(key.currentState!.backInDirectoryHistory(), isFalse);
  });

  testWidgets('SFTP keeps new file contents after a name collision and retries in place', (tester) async {
    final backend = _FakeSftpBackend({}, contents: {'/srv/app/old.txt':'original'});
    await tester.pumpWidget(_app(Scaffold(body: SftpPane(host: _host('alpha'), lease: null,
      onBack: () {}, backendOverride: backend))));
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('新建'));
    await _tap(tester, find.text('新建文本文件'));
    await tester.enterText(find.byType(TextField).first, 'old.txt');
    await tester.enterText(find.byType(TextField).last, 'draft');
    await _tap(tester, find.text('创建'));
    expect(find.textContaining('已存在同名项目'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField).last).controller!.text, 'draft');
    await tester.enterText(find.byType(TextField).first, 'new.txt');
    await _tap(tester, find.text('创建'));
    expect(backend.contents['/srv/app/old.txt'], 'original');
    expect(backend.contents['/srv/app/new.txt'], 'draft');
  });

  testWidgets('SFTP preview keeps its draft when a save fails', (tester) async {
    const entry = SftpEntry(
      name: 'config.txt',
      fullPath: '/srv/app/config.txt',
      kind: SftpEntryKind.code,
      sizeBytes: 3,
      permissions: '-rw-r--r--',
    );
    final backend = _FakeSftpBackend({}, contents: {entry.fullPath: 'old'});
    final pending = Completer<void>();
    String? sent;
    await tester.pumpWidget(_app(Scaffold(
      body: Builder(builder: (context) => TextButton(
        onPressed: () => openSftpFile(
          context,
          hostName: 'alpha',
          entry: entry,
          backend: backend,
          onDownload: (_) async {},
          onSaveEdited: (_, bytes, {expectedVersion}) {
            sent = utf8.decode(bytes);
            return pending.future;
          },
        ),
        child: const Text('Open preview'),
      )),
    )));
    await _tap(tester, find.text('Open preview'));
    await _tap(tester, find.text('编辑'));
    final editor = find.byType(TextField);
    await tester.enterText(editor, 'draft');
    await tester.pump();
    await tester.ensureVisible(find.text('保存上传'));
    await tester.tap(find.text('保存上传'));
    await tester.pump();
    expect(sent, 'draft');
    expect(tester.widget<TextField>(editor).readOnly, isTrue);
    pending.completeError(StateError('SSH connection closed'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(editor).readOnly, isFalse);
    expect(tester.widget<TextField>(editor).controller!.text, 'draft');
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
      final saves = <AppSettings>[];

      final controller = SettingsController(
        persist: false,
        loader: () => loadCompleter.future,
        saver: (value) async {
          inFlight++;
          if (inFlight > maxInFlight) maxInFlight = inFlight;
          if (saves.isEmpty) await saveGate.future;
          saves.add(value);
          inFlight--;
        },
      );

      final loadFuture = controller.load();
      controller.setThemeMode(ThemeMode.dark);
      controller.setColorway(TermxColorway.marine);
      controller.setLanguage(TermxLanguage.en);
      controller.setFontSize(15.0);
      controller.setFontSize(17.0);
      controller.setFontSize(19.0);

      loadCompleter.complete(
        const AppSettings(themeMode: ThemeMode.light, fontSize: 11.0, showExtraKeys: false),
      );
      await loadFuture;
      expect(controller.settings.themeMode, ThemeMode.dark);
      expect(controller.settings.colorway, TermxColorway.marine);
      expect(controller.settings.language, TermxLanguage.en);
      expect(controller.settings.fontSize, 19.0);

      saveGate.complete();
      await controller.flush();
      expect(maxInFlight, 1);
      expect(saves.last.fontSize, 19.0);
      expect(saves.last.showExtraKeys, isFalse);
      expect(controller.settings.showExtraKeys, isFalse);
      controller.dispose();
    },
  );

  test('settings expose a failed persistence attempt and can retry', () async {
    var saved = const AppSettings(allowRemoteClipboard: true);
    var fail = true;
    final controller = SettingsController(
      persist: false,
      loader: () async => saved,
      saver: (settings) async {
        if (fail) throw StateError('Storage unavailable');
        saved = settings;
      },
    );
    addTearDown(controller.dispose);
    await controller.load();
    controller.setAllowRemoteClipboard(false);
    await controller.flush();
    expect(controller.saveFailed, isTrue);
    expect(saved.allowRemoteClipboard, isTrue);
    fail = false;
    controller.retrySave();
    await controller.flush();
    expect(controller.saveFailed, isFalse);
    expect(saved.allowRemoteClipboard, isFalse);
  });

  testWidgets('quick connect credentials sheet hides remember switches', (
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
      _app(Scaffold(body: CredentialsDialog(host: quickHost, allowRemember: false))),
    );
    expect(find.text('在此设备安全记住密码'), findsNothing);

    await tester.pumpWidget(
      _app(
        Scaffold(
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
    await tester.pumpWidget(_app(HostList(store: store)));
    await tester.pumpAndSettle();

    await _tap(tester, find.text('alpha'));
    await _tap(tester, find.text('取消'));
    expect(find.text('alpha'), findsWidgets);

    await _tap(tester, find.byTooltip('返回主机'));
    await tester.longPress(find.text('alpha').last);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('编辑'));
    await tester.enterText(find.byType(TextField).at(1), 'alpha-v2');
    await _tap(tester, find.text('保存'));

    // Tapping the host row itself jumps straight back into the open terminal tab.
    await _tap(tester, find.text('alpha-v2').last);
    expect(find.text('alpha-v2'), findsWidgets);
    expect(find.byTooltip('返回主机'), findsOneWidget);

    await _tap(tester, find.byTooltip('返回主机'));
    await tester.longPress(find.text('alpha-v2').last);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('删除'));
    await _tap(tester, find.text('删除').last);

    expect(store.hosts, isEmpty);
    expect(store.forgotKeys, ['alpha']);
    expect(store.forgotPasswords, ['alpha']);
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

  test('POSIX argument escaping preserves embedded single quotes', () {
    expect(quotePosixShellArgument("qa'user"), "'qa'\"'\"'user'");
  });

  testWidgets(
    'editing the SSH target disconnects the open tab and reports cleanup failures',
    (tester) async {
      final store = _HostStore([_host('alpha')])..failToForgetPassword = true;
      await tester.pumpWidget(_app(HostList(store: store)));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('alpha'));
      await _tap(tester, find.text('取消'));
      await _tap(tester, find.byTooltip('返回主机'));
      await tester.longPress(find.text('alpha').last);
      await tester.pumpAndSettle();
      await _tap(tester, find.text('编辑'));
      await tester.enterText(
        find.byType(TextField).first,
        'other@alpha.example:22',
      );
      await _tap(tester, find.text('保存'));
      expect(store.hosts.single.username, 'other');
      expect(store.forgotPasswords, ['alpha']);
      expect(find.text('主机已更新，旧凭据清除失败'), findsOneWidget);

      await _tap(tester, find.text('SSH').first);
      expect(find.text('已断开'), findsOneWidget);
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
        _app(
          HostList(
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

      await _tap(tester, find.byTooltip('返回主机'));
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
      expect(
        () => connection.share(lease, _host('bravo').sshTarget),
        throwsStateError,
      );
      connection.share(lease, target);
      await connection.openTerminal(pty: const SSHPtyConfig());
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
      final list = client.onRun!;
      client.onRun = (command) {
        if (command.contains('list-sessions')) return list(command);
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
        connection.killNamedTmuxSession(session.name),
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

  test('SSH command timeout closes a channel that finishes opening late', () async {
    final opening = Completer<SSHSession>();
    final client = _FakeSshClient()..onExecute = () => opening.future;
    final command = SshCommand(client, 'true');
    await expectLater(
      command.run(timeout: const Duration(milliseconds: 20)),
      throwsA(isA<TimeoutException>()),
    );
    final session = _FakeSshSession();
    opening.complete(session);
    await Future<void>.delayed(Duration.zero);
    expect(session.closes, 1);
    expect(client.isClosed, isFalse);
  });

  testWidgets('tmux dialog keeps failed sessions and refreshes after success', (
    tester,
  ) async {
    var loads = 0;
    final killed = <String>[];
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: TmuxSessionDialog(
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
    await _tap(tester, find.byTooltip('结束远端 tmux'));
    await _tap(tester, find.text('结束远端 tmux').last);
    expect(find.text('work'), findsOneWidget);
    expect(find.text('结束远端会话失败'), findsOneWidget);
    expect(loads, 1);
    await _tap(tester, find.byTooltip('结束远端 tmux'));
    await _tap(tester, find.text('结束远端 tmux').last);
    expect(find.text('work'), findsNothing);
    expect(loads, 2);
    expect(killed, [r'$3', r'$3']);
  });

  testWidgets('settings show compact installed version and build number', (
    tester,
  ) async {
    PackageInfo.setMockInitialValues(
      appName: 'TermX',
      packageName: 'io.github.coxlong.termx',
      version: '2.7.3',
      buildNumber: '42',
      buildSignature: '',
    );
    await tester.pumpWidget(_app(HostList(store: _HostStore([]))));
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('设置'));

    final version = find.text('TermX 2.7.3 (42)');
    await tester.ensureVisible(version);
    await tester.pumpAndSettle();
    expect(version.hitTestable(), findsOneWidget);
  });

  testWidgets(
    '375x812 phone viewport renders Home, Settings, Workspace More, and safe-zone swipe in zh and en with zero overflow',
    (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final store = _HostStore([
        _host('prod-sg-primary', useTmux: true, pinned: true, note: 'API'),
        _host('dev-workstation', useTmux: true),
      ]);
      final settings = SettingsController(
        initial: const AppSettings(language: TermxLanguage.zh),
        persist: false,
      );
      addTearDown(settings.dispose);

      await tester.pumpWidget(
        MainApp(store: store, settingsController: settings),
      );
      await tester.pumpAndSettle();

      // Safe-zone drag at x=365 must NOT reveal swipe actions
      final rowY = tester.getCenter(find.text('prod-sg-primary')).dy;
      await tester.dragFrom(Offset(365, rowY), const Offset(-140, 0));
      await tester.pumpAndSettle();
      expect(find.text('资源').hitTestable(), findsNothing);

      // Drag inside content area opens swipe actions
      await tester.dragFrom(Offset(260, rowY), const Offset(-180, 0));
      await tester.pumpAndSettle();
      expect(find.text('资源').hitTestable(), findsOneWidget);
      expect(find.text('文件').hitTestable(), findsNothing);
      expect(find.text('更多').hitTestable(), findsNothing);

      // Settings in zh -> switch to en -> verify zero overflow
      await _tap(tester, find.byTooltip('设置'));
      expect(find.text('终端配色'), findsOneWidget);
      expect(find.text('13.5 pt'), findsOneWidget);
      await _tap(tester, find.text('English'));
      expect(find.text('Terminal Theme'), findsOneWidget);
      await _tap(tester, find.byTooltip('Close'));

      // Single-tapping host row directly enters workspace (0 modal sheets)
      await _tap(tester, find.text('dev-workstation'));
      await _tap(tester, find.text('Cancel'));
      await _tap(tester, find.byTooltip('More'));
      expect(find.text('New Session'), findsNothing);
      expect(find.byTooltip('New SSH'), findsOneWidget);
      expect(find.text('New on another host'), findsOneWidget);
      expect(find.text('Monitor'), findsOneWidget);
      expect(find.text('Files'), findsNothing);
      expect(find.byTooltip('Files'), findsOneWidget);
      expect(find.text('Rename Session'), findsNothing); // Disconnected
      expect(find.descendant(of: find.byType(TermxSheetFrame), matching: find.text('Reconnect')), findsOneWidget);
      expect(find.text('Extra Keys'), findsOneWidget);
      expect(find.text('Close Session'), findsOneWidget);
      expect(find.text('Paste'), findsNothing);
      expect(find.textContaining('28px'), findsNothing);
      await _tap(tester, find.text('Extra Keys'));
    },
  );

  testWidgets('terminal viewport stays full-width and uses one bar on narrow and landscape screens', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 560);
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 16);
    addTearDown(tester.view.reset);

    final settings = SettingsController(
      initial: const AppSettings(
        language: TermxLanguage.en,
        themeMode: ThemeMode.dark,
      ),
      persist: false,
    );
    addTearDown(settings.dispose);
    final host = _host('with-a-long-hostname-for-compact-terminal', useTmux: true);
    await tester.pumpWidget(MainApp(
      store: _HostStore([host]),
      settingsController: settings,
    ));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('with-a-long-hostname-for-compact-terminal'));
    await _tap(tester, find.text('Cancel'));
    final console = find.byType(TerminalView);
    final terminal = tester.widget<TerminalView>(console).terminal;

    for (final size in [const Size(320, 560), const Size(640, 320)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(tester.widget<TerminalView>(console).terminal, same(terminal));
      expect(tester.getRect(console), Rect.fromLTRB(
        0,
        24 + TermxSizes.topBar,
        size.width,
        size.height,
      ));
      final padding = tester.widget<TerminalView>(console).padding as EdgeInsets;
      expect(padding.left + padding.right, 16);
      expect(find.byTooltip('More').hitTestable(), findsOneWidget);
      final files = find.byTooltip('Files').hitTestable();
      final fileButton = tester.getRect(files);
      settings.setShowExtraKeys(false);
      await tester.pumpAndSettle();
      expect(tester.getRect(files), fileButton);
      settings.setShowExtraKeys(true);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'unified HostEditorSheet separates Add Host (Save only, single Name field) and Quick Connect with zero overflow on 375x812',
    (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      HostEditorResult? captured;
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  TextButton(
                    onPressed: () async {
                      captured = await showHostEditorSheet(context);
                    },
                    child: const Text('Open Add'),
                  ),
                  TextButton(
                    onPressed: () async {
                      captured = await showHostEditorSheet(
                        context,
                        quickConnect: true,
                      );
                    },
                    child: const Text('Open Quick'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      // Add Host mode: Save only (no Connect button), no redundant Note field
      await _tap(tester, find.text('Open Add'));
      expect(find.text('添加主机'), findsOneWidget);
      expect(find.text('地址'), findsOneWidget);
      expect(find.text('名称'), findsOneWidget);
      expect(find.text('备注'), findsNothing);
      expect(find.text('保存到主机列表'), findsNothing);
      expect(find.text('连接'), findsNothing);
      expect(find.text('保存'), findsOneWidget);

      await _tap(tester, find.text('私钥'));
      expect(find.text('粘贴'), findsOneWidget);
      await _tap(tester, find.text('密码'));

      await tester.enterText(find.byType(TextField).first, 'root@10.0.4.12:2222');
      await tester.enterText(find.byType(TextField).at(1), '生产节点');
      await _tap(tester, find.text('保存'));

      expect(captured, isNotNull);
      expect(captured!.saveToList, isTrue);
      expect(captured!.connectAfterSave, isFalse);
      expect(captured!.profile.name, '生产节点');
      expect(captured!.profile.username, 'root');
      expect(captured!.profile.host, '10.0.4.12');
      expect(captured!.profile.port, 2222);

      // Quick Connect mode: ephemeral connect with Connect button
      captured = null;
      await _tap(tester, find.text('Open Quick'));
      expect(find.text('临时连接'), findsOneWidget);
      expect(find.text('连接'), findsOneWidget);
      expect(find.text('名称'), findsNothing);
      await tester.enterText(find.byType(TextField).first, 'dev@192.168.1.50');
      await _tap(tester, find.text('连接'));
      expect(captured, isNotNull);
      expect(captured!.saveToList, isFalse);
      expect(captured!.connectAfterSave, isTrue);
      expect(captured!.profile.isTemporary, isTrue);
      expect(captured!.profile.useTmuxByDefault, isFalse);
    },
  );

  testWidgets('host key mismatch sheet compares fingerprints and defaults safe', (
    tester,
  ) async {
    bool? decision;
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                decision = await showHostKeyMismatchSheet(
                  context,
                  endpoint: '10.0.4.12:22',
                  savedFingerprint: 'OLD_FP_123',
                  receivedFingerprint: 'NEW_FP_456',
                );
              },
              child: const Text('Show Mismatch'),
            ),
          ),
        ),
      ),
    );
    await _tap(tester, find.text('Show Mismatch'));
    expect(find.text('指纹与上次不一致'), findsOneWidget);
    expect(find.text('OLD_FP_123'), findsOneWidget);
    expect(find.text('NEW_FP_456'), findsOneWidget);
    await _tap(tester, find.text('断开连接'));
    expect(decision, isFalse);
  });

  test('shell-safe commands resist fish/csh injection and SFTP helpers handle edge paths', () {
    final fishTmux = buildTmuxCommand(r'$(touch /tmp/pwn)', enableMouse: true);
    expect(fishTmux, startsWith('exec sh -c '));
    expect(fishTmux, isNot(contains('touch')));
    expect(fishTmux, isNot(contains(r'$(touch')));

    final fishTail = buildLogTailCommand(r'/var/log/$(id);rm -rf /.log');
    expect(fishTail, startsWith('exec sh -c '));
    expect(fishTail, isNot(contains(r'$(id)')));
    expect(fishTail, isNot(contains('rm -rf')));

    expect(classifyFileKind('access.log.gz'), SftpEntryKind.archive);
    expect(classifyFileKind('app.log.1'), SftpEntryKind.log);
    expect(normalizeRemotePath('//var///log//app/'), '/var/log/app');
    expect(
      stripAnsiEscapes('\x1b[32mINFO\x1b[0m \x1b]0;title\x07hello'),
      'INFO hello',
    );
  });

  test('VirtualKeyboardController runWithoutModifiers and extra Ctrl codes', () {
    final controller = VirtualKeyboardController();
    controller.lockCtrl();
    late String pasted;
    controller.runWithoutModifiers(() {
      pasted = controller.transformOutput('c');
    });
    expect(pasted, 'c');
    expect(controller.ctrl, ModifierState.locked);
    expect(controller.transformOutput('/'), '\x1f');
    expect(controller.transformOutput('6'), '\x1e');
    expect(controller.transformOutput('2'), '\x00');
  });

  test('ServerMonitorParser handles blank-device df, iowait clamp, and filters virtual NICs', () {
    final parser = ServerMonitorParser();
    final t0 = DateTime(2026, 12, 7, 12, 0, 0);
    parser.parse('''
===OS===
'Debian GNU/Linux 13'
===CPU===
cpu  1000 0 500 8500 200 0 0 0
===DISK===
                   1909664     954832   954832       50% /
===NET===
eth0 1048576 524288
veth9a8b 1048576 524288
docker0 1048576 524288
''', now: t0);
    final second = parser.parse('''
===OS===
'Debian GNU/Linux 13'
===CPU===
cpu  1050 0 550 8490 150 0 0 0
===DISK===
                   1909664     954832   954832       50% /
===NET===
eth0 3145728 1572864
veth9a8b 99999999 99999999
docker0 99999999 99999999
''', now: t0.add(const Duration(seconds: 2)));
    expect(second.osName, 'Debian 13');
    expect(second.hasCpu, isTrue);
    expect(second.cpuPercent, inInclusiveRange(0, 100));
    expect(second.hasDisk, isTrue);
    expect(second.diskPercent, 50);
    expect(second.hasNet, isTrue);
    expect(second.netDownMbps, closeTo(1.0, 0.05));
    expect(second.netSubLabel, contains('eth0'));
    expect(second.netSubLabel, isNot(contains('veth')));
  });

  testWidgets('CredentialsDialog shows saved unencrypted key banner and initialError', (
    tester,
  ) async {
    final keyHost = _host('keybox').copyWith(authMethod: AuthMethod.privateKey);
    final syntheticPem =
        '-----BEGIN RSA PRIVATE KEY-----\n'
        '${base64Encode(List<int>.filled(16, 0))}\n'
        '-----END RSA PRIVATE KEY-----';
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: CredentialsDialog(
            host: keyHost,
            savedPrivateKey: syntheticPem,
            initialError: '认证失败',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('已保存私钥'), findsOneWidget);
    expect(find.text('其他私钥'), findsOneWidget);
    expect(find.text('认证失败'), findsOneWidget);
    expect(find.text('连接'), findsOneWidget);

    await tester.pumpWidget(
      _app(
        Scaffold(
          body: CredentialsDialog(
            key: UniqueKey(),
            host: keyHost,
            savedPrivateKey: syntheticPem,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('将使用此主机已保存的私钥连接'), findsOneWidget);
  });

  testWidgets('LogPage renders stripped ANSI lines and toggles pause/resume', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: LogPage(
            hostName: 'alpha',
            path: '/var/log/app.log',
            lease: null,
            initialLines: const ['\x1b[32mINFO\x1b[0m server ready', 'GET /health 200'],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('app.log'), findsOneWidget);
    expect(find.textContaining('INFO server ready'), findsOneWidget);
    await _tap(tester, find.byTooltip('暂停'));
    expect(find.byTooltip('继续'), findsOneWidget);
  });

  testWidgets(
    'frameless TermxFormField, TermxShake, and gliding TermxPillSegmentedControl work with haptics scope',
    (tester) async {
      final haptics = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          haptics.add(call.arguments as String? ?? 'default');
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      await tester.pumpWidget(
        _app(
          TermxHapticsScope(
            enabled: true,
            child: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showHostEditorSheet(context),
                  child: const Text('Open Editor'),
                ),
              ),
            ),
          ),
        ),
      );
      await _tap(tester, find.text('Open Editor'));

      // Every text input inside the unified HostEditorSheet is frameless (InputBorder.none)
      final fields = tester.widgetList<TextField>(find.byType(TextField));
      expect(fields, isNotEmpty);
      for (final f in fields) {
        expect(f.decoration?.border, InputBorder.none);
      }

      // Switching auth triggers selection haptic and reveals PEM key field cleanly
      await _tap(tester, find.text('私钥'));
      expect(haptics, contains('HapticFeedbackType.selectionClick'));
      expect(find.text('粘贴'), findsOneWidget);

      // Submitting invalid empty address triggers validation error + destructive haptic + shake
      await _tap(tester, find.text('保存'));
      expect(find.text('请输入 user@host 或 user@host:port'), findsOneWidget);
      expect(haptics, contains('HapticFeedbackType.heavyImpact'));
    },
  );

  test('bundled monospace font config and WCAG AA contrast across all palettes', () {
    double contrast(Color a, Color b) {
      final l1 = a.computeLuminance();
      final l2 = b.computeLuminance();
      final hi = l1 > l2 ? l1 : l2;
      final lo = l1 > l2 ? l2 : l1;
      return (hi + 0.05) / (lo + 0.05);
    }

    expect(TermxTypography.monoPrimary, 'JetBrainsMono');
    expect(TermxTypography.monoFallback.first, 'SymbolsNerdFontMono');

    // Every terminal palette × brightness × colorway achieves AA onAccent contrast
    for (final pal in TerminalPaletteId.values) {
      for (final b in Brightness.values) {
        for (final c in TermxColorway.values) {
          final chrome = pal.resolveChrome(b, c);
          expect(
            contrast(chrome.onAccent, chrome.accent),
            greaterThanOrEqualTo(4.5),
            reason: '$pal / $b / $c onAccent contrast',
          );
        }
      }
    }

    // Gruvbox specifically picks dark bg ink over medium-luminance teal accent
    final gruvbox = TerminalPaletteId.gruvboxDark.resolveChrome(Brightness.dark);
    expect(gruvbox.onAccent, gruvbox.bg);

    final surfaces = {
      for (final b in Brightness.values)
        for (final c in TermxColorway.values) TermxPalette.resolve(b, c).bg,
    };
    expect(surfaces, hasLength(6));
    expect(const AppSettings().terminalPalette, TerminalPaletteId.adaptive);
    for (final b in Brightness.values) {
      for (final c in TermxColorway.values) {
        final p = TermxPalette.resolve(b, c);
        final textPairs = [
          (p.ink, p.bg),
          (p.ink2, p.chipBg),
          (p.placeholder, p.sheetInput),
          (p.accent, p.accentSoft),
          (p.accent, p.bg),
          (p.btnPrimaryInk, p.btnPrimaryBg),
          (p.onDanger, p.danger),
          (p.toastAct, p.ink),
        ];
        for (final (foreground, background) in textPairs) {
          expect(
            contrast(foreground, background),
            greaterThanOrEqualTo(4.5),
            reason: '$b / $c / $foreground on $background',
          );
        }
      }
    }
  });

  test('runWithConcurrencyLimit bounds in-flight SFTP symlink stat tasks', () async {
    var active = 0;
    var maxActive = 0;
    final completed = <int>[];
    final items = List<int>.generate(24, (i) => i);

    await runWithConcurrencyLimit<int>(
      items,
      concurrency: 4,
      task: (item) async {
        active++;
        if (active > maxActive) maxActive = active;
        await Future<void>.delayed(const Duration(milliseconds: 5));
        completed.add(item);
        active--;
      },
    );

    expect(completed.length, 24);
    expect(completed.toSet(), items.toSet());
    expect(maxActive, lessThanOrEqualTo(4));
    expect(maxActive, greaterThan(1));
  });

  testWidgets(
    'TermxPressable releases pressed scale when pointer drags past touch slop',
    (tester) async {
      await tester.pumpWidget(
        _app(
          const Scaffold(
            body: Center(
              child: TermxPressable(
                pressedScale: 0.9,
                child: SizedBox(width: 120, height: 60),
              ),
            ),
          ),
        ),
      );
      final center = tester.getCenter(find.byType(TermxPressable));
      final gesture = await tester.startGesture(center);
      await tester.pump();
      expect(
        tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale,
        0.9,
      );

      // Dragging further than kTouchSlop releases press state so scroll never looks stuck
      await gesture.moveBy(const Offset(0, 32));
      await tester.pump();
      expect(
        tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale,
        1.0,
      );
      await gesture.up();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'terminal workspace sheets adapt to dark terminal brightness inside a light app theme',
    (tester) async {
      final store = _HostStore([_host('night-box', useTmux: true)]);
      final settings = SettingsController(
        initial: const AppSettings(
          themeMode: ThemeMode.light,
          terminalPalette: TerminalPaletteId.tokyoNight,
          language: TermxLanguage.zh,
        ),
        persist: false,
      );
      addTearDown(settings.dispose);

      await tester.pumpWidget(
        MainApp(store: store, settingsController: settings),
      );
      await tester.pumpAndSettle();

      // Settings opened from Home follow light app brightness
      await _tap(tester, find.byTooltip('设置'));
      final homeSettingsCtx = tester.element(find.text('终端配色'));
      expect(Theme.of(homeSettingsCtx).brightness, Brightness.light);
      await _tap(tester, find.byTooltip('关闭'));

      // Enter terminal (dark Tokyo Night) and open Workspace More -> dark sheet!
      await _tap(tester, find.text('night-box'));
      await _tap(tester, find.text('取消'));
      await _tap(tester, find.byTooltip('更多'));
      final moreCtx = tester.element(find.text('在其他主机上新建'));
      expect(Theme.of(moreCtx).brightness, Brightness.dark);

      // Opening Settings from inside dark terminal also stays dark
      await _tap(tester, find.text('设置'));
      final termSettingsCtx = tester.element(find.text('终端配色'));
      expect(Theme.of(termSettingsCtx).brightness, Brightness.dark);
    },
  );

  test('SessionKeepAliveBridge invokes native channel and deduplicates updates', () async {
    const channel = MethodChannel('io.github.coxlong.termx/keepalive-test');
    final calls = <(String, Map<Object?, Object?>)>[];
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add((call.method, Map<Object?, Object?>.from(call.arguments as Map)));
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    final bridge = SessionKeepAliveBridge(channel: channel);
    await bridge.setKeepScreenOn(true);
    await bridge.setKeepScreenOn(true);
    await bridge.updateKeepAlive(
      active: true,
      sessionCount: 2,
      title: '2 active',
      body: 'Tap to return',
    );
    await bridge.updateKeepAlive(
      active: true,
      sessionCount: 2,
      title: '2 active',
      body: 'Tap to return',
    );
    await bridge.dispose();

    expect(calls.map((c) => c.$1).toList(), [
      'setKeepScreenOn',
      'updateKeepAlive',
      'setKeepScreenOn',
      'updateKeepAlive',
    ]);
    expect(calls[0].$2['enabled'], isTrue);
    expect(calls[1].$2['active'], isTrue);
    expect(calls[1].$2['count'], 2);
    expect(calls[2].$2['enabled'], isFalse);
    expect(calls[3].$2['active'], isFalse);
  });

  test('host transfer parses ~/.ssh/config and JSON, excludes secrets, and deduplicates', () {
    final existing = [
      _host('prod').copyWith(host: '10.0.0.10', username: 'deploy', port: 2222),
    ];

    const sshConfig = '''
# Global defaults
Host *
  User ubuntu
  Port 2200

Host prod-dup
  HostName 10.0.0.10
  User deploy
  Port 2222

Host web-01 web-02
  HostName 192.168.1.20
  IdentityFile ~/.ssh/id_ed25519

Host db-main
  HostName=db.internal.local
  Port=5432
''';

    final preview = parseImportedHosts(sshConfig, existing: existing);
    expect(preview.skippedDuplicates, 2); // prod-dup matches existing; web-02 duplicates web-01 target
    expect(preview.added.length, 2);
    expect(preview.added[0].name, 'web-01');
    expect(preview.added[0].username, 'ubuntu');
    expect(preview.added[0].port, 2200);
    expect(preview.added[0].authMethod, AuthMethod.privateKey);
    expect(preview.added[1].name, 'db-main');
    expect(preview.added[1].host, 'db.internal.local');
    expect(preview.added[1].port, 5432);

    // Export to SSH config & JSON and verify clean round-trip without secrets
    final exportedJson = exportHostsToJson(preview.added);
    expect(exportedJson, isNot(contains('"password":')));
    expect(exportedJson, isNot(contains('"privateKey":')));
    expect(exportedJson, isNot(contains('PRIVATE KEY')));
    final jsonRoundTrip = parseImportedHosts(exportedJson);
    expect(jsonRoundTrip.added.length, 2);
    expect(jsonRoundTrip.added.first.host, '192.168.1.20');

    final exportedSsh = exportHostsToSshConfig(preview.added);
    expect(exportedSsh, contains('Host web-01'));
    expect(exportedSsh, contains('Port 2200'));
    final sshRoundTrip = parseImportedHosts(exportedSsh);
    expect(sshRoundTrip.added.length, 2);
  });

  testWidgets(
    'HostEditorSheet supports Key Vault selection and HostTransferSheet imports hosts',
    (tester) async {
      final vaultKeys = [
        StoredKeyProfile(
          id: 'key-prod',
          name: '生产密钥',
          keyType: 'OpenSSH',
          encrypted: false,
          createdAt: DateTime(2026, 12, 1),
        ),
      ];
      HostEditorResult? result;
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  result = await showHostEditorSheet(
                    context,
                    vaultKeys: vaultKeys,
                  );
                },
                child: const Text('Add'),
              ),
            ),
          ),
        ),
      );
      await _tap(tester, find.text('Add'));
      await tester.enterText(find.byType(TextField).first, 'ops@10.0.1.8');
      await _tap(tester, find.text('私钥'));
      expect(find.text('生产密钥'), findsOneWidget);
      await _tap(tester, find.text('保存'));
      expect(result?.profile.keyId, 'key-prod');
      expect(result?.privateKeyToSave, isNull);

      // HostTransferSheet imports ~/.ssh/config cleanly
      final imported = <HostProfile>[];
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showHostTransferSheet(
                  context,
                  hosts: const [],
                  onImportHosts: (list) async => imported.addAll(list),
                ),
                child: const Text('Transfer'),
              ),
            ),
          ),
        ),
      );
      await _tap(tester, find.text('Transfer'));
      await tester.enterText(
        find.byType(TextField).first,
        'Host edge\n  HostName 10.2.3.4\n  User root\n',
      );
      await tester.pumpAndSettle();
      expect(find.text('可导入 1 台新主机'), findsOneWidget);
      await _tap(tester, find.text('导入 1 台主机'));
      expect(imported.length, 1);
      expect(imported.single.name, 'edge');
      expect(imported.single.host, '10.2.3.4');
    },
  );

  testWidgets(
    'KeyVaultSheet adds, lists, and deletes shared keys cleanly',
    (tester) async {
      final vault = _InMemoryKeyVault();
      final syntheticPem =
          '-----BEGIN RSA PRIVATE KEY-----\n'
          '${base64Encode(List<int>.filled(16, 0))}\n'
          '-----END RSA PRIVATE KEY-----';

      await tester.pumpWidget(
        _app(
          Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showKeyVaultSheet(context, vault: vault),
                child: const Text('Vault'),
              ),
            ),
          ),
        ),
      );
      await _tap(tester, find.text('Vault'));
      expect(find.text('暂无共享密钥，添加后可跨主机一键复用'), findsOneWidget);

      await _tap(tester, find.text('添加密钥'));
      await tester.enterText(find.byType(TextField).at(0), '运维主密钥');
      await tester.enterText(find.byType(TextField).at(1), syntheticPem);
      await tester.pumpAndSettle();
      await _tap(tester, find.text('保存'));
      expect(find.text('运维主密钥'), findsOneWidget);
      expect(vault.keys.length, 1);

      await _tap(tester, find.byTooltip('删除'));
      await _tap(tester, find.text('删除').last);
      expect(vault.keys, isEmpty);
      expect(find.text('暂无共享密钥，添加后可跨主机一键复用'), findsOneWidget);
    },
  );

  testWidgets(
    'tablet 1024x768 constrains sheet width and Home shows dismissible gesture tip + guide',
    (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final store = _HostStore([_host('tablet-node')]);
      final settings = SettingsController(
        initial: const AppSettings(language: TermxLanguage.zh),
        persist: false,
      );
      addTearDown(settings.dispose);

      await tester.pumpWidget(
        MainApp(store: store, settingsController: settings),
      );
      await tester.pumpAndSettle();

      // First-time gesture tip is visible on Home and opens GestureGuideSheet
      expect(find.text('左滑主机查看负载，左滑会话可关闭'), findsOneWidget);
      await _tap(tester, find.text('左滑主机查看负载，左滑会话可关闭'));
      expect(find.text('手势与操作速查'), findsOneWidget);

      // Sheet width is constrained to TermxSizes.sheetMaxW on wide tablet viewports
      final sheetBox = tester.getSize(find.byType(TermxSheetFrame));
      expect(sheetBox.width, lessThanOrEqualTo(TermxSizes.sheetMaxW));

      await _tap(tester, find.byTooltip('关闭'));

      // Dismissing the tip persists preference and hides banner
      await _tap(tester, find.byTooltip('不再提示'));
      expect(settings.settings.gestureTipDismissed, isTrue);
      expect(find.text('左滑主机查看负载，左滑会话可关闭'), findsNothing);
    },
  );
}

class _InMemoryKeyVault implements KeyVault {
  final List<StoredKeyProfile> keys = [];
  final Map<String, String> pems = {};

  @override
  Future<List<StoredKeyProfile>> loadKeys() async => List.of(keys);

  @override
  Future<void> saveKeys(List<StoredKeyProfile> next) async {
    keys
      ..clear()
      ..addAll(next);
  }

  @override
  Future<StoredKeyProfile> addKey({
    required String name,
    required String pem,
  }) async {
    final normalized = pem.trim().replaceAll('\r\n', '\n');
    final profile = StoredKeyProfile(
      id: StoredKeyProfile.newId(),
      name: name.trim(),
      keyType: StoredKeyProfile.detectKeyType(normalized),
      encrypted: SSHKeyPair.isEncryptedPem(normalized),
      createdAt: DateTime.now(),
    );
    keys.add(profile);
    pems[profile.id] = normalized;
    return profile;
  }

  @override
  Future<List<StoredKeyProfile>> renameKey(String id, String nextName) async {
    for (var i = 0; i < keys.length; i++) {
      if (keys[i].id == id) keys[i] = keys[i].copyWith(name: nextName.trim());
    }
    return List.of(keys);
  }

  @override
  Future<String?> readKeyPem(String id) async => pems[id];

  @override
  Future<List<StoredKeyProfile>> deleteKey(String id) async {
    keys.removeWhere((k) => k.id == id);
    pems.remove(id);
    return List.of(keys);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
