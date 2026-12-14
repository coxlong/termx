import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import '../ssh_connection.dart';

class _RawCounters {
  const _RawCounters({
    required this.at,
    required this.clockMs,
    required this.cpuTotal,
    required this.hasCpuStat,
    required this.cpuIdle,
    required this.rxBytes,
    required this.txBytes,
  });

  final DateTime at;
  final int clockMs;
  final int cpuTotal;
  final bool hasCpuStat;
  final int cpuIdle;
  final int rxBytes;
  final int txBytes;
}

/// Server health snapshot, including recent one-minute load readings.
class ServerTelemetry {
  const ServerTelemetry({
    required this.osName,
    required this.uptimeLabel,
    required this.loadAverage,
    this.loadHistory = const [],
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
    this.hasCpu = true,
    this.hasMem = true,
    this.hasDisk = true,
    this.hasNet = true,
  });

  final String osName;
  final String uptimeLabel;
  final String loadAverage;
  final List<double> loadHistory;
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
  final bool hasCpu;
  final bool hasMem;
  final bool hasDisk;
  final bool hasNet;
}

/// Lightweight pure-SSH telemetry probe (single-line POSIX `sh -c`, safe under
/// `sh`/`bash`/`zsh`/`fish`/`csh`/`tcsh`, with Linux `/proc` + macOS `sysctl` fallbacks).
const String serverMonitorProbeCommand =
    r'''sh -c 'echo ===OS===; os=$(grep -m1 "^PRETTY_NAME=" /etc/os-release 2>/dev/null | cut -d= -f2-); if [ -n "$os" ]; then echo "$os"; else uname -sr 2>/dev/null; fi; echo ===UPTIME===; if [ -r /proc/uptime ]; then cat /proc/uptime; elif command -v sysctl >/dev/null 2>&1; then boot=$(sysctl -n kern.boottime 2>/dev/null | sed -n "s/.*sec = \([0-9]*\).*/\1/p"); now=$(date +%s); [ -n "$boot" ] && echo "$((now - boot)) 0"; fi; echo ===LOAD===; if [ -r /proc/loadavg ]; then cat /proc/loadavg; elif command -v sysctl >/dev/null 2>&1; then sysctl -n vm.loadavg 2>/dev/null | tr -d "{}"; fi; echo ===CPU===; if [ -r /proc/stat ]; then head -n 1 /proc/stat; fi; echo ===CORES===; nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || grep -c ^processor /proc/cpuinfo 2>/dev/null || true; echo ===TEMP===; cat /sys/class/thermal/thermal_zone0/temp 2>/dev/null || true; echo ===MEM===; if [ -r /proc/meminfo ]; then awk "/^MemTotal:|^MemAvailable:|^MemFree:|^Buffers:|^Cached:/ {print \$1,\$2}" /proc/meminfo; elif command -v sysctl >/dev/null 2>&1 && command -v vm_stat >/dev/null 2>&1; then tot=$(sysctl -n hw.memsize 2>/dev/null); ps=$(pagesize 2>/dev/null || echo 4096); [ -n "$tot" ] && echo "MemTotal: $((tot / 1024))"; vm_stat 2>/dev/null | awk -v p="$ps" "/Pages free:|Pages inactive:|Pages speculative:/ {gsub(/\./,\"\",\$NF); s+=\$NF} END {if (s>0) printf \"MemAvailable: %.0f\n\", s*p/1024}"; fi; echo ===DISK===; df -kP / 2>/dev/null | tail -n 1 || true; echo ===NET===; if [ -r /proc/net/dev ]; then awk "NR>2 { if (\$1 == \"lo:\") next; gsub(/:/,\"\",\$1); print \$1,\$2,\$10 }" /proc/net/dev; fi' ''';

/// Parser for [serverMonitorProbeCommand] output with delta CPU & network rates.
class ServerMonitorParser {
  final Stopwatch _clock = Stopwatch()..start();
  _RawCounters? _previous;
  final List<double> _loadHistory = [];
  final List<double> _cpuHistory = [];
  final List<double> _netHistory = [];

