import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import '../ssh_connection.dart';

/// Raw kernel counters captured on each SSH telemetry poll for delta calculation.
class _RawCounters {
  const _RawCounters({
    required this.at,
    required this.cpuTotal,
    required this.cpuIdle,
    required this.rxBytes,
    required this.txBytes,
  });

  final DateTime at;
  final int cpuTotal;
  final int cpuIdle;
  final int rxBytes;
  final int txBytes;
}

/// Pure-SSH server health snapshot displayed in the Glass Monitor Sheet.
class ServerTelemetry {
  const ServerTelemetry({
    required this.osName,
    required this.uptimeLabel,
    required this.loadAverage,
    required this.cpuPercent,
    required this.cpuHistory,
    required this.coresLabel,
    required this.memPercent,
    required this.memSubLabel,
    required this.diskPercent,
    required this.diskSubLabel,
    required this.netDownMbps,
    required this.netUpMbps,
    required this.netHistory,
    required this.netSubLabel,
    this.isHealthy = true,
  });

  final String osName;
  final String uptimeLabel;
  final String loadAverage;
  final int cpuPercent;
  final List<double> cpuHistory;
  final String coresLabel;
  final int memPercent;
  final String memSubLabel;
  final int diskPercent;
  final String diskSubLabel;
  final double netDownMbps;
  final double netUpMbps;
  final List<double> netHistory;
  final String netSubLabel;
  final bool isHealthy;
}

/// Lightweight pure-SSH telemetry probe (Linux `/proc` + `df` + `uname`).
const String serverMonitorProbeCommand = r'''
sh -c '
echo "===OS==="
(grep -m1 "^PRETTY_NAME=" /etc/os-release 2>/dev/null | cut -d= -f2- | tr -d "\"") || uname -sr
echo "===UPTIME==="
cat /proc/uptime 2>/dev/null || echo "0 0"
echo "===LOAD==="
cat /proc/loadavg 2>/dev/null || echo "0.00 0.00 0.00"
echo "===CPU==="
head -n 1 /proc/stat 2>/dev/null || echo "cpu 0 0 0 0"
echo "===CORES==="
nproc 2>/dev/null || grep -c ^processor /proc/cpuinfo 2>/dev/null || echo 1
echo "===TEMP==="
cat /sys/class/thermal/thermal_zone0/temp 2>/dev/null || echo ""
echo "===MEM==="
awk "/^MemTotal:|^MemAvailable:|^MemFree:|^Buffers:|^Cached:/ {print \$1,\$2}" /proc/meminfo 2>/dev/null || true
echo "===DISK==="
df -kP / 2>/dev/null | tail -n 1 || true
echo "===NET==="
awk "NR>2 && \$1 !~ /^lo:/ {gsub(/:/,\"\",\$1); print \$1,\$2,\$10}" /proc/net/dev 2>/dev/null || true
'
''';

/// Stateless parser for [serverMonitorProbeCommand] output, supporting delta CPU & network rates.
class ServerMonitorParser {
  _RawCounters? _previous;
  final List<double> _cpuHistory = [];
  final List<double> _netHistory = [];

