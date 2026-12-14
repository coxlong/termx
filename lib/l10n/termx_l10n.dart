import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/terminal_palettes.dart';
import '../theme/termx_tokens.dart';

/// User-selected app language override.
enum TermxLanguage {
  system,
  zh,
  en;

  Locale? get locale => switch (this) {
    TermxLanguage.system => null,
    TermxLanguage.zh => const Locale('zh'),
    TermxLanguage.en => const Locale('en'),
  };
}

/// Concise, compile-time-paired Chinese (zh) and English (en) string table.
class TermxL10n {
  const TermxL10n(this.isEnglish);

  static const supportedLocales = <Locale>[Locale('en'), Locale('zh')];
  static const LocalizationsDelegate<TermxL10n> delegate = _TermxL10nDelegate();
  static const localizationsDelegates = <LocalizationsDelegate<dynamic>>[
    delegate,
    ...GlobalMaterialLocalizations.delegates,
  ];

  static TermxL10n of(BuildContext context) =>
      Localizations.of<TermxL10n>(context, TermxL10n) ?? const TermxL10n(true);

  static TermxL10n forLocale(Locale locale) =>
      TermxL10n(locale.languageCode != 'zh');

  final bool isEnglish;
  String _t(String zh, String en) => isEnglish ? en : zh;

  // Common
  String get cancel => _t('取消', 'Cancel');
  String get confirm => _t('确认', 'Confirm');
  String get save => _t('保存', 'Save');
  String get delete => _t('删除', 'Delete');
  String get edit => _t('编辑', 'Edit');
  String get close => _t('关闭', 'Close');
  String get retry => _t('重试', 'Retry');
  String get refresh => _t('刷新', 'Refresh');
  String get copy => _t('复制', 'Copy');
  String get paste => _t('粘贴', 'Paste');
  String get connect => _t('连接', 'Connect');
  String get reconnect => _t('重连', 'Reconnect');
  String get remove => _t('移除', 'Remove');
  String get replace => _t('更换', 'Replace');
  String get overwrite => _t('覆盖', 'Overwrite');
  String get pause => _t('暂停', 'Pause');
  String get resume => _t('继续', 'Resume');
  String get showPassword => _t('显示密码', 'Show password');
  String get hidePassword => _t('隐藏密码', 'Hide password');
  String get loading => _t('读取中…', 'Loading…');

