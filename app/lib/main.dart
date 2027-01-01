
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

const String kBaseUrl = 'https://nifty-banknifty-oi-bot.onrender.com';
// Render Environment मधील पूर्ण API_SECRET_KEY इथे टाका (उदा. 56e46365a3fac4be98fe48060da752020...)
const String kApiKey = '56e46365a3fac4be98fe48060da752020aa442671081cfca';

void main() {
  runApp(const OiTrackerApp());
}

class OiTrackerApp extends StatelessWidget {
  const OiTrackerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'OI Tracker',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      home: const OiHomeScreen(),
    );
  }
}

class OiHomeScreen extends StatefulWidget {
  const OiHomeScreen({super.key});

  @override
  State<OiHomeScreen> createState() => _OiHomeScreenState();
}

class _OiHomeScreenState extends State<OiHomeScreen> {
  String selectedSymbol = 'NIFTY';
  bool isLoading = false;
  bool isRefreshing = false;
  String? errorMessage;
  Map<String, dynamic>? chainData;

  Map<String, String> get _headers => {
        'accept': 'application/json',
        'x-api-key': kApiKey,
      };

  @override
  void initState() {
    super.initState();
    fetchChain();
  }

  Future<void> fetchChain() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    final uri = Uri.parse(
      '$kBaseUrl/api/chain?symbol=$selectedSymbol&expiry=AUTO',
    );

    try {
      final res = await http.get(uri, headers: _headers);
      if (res.statusCode == 200) {
        setState(() {
          chainData = jsonDecode(res.body) as Map<String, dynamic>;
        });
      } else {
        setState(() {
          errorMessage = 'HTTP ${res.statusCode}: ${res.body}';
        });
      }
    } catch (e) {
      setState(() {
        errorMessage = 'नेटवर्क एरर: $e';
      });
    } finally {
      if (mounted) {
        setState(() => isLoading = false);
      }
    }
  }

  Future<void> refreshAndFetch() async {
    setState(() {
      isRefreshing = true;
      errorMessage = null;
    });

    final uri = Uri.parse(
      '$kBaseUrl/api/refresh?symbol=$selectedSymbol&expiry=AUTO',
    );

    try {
      final res = await http.post(uri, headers: _headers);
      if (res.statusCode == 200) {
        await fetchChain();
      } else {
        setState(() {
          errorMessage = 'Refresh HTTP ${res.statusCode}: ${res.body}';
        });
      }
    } catch (e) {
      setState(() {
        errorMessage = 'रिफ्रेश एरर: $e';
      });
    } finally {
      if (mounted) {
        setState(() => isRefreshing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final strikes = (chainData?['strikes'] as List?) ?? const [];

    return Scaffold(
      appBar: AppBar(
        title: Text('$selectedSymbol OI Chain'),
        actions: [
          IconButton(
            onPressed: isRefreshing ? null : refreshAndFetch,
            icon: isRefreshing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
            tooltip: 'Refresh from Fyers',
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'NIFTY', label: Text('NIFTY')),
                ButtonSegment(value: 'BANKNIFTY', label: Text('BANKNIFTY')),
              ],
              selected: {selectedSymbol},
              onSelectionChanged: (val) {
                setState(() => selectedSymbol = val.first);
                fetchChain();
              },
            ),
          ),
          if (isLoading)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else if (errorMessage != null)
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    errorMessage!,
                    style: const TextStyle(color: Colors.redAccent),
                  ),
                ),
              ),
            )
          else if (chainData != null) ...[
            _SummaryCard(data: chainData!),
            Expanded(
              child: ListView.builder(
                itemCount: strikes.length,
                itemBuilder: (context, index) {
                  final row = strikes[index] as Map<String, dynamic>;
                  return ListTile(
                    dense: true,
                    title: Text('Strike: ${row['strike']}'),
                    subtitle: Text(
                      'CE OI: ${row['ce_oi']}  |  PE OI: ${row['pe_oi']}',
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final Map<String, dynamic> data;
  const _SummaryCard({required this.data});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Wrap(
          spacing: 16,
          runSpacing: 8,
          children: [
            Text('Spot: ${data['spot']}'),
            Text('Balance: ${data['balance_strike']}'),
            Text('Total OI: ${data['total_oi']}'),
            Text('Total Vol: ${data['total_vol']}'),
            Text('Source: ${data['source']}'),
          ],
        ),
      ),
    );
  }
}