  ServerTelemetry parse(String stdout, {int? rttMs, DateTime? now}) {
    final timestamp = now ?? DateTime.now();
    final clockMs = _clock.elapsedMilliseconds;
    final sections = _splitSections(stdout);

    final osRaw = (sections['OS'] ?? '').trim();
    final osName = osRaw.isEmpty ? 'Unix' : _shortenOsName(osRaw);

    final uptimeSeconds = _parseOptionalDouble(sections['UPTIME'] ?? '');
    final uptimeLabel = uptimeSeconds != null
        ? formatUptime(uptimeSeconds)
        : '—';

    final loadParts = (sections['LOAD'] ?? '')
        .trim()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .toList();
    final loadAverage = loadParts.length >= 3
        ? '${loadParts[0]} ${loadParts[1]} ${loadParts[2]}'
        : '—';

    final load = loadParts.length < 3 ? null : double.tryParse(loadParts.first);
    if (load != null && load.isFinite && load >= 0) {
      _loadHistory.add(load);
      if (_loadHistory.length > 60) _loadHistory.removeAt(0);
    } else {
      _loadHistory.clear();
    }

    final (cpuTotal, cpuIdle, hasCpuStat) = _parseCpuLine(
      sections['CPU'] ?? '',
    );
    final cores = int.tryParse((sections['CORES'] ?? '').trim());
    final tempMilliC = int.tryParse((sections['TEMP'] ?? '').trim());
    final tempText =
        tempMilliC != null && tempMilliC > 1000 && tempMilliC < 130000
        ? ' · ${(tempMilliC / 1000).round()}°C'
        : '';
    final coresLabel = cores != null ? '$cores vCPU$tempText' : '—';

    final (memPercent, memSubLabel, hasMem) = _parseMem(sections['MEM'] ?? '');
    final (diskPercent, diskSubLabel, hasDisk) = _parseDisk(
      sections['DISK'] ?? '',
    );
    final (iface, rxBytes, txBytes, hasNet) = _parseNet(sections['NET'] ?? '');

    var cpuPercent = 0;
    var hasCpu = false;
    var hasNetRate = false;
    var netDownMbps = 0.0;
    var netUpMbps = 0.0;

    final prev = _previous;
    if (prev != null) {
      if (hasCpuStat && prev.hasCpuStat) {
        final totalDiff = cpuTotal - prev.cpuTotal;
        final idleDiff = cpuIdle - prev.cpuIdle;
        if (totalDiff > 0) {
          final clampedIdle = idleDiff.clamp(0, totalDiff);
          cpuPercent = (((totalDiff - clampedIdle) * 100) / totalDiff)
              .round()
              .clamp(0, 100);
          hasCpu = true;
        }
      }
      final elapsedSec = now != null
          ? timestamp.difference(prev.at).inMilliseconds / 1000.0
          : (clockMs - prev.clockMs) / 1000.0;
      if (hasNet && elapsedSec > 0.1) {
        final rxDiff = math.max(0, rxBytes - prev.rxBytes);
        final txDiff = math.max(0, txBytes - prev.txBytes);
        netDownMbps = rxDiff / elapsedSec / (1024 * 1024);
        netUpMbps = txDiff / elapsedSec / (1024 * 1024);
        hasNetRate = true;
      }
    }

    _previous = _RawCounters(
      at: timestamp,
      clockMs: clockMs,
      cpuTotal: cpuTotal,
      hasCpuStat: hasCpuStat,
      cpuIdle: cpuIdle,
      rxBytes: rxBytes,
      txBytes: txBytes,
    );

    if (hasCpu) {
      _cpuHistory.add(cpuPercent.toDouble());
      if (_cpuHistory.length > 16) _cpuHistory.removeAt(0);
    }
    if (hasNetRate) {
      _netHistory.add(netDownMbps + netUpMbps);
      if (_netHistory.length > 16) _netHistory.removeAt(0);
    }

    final rttLabel = rttMs != null ? '${rttMs}ms RTT' : '';
    final netParts = <String>[
      if (hasNetRate) '↑ ${formatRate(netUpMbps)}',
      if (iface.isNotEmpty) iface,
      if (rttLabel.isNotEmpty) rttLabel,
    ];
    final netSubLabel = netParts.isEmpty ? '—' : netParts.join(' · ');

    return ServerTelemetry(
      osName: osName,
      uptimeLabel: uptimeLabel,
      loadAverage: loadAverage,
      loadHistory: List.unmodifiable(_loadHistory),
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
      hasCpu: hasCpu,
      hasMem: hasMem,
      hasDisk: hasDisk,
      hasNet: hasNetRate,
    );
  }
}

/// Polls an authenticated [SshClientLease] for lightweight server health metrics.
class ServerMonitorService {
  ServerMonitorService(this.lease);

  final SshClientLease lease;
  final ServerMonitorParser _parser = ServerMonitorParser();
  SshCommand? _probe;
  bool _closed = false;

  void close() {
    _closed = true;
    _probe?.close();
  }