  ServerTelemetry parse(
    String stdout, {
    int? rttMs,
    DateTime? now,
  }) {
    final timestamp = now ?? DateTime.now();
    final sections = _splitSections(stdout);

    final osRaw = (sections['OS'] ?? '').trim();
    final osName = osRaw.isEmpty ? 'Linux' : _shortenOsName(osRaw);

    final uptimeSeconds = _parseFirstDouble(sections['UPTIME'] ?? '');
    final uptimeLabel = formatUptime(uptimeSeconds);

    final loadParts = (sections['LOAD'] ?? '')
        .trim()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .toList();
    final loadAverage = loadParts.length >= 3
        ? '${loadParts[0]} ${loadParts[1]} ${loadParts[2]}'
        : '—';

    final (cpuTotal, cpuIdle) = _parseCpuLine(sections['CPU'] ?? '');
    final cores = int.tryParse((sections['CORES'] ?? '').trim()) ?? 1;
    final tempMilliC = int.tryParse((sections['TEMP'] ?? '').trim());
    final tempText =
        tempMilliC != null && tempMilliC > 1000 && tempMilliC < 130000
        ? ' · ${(tempMilliC / 1000).round()}°C'
        : '';
    final coresLabel = '$cores vCPU$tempText';

    final (memPercent, memSubLabel) = _parseMem(sections['MEM'] ?? '');
    final (diskPercent, diskSubLabel) = _parseDisk(sections['DISK'] ?? '');
    final (iface, rxBytes, txBytes) = _parseNet(sections['NET'] ?? '');

    int cpuPercent = 0;
    double netDownMbps = 0;
    double netUpMbps = 0;

    final prev = _previous;
    if (prev != null) {
      final totalDiff = cpuTotal - prev.cpuTotal;
      final idleDiff = cpuIdle - prev.cpuIdle;
      if (totalDiff > 0) {
        cpuPercent = (((totalDiff - idleDiff) * 100) / totalDiff)
            .round()
            .clamp(0, 100);
      }
      final elapsedSec =
          timestamp.difference(prev.at).inMilliseconds / 1000.0;
      if (elapsedSec > 0.1) {
        final rxDiff = math.max(0, rxBytes - prev.rxBytes);
        final txDiff = math.max(0, txBytes - prev.txBytes);
        netDownMbps = rxDiff / elapsedSec / (1024 * 1024);
        netUpMbps = txDiff / elapsedSec / (1024 * 1024);
      }
    } else if (loadParts.isNotEmpty) {
      // First sample before a delta window exists: approximate busy % from 1m load/cores.
      final load1 = double.tryParse(loadParts[0]) ?? 0;
      cpuPercent = ((load1 / math.max(1, cores)) * 100).round().clamp(1, 100);
    }

    _previous = _RawCounters(
      at: timestamp,
      cpuTotal: cpuTotal,
      cpuIdle: cpuIdle,
      rxBytes: rxBytes,
      txBytes: txBytes,
    );

    _cpuHistory.add(cpuPercent.toDouble());
    if (_cpuHistory.length > 16) _cpuHistory.removeAt(0);
    final totalNet = netDownMbps + netUpMbps;
    _netHistory.add(totalNet);
    if (_netHistory.length > 16) _netHistory.removeAt(0);

    final rttLabel = rttMs != null ? '${rttMs}ms RTT' : iface;
    final netSubLabel =
        '↑ ${formatRate(netUpMbps)} · ${iface.isNotEmpty && rttMs != null ? '$iface · $rttLabel' : rttLabel}';

    final healthy = cpuPercent < 90 && memPercent < 92 && diskPercent < 92;

    return ServerTelemetry(
      osName: osName,
      uptimeLabel: uptimeLabel,
      loadAverage: loadAverage,
      cpuPercent: cpuPercent,
      cpuHistory: _cpuHistory.length == 1
          ? [_cpuHistory.first, _cpuHistory.first]
          : List.unmodifiable(_cpuHistory),
      coresLabel: coresLabel,
      memPercent: memPercent,
      memSubLabel: memSubLabel,
      diskPercent: diskPercent,
      diskSubLabel: diskSubLabel,
      netDownMbps: netDownMbps,
      netUpMbps: netUpMbps,
      netHistory: _netHistory.length == 1
          ? [_netHistory.first, _netHistory.first]
          : List.unmodifiable(_netHistory),
      netSubLabel: netSubLabel,
      isHealthy: healthy,
    );
  }
}

/// Polls an authenticated [SshClientLease] for lightweight server health metrics.
class ServerMonitorService {
  ServerMonitorService(this.lease);

  final SshClientLease lease;
  final ServerMonitorParser _parser = ServerMonitorParser();

  Future<ServerTelemetry> fetchSample() async {
    if (!lease.isAlive) {
      throw StateError('SSH connection is closed');
    }
    int? rttMs;
    final sw = Stopwatch()..start();
    try {
      await lease.client.ping().timeout(const Duration(seconds: 2));
      sw.stop();
      rttMs = sw.elapsedMilliseconds;
    } catch (_) {
      rttMs = null;
    }

    final result = await lease.client
        .runWithResult(serverMonitorProbeCommand)
        .timeout(const Duration(seconds: 6));
    final stdout = utf8.decode(result.stdout, allowMalformed: true);
    return _parser.parse(stdout, rttMs: rttMs);
  }
}

Map<String, String> _splitSections(String raw) {
  final map = <String, StringBuffer>{};
  String? current;
  for (final line in const LineSplitter().convert(raw)) {
    final trimmed = line.trim();
    if (trimmed.startsWith('===') &&
        trimmed.endsWith('===') &&
        trimmed.length > 6) {
      current = trimmed.substring(3, trimmed.length - 3);
      map[current] = StringBuffer();
    } else if (current != null) {
      map[current]!.writeln(line);
    }
  }
  return {for (final e in map.entries) e.key: e.value.toString()};
}