  // Settings
  String get settings => _t('设置', 'Settings');
  String get appearance => _t('外观', 'Appearance');
  String get themeSystem => _t('跟随系统', 'System');
  String get themeLight => _t('浅色', 'Light');
  String get themeDark => _t('深色', 'Dark');
  String get colorway => _t('应用主题', 'App theme');
  String colorwayLabel(TermxColorway family, Brightness brightness) =>
      switch ((family, brightness)) {
        (TermxColorway.neutral, Brightness.dark) => _t('炭黑', 'Graphite'),
        (TermxColorway.marine, Brightness.dark) => _t('深潜', 'Abyss'),
        (TermxColorway.earth, Brightness.dark) => _t('焙茶', 'Hojicha'),
        (TermxColorway.neutral, Brightness.light) => _t('暖白', 'Warm White'),
        (TermxColorway.marine, Brightness.light) => _t('海雾', 'Sea mist'),
        (TermxColorway.earth, Brightness.light) => _t('砂岩', 'Sandstone'),
      };
  String get language => _t('语言', 'Language');
  String get languageSystem => _t('跟随系统', 'System');
  String get languageZh => '中文';
  String get languageEn => 'English';
  String get terminalPalette => _t('终端配色', 'Terminal Theme');
  String paletteLabel(TerminalPaletteId id) => switch (id) {
    TerminalPaletteId.adaptive => _t('跟随外观', 'Auto'),
    TerminalPaletteId.termxDark => _t('石墨', 'Graphite'),
    TerminalPaletteId.tokyoNight => 'Tokyo',
    TerminalPaletteId.catppuccinMocha => 'Mocha',
    TerminalPaletteId.gruvboxDark => 'Gruvbox',
    TerminalPaletteId.nord => 'Nord',
    TerminalPaletteId.termxLight => _t('云白', 'Studio'),
    TerminalPaletteId.snow => _t('纯白', 'Snow'),
    TerminalPaletteId.catppuccinLatte => 'Latte',
    TerminalPaletteId.solarizedLight => 'Solarized',
  };
  String get fontSize => _t('终端字号', 'Font Size');
  String get increaseFont => _t('增大字号', 'Increase font size');
  String get decreaseFont => _t('减小字号', 'Decrease font size');
  String get extraKeysBar => _t('底部快捷键栏', 'Extra Keys');
  String get hapticFeedback => _t('按键震动', 'Haptics');
  String get allowRemoteClipboard =>
      _t('远端复制同步（OSC 52）', 'Remote Copy Sync (OSC 52)');
  String get keepScreenOn => _t('终端屏幕常亮', 'Keep Screen On');
  String get keepScreenOnSubtitle =>
      _t('在终端界面保持屏幕不自动熄灭', 'Prevent screen sleep in terminal');
  String get backgroundKeepAlive => _t('后台连接保活', 'Background Keep-Alive');
  String get remoteTaskNotifications =>
      _t('远端任务通知', 'Remote task notifications');
  String get remoteTaskNotificationsHint =>
      _t('允许此主机发送任务进度和提醒', 'Allow progress and alerts from this host');
  String get remoteTaskRunning => _t('远端任务运行中', 'Remote task running');
  String get remoteTaskPaused => _t('远端任务已暂停', 'Remote task paused');
  String get remoteTaskError => _t('远端任务出错', 'Remote task error');
  String get remoteTaskUpdate => _t('远端任务有更新', 'Remote task update');
  String get shellCommandRunning => _t('命令运行中', 'Command running');
  String get shellCommandFinished => _t('命令已结束', 'Command finished');
  String get shellCommandSucceeded => _t('上一条命令成功', 'Last command succeeded');
  String shellCommandFailed(int code) =>
      _t('上一条命令退出码 $code', 'Last command exited with code $code');
  String get cannotOpenTerminalLink => _t('无法打开链接', 'Could not open link');
  String get backgroundKeepAliveSubtitle => _t(
    '连接时显示静默通知，减少后台断连',
    'Silent notification while connected to reduce drops',
  );
  String keepAliveNotificationTitle(int count) => _t(
    '$count 个活跃会话',
    count == 1 ? '1 active session' : '$count active sessions',
  );
  String get keepAliveNotificationBody =>
      _t('点击返回 TermX', 'Tap to return to TermX');

  // Key Vault
  String get keyVault => _t('全局密钥库', 'Key Vault');
  String keyVaultSubtitle(int count) => _t(
    count == 0 ? '集中管理可跨主机复用的 SSH 私钥' : '已保存 $count 把共享私钥',
    count == 0
        ? 'Manage reusable SSH private keys'
        : (count == 1 ? '1 shared key saved' : '$count shared keys saved'),
  );
  String get keyVaultLoadFailed => _t('无法读取密钥库', 'Could not load key vault');
  String get keyVaultEmpty => _t('暂无共享密钥，添加后可跨主机一键复用', 'No shared keys yet');
  String get addKey => _t('添加密钥', 'Add Key');
  String get keyName => _t('密钥名称', 'Key Name');
  String get keyNameHint => _t('例如：生产运维密钥', 'e.g. Prod Deploy Key');
  String get validateKeyNameEmpty => _t('请输入密钥名称', 'Enter a key name');
  String get renameKey => _t('重命名密钥', 'Rename Key');
  String get confirmDeleteKeyTitle => _t('删除密钥？', 'Delete key?');
  String get confirmDeleteKeyBody => _t(
    '使用此密钥的主机将在下次连接时要求重新提供凭据。',
    'Hosts linked to this key will ask for credentials on next connect.',
  );
  String keySaved(String name) => _t('已保存密钥 $name', 'Saved key $name');
  String keyDeleted(String name) => _t('已删除密钥 $name', 'Deleted key $name');
  String get keyEncryptedTag => _t('需口令', 'Passphrase');
  String get keyPlainTag => _t('无口令', 'Plain');
  String get keySourceVault => _t('密钥库', 'Vault');
  String get keySourceCustom => _t('独立私钥', 'Custom');
  String get selectVaultKey => _t('选择共享密钥', 'Shared Key');
  String get vaultKeyMissing => _t('关联密钥已删除，请重新选择', 'Linked key removed');
  String get importFile => _t('导入', 'Import');
  String get importKeyFailed => _t('无法读取私钥文件', 'Could not read key file');