  Future<ServerTelemetry> fetchSample() async {
    if (_closed || !lease.isAlive) throw StateError('SSH connection is closed');
    int? rttMs;
    final sw = Stopwatch()..start();
    try {
      await lease.client.ping().timeout(const Duration(seconds: 2));
      sw.stop();
      rttMs = sw.elapsedMilliseconds;
    } catch (_) {
      rttMs = null;
    }

    if (_closed) throw StateError('Server monitor closed');
    final probe = SshCommand(lease.client, serverMonitorProbeCommand);
    _probe = probe;
    try {
      final result = await probe.run(timeout: const Duration(seconds: 6));
      if (result.exitCode != 0 || result.exitSignal != null) {
        throw StateError('Server monitor probe failed');
      }
      final stdout = utf8.decode(result.stdout, allowMalformed: true);
      return _parser.parse(stdout, rttMs: rttMs);
    } finally {
      _probe = null;
    }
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
  final cleaned = raw
      .replaceAll('"', '')
      .replaceAll("'", '')
      .replaceAll(' GNU/Linux', '')
      .replaceAll(' LTS', '')
      .trim();
  if (cleaned.length <= 24) return cleaned;
  return cleaned.substring(0, 24).trim();
}

double? _parseOptionalDouble(String raw) {
  final first = raw.trim().split(RegExp(r'\s+')).firstOrNull ?? '';
  if (first.isEmpty) return null;
  final value = double.tryParse(first);
  return value != null && value.isFinite && value >= 0 ? value : null;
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

(int total, int idle, bool valid) _parseCpuLine(String raw) {
  final parts = raw.trim().split(RegExp(r'\s+'));
  if (parts.length < 5) return (0, 0, false);
  final nums = [for (final p in parts.skip(1)) int.tryParse(p) ?? 0];
  final total = nums.fold<int>(0, (a, b) => a + b);
  if (total <= 0) return (0, 0, false);
  final idle =
      (nums.length > 3 ? nums[3] : 0) + (nums.length > 4 ? nums[4] : 0);
  return (total, idle, true);
}

(int percent, String sub, bool valid) _parseMem(String raw) {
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
  if (totalKb <= 0) return (0, '—', false);
  final availKb =
      values['MemAvailable'] ??
      ((values['MemFree'] ?? 0) +
          (values['Buffers'] ?? 0) +
          (values['Cached'] ?? 0));
  final usedKb = math.max(0, totalKb - availKb);
  final pct = ((usedKb * 100) / totalKb).round().clamp(0, 100);
  return (pct, '${_formatGb(usedKb)} / ${_formatGb(totalKb)}', true);
}

(int percent, String sub, bool valid) _parseDisk(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty || trimmed.startsWith('Filesystem')) {
    return (0, '—', false);
  }
  final parts = trimmed.split(RegExp(r'\s+'));
  var pctIdx = -1;
  int? parsedPct;
  for (var i = parts.length - 1; i >= 3; i--) {
    final token = parts[i];
    if (!token.endsWith('%')) continue;
    final val = int.tryParse(token.substring(0, token.length - 1));
    if (val != null) {
      pctIdx = i;
      parsedPct = val;
      break;
    }
  }
  if (pctIdx < 3) return (0, '—', false);
  final totalKb = int.tryParse(parts[pctIdx - 3]);
  final usedKb = int.tryParse(parts[pctIdx - 2]);
  final availKb = int.tryParse(parts[pctIdx - 1]);
  if (totalKb == null ||
      totalKb <= 0 ||
      usedKb == null ||
      usedKb < 0 ||
      availKb == null ||
      availKb < 0) {
    return (0, '—', false);
  }
  final device = parts.sublist(0, pctIdx - 3).join(' ').split('/').last;
  final pct = (parsedPct ?? ((usedKb * 100) / totalKb).round()).clamp(0, 100);
  final label = device.isEmpty
      ? '${_formatGb(usedKb)} / ${_formatGb(totalKb)}'
      : '${_formatGb(usedKb)} / ${_formatGb(totalKb)} · $device';
  return (pct, label, true);
}

bool _isVirtualInterface(String name) =>
    name.startsWith('veth') ||
    name.startsWith('docker') ||
    name.startsWith('br-') ||
    name.startsWith('virbr') ||
    name.startsWith('cni') ||
    name.startsWith('flannel') ||
    name.startsWith('cali') ||
    name.startsWith('podman') ||
    name.startsWith('kube-ipvs') ||
    name.startsWith('tun') ||
    name.startsWith('tap');

(String iface, int rxBytes, int txBytes, bool valid) _parseNet(String raw) {
  final entries = <({String name, int rx, int tx, bool virtual})>[];
  for (final line in const LineSplitter().convert(raw)) {
    final parts = line.trim().split(RegExp(r'\s+'));
    if (parts.length < 3) continue;
    final name = parts[0];
    if (name == 'lo') continue;
    final rx = int.tryParse(parts[1]);
    final tx = int.tryParse(parts[2]);
    if (rx == null || tx == null) continue;
    entries.add((
      name: name,
      rx: rx,
      tx: tx,
      virtual: _isVirtualInterface(name),
    ));
  }
  if (entries.isEmpty) return ('', 0, 0, false);

  final physical = entries.where((e) => !e.virtual).toList();
  final selected = physical.isNotEmpty ? physical : entries;

  var primaryIface = '';
  var maxTraffic = -1;
  var totalRx = 0;
  var totalTx = 0;
  for (final e in selected) {
    totalRx += e.rx;
    totalTx += e.tx;
    if (e.rx + e.tx > maxTraffic) {
      maxTraffic = e.rx + e.tx;
      primaryIface = e.name;
    }
  }
  return (primaryIface, totalRx, totalTx, true);
}

String _formatGb(int kib) {
  final gb = kib / (1024 * 1024);
  if (gb >= 100) return '${gb.round()} GB';
  return '${gb.toStringAsFixed(1)} GB';
}
