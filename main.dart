import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:candlesticks/candlesticks.dart';
import 'package:path_provider/path_provider.dart';
import 'package:csv/csv.dart';
import 'package:share/share.dart';

void main() {
  runApp(TradingGameApp());
}

class TradingGameApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Day Trading Game v3',
      theme: ThemeData(primarySwatch: Colors.indigo),
      home: HomeScreen(),
    );
  }
}

class HomeScreen extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Day Trading Game - v3 (Live-like Market)')),
      body: Padding(
        padding: EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ElevatedButton(
              child: Text('Simulator (Advanced Candles)'),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AdvancedSimulator())),
            ),
            ElevatedButton(
              child: Text('Risk/Reward Visualizer'),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => RiskRewardScreen())),
            ),
            ElevatedButton(
              child: Text('Weekly Report & Analytics'),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => WeeklyReportScreen())),
            ),
          ],
        ),
      ),
    );
  }
}

// -----------------------
// Advanced Simulator Screen
// -----------------------
class AdvancedSimulator extends StatefulWidget {
  @override
  _AdvancedSimulatorState createState() => _AdvancedSimulatorState();
}

class _AdvancedSimulatorState extends State<AdvancedSimulator> {
  List<Candle> candles = [];
  bool loading = true;
  int playIndex = 0;
  Timer? _playTimer;
  bool isPlaying = false;

  // Trade state
  double account = 10000.0;
  bool inPosition = false;
  bool positionLong = true;
  double entryPrice = 0.0;
  double stopPrice = 0.0;
  double targetPrice = 0.0;
  int positionSize = 0;
  List<Map<String, dynamic>> trades = [];

  @override
  void initState() {
    super.initState();
    _loadCandles();
  }

  Future<void> _loadCandles() async {
    final data = await rootBundle.loadString('assets/sample_candles.csv');
    final lines = const LineSplitter().convert(data);
    final rows = lines.skip(1).map((l) => l.split(',')).toList();
    candles = rows.map((r) => Candle(
      date: DateTime.now(), // placeholder dates for chart; real app should parse actual timestamps
      open: double.parse(r[1]),
      high: double.parse(r[2]),
      low: double.parse(r[3]),
      close: double.parse(r[4]),
      volume: double.parse(r[5]),
    )).toList();
    setState(() {
      loading = false;
      playIndex = 0;
    });
  }

  // Play controls
  void _play() {
    if (isPlaying) return;
    isPlaying = true;
    _playTimer = Timer.periodic(Duration(milliseconds: 700), (_) {
      setState(() {
        if (playIndex < candles.length - 1) {
          playIndex++;
        } else {
          _pause();
        }
      });
    });
  }

  void _pause() {
    _playTimer?.cancel();
    _playTimer = null;
    isPlaying = false;
  }

  void _rewind() {
    setState(() {
      playIndex = (playIndex - 10).clamp(0, candles.length - 1);
    });
  }

  void _fastForward() {
    setState(() {
      playIndex = (playIndex + 10).clamp(0, candles.length - 1);
    });
  }

  // Orders
  void _enterPosition({required bool long}) {
    if (inPosition) return;
    final price = candles[playIndex].close;
    setState(() {
      inPosition = true;
      positionLong = long;
      entryPrice = price;
      // default position size based on risk: risk 1% of account
      double riskPerTrade = account * 0.01;
      double defaultStop = long ? price - (price * 0.005) : price + (price * 0.005); // 0.5% stop for demo
      stopPrice = defaultStop;
      positionSize = (riskPerTrade / (price - stopPrice).abs()).round();
      targetPrice = long ? price + (price * 0.01) : price - (price * 0.01); // 1% target
    });
  }

  void _exitPosition({double? exitAt}) {
    if (!inPosition) return;
    final exitPrice = exitAt ?? candles[playIndex].close;
    double pnl = 0.0;
    if (positionLong) {
      pnl = (exitPrice - entryPrice) * positionSize;
    } else {
      pnl = (entryPrice - exitPrice) * positionSize;
    }
    setState(() {
      account += pnl;
      trades.add({
        'entry': entryPrice,
        'exit': exitPrice,
        'size': positionSize,
        'pnl': pnl,
        'long': positionLong,
        'time_index': playIndex
      });
      inPosition = false;
    });
    _saveTrades();
  }

  // Stop / limit simulation check on each tick
  void _checkStops() {
    if (!inPosition) return;
    final current = candles[playIndex].close;
    // stop
    if (positionLong && current <= stopPrice) {
      _exitPosition(exitAt: stopPrice);
    } else if (!positionLong && current >= stopPrice) {
      _exitPosition(exitAt: stopPrice);
    }
    // target
    if (positionLong && current >= targetPrice) {
      _exitPosition(exitAt: targetPrice);
    } else if (!positionLong && current <= targetPrice) {
      _exitPosition(exitAt: targetPrice);
    }
  }