  // Host Import / Export
  String get hostTransfer => _t('主机导入与导出', 'Import & Export Hosts');
  String get hostTransferSubtitle =>
      _t('SSH 配置与 JSON，不含密码和私钥', '~/.ssh/config & JSON (no secrets)');
  String get tabImport => _t('导入', 'Import');
  String get tabExport => _t('导出', 'Export');
  String get formatSshConfig => 'SSH Config';
  String get formatJson => 'JSON';
  String get exportCopyAll => _t('复制全部', 'Copy All');
  String get exportSaveFile => _t('保存文件', 'Save File');
  String exportSaved(String location) =>
      _t('已导出至 $location', 'Exported to $location');
  String get exportEmpty => _t('暂无可导出的已保存主机', 'No saved hosts to export');
  String get exportSafeNote => _t(
    '仅导出主机连接元数据，绝不包含密码与私钥。',
    'Exports host metadata only — passwords and private keys are excluded.',
  );
  String get importPasteHint =>
      _t('粘贴 SSH 配置或 TermX JSON', 'Paste ~/.ssh/config or TermX JSON');
  String get importFromFile => _t('选文件', 'Pick file');
  String importPreviewSummary(int added, int skipped) => _t(
    skipped > 0 ? '可导入 $added 台新主机（跳过 $skipped 台重复）' : '可导入 $added 台新主机',
    skipped > 0
        ? '$added new hosts ($skipped duplicates skipped)'
        : (added == 1 ? '1 new host ready' : '$added new hosts ready'),
  );
  String get importInvalid => _t(
    '未找到有效主机，请检查 SSH 配置或 JSON 格式',
    'No valid hosts. Check the SSH config or TermX JSON.',
  );
  String get importTooLarge =>
      _t('导入内容不能超过 1 MB', 'Import size must be 1 MB or less');
  String get copyFailed => _t('无法写入剪贴板', 'Could not copy to the clipboard');
  String get pasteFailed => _t('无法读取剪贴板', 'Could not read the clipboard');
  String importInvalidCount(int count) => _t(
    '已跳过 $count 条无效记录',
    count == 1 ? 'Skipped 1 invalid entry' : 'Skipped $count invalid entries',
  );
  String importDuplicates(int count) => _t(
    '$count 台主机已存在',
    count == 1 ? '1 host already exists' : '$count hosts already exist',
  );
  String importConfirm(int count) =>
      _t('导入 $count 台主机', count == 1 ? 'Import 1 Host' : 'Import $count Hosts');
  String importedHosts(int count) => _t(
    '已导入 $count 台主机',
    count == 1 ? 'Imported 1 host' : 'Imported $count hosts',
  );

  // Gesture Guide & Home Tip
  String get gestureGuide => _t('手势与操作速查', 'Gestures & Shortcuts');
  String get gestureGuideSubtitle =>
      _t('查看滑动、长按与缩放手势', 'Swipes, quick switches, and zoom tips');
  String get homeGestureTip => _t(
    '左滑主机查看负载，左滑会话可关闭',
    'Swipe left on a host to monitor it or on a session to close it',
  );
  String get dismissTip => _t('不再提示', 'Dismiss tip');
  String get gestureSectionHome => _t('主页', 'Home');
  String get gestureSectionTerminal => _t('终端工作台', 'Terminal');
  String get gestureSectionSftp => _t('文件管理', 'SFTP Files');
  String get gestureHomeSwipe => _t('主机行左滑', 'Swipe Host Left');
  String get gestureHomeSwipeDesc =>
      _t('查看资源监控，左滑会话可关闭', 'Show Monitor. Swipe a session left to close it.');
  String get gestureHomeLongPress => _t('主机行长按', 'Long-Press Host');
  String get gestureHomeLongPressDesc => _t(
    '长按名称管理主机，长按地址复制',
    'Hold the name to manage the host or the address to copy it',
  );
  String get gestureTopbarTap => _t('轻点顶栏标题', 'Tap Session Title');
  String get gestureTopbarTapDesc =>
      _t('切换、关闭或新建会话', 'Open cross-host session switcher');
  String get gestureTopbarSwipe => _t('左右滑顶栏或正文', 'Swipe Header or Screen');
  String get gestureTopbarSwipeDesc => _t(
    '在会话间切换，屏幕边缘保留系统返回手势',
    'Switch sessions. Swipe from the screen edge to go back.',
  );
  String get gestureTopbarLongPress => _t('长按顶栏标题', 'Long-Press Session Title');
  String get gestureTopbarLongPressDesc =>
      _t('重命名当前 tmux 会话或关闭/结束会话', 'Rename, close, or kill remote tmux');
  String get gesturePinchZoom => _t('双指捏合终端', 'Pinch Terminal');
  String get gesturePinchZoomDesc =>
      _t('实时调节终端字号', 'Resize terminal font size smoothly');
  String get gestureSftpSwipe => _t('左右滑动文件页标题', 'Swipe the Files Title');
  String get gestureSftpSwipeDesc => _t(
    '切换终端和文件会话，保留目录和草稿',
    'Switch sessions without losing your folder or draft',
  );
  String get gestureSftpLongPress => _t('长按文件或目录', 'Long-Press Item');
  String get gestureSftpLongPressDesc =>
      _t('下载、重命名、复制完整路径或删除', 'Download, rename, copy path, or delete');

