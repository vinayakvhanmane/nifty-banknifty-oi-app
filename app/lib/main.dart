import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:fl_chart/fl_chart.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runZonedGuarded(() => runApp(const Index32App()), (_, __) {});
}

double _d(dynamic v, [double f = 0.0]) =>
    v is num ? v.toDouble() : double.tryParse(v?.toString() ?? '') ?? f;

Map<String, dynamic> _m(dynamic v) =>
    v is Map<String, dynamic> ? v : (v is Map ? v.map((k, val) => MapEntry(k.toString(), val)) : {});

class Index32App extends StatelessWidget {
  const Index32App({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NIFTY / BANKNIFTY 32-Strike OI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0D1117),
        cardColor: const Color(0xFF14181E),
      ),
      home: const Index32Dashboard(),
    );
  }
}

class Index32Dashboard extends StatefulWidget {
  const Index32Dashboard({super.key});
  @override
  State<Index32Dashboard> createState() => _Index32DashboardState();
}

class _Index32DashboardState extends State<Index32Dashboard> {
  static const String baseUrl = 'https://nifty-banknifty-oi-bot.onrender.com';
  static const String apiKey = 'YOUR_API_SECRET_KEY';

  String _symbol = 'NIFTY';
  String _expiry = 'AUTO';
  String? _session;
  bool _loading = false;
  int _errCount = 0;
  String? _errMsg;
  Timer? _timer;

