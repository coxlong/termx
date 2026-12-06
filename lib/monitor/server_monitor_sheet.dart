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
  bool _notConnected = false;
  bool _pollFailed = false;
  bool _loading = true;
  bool _polling = false;
  bool _scheduledDeltaPoll = false;
  Timer? _timer;
  Timer? _deltaTimer;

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
    if (_polling) return;
    final lease = widget.getLease();
    if (lease == null || !lease.isAlive) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _notConnected = true;
      });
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
    try {
      final sample = await _service!.fetchSample();
      if (!mounted || !identical(widget.getLease(), lease)) return;
      setState(() {
        _telemetry = sample;
        _notConnected = false;
        _pollFailed = false;
        _loading = false;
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
      setState(() {
        _loading = false;
        _pollFailed = true;
      });
    } finally {
      _polling = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _deltaTimer?.cancel();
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
        tone: _notConnected ? TermxDotTone.warn : TermxDotTone.live,
      ),
      title: widget.host.name,
      subtitle: widget.host.address,
      trailing: widget.initialTelemetry == null
          ? Tooltip(
              message: l10n.refresh,
              child: Material(
                color: palette.btnBg,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => unawaited(_poll()),
                  child: SizedBox(
                    width: TermxSizes.compactBtn,
                    height: TermxSizes.compactBtn,
                    child: Icon(
                      Icons.refresh_rounded,
                      size: TermxSizes.iconMd,
                      color: palette.ink2,
                    ),
                  ),
                ),
              ),
            )
          : null,
      child: _buildBody(palette, l10n, data),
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
          if (widget.onReconnect != null) ...[
            const SizedBox(height: TermxSpacing.stackGap),
            TermxPrimaryButton(
              label: l10n.reconnect,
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
        if (_notConnected || _pollFailed) ...[
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: TermxSpacing.s3,
              vertical: TermxSpacing.s2,
            ),
            decoration: BoxDecoration(
              color: palette.warnSoft,
              borderRadius: TermxRadius.brMd,
            ),
            child: Row(
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: TermxSizes.iconSm,
                  color: palette.warn,
                ),
                const SizedBox(width: TermxSpacing.s2),
                Expanded(
                  child: Text(
                    _notConnected
                        ? l10n.monitorNotConnected
                        : l10n.monitorRefreshFailed,
                    style: TermxTypography.caption(
                      palette.warn,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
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
          child: Row(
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
              Text.rich(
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
              ),
            ],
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
          SizedBox(
            height: TermxSpacing.s6,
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
                      color: palette.ink,
                      tabular: true,
                    ),
                  ),
                ),
              ],
            ),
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
          duration: TermxMotion.bar,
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
    height: TermxSizes.sparklineH,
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