  // Home
  String get addHost => _t('添加主机', 'Add Host');
  String get hosts => _t('主机', 'Hosts');
  String get searchHosts => _t('搜索主机或会话', 'Search hosts or sessions');
  String get noMatches => _t('没有匹配的主机或会话', 'No matching hosts or sessions');
  String get emptyHint => _t(
    '保存常用的 SSH 地址，随时连接终端或管理文件。',
    'Save an SSH host for quick access to its shell and files.',
  );
  String get connected => _t('已连接', 'Connected');
  String get quickConnect => _t('临时连接', 'Quick Connect');
  String get emptyTitle => _t('从第一台主机开始', 'Start with your first host');
  String get loadHostsFailed => _t('读取主机失败', 'Failed to load hosts');
  String get saveFailed => _t('保存失败，请重试', 'Failed to save');
  String get updatedHostOldCredFailed =>
      _t('主机已更新，旧凭据清除失败', 'Host updated, old credentials kept');
  String get hostActionPin => _t('置顶主机', 'Pin Host');
  String get hostActionUnpin => _t('取消置顶', 'Unpin Host');
  String get security => _t('安全', 'Security');
  String get openFiles => _t('打开文件管理', 'Open Files');
  String get cancelTransferAndClose =>
      _t('中止传输并关闭会话？', 'Stop transfer and close session?');
  String get hostActionForgetKey => _t('清除私钥', 'Forget Key');
  String get hostActionForgetPassword => _t('清除密码', 'Forget Password');
  String get hostActionForgetFingerprint => _t('清除主机指纹', 'Forget Fingerprint');
  String get forgetFingerprintDisconnects =>
      _t('现有连接将断开，重连需核对指纹', 'Open connections will close');
  String get confirmForgetFingerprintTitle =>
      _t('清除主机指纹？', 'Forget host fingerprint?');
  String get confirmDeleteHostTitle => _t('删除主机？', 'Delete host?');
  String activeConnectionsCount(int count) =>
      _t('$count 个连接', count == 1 ? '1 live' : '$count live');
  String get swipeMonitor => _t('资源', 'Monitor');
  String fileActions(String name) => _t('管理 $name', 'Manage $name');
  String get swipeMore => _t('更多', 'More');

