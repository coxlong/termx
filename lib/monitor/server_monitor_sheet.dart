import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../host_store.dart';
import '../ssh_connection.dart';
import '../theme/termx_theme.dart';
import '../ui/common_widgets.dart';
import 'server_monitor_service.dart';

/// Opens the zero-context-loss Glass Server Monitor bottom sheet over the live terminal.
Future<void> showServerMonitorSheet(
  BuildContext context, {
  required HostProfile host,
  required SshClientLease? Function() getLease,
  VoidCallback? onReconnect,
  ServerTelemetry? initialTelemetry,
}) => showTermxSheet<void>(
  context,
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

class _ServerMonitorSheetState extends State<ServerMonitorSheet> {
  ServerMonitorService? _service;
  SshClientLease? _boundLease;
  ServerTelemetry? _telemetry;
  String? _error;
  bool _loading = true;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _telemetry = widget.initialTelemetry;
    _loading = _telemetry == null;
    if (_telemetry == null) {
      unawaited(_poll());
      _timer = Timer.periodic(
        const Duration(seconds: 3),
        (_) => unawaited(_poll()),
      );
    }
  }

  Future<void> _poll() async {
    final lease = widget.getLease();
    if (lease == null || !lease.isAlive) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '当前主机尚未连接，连接后即可查看实时资源指标。';
      });
      return;
    }
    if (!identical(_boundLease, lease)) {
      _boundLease = lease;
      _service = ServerMonitorService(lease);
    }
    try {
      final sample = await _service!.fetchSample();
      if (!mounted) return;
      setState(() {
        _telemetry = sample;
        _error = null;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error ??= '无法读取远端系统指标，请确认主机支持标准 Linux /proc。';
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final data = _telemetry;
    final hasLease = widget.getLease()?.isAlive == true || data != null;
    final healthy = data?.isHealthy ?? true;

    return TermxSheetFrame(
      title: widget.host.name,
      subtitle: widget.host.address,
      titleLeading: TermxLiveDot(
        tone: !hasLease
            ? TermxDotTone.warn
            : healthy
            ? TermxDotTone.live
            : TermxDotTone.warn,
      ),
      headerTrailing: data != null
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: healthy ? palette.liveSoft : palette.warnSoft,
                borderRadius: TermxRadius.brPill,
              ),
              child: Text(
                healthy ? '运行健康' : '负载偏高',
                style: TermxTypography.meta(
                  healthy ? palette.okInk : palette.warn,
                  weight: FontWeight.w600,
                ),
              ),
            )
          : null,
      child: _buildBody(palette, data),
    );
  }

  Widget _buildBody(TermxPalette palette, ServerTelemetry? data) {
    if (_loading && data == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: TermxSpacing.s6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.6,
                color: palette.accent,
              ),
            ),
            const SizedBox(height: TermxSpacing.s3),
            Text(
              '正在通过 SSH 采集系统指标…',
              style: TermxTypography.sub(palette.ink2),
            ),
          ],
        ),
      );
    }

    if (data == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: TermxSpacing.cardPadding,
            decoration: BoxDecoration(
              color: palette.sheetGroup,
              borderRadius: TermxRadius.brLg,
              border: palette.cardBorder,
              boxShadow: palette.cardShadow,
            ),
            child: Text(
              _error ?? '暂无实时指标',
              style: TermxTypography.sub(
                palette.ink2,
                height: TermxTypography.lhProse,
              ),
            ),
          ),
          if (widget.onReconnect != null) ...[
            const SizedBox(height: TermxSpacing.stackGap),
            TermxPrimaryButton(
              label: '重新连接并刷新',
              icon: Icons.refresh_rounded,
              onPressed: () {
                Navigator.of(context).pop();
                widget.onReconnect?.call();
              },
            ),
          ],
        ],
      );
    }

    final cpuMax = math.max(
      40.0,
      data.cpuHistory.fold<double>(0, math.max) * 1.45,
    );
    final netMax = math.max(
      8.0,
      data.netHistory.fold<double>(0, math.max) * 1.25,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Single-line OS / Uptime + Load pill (.mon-meta-pill)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
          decoration: BoxDecoration(
            color: palette.sheetGroup,
            borderRadius: TermxRadius.brLg,
            border: palette.cardBorder,
            boxShadow: palette.cardShadow,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${data.osName} · 已运行 ${data.uptimeLabel}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TermxTypography.mono(
                    fontSize: TermxTypography.metaSize,
                    letterSpacing: -0.2,
                    color: palette.ink2,
                  ),
                ),
              ),
              const SizedBox(width: TermxSpacing.s2),
              Text.rich(
                TextSpan(
                  style: TermxTypography.mono(
                    fontSize: TermxTypography.metaSize,
                    letterSpacing: -0.2,
                    color: palette.ink2,
                    tabular: true,
                  ),
                  children: [
                    const TextSpan(text: '负载 '),
                    TextSpan(
                      text: data.loadAverage,
                      style: TextStyle(
                        color: palette.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                maxLines: 1,
              ),
            ],
          ),
        ),
        const SizedBox(height: TermxSpacing.stackGap),
        // 2×2 Bento Metric Grid (.mon-grid) — Pure-SSH truthful, zero htop clutter
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _MonitorCard(
                label: 'CPU',
                value: '${data.cpuPercent}%',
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
                label: '内存',
                value: '${data.memPercent}%',
                subLabel: data.memSubLabel,
                visual: _ProgressBar(
                  fraction: data.memPercent / 100.0,
                  gradient: palette.liveGradient,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: TermxSpacing.itemGap),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _MonitorCard(
                label: '磁盘',
                value: '${data.diskPercent}%',
                subLabel: data.diskSubLabel,
                visual: _ProgressBar(
                  fraction: data.diskPercent / 100.0,
                  gradient: palette.accentGradient,
                ),
              ),
            ),
            const SizedBox(width: TermxSpacing.itemGap),
            Expanded(
              child: _MonitorCard(
                label: '网络',
                value: '↓${formatRate(data.netDownMbps)}',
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
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.sheetGroup,
        borderRadius: TermxRadius.brLg,
        border: palette.cardBorder,
        boxShadow: palette.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 25,
            child: Row(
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
                const SizedBox(width: TermxSpacing.s1),
                Flexible(
                  child: Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TermxTypography.mono(
                      fontSize: compactValue
                          ? TermxTypography.bodySize
                          : TermxTypography.titleSize,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                      color: palette.ink,
                      tabular: true,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          visual,
          const SizedBox(height: 10),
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
    return SizedBox(
      height: 34,
      child: Center(
        child: Container(
          height: 7,
          decoration: BoxDecoration(
            color: palette.chipBg,
            borderRadius: TermxRadius.brPill,
          ),
          clipBehavior: Clip.antiAlias,
          child: Align(
            alignment: Alignment.centerLeft,
            child: AnimatedFractionallySizedBox(
              duration: const Duration(milliseconds: 400),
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
        ),
      ),
    );
  }
}

class _Sparkline extends StatelessWidget {
  const _Sparkline({
    required this.values,
    required this.maxValue,
    required this.color,
  });

  final List<double> values;
  final double maxValue;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 34,
    width: double.infinity,
    child: CustomPaint(
      painter: _SparklinePainter(
        values: values,
        maxValue: maxValue,
        color: color,
      ),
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
    if (values.isEmpty || size.width <= 0 || size.height <= 0) return;
    const pad = 3.0;
    final safeMax = maxValue <= 0 ? 1.0 : maxValue;
    final pts = <Offset>[];
    final denom = math.max(1, values.length - 1);
    for (var i = 0; i < values.length; i++) {
      final x = (i / denom) * size.width;
      final norm = (values[i].clamp(0, safeMax)) / safeMax;
      final y = size.height - pad - norm * (size.height - pad * 2);
      pts.add(Offset(x, y));
    }

    final linePath = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      linePath.lineTo(pts[i].dx, pts[i].dy);
    }

    final areaPath = Path.from(linePath)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(areaPath, Paint()..color = color.withValues(alpha: 0.14));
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