  Future<void> _saveTrades() async {
    final prefs = await SharedPreferences.getInstance();
    prefs.setString('trades_v3', jsonEncode(trades));
  }

  Future<void> _loadTrades() async {
    final prefs = await SharedPreferences.getInstance();
    final s = prefs.getString('trades_v3');
    if (s != null) {
      trades = jsonDecode(s).cast<Map<String, dynamic>>();
      setState((){});
    }
  }

  // Export trades CSV and share
  Future<void> _exportTradesCsv() async {
    if (trades.isEmpty) return;
    List<List<dynamic>> rows = [
      ['entry','exit','size','pnl','long','time_index']
    ];
    trades.forEach((t) {
      rows.add([t['entry'], t['exit'], t['size'], t['pnl'], t['long'], t['time_index']]);
    });
    String csv = const ListToCsvConverter().convert(rows);
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/trades_export.csv');
    await file.writeAsString(csv);
    Share.shareFiles([file.path], text: 'Exported trades from Day Trading Game v3');
  }

  // Analytics: win rate, avg R, max drawdown
  Map<String, dynamic> _analytics() {
    if (trades.isEmpty) return {'win_rate': 0.0, 'avg_pnl': 0.0, 'max_drawdown': 0.0};
    int wins = trades.where((t) => (t['pnl'] as num) > 0).length;
    double winRate = wins / trades.length;
    double avg = trades.fold(0.0, (a, b) => a + (b['pnl'] as num)) / trades.length;
    // simple max drawdown on equity curve
    double peak = 0.0;
    double dd = 0.0;
    double eq = 0.0;
    for (var t in trades) {
      eq += (t['pnl'] as num);
      if (eq > peak) peak = eq;
      double curDd = peak - eq;
      if (curDd > dd) dd = curDd;
    }
    return {'win_rate': winRate, 'avg_pnl': avg, 'max_drawdown': dd};
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Advanced Simulator')),
      body: loading ? Center(child: CircularProgressIndicator()) : Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(8.0),
              child: Candlesticks(
                candles: candles.sublist(0, (playIndex+1).clamp(1, candles.length)),
                onLoadMoreCandles: (){},
                indicators: [],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal:12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Sim Time Index: \$playIndex'),
                Row(
                  children: [
                    IconButton(icon: Icon(Icons.fast_rewind), onPressed: _rewind),
                    IconButton(icon: Icon(isPlaying ? Icons.pause : Icons.play_arrow), onPressed: isPlaying ? _pause : _play),
                    IconButton(icon: Icon(Icons.fast_forward), onPressed: _fastForward),
                    Spacer(),
                    ElevatedButton(onPressed: () => _enterPosition(long: true), child: Text('Buy')),
                    SizedBox(width:8),
                    ElevatedButton(onPressed: () => _enterPosition(long: false), child: Text('Short')),
                    SizedBox(width:8),
                    ElevatedButton(onPressed: () => _exitPosition(), child: Text('Exit')),
                  ],
                ),
                SizedBox(height:8),
                Row(
                  children: [
                    Text('Account: ' + account.toStringAsFixed(2)),
                    SizedBox(width:12),
                    ElevatedButton(onPressed: _loadTrades, child: Text('Load Trades')),
                    SizedBox(width:8),
                    ElevatedButton(onPressed: _exportTradesCsv, child: Text('Export Trades (CSV)')),
                  ],
                ),
                SizedBox(height:8),
                // Analytics summary
                Builder(builder: (_) {
                  final a = _analytics();
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      Text('Win%: ' + (a['win_rate']*100).toStringAsFixed(1) + '%'),
                      Text('Avg: ' + (a['avg_pnl']).toStringAsFixed(2)),
                      Text('Max DD: ' + (a['max_drawdown']).toStringAsFixed(2)),
                    ],
                  );
                }),
                SizedBox(height:8),
                // Trades list
                Container(
                  height:120,
                  child: ListView.builder(
                    itemCount: trades.length,
                    itemBuilder: (c,i){
                      final t = trades[i];
                      return ListTile(
                        dense: true,
                        title: Text('${t['long'] ? 'LONG' : 'SHORT'} PnL: \${(t['pnl'] as num).toStringAsFixed(2)}'),
                        subtitle: Text('Entry: \${t['entry']} Exit: \${t['exit']} Size: \${t['size']} Index: \${t['time_index']}'),
                      );
                    },
                  ),
                )
              ],
            ),
          )
        ],
      ),
    );
  }
}