  // Quick Connect & Host Editor
  String get quickConnectAddress => _t('地址', 'Address');
  String get quickConnectInvalid =>
      _t('请输入 user@host 或 user@host:port', 'Use user@host or user@host:port');
  String get authMethod => _t('认证', 'Auth');
  String get authPassword => _t('密码', 'Password');
  String get authPrivateKey => _t('私钥', 'Key');
  String get connectNow => _t('连接', 'Connect');
  String get editHost => _t('编辑主机', 'Edit Host');
  String get fieldName => _t('名称', 'Name');
  String get fieldOptional => _t('选填', 'Optional');
  String get passwordOptionalHint =>
      _t('可留空，连接时询问', 'Optional, asked on connect');
  String get passwordSavedHint =>
      _t('已保存，留空保持不变', 'Saved, leave blank to keep');
  String get savedPasswordBanner => _t('已保存密码', 'Password saved');
  String get savedKeyBanner => _t('已保存私钥', 'Private key saved');
  String get targetChangedCredNotice =>
      _t('连接目标已变更，需重新提供凭据', 'Target changed — re-enter credentials');
  String get privateKeyLabel => _t('私钥', 'Private Key');
  String get privateKeyHint => _t(
    '粘贴完整私钥，包含 BEGIN 和 END 行',
    'Paste full key including BEGIN and END lines',
  );
  String get keyTooLong => _t('私钥内容过长', 'Key is too large');
  String get keyValidEncrypted =>
      _t('已识别加密私钥，连接时需口令', 'Encrypted key detected. Passphrase required.');
  String get keyValidPlain => _t('已识别私钥格式', 'Key format recognized');
  String get keyInvalid => _t('私钥格式无效', 'Invalid key format');
  String get keyIncompleteToast => _t('私钥格式不完整', 'Incomplete private key');
  String get clipboardEmpty => _t('剪贴板为空', 'Clipboard is empty');
  String get defaultTmux => _t('启用 tmux', 'Use tmux');
  String get defaultTmuxSession => _t('默认会话名', 'Default Session');
  String get quickSessionName => _t('会话名', 'Session Name');
  String get saveHost => _t('保存', 'Save');
  String get validateUsernameEmpty => _t('请输入用户名', 'Enter a username');
  String get validateUsernameWhitespace =>
      _t('用户名不能包含空格或 @', 'Invalid username characters');
  String get validateTmuxEmpty => _t('请输入会话名', 'Enter a session name');
  String get validateTmuxChars =>
      _t('会话名不能包含 . 或 :', 'Session name cannot contain . or :');

  // Credentials
  String get authRequiredTitle => _t('需要认证', 'Auth Required');
  String get passwordLogin => _t('SSH 登录密码', 'SSH Password');
  String get useSavedKey => _t('已保存私钥', 'Saved Key');
  String get useOtherKey => _t('其他私钥', 'Other Key');
  String get passphrase => _t('私钥口令', 'Passphrase');
  String get usingSavedKeyHint =>
      _t('将使用此主机已保存的私钥连接', 'Connecting with saved private key');
  String get rememberKey => _t('在此设备安全记住私钥', 'Remember key on this device');
  String get rememberPassword =>
      _t('在此设备安全记住密码', 'Remember password on this device');
  String get enterKey => _t('请输入私钥', 'Enter private key');
  String get enterPassphrase => _t('请输入口令', 'Enter passphrase');
  String get enterPassword => _t('请输入密码', 'Enter password');
  String get invalidKeyOrPassphrase =>
      _t('私钥或口令无效', 'Invalid key or passphrase');

  // Tmux Dialog
  String get createAndEnter => _t('创建并进入', 'Create & Open');
  String get sessionsLoadFailed => _t('无法获取会话列表', 'Could not list sessions');
  String windowsStatus(int count, {required bool attached}) => _t(
    attached ? '$count 窗口 · 已附加' : '$count 窗口 · 后台',
    attached ? '$count win · attached' : '$count win · detached',
  );
  String get openLocally => _t('已打开', 'Open');