  Map<String, dynamic> _data = {};
  List<dynamic> _rows = [];
  List<String> _expiries = ['AUTO'];
  List<String> _sessions = [];

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (apiKey.isNotEmpty && apiKey != 'YOUR_API_SECRET_KEY') 'x-api-key': apiKey,
      };

  @override
  void initState() {
    super.initState();
    _fetch();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _fetch(silent: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refreshNow() async {
    setState(() {
      _loading = true;
      _errCount = 0;
    });
    try {
      await http
          .post(Uri.parse('$baseUrl/api/refresh?symbol=$_symbol&expiry=$_expiry'), headers: _headers)
          .timeout(const Duration(seconds: 25));
    } catch (_) {}
    await _fetch();
  }

  Future<void> _fetch({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);
    final q = <String, String>{'symbol': _symbol};
    if (_expiry != 'AUTO') q['expiry_code'] = _expiry;
    if (_session != null && _session!.isNotEmpty) q['session_filter'] = _session!;

    try {
      final res = await http.get(Uri.parse('$baseUrl/api/dashboard').replace(queryParameters: q), headers: _headers).timeout(const Duration(seconds: 40));
      if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
      final decoded = _m(jsonDecode(res.body));
      if (!mounted) return;

      final exps = ((decoded['available_expiries'] as List?) ?? []).map((e) => e.toString()).where((e) => e.isNotEmpty).toSet().toList();
      if (!exps.contains('AUTO')) exps.add('AUTO');
      final sess = ((decoded['available_oi_sessions'] as List?) ?? []).map((e) => e.toString()).where((e) => e.isNotEmpty).toList();

      setState(() {
        _data = decoded;
        _rows = (decoded['rows'] as List?) ?? [];
        _expiries = exps;
        _sessions = sess;
        _session ??= decoded['session_id']?.toString();
        _errCount = 0;
        _errMsg = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errCount += 1;
        if (_errCount >= 3) _errMsg = 'Failed to update: $e';
        _loading = false;
      });
    }
  }

  String _compact(double v) {
    final a = v.abs();
    if (a >= 1000000) return '${(v / 1000000).toStringAsFixed(2)}M';
    if (a >= 1000) return '${(v / 1000).toStringAsFixed(1)}K';
    return v.toStringAsFixed(0);
  }

  @override
  Widget build(BuildContext context) {
    final latest = _m(_data['latest']);
    final spot = _d(latest['spot']);
    final vwap = _d(latest['vwap']);
    final anc = _d(_data['anchor_spot']);
    final pe0 = _d(latest['pe_oi_chg_0']);
    final ce0 = _d(latest['ce_oi_chg_0']);
    final signal = (latest['signal_state'] ?? 'WAIT').toString();
    final isBull = signal == 'BULLISH';

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D1117),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$_symbol 32-Strike Live OI', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            Text(
              'Session: ${_session ?? "-"} • Anchor (09:25): ${anc > 0 ? anc.toStringAsFixed(0) : "Pending"}',
              style: const TextStyle(fontSize: 11, color: Colors.white60),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _loading ? null : _refreshNow,
            icon: _loading ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.refresh, color: Colors.greenAccent),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refreshNow,
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'NIFTY', label: Text('NIFTY')),
                ButtonSegment(value: 'BANKNIFTY', label: Text('BANKNIFTY')),
              ],
              selected: {_symbol},
              onSelectionChanged: (s) {
                setState(() {
                  _symbol = s.first;
                  _expiry = 'AUTO';
                  _session = null;
                  _rows = [];
                });
                _fetch();
              },
            ),
            if (_errMsg != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Colors.red.shade900.withOpacity(0.85), borderRadius: BorderRadius.circular(10)),
                child: Text(_errMsg!, style: const TextStyle(fontSize: 12)),
              ),
            ],
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: const Color(0xFF14181E), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white12)),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('SPOT / VWAP', style: TextStyle(color: Colors.white54, fontSize: 11)),
                      Text(spot.toStringAsFixed(2), style: const TextStyle(color: Colors.amber, fontSize: 24, fontWeight: FontWeight.bold)),
                      Text('VWAP: ${vwap.toStringAsFixed(2)}', style: const TextStyle(color: Colors.cyanAccent, fontSize: 12)),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(signal, style: TextStyle(color: isBull ? Colors.greenAccent : Colors.redAccent, fontWeight: FontWeight.bold)),
                      Text('PE Δ0: ${_compact(pe0)}', style: const TextStyle(color: Colors.greenAccent, fontSize: 12)),
                      Text('CE Δ0: ${_compact(ce0)}', style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: _dd('Expiry', _expiry, _expiries, (v) { if (v != null) { setState(() => _expiry = v); _fetch(); } })),
                if (_sessions.isNotEmpty) ...[
                  const SizedBox(width: 10),
                  Expanded(child: _dd('Session', _session ?? _sessions.first, _sessions, (v) { if (v != null) { setState(() => _session = v); _fetch(); } })),
                ],
              ],
            ),
            const SizedBox(height: 12),
            if (_rows.length < 2)
              const SizedBox(height: 180, child: Center(child: Text('09:25 नंतर डेटा जमा होत आहे...', style: TextStyle(color: Colors.white70))))
            else ...[
              _chart('32-Strike Cumulative OI Δ (0-Base)', 'PE Δ OI', Colors.greenAccent, 'CE Δ OI', Colors.redAccent, 'pe_oi_chg_0', 'ce_oi_chg_0', zero: true),
              const SizedBox(height: 12),
              _chart('$_symbol Spot vs VWAP', 'Spot', Colors.amber, 'VWAP', Colors.cyanAccent, 'spot', 'vwap', price: true),
              const SizedBox(height: 12),
              _chart('32-Strike Cumulative Volume Δ (0-Base)', 'PE Δ Vol', Colors.greenAccent, 'CE Δ Vol', Colors.redAccent, 'pe_vol_chg_0', 'ce_vol_chg_0', zero: true),
              const SizedBox(height: 12),
              _chart('32-Strike Cumulative Premium Δ (0-Base)', 'PE Δ Prem', Colors.greenAccent, 'CE Δ Prem', Colors.redAccent, 'pe_prem_chg_0', 'ce_prem_chg_0', zero: true),
              const SizedBox(height: 12),
              _chart('32-Strike Cumulative Δ IV (0-Base)', 'PE Δ IV', Colors.greenAccent, 'CE Δ IV', Colors.redAccent, 'pe_iv_chg_0', 'ce_iv_chg_0', zero: true, suffix: '%'),
              const SizedBox(height: 12),
              _chart('Above Anchor (16) OI Δ (0-Base)', 'Above PE OI', Colors.greenAccent, 'Above CE OI', Colors.redAccent, 'above_pe_oi_0', 'above_ce_oi_0', zero: true),
              const SizedBox(height: 12),
              _chart('Above Anchor (16) Volume Δ (0-Base)', 'Above PE Vol', Colors.greenAccent, 'Above CE Vol', Colors.redAccent, 'above_pe_vol_0', 'above_ce_vol_0', zero: true),
              const SizedBox(height: 12),
              _chart('Below Anchor (16) OI Δ (0-Base)', 'Below PE OI', Colors.greenAccent, 'Below CE OI', Colors.redAccent, 'below_pe_oi_0', 'below_ce_oi_0', zero: true),
              const SizedBox(height: 12),
              _chart('Below Anchor (16) Volume Δ (0-Base)', 'Below PE Vol', Colors.greenAccent, 'Below CE Vol', Colors.redAccent, 'below_pe_vol_0', 'below_ce_vol_0', zero: true),
            ],
          ],
        ),
      ),
    );
  }

  Widget _dd(String label, String val, List<String> items, ValueChanged<String?> onChanged) {
    final safe = items.contains(val) ? val : items.first;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(color: const Color(0xFF14181E), borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white12)),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: safe,
          isExpanded: true,
          dropdownColor: const Color(0xFF1A2029),
          items: items.map((e) => DropdownMenuItem(value: e, child: Text('$label: $e', style: const TextStyle(fontSize: 12)))).toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _chart(String title, String l1, Color c1, String l2, Color c2, String k1, String k2, {bool price = false, bool zero = false, String suffix = ''}) {
    final s1 = <FlSpot>[];
    final s2 = <FlSpot>[];
    double minY = zero ? 0 : double.infinity;
    double maxY = zero ? 0 : -double.infinity;

    for (int i = 0; i < _rows.length; i++) {
      final r = _m(_rows[i]);
      final v1 = _d(r[k1]);
      final v2 = _d(r[k2]);
      s1.add(FlSpot(i.toDouble(), v1));
      s2.add(FlSpot(i.toDouble(), v2));
      if (v1 < minY) minY = v1;
      if (v2 < minY) minY = v2;
      if (v1 > maxY) maxY = v1;
      if (v2 > maxY) maxY = v2;
    }
    final pad = (maxY - minY) == 0 ? 10.0 : (maxY - minY) * 0.12;
    minY -= pad;
    maxY += pad;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: const Color(0xFF14181E), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Row(children: [_dot(l1, c1), const SizedBox(width: 14), _dot(l2, c2)]),
          const SizedBox(height: 12),
          SizedBox(
            height: 205,
            child: LineChart(
              LineChartData(
                minY: minY,
                maxY: maxY,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (v) => FlLine(
                    color: (zero && v.abs() < 0.0001) ? Colors.white38 : Colors.white10,
                    strokeWidth: (zero && v.abs() < 0.0001) ? 1.2 : 1,
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 56,
                      getTitlesWidget: (v, _) => Text('${price ? v.toStringAsFixed(0) : _compact(v)}$suffix', style: const TextStyle(color: Colors.white54, fontSize: 10)),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: (_rows.length / 4).clamp(1, double.infinity),
                      getTitlesWidget: (v, _) {
                        final i = v.toInt();
                        if (i < 0 || i >= _rows.length) return const SizedBox.shrink();
                        final ts = _m(_rows[i])['ts_minute'].toString();
                        final t = ts.contains(' ') ? ts.split(' ').last : ts;
                        return Padding(padding: const EdgeInsets.only(top: 6), child: Text(t, style: const TextStyle(color: Colors.white54, fontSize: 10)));
                      },
                    ),
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(spots: s1, isCurved: true, color: c1, barWidth: 2.2, dotData: const FlDotData(show: false)),
                  LineChartBarData(spots: s2, isCurved: true, color: c2, barWidth: 2.2, dotData: const FlDotData(show: false)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dot(String label, Color c) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 9, height: 9, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
        ],
      );
}