String _shortenOsName(String raw) {
  final cleaned = raw.replaceAll(' GNU/Linux', '').replaceAll(' LTS', '').trim();
  if (cleaned.length <= 24) return cleaned;
  return cleaned.substring(0, 24).trim();
}

double _parseFirstDouble(String raw) {
  final first = raw.trim().split(RegExp(r'\s+')).firstOrNull ?? '';
  return double.tryParse(first) ?? 0;
}

String formatUptime(double seconds) {
  final totalMinutes = (seconds / 60).floor();
  if (totalMinutes <= 0) return '<1m';
  final days = totalMinutes ~/ (60 * 24);
  final hours = (totalMinutes % (60 * 24)) ~/ 60;
  final mins = totalMinutes % 60;
  if (days > 0) return '${days}d ${hours}h';
  if (hours > 0) return '${hours}h ${mins}m';
  return '${mins}m';
}

String formatRate(double mbPerSec) {
  if (mbPerSec < 0.05) return '0.0 MB/s';
  if (mbPerSec < 10) return '${mbPerSec.toStringAsFixed(1)} MB/s';
  return '${mbPerSec.round()} MB/s';
}

(int total, int idle) _parseCpuLine(String raw) {
  final parts = raw.trim().split(RegExp(r'\s+'));
  if (parts.length < 5) return (0, 0);
  final nums = [for (final p in parts.skip(1)) int.tryParse(p) ?? 0];
  final total = nums.fold<int>(0, (a, b) => a + b);
  final idle = (nums.length > 3 ? nums[3] : 0) + (nums.length > 4 ? nums[4] : 0);
  return (total, idle);
}

(int percent, String sub) _parseMem(String raw) {
  final values = <String, int>{};
  for (final line in const LineSplitter().convert(raw)) {
    final parts = line.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      final key = parts[0].replaceAll(':', '');
      final kb = int.tryParse(parts[1]);
      if (kb != null) values[key] = kb;
    }
  }
  final totalKb = values['MemTotal'] ?? 0;
  if (totalKb <= 0) return (0, '—');
  final availKb =
      values['MemAvailable'] ??
      ((values['MemFree'] ?? 0) +
          (values['Buffers'] ?? 0) +
          (values['Cached'] ?? 0));
  final usedKb = math.max(0, totalKb - availKb);
  final pct = ((usedKb * 100) / totalKb).round().clamp(0, 100);
  return (pct, '${_formatGb(usedKb)} / ${_formatGb(totalKb)}');
}

(int percent, String sub) _parseDisk(String raw) {
  final parts = raw.trim().split(RegExp(r'\s+'));
  if (parts.length < 5) return (0, '—');
  final device = parts[0].split('/').last;
  final totalKb = int.tryParse(parts[1]) ?? 0;
  final usedKb = int.tryParse(parts[2]) ?? 0;
  final pctStr = parts[4].replaceAll('%', '');
  final pct =
      int.tryParse(pctStr) ??
      (totalKb > 0 ? ((usedKb * 100) / totalKb).round().clamp(0, 100) : 0);
  return (pct, '${_formatGb(usedKb)} / ${_formatGb(totalKb)} · $device');
}

(String iface, int rxBytes, int txBytes) _parseNet(String raw) {
  String primaryIface = '';
  var maxTraffic = -1;
  var totalRx = 0;
  var totalTx = 0;
  for (final line in const LineSplitter().convert(raw)) {
    final parts = line.trim().split(RegExp(r'\s+'));
    if (parts.length < 3) continue;
    final name = parts[0];
    final rx = int.tryParse(parts[1]) ?? 0;
    final tx = int.tryParse(parts[2]) ?? 0;
    totalRx += rx;
    totalTx += tx;
    if (rx + tx > maxTraffic) {
      maxTraffic = rx + tx;
      primaryIface = name;
    }
  }
  return (primaryIface, totalRx, totalTx);
}

String _formatGb(int kib) {
  final gb = kib / (1024 * 1024);
  if (gb >= 100) return '${gb.round()} GB';
  if (gb >= 10) return '${gb.toStringAsFixed(1)} GB';
  return '${gb.toStringAsFixed(1)} GB';
}