  // Terminal Workspace & Pane
  String get backToHosts => _t('返回主机', 'Hosts');
  String get switchWorkspace => _t('切换会话', 'Switch Session');
  String get terminalMenu => _t('更多', 'More');
  String get workspaceOptions => _t('会话菜单', 'Session Menu');
  String get sessions => _t('会话', 'Sessions');
  String get otherHosts => _t('其他主机', 'Other hosts');
  String get currentHost => _t('当前', 'Current');
  String get newLabel => _t('新建', 'New');
  String get newElsewhere => _t('在其他主机上新建', 'New on another host');
  String get copyAddress => _t('复制地址', 'Copy address');
  String get gestureHoldPlus =>
      _t('长按加号选择主机或会话类型', 'Hold plus to choose a host or session type');
  String get newSsh => _t('新建 SSH', 'New SSH');
  String get newFiles => _t('新建 SFTP', 'New SFTP');
  String get chooseTmux => _t('选择或新建 tmux', 'Choose or start tmux');
  String get newSession => _t('新建会话', 'New Session');
  String get serverMonitor => _t('资源监控', 'Monitor');
  String get fileManager => _t('文件管理', 'Files');
  String get sessionActions => _t('会话操作', 'Session Actions');
  String get renameSession => _t('重命名会话', 'Rename Session');
  String get saveSessionName => _t('保存名称', 'Save Name');
  String sessionRenamed(String name) => _t('已重命名为 $name', 'Renamed to $name');
  String get sessionRenameFailed => _t('重命名失败', 'Rename failed');
  String get sessionRenameOffline => _t('请先连接后再重命名', 'Connect before renaming');
  String get closeTab => _t('关闭会话', 'Close Session');
  String get killRemoteTmux => _t('结束远端 tmux', 'Kill Remote tmux');
  String get confirmKillRemoteTmuxTitle =>
      _t('结束远端 tmux？', 'Kill remote tmux?');
  String get confirmKillRemoteTmuxBody => _t(
    '该会话内运行中的进程将立即终止，且无法恢复。',
    'Running processes inside this session will terminate immediately.',
  );
  String get killRemoteTmuxOffline =>
      _t('离线状态无法结束远端会话', 'Cannot kill remote session offline');
  String get tmuxKillFailed => _t('结束远端会话失败', 'Failed to kill remote session');
  String get tmuxNotFound =>
      _t('服务器未安装 tmux 或不在 PATH 中', 'tmux not found on server');
  String get openPlainShellInstead => _t('改用普通 SSH', 'Open Plain SSH');
  String get pasteTooLarge => _t('剪贴板内容过大', 'Clipboard content is too large');
  String get noOpenSessions => _t('暂无已打开会话', 'No open sessions');
  String get disconnected => _t('已断开', 'Disconnected');
  String get changeCredentials => _t('更换凭据', 'Credentials');
  String get scrollToBottom => _t('回到底部', 'Bottom');
  String get copied => _t('已复制', 'Copied');
  String get sshStageConnecting => _t('连接中…', 'Connecting…');
  String get sshStageVerifying => _t('核验指纹…', 'Verifying…');
  String get sshStageAuthenticating => _t('认证中…', 'Authenticating…');
  String get sshStageOpeningShell => _t('打开终端…', 'Opening shell…');
  String get verifyHostKeyTitle => _t('核对主机指纹', 'Verify Host Key');
  String firstConnectSubtitle(String addr) =>
      _t('首次连接 $addr', 'First connect · $addr');
  String get hostKeyMismatchTitle => _t('指纹与上次不一致', 'Host Key Changed');
  String hostKeyMismatchBody(String endpoint) => _t(
    '$endpoint 出示的指纹与本机保存的不同。可能是服务器重装，也可能是中间人攻击。',
    'The fingerprint from $endpoint differs from the saved key. The server may have been rebuilt, or a MITM attack may be underway.',
  );
  String get savedFingerprint => _t('已保存', 'Saved');
  String get receivedFingerprint => _t('本次', 'Received');
  String get disconnect => _t('断开连接', 'Disconnect');
  String get trustAnyway => _t('仍然信任', 'Trust Anyway');
  String get hostKeyChangedWarning =>
      _t('主机指纹已变更，连接已阻止', 'Host key changed, connection blocked');
  String get trustAndConnect => _t('信任并连接', 'Trust & Connect');
  String get reconnectNow => _t('立即重连', 'Reconnect');
  String get connectFailedTitle => _t('连接失败', 'Connection Failed');
  String get sessionEnded => _t('会话已结束', 'Session ended');
  String sessionExited(int code) => _t('已退出（$code）', 'Exited ($code)');
  String sessionSignaled(String signal) =>
      _t('已终止（$signal）', 'Terminated ($signal)');
  String get disconnectedInBackground =>
      _t('后台连接已断开', 'Disconnected in background');
  String get authFailed => _t('认证失败', 'Authentication failed');
  String get connectionFailed => _t('无法连接服务器', 'Connection failed');
  String get connectionTimedOut => _t('连接超时', 'Connection timed out');
  String get hostKeyRejected => _t('已拒绝主机指纹', 'Host key rejected');

  // Extra Keys Tooltips
  String get keyPaste => _t('粘贴', 'Paste');
  String get showKeyboard => _t('显示键盘', 'Show Keyboard');
  String get hideKeyboard => _t('隐藏键盘', 'Hide Keyboard');
  String get keyUp => _t('上', 'Up');
  String get keyDown => _t('下', 'Down');
  String get keyLeft => _t('左', 'Left');
  String get keyRight => _t('右', 'Right');

