import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../host_store.dart';
import '../l10n/termx_l10n.dart';
import '../ssh_connection.dart';
import '../theme/termx_theme.dart';
import '../ui/common_widgets.dart';
import 'server_monitor_service.dart';

/// Opens the Glass Server Monitor bottom sheet over the active terminal.
Future<void> showServerMonitorSheet(
  BuildContext context, {
  required HostProfile host,
  required SshClientLease? Function() getLease,
  VoidCallback? onReconnect,
  ServerTelemetry? initialTelemetry,
  Brightness? brightnessOverride,
}) => showTermxSheet<void>(
  context,
  brightnessOverride: brightnessOverride,
  builder: (_) => ServerMonitorSheet(
    host: host,
    getLease: getLease,
    onReconnect: onReconnect,
    initialTelemetry: initialTelemetry,
  ),
);

class ServerMonitorSheet extends StatefulWidget {
  const ServerMonitorSheet({
    super.key,
    required this.host,
    required this.getLease,
    this.onReconnect,
    this.initialTelemetry,
  });

  final HostProfile host;
  final SshClientLease? Function() getLease;
  final VoidCallback? onReconnect;
  final ServerTelemetry? initialTelemetry;

  @override
  State<ServerMonitorSheet> createState() => _ServerMonitorSheetState();
}