// -----------------------
// Risk/Reward Visualizer (unchanged from v2)
// -----------------------
class RiskRewardScreen extends StatefulWidget {
  @override
  _RiskRewardScreenState createState() => _RiskRewardScreenState();
}

class _RiskRewardScreenState extends State<RiskRewardScreen> {
  double entry = 100.0;
  double stop = 99.5;
  double target = 101.0;

  double get risk => (entry - stop).abs();
  double get reward => (target - entry).abs();
  double get rr => risk == 0 ? 0 : reward / risk;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Risk/Reward Visualizer')),
      body: Padding(
        padding: EdgeInsets.all(12),
        child: Column(
          children: [
            Text('Entry: ' + entry.toStringAsFixed(2)),
            Slider(value: entry, min: 90, max: 110, onChanged: (v) => setState(() { entry = v; })),
            Text('Stop: ' + stop.toStringAsFixed(2)),
            Slider(value: stop, min: 90, max: 110, onChanged: (v) => setState(() { stop = v; })),
            Text('Target: ' + target.toStringAsFixed(2)),
            Slider(value: target, min: 90, max: 120, onChanged: (v) => setState(() { target = v; })),
            SizedBox(height: 12),
            Text('Risk = ' + risk.toStringAsFixed(2) + ' | Reward = ' + reward.toStringAsFixed(2)),
            Text('R:R = ' + rr.toStringAsFixed(2), style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            SizedBox(height: 12),
            Container(
              height: 40,
              color: Colors.grey[200],
              child: LayoutBuilder(builder: (context, cons) {
                final width = cons.maxWidth;
                double norm(double p) => (p - 90) / (120 - 90);
                final ePos = norm(entry) * width;
                final sPos = norm(stop) * width;
                final tPos = norm(target) * width;
                return Stack(
                  children: [
                    Positioned(left: sPos.clamp(0, width), top: 0, bottom: 0, child: Container(width: 2, color: Colors.red)),
                    Positioned(left: ePos.clamp(0, width), top: 0, bottom: 0, child: Container(width: 2, color: Colors.blue)),
                    Positioned(left: tPos.clamp(0, width), top: 0, bottom: 0, child: Container(width: 2, color: Colors.green)),
                    Positioned(left: 0, top: 12, child: Text('Stop', style: TextStyle(color: Colors.red))),
                    Positioned(left: ePos.clamp(0, width), top: 12, child: Text('Entry', style: TextStyle(color: Colors.blue))),
                    Positioned(left: tPos.clamp(0, width), top: 12, child: Text('Target', style: TextStyle(color: Colors.green))),
                  ],
                );
              }),
            ),
          ],
        ),
      ),
    );
  }
}

// -----------------------
// Weekly Report (enhanced)
// -----------------------
class WeeklyReportScreen extends StatefulWidget {
  @override
  _WeeklyReportScreenState createState() => _WeeklyReportScreenState();
}

class _WeeklyReportScreenState extends State<WeeklyReportScreen> {
  List<Map<String,dynamic>> trades = [];
  double total = 0.0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final s = prefs.getString('trades_v3');
    if (s != null) {
      trades = jsonDecode(s).cast<Map<String,dynamic>>();
      total = trades.fold(0.0, (a,b) => a + (b['pnl'] as num));
      setState((){});
    }
  }

  @override
  Widget build(BuildContext context) {
    double wins = trades.where((t) => (t['pnl'] as num) > 0).length.toDouble();
    double winRate = trades.isEmpty ? 0.0 : wins / trades.length;
    return Scaffold(
      appBar: AppBar(title: Text('Weekly Report & Analytics')),
      body: Padding(
        padding: EdgeInsets.all(12),
        child: Column(
          children: [
            Text('Total Realized P&L: ' + total.toStringAsFixed(2), style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            SizedBox(height:8),
            Text('Trades: ' + trades.length.toString() + ' | Win Rate: ' + (winRate*100).toStringAsFixed(1) + '%'),
            SizedBox(height:12),
            Expanded(
              child: ListView.builder(
                itemCount: trades.length,
                itemBuilder: (c,i){
                  final t = trades[i];
                  return ListTile(
                    title: Text('\${t['long'] ? 'LONG' : 'SHORT'} PnL: \${(t['pnl'] as num).toStringAsFixed(2)}'),
                    subtitle: Text('Entry: \${t['entry']} Exit: \${t['exit']} Size: \${t['size']} Index: \${t['time_index']}'),
                  );
                },
              ),
            )
          ],
        ),
      ),
    );
  }
}