  // Server Monitor
  String get monitorNotConnected => _t('主机未连接', 'Host not connected');
  String get monitorLoadFailed => _t(
    '无法采集指标，请检查远程命令执行权限',
    'Cannot read metrics. Check permission to run remote commands.',
  );
  String get monitorRefreshFailed => _t('刷新失败', 'Refresh failed');
  String get monitorUptime => _t('运行', 'Up');
  String get loadWindows =>
      _t('平均负载 · 1 / 5 / 15 分钟', 'Load average · 1 / 5 / 15 min');
  String get loadTrend => _t('最近采样 · 1 分钟负载', 'Recent samples · 1 min load');
  String get monitorLoad => _t('负载', 'Load');
  String get monitorCpu => 'CPU';
  String get monitorMemory => _t('内存', 'Memory');
  String get monitorDisk => _t('磁盘', 'Disk');
  String get monitorNetwork => _t('网络', 'Network');

  // SFTP & File Preview
  String get sftpNotConnected => _t('主机未连接', 'Host not connected');
  String get sftpConnecting => _t('正在连接主机…', 'Connecting to host…');
  String get sftpLoadFailed => _t('无法打开 SFTP', 'Failed to open SFTP');
  String get sftpNetworkError =>
      _t('连接异常，无法读取目录', 'Network error reading folder');
  String sftpAccessDenied(String path) => _t('无法访问 $path', 'Cannot open $path');
  String get showHidden => _t('显示隐藏文件', 'Show hidden files');
  String get onlyHiddenFiles =>
      _t('此目录仅包含隐藏文件', 'This folder contains only hidden files');
  String get sftpEmptyDir => _t('目录为空', 'Empty folder');
  String sftpItemCount(int count) =>
      _t('$count 项', count == 1 ? '1 item' : '$count items');
  String get sortByName => _t('按名称', 'Name');
  String get sizeLabel => _t('大小', 'Size');
  String get sortBySize => _t('按大小', 'Size');
  String get invalidPath => _t('请输入有效的目录路径', 'Enter a valid folder path');
  String get clearSearch => _t('清空搜索', 'Clear search');
  String get goToDirectory => _t('前往目录', 'Go to folder');
  String get toggleHiddenFiles => _t('隐藏文件', 'Hidden Files');
  String get newItem => _t('新建', 'New');
  String get uploadLocalFile => _t('上传本地文件', 'Upload Local File');
  String get newFolder => _t('新建目录', 'New Folder');
  String get newTextFile => _t('新建文本文件', 'New Text File');
  String get fileName => _t('文件名', 'File Name');
  String get folderName => _t('目录名', 'Folder Name');
  String get fileContent => _t('内容', 'Content');
  String sftpNameExists(String name) =>
      _t('已存在同名项目：$name', '$name already exists');
  String get sftpOverwriteTitle => _t('覆盖远端文件？', 'Overwrite remote file?');
  String get sftpOverwriteBody => _t(
    '远端已存在同名文件，继续上传将替换原文件。',
    'A file with the same name already exists. Uploading will replace it.',
  );
  String sftpDirNotEmpty(String name) =>
      _t('目录「$name」非空，请先清空内容', 'Folder "$name" is not empty');
  String get sftpTransferBusy =>
      _t('已有传输任务正在进行', 'Another transfer is in progress');
  String get transferCancelled => _t('已取消传输', 'Transfer cancelled');
  String get sftpPickFailed => _t('无法读取所选文件', 'Could not read file');
  String get sftpSafeReplaceUnavailable =>
      _t('文件已变更或不支持安全保存，请重新打开', 'File changed or safe save unsupported');
  String invalidName(String name) {
    if (name.trim().isEmpty) return _t('请输入名称', 'Enter a name');
    if (name == '.' || name == '..') {
      return _t('不能使用 . 或 .. 作为名称', 'The names . and .. are reserved');
    }
    if (name.contains('/')) return _t('名称不能包含斜杠 /', 'Remove / from the name');
    return _t('名称不能包含控制字符', 'Remove control characters from the name');
  }