class _ServerMonitorSheetState extends State<ServerMonitorSheet>
    with WidgetsBindingObserver {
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
    if (_telemetry == null) {
      _startPolling();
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
    if (widget.initialTelemetry != null) return;
    if (state == AppLifecycleState.resumed) {
      if (_timer == null) _startPolling();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _stopPolling();
    }
  }

  Future<void> _poll({bool manual = false}) async {
    if (_polling) return;
    final lease = widget.getLease();
    if (lease == null || !lease.isAlive) {
      if (!mounted) return;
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
      if (!mounted || !identical(widget.getLease(), lease)) return;
      setState(() {
        _telemetry = sample;
        _notConnected = false;
        _pollFailed = false;
        _loading = false;
        _refreshing = false;
      });
      if (!_scheduledDeltaPoll && (!sample.hasCpu || !sample.hasNet)) {
        _scheduledDeltaPoll = true;
        _deltaTimer = Timer(
          const Duration(milliseconds: 600),
          () => unawaited(_poll()),
        );
      }
    } catch (_) {
      if (!mounted) return;
      final disconnected = widget.getLease()?.isAlive != true;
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    final data = _telemetry;

    return TermxSheetFrame(
      titleLeading: TermxLiveDot(
        tone: _notConnected
            ? TermxDotTone.warn
            : (_pollFailed ? TermxDotTone.danger : TermxDotTone.live),
      ),
      title: widget.host.name,
      subtitle: widget.host.address,
      trailing: widget.initialTelemetry == null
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
          key: ValueKey(_loading && data == null ? 'load' : data == null ? 'err' : 'ok'),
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
              _notConnected ? l10n.monitorNotConnected : l10n.monitorLoadFailed,
              style: TermxTypography.sub(palette.ink2),
            ),
          ),
          if (_notConnected && widget.onReconnect != null) ...[
            const SizedBox(height: TermxSpacing.stackGap),
            TermxPrimaryButton(
              label: l10n.reconnect,
              icon: Icons.refresh_rounded,
              onPressed: () {
                Navigator.of(context).pop();
                widget.onReconnect?.call();
              },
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
                if (_notConnected && widget.onReconnect != null) ...[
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
                          Navigator.of(context).pop();
                          widget.onReconnect?.call();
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
        TermxCard(
          color: palette.sheetGroup,
          radius: TermxRadius.brLg,
          padding: const EdgeInsets.symmetric(
            horizontal: TermxSpacing.s35,
            vertical: TermxSpacing.s25,
          ),
          child: LayoutBuilder(
            builder: (context, constraints) => Row(
              children: [
                Expanded(
                  child: Text(
                    '${data.osName} · ${l10n.monitorUptime} ${data.uptimeLabel}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TermxTypography.mono(
                      fontSize: TermxTypography.metaSize,
                      color: palette.ink2,
                    ),
                  ),
                ),
                const SizedBox(width: TermxSpacing.s2),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth * 0.52,
                  ),
                  child: Text.rich(
                    TextSpan(
                      style: TermxTypography.mono(
                        fontSize: TermxTypography.metaSize,
                        color: palette.ink2,
                        tabular: true,
                      ),
                      children: [
                        TextSpan(text: '${l10n.monitorLoad} '),
                        TextSpan(
                          text: data.loadAverage,
                          style: TermxTypography.mono(
                            fontSize: TermxTypography.metaSize,
                            fontWeight: FontWeight.w600,
                            color: palette.ink,
                            tabular: true,
                          ),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: TermxSpacing.stackGap),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _MonitorCard(
                  label: l10n.monitorCpu,
                  value: data.hasCpu ? '${data.cpuPercent}%' : '—',
                  subLabel: data.coresLabel,
                  visual: _Sparkline(
                    values: data.cpuHistory,
                    maxValue: cpuMax,
                    color: palette.accent,
                  ),
                ),
              ),
              const SizedBox(width: TermxSpacing.itemGap),
              Expanded(
                child: _MonitorCard(
                  label: l10n.monitorMemory,
                  value: data.hasMem ? '${data.memPercent}%' : '—',
                  subLabel: data.memSubLabel,
                  visual: _ProgressBar(
                    fraction: data.hasMem ? data.memPercent / 100.0 : 0,
                    gradient: palette.liveGradient,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: TermxSpacing.itemGap),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _MonitorCard(
                  label: l10n.monitorDisk,
                  value: data.hasDisk ? '${data.diskPercent}%' : '—',
                  subLabel: data.diskSubLabel,
                  visual: _ProgressBar(
                    fraction: data.hasDisk ? data.diskPercent / 100.0 : 0,
                    gradient: palette.accentGradient,
                  ),
                ),
              ),
              const SizedBox(width: TermxSpacing.itemGap),
              Expanded(
                child: _MonitorCard(
                  label: l10n.monitorNetwork,
                  value: data.hasNet ? '↓${formatRate(data.netDownMbps)}' : '—',
                  compactValue: true,
                  subLabel: data.netSubLabel,
                  visual: _Sparkline(
                    values: data.netHistory,
                    maxValue: netMax,
                    color: palette.live,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MonitorCard extends StatelessWidget {
  const _MonitorCard({
    required this.label,
    required this.value,
    required this.subLabel,
    required this.visual,
    this.compactValue = false,
  });

  final String label;
  final String value;
  final String subLabel;
  final Widget visual;
  final bool compactValue;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return TermxCard(
      color: palette.sheetGroup,
      radius: TermxRadius.brLg,
      padding: TermxSpacing.compactCardPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                label,
                style: TermxTypography.sub(
                  palette.ink2,
                  weight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: TermxSpacing.s15),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    value,
                    maxLines: 1,
                    style: TermxTypography.mono(
                      fontSize: compactValue
                          ? TermxTypography.bodySize
                          : TermxTypography.titleSize,
                      fontWeight: FontWeight.w700,
                      color: palette.ink,
                      tabular: true,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: TermxSpacing.s25),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: visual,
            ),
          ),
          const SizedBox(height: TermxSpacing.s25),
          Text(
            subLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TermxTypography.mono(
              fontSize: TermxTypography.metaSize,
              color: palette.ink3,
              tabular: true,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.fraction, required this.gradient});

  final double fraction;
  final Gradient gradient;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return Container(
      height: TermxSizes.meterTrackH,
      decoration: BoxDecoration(
        color: palette.chipBg,
        borderRadius: TermxRadius.brPill,
      ),
      clipBehavior: Clip.antiAlias,
      child: Align(
        alignment: Alignment.centerLeft,
        child: AnimatedFractionallySizedBox(
          duration: TermxMotion.of(context, TermxMotion.bar),
          curve: TermxMotion.ease,
          widthFactor: fraction.clamp(0.0, 1.0),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: gradient,
              borderRadius: TermxRadius.brPill,
            ),
            child: const SizedBox.expand(),
          ),
        ),
      ),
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
      Paint()..color = color.withValues(alpha: TermxOpacity.glass),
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
