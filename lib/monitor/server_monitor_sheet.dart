import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../host_connections.dart';
import '../host_store.dart';
import '../l10n/termx_l10n.dart';
import '../ssh_connection.dart';
import '../theme/termx_theme.dart';
import '../ui/common_widgets.dart';
import 'server_monitor_service.dart';

/// The probe borrows an SSH connection only for the lifetime of the sheet.
Future<void> showServerMonitorSheet(
  BuildContext context, {
  required HostProfile host,
  HostConnections? connections,
  ServerTelemetry? initialTelemetry,
  Brightness? brightnessOverride,
}) => showTermxSheet<void>(
  context,
  floating: true,
  brightnessOverride: brightnessOverride,
  builder: (_) => ServerMonitorSheet(
    host: host,
    connections: connections,
    initialTelemetry: initialTelemetry,
  ),
);

class ServerMonitorSheet extends StatefulWidget {
  const ServerMonitorSheet({
    super.key,
    required this.host,
    this.connections,
    this.initialTelemetry,
  }) : assert(connections != null || initialTelemetry != null);

  final HostProfile host;
  final HostConnections? connections;
  final ServerTelemetry? initialTelemetry;

  @override
  State<ServerMonitorSheet> createState() => _ServerMonitorSheetState();
}

class _ServerMonitorSheetState extends State<ServerMonitorSheet>
    with WidgetsBindingObserver {
  SshConnection? _connection;
  String? _loginError;
  bool _loggingIn = false;
  SshClientLease? get _lease => _connection?.lease;
  bool _paused = false;

  Future<void> _connect() async {
    if (_loggingIn || !mounted) return;
    final pool = widget.connections!;
    _stopPolling();
    _service?.close();
    _connection?.close().ignore();
    final connection = _connection = pool.create();
    setState(() {
      _loginError = null;
      _telemetry = null;
      _loggingIn = _loading = true;
      _notConnected = _pollFailed = false;
    });
    try {
      await pool.connect(
        context,
        widget.host,
        connection,
        cacheCredentials: false,
      );
      if (!mounted || _connection != connection) return;
      _loggingIn = false;
      if (!_paused) _startPolling();
    } catch (error) {
      if (!mounted || _connection != connection) return;
      connection.close().ignore();
      if (error is LoginFailure && error.cancelled) {
        if (ModalRoute.isCurrentOf(context) == true) Navigator.pop(context);
        return;
      }
      setState(() {
        _loginError = HostConnections.describe(context.l10n, error);
        _loggingIn = _loading = false;
        _notConnected = true;
      });
    }
  }

  ServerMonitorService? _service;
  SshClientLease? _boundLease;
  ServerTelemetry? _telemetry;
  bool _notConnected = false;
  bool _pollFailed = false;
  bool _loading = true;
  bool _refreshing = false;
  bool _polling = false;
  bool _scheduledDeltaPoll = false;
  Timer? _timer;
  Timer? _deltaTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _telemetry = widget.initialTelemetry;
    _loading = _telemetry == null;
    if (widget.connections != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => unawaited(_connect()),
      );
    }
  }

  void _startPolling() {
    _timer?.cancel();
    unawaited(_poll());
    _timer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => unawaited(_poll()),
    );
  }

  void _stopPolling() {
    _timer?.cancel();
    _timer = null;
    _deltaTimer?.cancel();
    _deltaTimer = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (widget.connections == null) return;
    if (state == AppLifecycleState.resumed) {
      _paused = false;
      if (_timer == null && !_loggingIn && _loginError == null) _startPolling();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _paused = true;
      _stopPolling();
    }
  }

  Future<void> _poll({bool manual = false}) async {
    if (_polling || _paused || !mounted) return;
    final lease = _lease;
    if (lease == null || !lease.isAlive) {
      _stopPolling();
      if (!_notConnected || _loading || _refreshing || _pollFailed) {
        setState(() {
          _loading = false;
          _refreshing = false;
          _notConnected = true;
          _pollFailed = false;
        });
      }
      return;
    }
    if (!identical(_boundLease, lease)) {
      _service?.close();
      _deltaTimer?.cancel();
      _scheduledDeltaPoll = false;
      _boundLease = lease;
      _service = ServerMonitorService(lease);
    }
    _polling = true;
    if (manual && mounted) {
      setState(() {
        _refreshing = true;
        if (_telemetry == null) _loading = true;
      });
    }
    try {
      final sample = await _service!.fetchSample();
      if (!mounted || !identical(_lease, lease)) return;
      setState(() {
        _telemetry = sample;
        _notConnected = false;
        _pollFailed = false;
        _loading = false;
        _refreshing = false;
      });
      if (_timer != null &&
          !_scheduledDeltaPoll &&
          (!sample.hasCpu || !sample.hasNet)) {
        _scheduledDeltaPoll = true;
        _deltaTimer = Timer(
          const Duration(milliseconds: 600),
          () => unawaited(_poll()),
        );
      }
    } catch (_) {
      if (!mounted) return;
      final disconnected = _lease?.isAlive != true;
      setState(() {
        _loading = false;
        _refreshing = false;
        _notConnected = disconnected;
        _pollFailed = !disconnected;
      });
    } finally {
      _polling = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopPolling();
    _service?.close();
    _connection?.close().ignore();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    final data = _telemetry;

    return TermxSheetFrame(
      title: widget.host.name,
      trailing: widget.initialTelemetry == null && data != null
          ? Tooltip(
              message: l10n.refresh,
              child: TermxPressable(
                enabled: !_refreshing,
                pressedScale: 0.90,
                child: Material(
                  color: palette.btnBg,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: _refreshing
                        ? null
                        : () {
                            TermxFeedback.tap(context);
                            unawaited(_poll(manual: true));
                          },
                    child: SizedBox(
                      width: TermxSizes.compactBtn,
                      height: TermxSizes.compactBtn,
                      child: Center(
                        child: _refreshing
                            ? SizedBox(
                                width: TermxSizes.iconSm,
                                height: TermxSizes.iconSm,
                                child: CircularProgressIndicator(
                                  strokeWidth: TermxSizes.spinnerStroke,
                                  color: palette.accent,
                                ),
                              )
                            : Icon(
                                Icons.refresh_rounded,
                                size: TermxSizes.iconMd,
                                color: palette.ink2,
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            )
          : null,
      child: AnimatedSwitcher(
        duration: TermxMotion.of(context, TermxMotion.med),
        switchInCurve: TermxMotion.ease,
        switchOutCurve: TermxMotion.ease,
        child: KeyedSubtree(
          key: ValueKey(
            _loading && data == null
                ? 'load'
                : data == null
                ? 'err'
                : 'ok',
          ),
          child: _buildBody(palette, l10n, data),
        ),
      ),
    );
  }

  Widget _buildBody(
    TermxPalette palette,
    TermxL10n l10n,
    ServerTelemetry? data,
  ) {
    if (_loading && data == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: TermxSpacing.s6),
        child: Center(
          child: SizedBox(
            width: TermxSizes.spinnerSm,
            height: TermxSizes.spinnerSm,
            child: CircularProgressIndicator(
              strokeWidth: TermxSizes.spinnerStroke,
              color: palette.accent,
            ),
          ),
        ),
      );
    }

    if (data == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TermxCard(
            color: palette.sheetGroup,
            radius: TermxRadius.brLg,
            padding: TermxSpacing.cardPadding,
            child: Text(
              _notConnected
                  ? _loginError ?? l10n.monitorNotConnected
                  : l10n.monitorLoadFailed,
              style: TermxTypography.sub(palette.ink2),
            ),
          ),
          if (_notConnected) ...[
            const SizedBox(height: TermxSpacing.stackGap),
            TermxPrimaryButton(
              label: l10n.reconnect,
              icon: Icons.refresh_rounded,
              onPressed: _connect,
            ),
          ] else if (!_notConnected) ...[
            const SizedBox(height: TermxSpacing.stackGap),
            TermxPrimaryButton(
              label: l10n.retry,
              icon: Icons.refresh_rounded,
              onPressed: () => unawaited(_poll(manual: true)),
            ),
          ],
        ],
      );
    }

    final load = data.loadAverage.trim().split(RegExp(r'[,\s]+'));
    final cpuMax = math.max(
      40.0,
      math.min(100.0, data.cpuHistory.fold<double>(0, math.max) * 1.45),
    );
    final netMax = math.max(
      8.0,
      data.netHistory.fold<double>(0, math.max) * 1.25,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_notConnected || _pollFailed) ...[
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: TermxSpacing.s3,
              vertical: TermxSpacing.s2,
            ),
            decoration: BoxDecoration(
              color: _notConnected ? palette.warnSoft : palette.dangerSoft,
              borderRadius: TermxRadius.brMd,
            ),
            child: Row(
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: TermxSizes.iconSm,
                  color: _notConnected ? palette.warn : palette.danger,
                ),
                const SizedBox(width: TermxSpacing.s2),
                Expanded(
                  child: Text(
                    _notConnected
                        ? l10n.monitorNotConnected
                        : l10n.monitorRefreshFailed,
                    style: TermxTypography.caption(
                      _notConnected ? palette.warn : palette.danger,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
                if (_notConnected) ...[
                  const SizedBox(width: TermxSpacing.s2),
                  TermxPressable(
                    pressedScale: 0.93,
                    child: Material(
                      color: palette.sheetGroup,
                      borderRadius: TermxRadius.brPill,
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () {
                          TermxFeedback.tap(context);
                          unawaited(_connect());
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: TermxSpacing.s25,
                            vertical: TermxSpacing.s1,
                          ),
                          child: Text(
                            l10n.reconnect,
                            style: TermxTypography.meta(
                              palette.warn,
                              weight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: TermxSpacing.stackGap),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(11, 5, 11, 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.loadWindows,
                style: TermxTypography.caption(palette.ink3),
              ),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      load.first,
                      style: TermxTypography.title(
                        palette.ink,
                        weight: FontWeight.w500,
                      ).copyWith(fontSize: 36, letterSpacing: -1.8),
                    ),
                    for (final sample in load.skip(1)) ...[
                      const SizedBox(width: 17),
                      Text(
                        sample,
                        style: TermxTypography.mono(
                          color: palette.ink3,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (data.loadHistory.length > 1) ...[
                const SizedBox(height: 15),
                SizedBox(
                  height: 74,
                  child: _Sparkline(
                    values: data.loadHistory,
                    maxValue: math.max(
                      .1,
                      data.loadHistory.reduce(math.max) * 1.1,
                    ),
                    color: palette.accent,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.loadTrend,
                  style: TermxTypography.caption(palette.ink3)
                      .copyWith(fontSize: 11),
                ),
              ],
              const SizedBox(height: 21),
              LayoutBuilder(
                builder: (ctx, bounds) {
                  final columns =
                      bounds.maxWidth / MediaQuery.textScalerOf(ctx).scale(1) <
                          310
                      ? 2
                      : 4;
                  final metrics = [
                    (
                      l10n.monitorCpu,
                      data.hasCpu ? '${data.cpuPercent}%' : '—',
                    ),
                    (
                      l10n.monitorMemory,
                      data.hasMem ? '${data.memPercent}%' : '—',
                    ),
                    (
                      l10n.monitorDisk,
                      data.hasDisk ? '${data.diskPercent}%' : '—',
                    ),
                    (
                      l10n.monitorNetwork,
                      data.hasNet ? '↓ ${formatRate(data.netDownMbps)}' : '—',
                    ),
                  ];
                  return Wrap(
                    runSpacing: 12,
                    children: [
                      for (final (label, value) in metrics)
                        SizedBox(
                          width: bounds.maxWidth / columns,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                label,
                                style: TermxTypography.caption(palette.ink3),
                              ),
                              const SizedBox(height: 5),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  value,
                                  style: TermxTypography.mono(
                                    color: palette.ink,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 8),
              Theme(
                data: Theme.of(context)
                    .copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: EdgeInsets.zero,
                  title: Text(
                    '${data.osName} · ${l10n.monitorUptime} ${data.uptimeLabel}',
                    style: TermxTypography.caption(palette.ink2),
                  ),
                  children: [
                    for (final (label, detail) in [
                      (l10n.monitorCpu, data.coresLabel),
                      (l10n.monitorMemory, data.memSubLabel),
                      (l10n.monitorDisk, data.diskSubLabel),
                      (l10n.monitorNetwork, data.netSubLabel),
                    ])
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Text(
                              label,
                              style: TermxTypography.caption(palette.ink3),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Text(
                                detail,
                                textAlign: TextAlign.right,
                                style: TermxTypography.mono(
                                  color: palette.ink2,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (data.hasNet)
                      Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          '↑ ${formatRate(data.netUpMbps)}',
                          style: TermxTypography.mono(
                            color: palette.ink2,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    if (data.cpuHistory.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        l10n.monitorCpu,
                        style: TermxTypography.caption(palette.ink3),
                      ),
                      _Sparkline(
                        values: data.cpuHistory,
                        maxValue: cpuMax,
                        color: palette.accent,
                      ),
                    ],
                    if (data.netHistory.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        '${l10n.monitorNetwork} ↓↑',
                        style: TermxTypography.caption(palette.ink3),
                      ),
                      _Sparkline(
                        values: data.netHistory,
                        maxValue: netMax,
                        color: palette.path,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Sparkline extends StatefulWidget {
  const _Sparkline({
    required this.values,
    required this.maxValue,
    required this.color,
  });

  final List<double> values;
  final double maxValue;
  final Color color;

  @override
  State<_Sparkline> createState() => _SparklineState();
}

class _SparklineState extends State<_Sparkline>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: TermxMotion.bar,
    value: 1.0,
  );
  late List<double> _fromValues = List<double>.of(widget.values);
  late List<double> _toValues = List<double>.of(widget.values);
  late double _fromMax = widget.maxValue;
  late double _toMax = widget.maxValue;

  static bool _sameValues(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if ((a[i] - b[i]).abs() > 0.001) return false;
    }
    return true;
  }

  static double _sampleAt(List<double> values, double u) {
    if (values.isEmpty) return 0;
    if (values.length == 1) return values.first;
    final scaled = u.clamp(0.0, 1.0) * (values.length - 1);
    final lo = scaled.floor().clamp(0, values.length - 1);
    final hi = scaled.ceil().clamp(0, values.length - 1);
    final frac = scaled - lo;
    return values[lo] + (values[hi] - values[lo]) * frac;
  }

  List<double> _interpolatedValues(double t) {
    if (_toValues.isEmpty) return const [];
    if (_fromValues.isEmpty || t >= 1.0) return _toValues;
    final count = _toValues.length;
    if (count == 1) {
      final a = _fromValues.last;
      final b = _toValues.first;
      return [a + (b - a) * t];
    }
    return List<double>.generate(count, (i) {
      final u = i / (count - 1);
      final a = _sampleAt(_fromValues, u);
      final b = _toValues[i];
      return a + (b - a) * t;
    });
  }

  @override
  void didUpdateWidget(covariant _Sparkline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_sameValues(oldWidget.values, widget.values) ||
        (oldWidget.maxValue - widget.maxValue).abs() > 0.01) {
      final t = TermxMotion.ease.transform(_controller.value);
      _fromValues = _interpolatedValues(t);
      _fromMax = _fromMax + (_toMax - _fromMax) * t;
      _toValues = List<double>.of(widget.values);
      _toMax = widget.maxValue;
      if (MediaQuery.disableAnimationsOf(context)) {
        _controller.value = 1.0;
      } else {
        _controller.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: TermxSizes.sparklineH,
    width: double.infinity,
    child: AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = TermxMotion.ease.transform(_controller.value);
        final currentValues = _interpolatedValues(t);
        final currentMax = _fromMax + (_toMax - _fromMax) * t;
        return CustomPaint(
          painter: _SparklinePainter(
            values: currentValues,
            maxValue: currentMax,
            color: widget.color,
          ),
        );
      },
    ),
  );
}

class _SparklinePainter extends CustomPainter {
  const _SparklinePainter({
    required this.values,
    required this.maxValue,
    required this.color,
  });

  final List<double> values;
  final double maxValue;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    const pad = 3.5;
    final usableW = math.max(1.0, size.width - pad * 2);
    final usableH = math.max(1.0, size.height - pad * 2);
    if (values.isEmpty) {
      final y = size.height - pad;
      canvas.drawLine(
        Offset(pad, y),
        Offset(size.width - pad, y),
        Paint()
          ..color = color.withValues(alpha: TermxOpacity.subtle)
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      );
      return;
    }

    final safeMax = maxValue <= 0 ? 1.0 : maxValue;
    final pts = <Offset>[];
    if (values.length == 1) {
      final norm = (values.first.clamp(0, safeMax)) / safeMax;
      final y = size.height - pad - norm * usableH;
      pts.add(Offset(pad, y));
      pts.add(Offset(size.width - pad, y));
    } else {
      final denom = values.length - 1;
      for (var i = 0; i < values.length; i++) {
        final x = pad + (i / denom) * usableW;
        final norm = (values[i].clamp(0, safeMax)) / safeMax;
        final y = size.height - pad - norm * usableH;
        pts.add(Offset(x, y));
      }
    }

    final linePath = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      linePath.lineTo(pts[i].dx, pts[i].dy);
    }

    final areaPath = Path.from(linePath)
      ..lineTo(pts.last.dx, size.height)
      ..lineTo(pts.first.dx, size.height)
      ..close();

    canvas.drawPath(
      areaPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: .26), color.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      linePath,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(pts.last, 3, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) =>
      oldDelegate.values != values ||
      oldDelegate.maxValue != maxValue ||
      oldDelegate.color != color;
}