  String get create => _t('创建', 'Create');
  String uploading(String name) => _t('上传 $name', 'Uploading $name');
  String downloading(String name) => _t('下载 $name', 'Downloading $name');
  String uploaded(String name) => _t('已上传 $name', 'Uploaded $name');
  String downloaded(String name, String location) =>
      _t('已保存 $name 至 $location', 'Saved $name to $location');
  String downloadFailed(String name) =>
      _t('下载 $name 失败', 'Failed to download $name');
  String uploadFailed(String name) =>
      _t('上传 $name 失败', 'Failed to upload $name');
  String itemCreated(String name) => _t('已创建 $name', 'Created $name');
  String folderCreateFailed(String name) =>
      _t('创建 $name 失败', 'Failed to create $name');
  String get renameItem => _t('重命名', 'Rename');
  String renamed(String name) => _t('已重命名为 $name', 'Renamed to $name');
  String renameFailed(String name) =>
      _t('重命名 $name 失败', 'Failed to rename $name');
  String get confirmDeleteFile => _t('删除文件？', 'Delete file?');
  String get confirmDeleteFolder => _t('删除目录？', 'Delete folder?');
  String get confirmDeleteLink => _t('删除符号链接？', 'Delete symbolic link?');
  String deleted(String name) => _t('已删除 $name', 'Deleted $name');
  String deleteFailed(String name) =>
      _t('删除 $name 失败', 'Failed to delete $name');
  String get copyPath => _t('复制路径', 'Copy Path');
  String get pathCopied => _t('已复制路径', 'Path copied');
  String get fileKindCode => _t('文本', 'Text');
  String get fileKindLog => _t('日志', 'Log');
  String get fileKindImage => _t('图片', 'Image');
  String get fileKindArchive => _t('归档', 'Archive');
  String get fileKindFile => _t('文件', 'File');
  String get fileKindDir => _t('目录', 'Folder');
  String get previewLoadFailed => _t('无法读取文件', 'Failed to read file');
  String get previewImageFailed => _t('无法预览此图片', 'Cannot preview image');
  String get previewImageTooLarge =>
      _t('图片过大，请下载后查看', 'Image too large — download to view');
  String get previewBinaryHint => _t(
    '二进制文件不支持直接预览，请下载到本地查看。',
    'Binary file cannot be previewed. Download to view.',
  );
  String get previewSpecialFileHint => _t(
    '系统特殊文件不支持预览或下载。',
    'Special system files cannot be previewed or downloaded.',
  );
  String get previewSymlinkReadOnly =>
      _t('符号链接（只读）', 'Symbolic link (read-only)');
  String get previewEmpty => _t('文件内容为空', 'This file is empty');
  String get previewNonUtf8ReadOnly =>
      _t('非 UTF-8（只读）', 'Non-UTF-8 (Read-only)');
  String previewTruncated(String size) => _t('仅显示前 $size', 'First $size');
  String get findInFile => _t('在文件中查找', 'Find in file');
  String get nextMatch => _t('下一个匹配项', 'Next match');
  String get previousMatch => _t('上一个匹配项', 'Previous match');
  String get copyContent => _t('复制内容', 'Copy content');
  String get previewArchive =>
      _t('归档文件需下载后解压', 'Download to extract this archive');
  String get paused => _t('已暂停', 'Paused');
  String get editing => _t('编辑中', 'Editing');
  String get confirmDiscardEditTitle =>
      _t('放弃未保存的修改？', 'Discard unsaved changes?');
  String get download => _t('下载', 'Download');
  String get downloadLocal => _t('下载到本地', 'Download');
  String get discard => _t('放弃', 'Discard');
  String get saveAndUpload => _t('保存上传', 'Save & Upload');
  String savedAndUploaded(String name) => _t('已保存 $name', 'Saved $name');
  String get sftpTailFailed => _t('日志追踪已中断', 'Log follow stopped unexpectedly');
  String get sftpWaitingForLogs => _t('等待新日志输出…', 'Waiting for log output…');
  String get sftpOfflineCannotTail => _t('主机未连接，无法追踪日志', 'Host not connected');
  String get tailInTerminal => _t('追踪日志', 'Follow Log');
  String get yesterday => _t('昨天', 'Yesterday');
  String formatMonthDay(int month, int day) =>
      _t('$month月$day日', '$month/$day');
}

extension TermxL10nContext on BuildContext {
  TermxL10n get l10n => TermxL10n.of(this);
}

class _TermxL10nDelegate extends LocalizationsDelegate<TermxL10n> {
  const _TermxL10nDelegate();

  @override
  bool isSupported(Locale locale) =>
      locale.languageCode == 'zh' || locale.languageCode == 'en';

  @override
  Future<TermxL10n> load(Locale locale) =>
      SynchronousFuture<TermxL10n>(TermxL10n.forLocale(locale));

  @override
  bool shouldReload(covariant _TermxL10nDelegate old) => false;
}
