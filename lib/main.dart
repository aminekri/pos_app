import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('fr_FR', null);
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(const MyApp());
}

class C {
  static const bg = Color(0xFF0B1120);
  static const sidebar = Color(0xFF111827);
  static const surface = Color(0xFFF8FAFC);
  static const surfaceAlt = Color(0xFFF1F5F9);
  static const accent = Color(0xFF6366F1);
  static const accentSoft = Color(0xFF818CF8);
  static const green = Color(0xFF34D399);
  static const greenDk = Color(0xFF059669);
  static const red = Color(0xFFEF4444);
  static const amber = Color(0xFFF59E0B);
  static const t1 = Color(0xFFF8FAFC);
  static const t2 = Color(0xFF94A3B8);
  static const t3 = Color(0xFF64748B);
  static const border = Color(0xFF334155);
  static const dark = Color(0xFF0F172A);
  static const card = Color(0xFF1E293B);
}

Color _a(Color c, double o) => c.withAlpha((o * 255).round());

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext c) => MaterialApp(
    debugShowCheckedModeBanner: false, title: 'POS',
    theme: ThemeData(fontFamily: 'Segoe UI', useMaterial3: true, colorSchemeSeed: C.accent, brightness: Brightness.light),
    home: const AuthScreen());
}

bool isMobile(BuildContext c) => MediaQuery.of(c).size.width < 700;

String? getDigit(KeyEvent e) {
  final c = e.character;
  if (c != null && RegExp(r'^[0-9]$').hasMatch(c)) { return c; }
  final m = {
    LogicalKeyboardKey.numpad0: '0', LogicalKeyboardKey.numpad1: '1', LogicalKeyboardKey.numpad2: '2',
    LogicalKeyboardKey.numpad3: '3', LogicalKeyboardKey.numpad4: '4', LogicalKeyboardKey.numpad5: '5',
    LogicalKeyboardKey.numpad6: '6', LogicalKeyboardKey.numpad7: '7', LogicalKeyboardKey.numpad8: '8',
    LogicalKeyboardKey.numpad9: '9',
  };
  return m[e.logicalKey];
}

InputDecoration _deco(String l) => InputDecoration(
  labelText: l, isDense: true,
  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE2E8F0), width: 1.5)),
  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE2E8F0), width: 1.5)),
  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: C.accent, width: 2)),
  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12));

String fmtD(DateTime d) => DateFormat('dd/MM/yyyy').format(d);
String fmtS(DateTime d) => DateFormat('dd/MM').format(d);

String safeStr(DocumentSnapshot doc, String field) {
  try {
    final data = doc.data() as Map<String, dynamic>?;
    if (data == null || !data.containsKey(field)) { return ""; }
    return data[field]?.toString() ?? "";
  } catch (_) { return ""; }
}

String sMs(Map<String, dynamic> d, String f) => d.containsKey(f) ? (d[f]?.toString() ?? "") : "";
num sMn(Map<String, dynamic> d, String f) => d.containsKey(f) ? (d[f] as num? ?? 0) : 0;

// ══════════════════
// CAMERA SCANNER DIALOG — used in mobile
// ══════════════════
class _CameraScanDialog extends StatefulWidget {
  final Function(String code) onScanned;
  const _CameraScanDialog({required this.onScanned});
  @override
  State<_CameraScanDialog> createState() => _CameraScanDialogState();
}

class _CameraScanDialogState extends State<_CameraScanDialog> {
  bool _scanned = false;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: SizedBox(
        width: 380,
        height: 460,
        child: Column(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(color: _a(C.greenDk, 0.06), borderRadius: const BorderRadius.vertical(top: Radius.circular(16))),
            child: Row(children: [
              const Icon(Icons.qr_code_scanner_rounded, color: C.greenDk, size: 22),
              const SizedBox(width: 10),
              const Expanded(child: Text("Scanner Code-Barre", style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: C.dark))),
              IconButton(icon: const Icon(Icons.close_rounded, size: 20), onPressed: () { Navigator.pop(context); }),
            ]),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
              child: MobileScanner(
                onDetect: (capture) {
                  if (_scanned) { return; }
                  for (final barcode in capture.barcodes) {
                    final code = barcode.rawValue;
                    if (code != null && code.isNotEmpty) {
                      _scanned = true;
                      Navigator.pop(context);
                      widget.onScanned(code);
                      return;
                    }
                  }
                },
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

// ══════════════════
// 1. AUTH
// ══════════════════
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthState();
}

class _AuthState extends State<AuthScreen> with SingleTickerProviderStateMixin {
  String pin = "";
  bool shake = false, ok = false;
  final _fn = FocusNode();
  late final _sc = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));
  late final _sa = Tween(begin: 0.0, end: 1.0).animate(CurvedAnimation(parent: _sc, curve: Curves.elasticIn));

  @override
  void initState() {
    super.initState();
    _sc.addStatusListener((s) {
      if (s == AnimationStatus.completed) { _sc.reset(); setState(() { pin = ""; shake = false; }); }
    });
  }

  @override
  void dispose() { _sc.dispose(); _fn.dispose(); super.dispose(); }

  void _tap(String v) {
    if (ok) { return; }
    setState(() { if (v == "C") { pin = ""; } else if (pin.length < 4) { pin += v; } });
    _chk();
  }

  void _kb(KeyEvent e) {
    if (e is! KeyDownEvent || ok) { return; }
    final d = getDigit(e);
    if (d != null && pin.length < 4) { setState(() { pin += d; }); _chk(); }
    else if (e.logicalKey == LogicalKeyboardKey.backspace && pin.isNotEmpty) { setState(() { pin = pin.substring(0, pin.length - 1); }); }
    else if (e.logicalKey == LogicalKeyboardKey.escape) { setState(() { pin = ""; }); }
  }

  void _chk() {
    if (pin.length != 4) { return; }
    if (pin == "0000") {
      setState(() { ok = true; });
      Future.delayed(const Duration(milliseconds: 400), () { if (mounted) { Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const AdminDashboard())); } });
    } else if (pin == "1111") {
      setState(() { ok = true; });
      Future.delayed(const Duration(milliseconds: 400), () { if (mounted) { Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const CaisseScreen())); } });
    } else {
      setState(() { shake = true; }); _sc.forward();
    }
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) { if (!_fn.hasFocus) { _fn.requestFocus(); } });
    final mob = isMobile(context);
    return KeyboardListener(focusNode: _fn, onKeyEvent: _kb,
      child: Scaffold(backgroundColor: C.bg, body: SafeArea(child: Center(child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: mob ? 24 : 40, vertical: 40),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AnimatedContainer(duration: const Duration(milliseconds: 300), width: mob ? 70 : 90, height: mob ? 70 : 90,
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: ok ? C.green : C.accent, width: 2), color: _a(ok ? C.green : C.accent, 0.08)),
            child: Icon(ok ? Icons.lock_open_rounded : Icons.lock_rounded, color: ok ? C.green : C.accent, size: mob ? 30 : 38)),
          SizedBox(height: mob ? 16 : 24),
          Text("CODE PIN", style: TextStyle(color: C.t3, fontSize: mob ? 10 : 12, letterSpacing: 4, fontWeight: FontWeight.w600)),
          SizedBox(height: mob ? 14 : 20),
          AnimatedBuilder(animation: _sa, builder: (_, ch) {
            final dx = shake ? 8 * _sa.value * ((_sc.value * 4).round().isEven ? 1 : -1) : 0.0;
            return Transform.translate(offset: Offset(dx, 0), child: ch);
          }, child: Row(mainAxisAlignment: MainAxisAlignment.center, children: List.generate(4, (i) {
            final f = i < pin.length;
            return AnimatedContainer(duration: const Duration(milliseconds: 150), margin: EdgeInsets.symmetric(horizontal: mob ? 8 : 10),
              width: f ? 18 : 16, height: f ? 18 : 16,
              decoration: BoxDecoration(shape: BoxShape.circle, color: f ? (ok ? C.green : C.accent) : Colors.transparent,
                border: Border.all(color: f ? (ok ? C.green : C.accent) : C.border, width: 2)));
          }))),
          SizedBox(height: mob ? 30 : 44),
          SizedBox(width: mob ? 210 : 240, child: GridView.count(shrinkWrap: true, crossAxisCount: 3, mainAxisSpacing: 8, crossAxisSpacing: 8,
            childAspectRatio: mob ? 1.5 : 1.3, physics: const NeverScrollableScrollPhysics(),
            children: ["1","2","3","4","5","6","7","8","9","C","0",""].map((k) {
              if (k.isEmpty) { return const SizedBox(); }
              return Material(color: k == "C" ? _a(C.red, 0.07) : _a(Colors.white, 0.04), borderRadius: BorderRadius.circular(12),
                child: InkWell(borderRadius: BorderRadius.circular(12), onTap: () { _tap(k); },
                  child: Center(child: Text(k, style: TextStyle(color: k == "C" ? C.red : C.t1, fontSize: mob ? 18 : 22, fontWeight: FontWeight.w600)))));
            }).toList())),
          SizedBox(height: mob ? 20 : 28),
          Text("ADMIN: 0000  •  CAISSE: 1111", style: TextStyle(color: _a(C.t3, 0.4), fontSize: mob ? 9 : 11)),
        ]))))));
  }
}

// ══════════════════
// 2. ADMIN
// ══════════════════
class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});
  @override
  State<AdminDashboard> createState() => _AdminState();
}

class _AdminState extends State<AdminDashboard> {
  int tab = 0;
  final _db = FirebaseFirestore.instance;
  String? prodCatFilter;
  bool showLowOnly = false;
  DateTime _from = DateTime.now();
  DateTime _to = DateTime.now();
  bool _isRange = false;

  void _logout() { Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const AuthScreen())); }

  @override
  Widget build(BuildContext ctx) {
    final mob = isMobile(ctx);
    final pages = [_stats(mob), _prods(mob), _cats(mob)];
    if (mob) {
      return Scaffold(backgroundColor: C.surface,
        appBar: AppBar(backgroundColor: C.sidebar, foregroundColor: C.t1, title: const Text("Admin", style: TextStyle(fontWeight: FontWeight.w800)),
          actions: [IconButton(icon: const Icon(Icons.logout_rounded, size: 20), onPressed: _logout)]),
        body: SafeArea(child: pages[tab]),
        bottomNavigationBar: NavigationBar(selectedIndex: tab, onDestinationSelected: (i) { setState(() { tab = i; }); },
          destinations: const [
            NavigationDestination(icon: Icon(Icons.analytics_rounded), label: "Stats"),
            NavigationDestination(icon: Icon(Icons.inventory_2_rounded), label: "Produits"),
            NavigationDestination(icon: Icon(Icons.category_rounded), label: "Catégories")]));
    }
    return Scaffold(backgroundColor: C.surface, body: Row(children: [
      Container(width: 220, color: C.sidebar, child: Column(children: [
        Container(width: double.infinity, padding: const EdgeInsets.fromLTRB(20, 32, 20, 24),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: _a(C.border, 0.3)))),
          child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text("SYSTÈME", style: TextStyle(color: C.green, fontSize: 10, letterSpacing: 3, fontWeight: FontWeight.w600)),
            SizedBox(height: 4),
            Text("Admin Panel", style: TextStyle(color: C.t1, fontSize: 18, fontWeight: FontWeight.w800))])),
        const SizedBox(height: 8),
        _nav(0, Icons.analytics_rounded, "Statistiques"), _nav(1, Icons.inventory_2_rounded, "Produits"), _nav(2, Icons.category_rounded, "Catégories"),
        const Spacer(),
        Padding(padding: const EdgeInsets.all(10), child: Material(color: _a(C.red, 0.07), borderRadius: BorderRadius.circular(10),
          child: InkWell(borderRadius: BorderRadius.circular(10), onTap: _logout,
            child: const Padding(padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(children: [Icon(Icons.logout_rounded, color: C.red, size: 16), SizedBox(width: 8),
                Text("Déconnexion", style: TextStyle(color: C.red, fontWeight: FontWeight.w600, fontSize: 13))]))))),
        const SizedBox(height: 10),
      ])),
      Expanded(child: Padding(padding: const EdgeInsets.all(24), child: pages[tab])),
    ]));
  }

  Widget _nav(int i, IconData ic, String l) {
    final a = tab == i;
    return Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: Material(color: a ? _a(C.accent, 0.12) : Colors.transparent, borderRadius: BorderRadius.circular(10),
        child: InkWell(borderRadius: BorderRadius.circular(10), onTap: () { setState(() { tab = i; }); },
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(children: [Icon(ic, color: a ? C.accentSoft : C.t2, size: 18), const SizedBox(width: 10),
              Text(l, style: TextStyle(color: a ? C.accentSoft : C.t2, fontWeight: FontWeight.w600, fontSize: 13))])))));
  }

  // ── Stats (same as before, not repeated for brevity — kept from previous version) ──
  Future<void> _pickDate() async {
    final p = await showDatePicker(context: context, initialDate: _from, firstDate: DateTime(2020), lastDate: DateTime.now());
    if (p != null) { setState(() { _from = p; _to = p; _isRange = false; }); }
  }
  Future<void> _pickRange() async {
    final p = await showDateRangePicker(context: context, firstDate: DateTime(2020), lastDate: DateTime.now(), initialDateRange: DateTimeRange(start: _from, end: _to));
    if (p != null) { setState(() { _from = p.start; _to = p.end; _isRange = true; }); }
  }
  void _setPreset(String p) {
    final now = DateTime.now();
    setState(() {
      if (p == "today") { _from = DateTime(now.year, now.month, now.day); _to = _from; _isRange = false; }
      else if (p == "yesterday") { final y = now.subtract(const Duration(days: 1)); _from = DateTime(y.year, y.month, y.day); _to = _from; _isRange = false; }
      else if (p == "7d") { _from = now.subtract(const Duration(days: 6)); _to = now; _isRange = true; }
      else if (p == "30d") { _from = now.subtract(const Duration(days: 29)); _to = now; _isRange = true; }
      else if (p == "all") { _from = DateTime(2020); _to = now; _isRange = true; }
    });
  }

  Widget _stats(bool mob) {
    return StreamBuilder<QuerySnapshot>(
      stream: _db.collection('ventes').orderBy('date_ventes', descending: true).snapshots(),
      builder: (ctx, snap) {
        if (!snap.hasData) { return const Center(child: CircularProgressIndicator(color: C.accent)); }
        final fromS = DateTime(_from.year, _from.month, _from.day);
        final toE = DateTime(_to.year, _to.month, _to.day, 23, 59, 59);
        double caTotal = 0, caSel = 0; int ventesTotal = 0, ventesSel = 0;
        Map<String, int> topSel = {}; List<Map<String, dynamic>> selV = [];
        Map<String, double> dailyCA = {}; Map<String, int> dailyCnt = {};

        for (var doc in snap.data!.docs) {
          final d = doc.data() as Map<String, dynamic>;
          final prix = (d['prix_ventes'] ?? 0.0).toDouble();
          caTotal += prix; ventesTotal++;
          DateTime? date;
          if (d['date_ventes'] != null) { try { date = (d['date_ventes'] as Timestamp).toDate(); } catch (_) {} }
          if (date != null && !date.isBefore(fromS) && !date.isAfter(toE)) {
            caSel += prix; ventesSel++; selV.add({...d, '_date': date});
            final dk = fmtS(date); dailyCA[dk] = (dailyCA[dk] ?? 0) + prix; dailyCnt[dk] = (dailyCnt[dk] ?? 0) + 1;
            for (var i in (d['produits'] ?? [])) { final n = i['nom']?.toString() ?? "?"; final q = (i['qty'] ?? 0) as int; topSel[n] = (topSel[n] ?? 0) + q; }
          }
        }

        List<_CP> chartPts = [];
        if (_isRange) {
          int days = toE.difference(fromS).inDays + 1;
          if (days > 90) { days = 90; }
          for (int i = days - 1; i >= 0; i--) {
            final day = DateTime(toE.year, toE.month, toE.day).subtract(Duration(days: i));
            final k = fmtS(day); chartPts.add(_CP(k, dailyCA[k] ?? 0, dailyCnt[k] ?? 0));
          }
        }
        final sortedTop = topSel.keys.toList()..sort((a, b) => topSel[b]!.compareTo(topSel[a]!));
        final dateLabel = _isRange ? "${fmtD(_from)} → ${fmtD(_to)}" : fmtD(_from);

        return Padding(padding: EdgeInsets.symmetric(horizontal: mob ? 12 : 0), child: ListView(children: [
          Text("Statistiques", style: TextStyle(fontSize: mob ? 20 : 26, fontWeight: FontWeight.w800, color: C.dark)),
          const SizedBox(height: 16),
          // Date zone
          Container(padding: EdgeInsets.all(mob ? 14 : 18), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: [BoxShadow(color: _a(Colors.black, 0.03), blurRadius: 8)]),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Row(children: [Icon(Icons.calendar_month_rounded, color: C.accent, size: 20), SizedBox(width: 8), Text("Période", style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: C.dark))]),
              const SizedBox(height: 12),
              Wrap(spacing: 6, runSpacing: 6, children: [_pBtn("Aujourd'hui", "today", mob), _pBtn("Hier", "yesterday", mob), _pBtn("7 jours", "7d", mob), _pBtn("30 jours", "30d", mob), _pBtn("Tout", "all", mob)]),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: InkWell(onTap: _pickDate, borderRadius: BorderRadius.circular(10),
                  child: Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: _a(C.accent, 0.3)), color: _a(C.accent, 0.04)),
                    child: const Row(children: [Icon(Icons.calendar_today_rounded, size: 16, color: C.accent), SizedBox(width: 8), Text("Un jour", style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: C.accent))])))),
                const SizedBox(width: 8),
                Expanded(child: InkWell(onTap: _pickRange, borderRadius: BorderRadius.circular(10),
                  child: Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: _a(C.greenDk, 0.3)), color: _a(C.greenDk, 0.04)),
                    child: const Row(children: [Icon(Icons.date_range_rounded, size: 16, color: C.greenDk), SizedBox(width: 8), Text("Période", style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: C.greenDk))])))),
              ]),
              const SizedBox(height: 10),
              Container(width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), color: _a(C.accent, 0.06)),
                child: Row(children: [Icon(_isRange ? Icons.date_range_rounded : Icons.today_rounded, size: 16, color: C.accent), const SizedBox(width: 8),
                  Expanded(child: Text(dateLabel, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: C.accent)))])),
            ])),
          const SizedBox(height: 16),
          // Cards
          LayoutBuilder(builder: (_, cst) {
            final w = mob ? (cst.maxWidth - 12) / 2 : (cst.maxWidth - 36) / 4;
            return Wrap(spacing: 12, runSpacing: 12, children: [
              _SC("CA Sélection", "${caSel.toStringAsFixed(3)} DT", Icons.payments_rounded, C.green, w, mob),
              _SC("Ventes", "$ventesSel", Icons.receipt_rounded, C.accent, w, mob),
              _SC("CA Total", "${caTotal.toStringAsFixed(3)} DT", Icons.account_balance_wallet_rounded, C.greenDk, w, mob),
              _SC("Ventes Totales", "$ventesTotal", Icons.receipt_long_rounded, C.accentSoft, w, mob),
            ]);
          }),
          const SizedBox(height: 20),
          // Chart for range
          if (_isRange && chartPts.length > 1) ...[
            Container(width: double.infinity, padding: EdgeInsets.all(mob ? 14 : 20),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: [BoxShadow(color: _a(Colors.black, 0.03), blurRadius: 8)]),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [const Icon(Icons.show_chart_rounded, color: C.accent, size: 18), const SizedBox(width: 8),
                  const Expanded(child: Text("Courbe", style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: C.dark))),
                  _legend("CA", C.accent), const SizedBox(width: 6), _legend("Nb", C.greenDk)]),
                const SizedBox(height: 16),
                SizedBox(height: mob ? 160 : 220, child: _chart(chartPts, mob)),
              ])),
            const SizedBox(height: 20),
          ],
          // Détails
          Container(padding: EdgeInsets.all(mob ? 14 : 18), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: [BoxShadow(color: _a(Colors.black, 0.03), blurRadius: 8)]),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [const Icon(Icons.list_alt_rounded, color: C.accent, size: 18), const SizedBox(width: 8),
                Expanded(child: Text("Détail des ventes", style: TextStyle(fontSize: mob ? 13 : 15, fontWeight: FontWeight.w700, color: C.dark))),
                Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: _a(C.accent, 0.08), borderRadius: BorderRadius.circular(8)),
                  child: Text("$ventesSel", style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: C.accent)))]),
              const SizedBox(height: 12),
              if (selV.isEmpty) Padding(padding: const EdgeInsets.all(20), child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.inbox_rounded, size: 40, color: _a(C.t2, 0.4)), const SizedBox(height: 8), const Text("Aucune vente", style: TextStyle(color: C.t2))])))
              else ...selV.map((v) {
                final date = v['_date'] as DateTime; final prods = v['produits'] as List? ?? []; final prix = (v['prix_ventes'] ?? 0.0).toDouble();
                return Container(margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: _a(C.surfaceAlt, 0.7), borderRadius: BorderRadius.circular(10), border: Border(left: BorderSide(color: C.green, width: 3))),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [Text(DateFormat('dd/MM HH:mm').format(date), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _a(C.t3, 0.8))),
                      const Spacer(), Text("${prix.toStringAsFixed(3)} DT", style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: C.accent))]),
                    const SizedBox(height: 6),
                    Wrap(spacing: 6, runSpacing: 4, children: prods.map<Widget>((p) => Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6), border: Border.all(color: _a(C.border, 0.15))),
                      child: Text("${p['nom'] ?? '?'} ×${p['qty'] ?? 0}", style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)))).toList()),
                  ]));
              }),
            ])),
          const SizedBox(height: 20),
          // Top
          Container(padding: EdgeInsets.all(mob ? 14 : 18), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: [BoxShadow(color: _a(Colors.black, 0.03), blurRadius: 8)]),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text("Top Produits", style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: C.dark)), const SizedBox(height: 12),
              if (sortedTop.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Center(child: Text("Aucune donnée", style: TextStyle(color: C.t2))))
              else ...sortedTop.take(10).toList().asMap().entries.map((e) => Padding(padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  Container(width: 24, height: 24, decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), color: e.key == 0 ? const Color(0xFFFEF3C7) : C.surfaceAlt),
                    alignment: Alignment.center, child: Text("${e.key + 1}", style: const TextStyle(fontWeight: FontWeight.w700, color: C.t3, fontSize: 11))),
                  const SizedBox(width: 10),
                  Expanded(child: Text(e.value, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13), overflow: TextOverflow.ellipsis)),
                  Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: const Color(0xFFF0FDF4), borderRadius: BorderRadius.circular(10)),
                    child: Text("${topSel[e.value]} vendus", style: const TextStyle(color: C.greenDk, fontWeight: FontWeight.w700, fontSize: 11)))]))),
            ])),
          const SizedBox(height: 20),
        ]));
      });
  }

  Widget _pBtn(String l, String k, bool mob) => InkWell(onTap: () { _setPreset(k); }, borderRadius: BorderRadius.circular(8),
    child: Container(padding: EdgeInsets.symmetric(horizontal: mob ? 10 : 14, vertical: 6), decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), color: C.surfaceAlt),
      child: Text(l, style: TextStyle(fontSize: mob ? 11 : 12, fontWeight: FontWeight.w600, color: C.t3))));

  Widget _legend(String l, Color c) => Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: _a(c, 0.08), borderRadius: BorderRadius.circular(6)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [Container(width: 10, height: 3, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2))), const SizedBox(width: 4),
      Text(l, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: c))]));

  Widget _chart(List<_CP> data, bool mob) {
    double mx = data.fold(0.0, (m, d) => d.ca > m ? d.ca : m);
    double mc = data.fold(0.0, (m, d) => d.cnt.toDouble() > m ? d.cnt.toDouble() : m);
    if (mx == 0) { mx = 10; } if (mc == 0) { mc = 5; }
    final iv = data.length > 20 ? 5.0 : (data.length > 10 ? 3.0 : 2.0);
    return LineChart(LineChartData(
      gridData: FlGridData(show: true, drawVerticalLine: false, horizontalInterval: mx / 4, getDrawingHorizontalLine: (v) => FlLine(color: const Color(0xFFF1F5F9), strokeWidth: 1)),
      titlesData: FlTitlesData(topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: !mob, reservedSize: 36, getTitlesWidget: (v, _) => v < 0 || v > mc ? const SizedBox() : Padding(padding: const EdgeInsets.only(left: 4), child: Text(v.toInt().toString(), style: const TextStyle(fontSize: 9, color: C.greenDk))))),
        leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: !mob, reservedSize: 44, getTitlesWidget: (v, _) => Padding(padding: const EdgeInsets.only(right: 4), child: Text(v.toStringAsFixed(0), style: const TextStyle(fontSize: 9, color: C.t3))))),
        bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 24, interval: iv, getTitlesWidget: (v, _) { final i = v.toInt(); if (i < 0 || i >= data.length) { return const SizedBox(); } return Padding(padding: const EdgeInsets.only(top: 4), child: Text(data[i].lbl, style: const TextStyle(fontSize: 8, color: C.t3, fontWeight: FontWeight.w600))); }))),
      borderData: FlBorderData(show: false), minX: 0, maxX: (data.length - 1).toDouble(), minY: 0, maxY: mx * 1.15,
      lineTouchData: LineTouchData(touchTooltipData: LineTouchTooltipData(getTooltipItems: (spots) => spots.map((s) {
        final d = data[s.x.toInt()]; return LineTooltipItem(s.barIndex == 0 ? "${d.lbl}\n${d.ca.toStringAsFixed(3)} DT" : "${d.cnt} ventes", TextStyle(color: s.barIndex == 0 ? C.accent : C.greenDk, fontWeight: FontWeight.w700, fontSize: 10)); }).toList())),
      lineBarsData: [
        LineChartBarData(spots: data.asMap().entries.map((e) => FlSpot(e.key.toDouble(), e.value.ca)).toList(), isCurved: true, curveSmoothness: 0.25, color: C.accent, barWidth: 2.5, dotData: FlDotData(show: data.length <= 14), belowBarData: BarAreaData(show: true, color: _a(C.accent, 0.06))),
        LineChartBarData(spots: data.asMap().entries.map((e) => FlSpot(e.key.toDouble(), e.value.cnt * (mx / mc))).toList(), isCurved: true, curveSmoothness: 0.25, color: C.greenDk, barWidth: 2, dotData: FlDotData(show: data.length <= 14), dashArray: [5, 4]),
      ]));
  }

  // ── Produits ──
  Widget _prods(bool mob) {
    return Padding(padding: EdgeInsets.symmetric(horizontal: mob ? 12 : 0), child: Column(children: [
      Row(children: [
        Expanded(child: Text("Produits", style: TextStyle(fontSize: mob ? 20 : 26, fontWeight: FontWeight.w800, color: C.dark))),
        Padding(padding: const EdgeInsets.only(right: 8), child: FilterChip(
          avatar: Icon(Icons.warning_amber_rounded, size: 16, color: showLowOnly ? C.red : C.t3),
          label: Text("< 5", style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: showLowOnly ? C.red : C.t3)),
          selected: showLowOnly, selectedColor: _a(C.red, 0.1), checkmarkColor: C.red, onSelected: (v) { setState(() { showLowOnly = v; }); }, visualDensity: VisualDensity.compact)),
        FilledButton.icon(onPressed: _addP, icon: const Icon(Icons.add, size: 16), label: Text(mob ? "" : "Ajouter"),
          style: FilledButton.styleFrom(backgroundColor: C.accent, padding: EdgeInsets.symmetric(horizontal: mob ? 10 : 18, vertical: 10), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)))),
      ]),
      const SizedBox(height: 10),
      SizedBox(height: 38, child: StreamBuilder<QuerySnapshot>(stream: _db.collection('categories').snapshots(), builder: (_, cs) {
        if (!cs.hasData) { return const SizedBox(); }
        return ListView(scrollDirection: Axis.horizontal, children: [
          _chip("Tous", prodCatFilter == null, () { setState(() { prodCatFilter = null; }); }),
          ...cs.data!.docs.map((d) { final n = safeStr(d, 'nom_categorie'); if (n.isEmpty) { return const SizedBox.shrink(); }
            return _chip(n, prodCatFilter == d.id, () { setState(() { prodCatFilter = prodCatFilter == d.id ? null : d.id; }); }); }),
        ]); })),
      const SizedBox(height: 10),
      Expanded(child: StreamBuilder<QuerySnapshot>(
        stream: prodCatFilter != null ? _db.collection('produits').where('id_categorie', isEqualTo: prodCatFilter).snapshots() : _db.collection('produits').snapshots(),
        builder: (_, snap) {
          if (!snap.hasData) { return const Center(child: CircularProgressIndicator()); }
          var docs = snap.data!.docs;
          if (showLowOnly) { docs = docs.where((d) => sMn(d.data() as Map<String, dynamic>, 'quantite').toInt() < 5).toList(); }
          if (docs.isEmpty) { return const Center(child: Text("Aucun produit", style: TextStyle(color: C.t2))); }
          return ListView.separated(itemCount: docs.length, separatorBuilder: (_, _) => const SizedBox(height: 8), itemBuilder: (_, i) {
            final doc = docs[i]; final d = doc.data() as Map<String, dynamic>;
            final stk = sMn(d, 'quantite').toInt(); final low = stk < 5;
            final nom = sMs(d, 'nom_produit'); final prix = sMn(d, 'prix_produit').toDouble(); final bc = sMs(d, 'code_barre');
            return Container(
              decoration: BoxDecoration(color: low ? _a(C.red, 0.04) : Colors.white, borderRadius: BorderRadius.circular(12),
                boxShadow: [BoxShadow(color: _a(Colors.black, 0.03), blurRadius: 6)], border: Border(left: BorderSide(color: low ? C.red : C.green, width: 3))),
              child: ListTile(dense: mob, contentPadding: EdgeInsets.symmetric(horizontal: mob ? 10 : 16, vertical: 2),
                title: Text(nom, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: low ? C.red : C.dark)),
                subtitle: Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text("Stock: $stk", style: TextStyle(color: low ? C.red : C.t3, fontSize: 12, fontWeight: FontWeight.w700)),
                  if (low) const Text("⚠️", style: TextStyle(fontSize: 12)),
                  if (bc.isNotEmpty) Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1), decoration: BoxDecoration(color: _a(C.greenDk, 0.08), borderRadius: BorderRadius.circular(5)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.qr_code_rounded, size: 10, color: C.greenDk), const SizedBox(width: 3),
                      Text(bc, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: C.greenDk))])),
                ]),
                trailing: mob
                  ? PopupMenuButton(itemBuilder: (_) => [PopupMenuItem(onTap: () { _editP(doc.id, nom, prix, stk); }, child: const Row(children: [Icon(Icons.edit, size: 16), SizedBox(width: 8), Text("Modifier")])),
                      PopupMenuItem(onTap: () { doc.reference.delete(); }, child: const Row(children: [Icon(Icons.delete, size: 16, color: C.red), SizedBox(width: 8), Text("Supprimer", style: TextStyle(color: C.red))]))])
                  : Row(mainAxisSize: MainAxisSize.min, children: [
                      Text("${prix.toStringAsFixed(3)} DT", style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: low ? C.red : C.accent)),
                      IconButton(icon: const Icon(Icons.edit_rounded, size: 18, color: C.accent), onPressed: () { _editP(doc.id, nom, prix, stk); }),
                      IconButton(icon: const Icon(Icons.delete_outline, size: 18, color: C.t2), onPressed: () { doc.reference.delete(); }),
                    ])));
          });
        })),
    ]));
  }

  Widget _chip(String l, bool s, VoidCallback t) => Padding(padding: const EdgeInsets.only(right: 6),
    child: FilterChip(label: Text(l, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: s ? C.accent : C.t3)),
      selected: s, selectedColor: _a(C.accent, 0.12), checkmarkColor: C.accent, onSelected: (_) { t(); }, visualDensity: VisualDensity.compact));

  Widget _cats(bool mob) {
    return Padding(padding: EdgeInsets.symmetric(horizontal: mob ? 12 : 0), child: Column(children: [
      Row(children: [
        Expanded(child: Text("Catégories", style: TextStyle(fontSize: mob ? 20 : 26, fontWeight: FontWeight.w800, color: C.dark))),
        FilledButton.icon(onPressed: _addC, icon: const Icon(Icons.add, size: 16), label: Text(mob ? "" : "Ajouter"),
          style: FilledButton.styleFrom(backgroundColor: C.accent, padding: EdgeInsets.symmetric(horizontal: mob ? 10 : 18, vertical: 10), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)))),
      ]),
      const SizedBox(height: 14),
      Expanded(child: StreamBuilder<QuerySnapshot>(stream: _db.collection('categories').snapshots(), builder: (_, snap) {
        if (!snap.hasData) { return const Center(child: CircularProgressIndicator()); }
        return ListView.separated(itemCount: snap.data!.docs.length, separatorBuilder: (_, _) => const SizedBox(height: 8), itemBuilder: (_, i) {
          final doc = snap.data!.docs[i]; final name = safeStr(doc, 'nom_categorie');
          return Container(decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), boxShadow: [BoxShadow(color: _a(Colors.black, 0.03), blurRadius: 6)]),
            child: ListTile(dense: mob, leading: const Icon(Icons.label_rounded, color: C.accent, size: 20),
              title: Text(name.isEmpty ? "(sans nom)" : name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              trailing: IconButton(icon: const Icon(Icons.delete_outline, size: 18, color: C.t2), onPressed: () { doc.reference.delete(); }))); }); })),
    ]));
  }

  void _addC() { final c = TextEditingController();
    showDialog(context: context, builder: (ctx) => AlertDialog(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      title: const Text("Catégorie", style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
      content: TextField(controller: c, autofocus: true, decoration: _deco("Nom")),
      actions: [TextButton(onPressed: () { Navigator.pop(ctx); }, child: const Text("Annuler")),
        FilledButton(onPressed: () { if (c.text.trim().isNotEmpty) { _db.collection('categories').add({'nom_categorie': c.text.trim()}); } Navigator.pop(ctx); },
          style: FilledButton.styleFrom(backgroundColor: C.accent), child: const Text("OK"))])); }

  // ── Add/Edit Product (mobile=textfields, desktop=numpad) ──
  void _addP() async {
    final cats = await _db.collection('categories').get();
    if (!mounted) { return; }
    final mob = isMobile(context);
    showDialog(context: context, builder: (ctx) => _ProdDialog(cats: cats.docs, isMobile: mob,
      onSave: (n, p, s, c, b) {
        final data = <String, dynamic>{'nom_produit': n, 'prix_produit': p, 'quantite': s, 'id_categorie': c};
        if (b.isNotEmpty) { data['code_barre'] = b; }
        _db.collection('produits').add(data); Navigator.pop(ctx);
      }));
  }

  void _editP(String id, String nom, num prix, int stk) async {
    final doc = await _db.collection('produits').doc(id).get();
    final bc = doc.exists ? sMs(doc.data() as Map<String, dynamic>, 'code_barre') : "";
    if (!mounted) { return; }
    final mob = isMobile(context);
    showDialog(context: context, builder: (ctx) => _ProdDialog(isMobile: mob, isEdit: true, initNom: nom, initPrix: prix.toStringAsFixed(3), initStock: "$stk", initBarcode: bc,
      onSave: (n, p, s, _, b) { _db.collection('produits').doc(id).update(<String, dynamic>{'nom_produit': n, 'prix_produit': p, 'quantite': s, 'code_barre': b}); Navigator.pop(ctx); }));
  }
}

class _CP { final String lbl; final double ca; final int cnt; _CP(this.lbl, this.ca, this.cnt); }

class _SC extends StatelessWidget {
  final String l, v; final IconData ic; final Color cl; final double w; final bool mob;
  const _SC(this.l, this.v, this.ic, this.cl, this.w, this.mob);
  @override
  Widget build(BuildContext ctx) => Container(width: w, padding: EdgeInsets.all(mob ? 12 : 16),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), boxShadow: [BoxShadow(color: _a(Colors.black, 0.03), blurRadius: 6)]),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(ic, color: _a(cl, 0.5), size: mob ? 18 : 22), SizedBox(height: mob ? 6 : 10),
      Text(l, style: TextStyle(color: C.t3, fontSize: mob ? 10 : 11, fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis),
      const SizedBox(height: 2),
      FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(v, style: TextStyle(fontSize: mob ? 15 : 20, fontWeight: FontWeight.w800, color: cl)))]));
}

// ══════════════════
// PRODUCT DIALOG — mobile=text fields, desktop=numpad
// ══════════════════
class _ProdDialog extends StatefulWidget {
  final List<QueryDocumentSnapshot>? cats;
  final bool isMobile, isEdit;
  final String? initNom, initPrix, initStock, initBarcode;
  final Function(String nom, double prix, int stock, String? cat, String barcode) onSave;
  const _ProdDialog({this.cats, required this.isMobile, this.isEdit = false, this.initNom, this.initPrix, this.initStock, this.initBarcode, required this.onSave});
  @override
  State<_ProdDialog> createState() => _ProdDialogState();
}

class _ProdDialogState extends State<_ProdDialog> {
  late final nC = TextEditingController(text: widget.initNom ?? "");
  late final bC = TextEditingController(text: widget.initBarcode ?? "");
  // Mobile uses text controllers
  late final pC = TextEditingController(text: widget.initPrix ?? "");
  late final sC = TextEditingController(text: widget.initStock ?? "");
  // Desktop uses numpad strings
  late String pS = widget.initPrix ?? "";
  late String sS = widget.initStock ?? "";
  String af = "prix";
  String? cat;
  bool txtFocus = false;
  final _df = FocusNode();
  final _tf = FocusNode();

  @override
  void initState() { super.initState(); _tf.addListener(() { setState(() { txtFocus = _tf.hasFocus; }); }); }
  @override
  void dispose() { nC.dispose(); bC.dispose(); pC.dispose(); sC.dispose(); _df.dispose(); _tf.dispose(); super.dispose(); }

  void _np(String k) {
    setState(() {
      if (af == "prix") {
        if (k == "C") { pS = ""; } else if (k == "⌫") { if (pS.isNotEmpty) { pS = pS.substring(0, pS.length - 1); } } else if (k == ".") { if (!pS.contains(".")) { pS += pS.isEmpty ? "0." : "."; } } else { pS += k; }
      } else {
        if (k == "C") { sS = ""; } else if (k == "⌫") { if (sS.isNotEmpty) { sS = sS.substring(0, sS.length - 1); } } else if (k == ".") { /* skip */ } else { sS += k; }
      }
    });
  }

  void _kbHandler(KeyEvent e) {
    if (e is! KeyDownEvent || txtFocus) { return; }
    final d = getDigit(e);
    if (d != null) { _np(d); }
    else if (e.logicalKey == LogicalKeyboardKey.backspace) { _np("⌫"); }
    else if (e.logicalKey == LogicalKeyboardKey.delete) { _np("C"); }
    else if (e.logicalKey == LogicalKeyboardKey.period || e.logicalKey == LogicalKeyboardKey.numpadDecimal) { _np("."); }
    else if (e.logicalKey == LogicalKeyboardKey.tab) { setState(() { af = af == "prix" ? "stock" : "prix"; }); }
  }

  void _scanBarcode() {
    if (widget.isMobile) {
      showDialog(context: context, builder: (_) => _CameraScanDialog(onScanned: (code) { setState(() { bC.text = code; }); }));
    } else {
      final ctrl = TextEditingController();
      showDialog(context: context, builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Row(children: [Icon(Icons.qr_code_scanner_rounded, color: C.accent), SizedBox(width: 10), Text("Code-Barre", style: TextStyle(fontWeight: FontWeight.w700))]),
        content: TextField(controller: ctrl, autofocus: true, decoration: _deco("Scannez ou tapez le code"), onSubmitted: (v) { if (v.trim().isNotEmpty) { setState(() { bC.text = v.trim(); }); Navigator.pop(ctx); } }),
        actions: [TextButton(onPressed: () { Navigator.pop(ctx); }, child: const Text("Annuler")),
          FilledButton(onPressed: () { if (ctrl.text.trim().isNotEmpty) { setState(() { bC.text = ctrl.text.trim(); }); Navigator.pop(ctx); } },
            style: FilledButton.styleFrom(backgroundColor: C.accent), child: const Text("OK"))]));
    }
  }

  void _submit() {
    if (nC.text.trim().isEmpty) { return; }
    if (!widget.isEdit && cat == null) { return; }
    final prix = widget.isMobile ? (double.tryParse(pC.text) ?? 0) : (double.tryParse(pS) ?? 0);
    final stock = widget.isMobile ? (int.tryParse(sC.text) ?? 0) : (int.tryParse(sS) ?? 0);
    widget.onSave(nC.text.trim(), prix, stock, cat, bC.text.trim());
  }

  @override
  Widget build(BuildContext ctx) {
    if (!widget.isMobile && !txtFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) { if (!_df.hasFocus && !txtFocus) { _df.requestFocus(); } });
    }
    final nk = ["7","8","9","4","5","6","1","2","3",".","0","⌫"];

    Widget content = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(widget.isEdit ? "Modifier" : "Nouveau Produit", style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      const SizedBox(height: 16),
      TextField(controller: nC, focusNode: widget.isMobile ? null : _tf, autofocus: true, decoration: _deco("Nom du produit")),
      const SizedBox(height: 10),
      // Barcode
      Row(children: [
        Expanded(child: TextField(controller: bC, decoration: _deco("Code-barre").copyWith(prefixIcon: const Icon(Icons.qr_code_rounded, size: 18)))),
        const SizedBox(width: 8),
        SizedBox(height: 46, child: FilledButton.icon(onPressed: _scanBarcode,
          icon: Icon(widget.isMobile ? Icons.camera_alt_rounded : Icons.qr_code_scanner_rounded, size: 18),
          label: Text(widget.isMobile ? "Scan" : "Scan", style: const TextStyle(fontSize: 12)),
          style: FilledButton.styleFrom(backgroundColor: C.greenDk, padding: const EdgeInsets.symmetric(horizontal: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))))),
      ]),
      const SizedBox(height: 10),
      // Prix & Stock
      if (widget.isMobile) ...[
        Row(children: [
          Expanded(child: TextField(controller: pC, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: _deco("Prix (DT)"))),
          const SizedBox(width: 10),
          Expanded(child: TextField(controller: sC, keyboardType: TextInputType.number, decoration: _deco("Stock"))),
        ]),
      ] else ...[
        Row(children: [_fBox("prix", "PRIX", pS, Icons.payments_rounded, true), const SizedBox(width: 12), _fBox("stock", "STOCK", sS, Icons.inventory_2_rounded, false)]),
        const SizedBox(height: 8),
        Container(padding: const EdgeInsets.all(6), decoration: BoxDecoration(color: const Color(0xFFFAFBFC), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFF1F5F9))),
          child: GridView.count(shrinkWrap: true, crossAxisCount: 3, mainAxisSpacing: 5, crossAxisSpacing: 5, childAspectRatio: 2.6, physics: const NeverScrollableScrollPhysics(),
            children: nk.map((k) {
              Color fg = C.dark, bg = Colors.white;
              if (k == "⌫") { fg = C.amber; }
              if (k == "." && af == "stock") { fg = _a(C.t2, 0.3); bg = const Color(0xFFF8FAFC); }
              return InkWell(borderRadius: BorderRadius.circular(8), onTap: () { _np(k); },
                child: Container(decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE2E8F0))),
                  alignment: Alignment.center, child: Text(k, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: fg))));
            }).toList())),
        const SizedBox(height: 4),
        SizedBox(width: double.infinity, height: 34, child: TextButton(onPressed: () { _np("C"); },
          style: TextButton.styleFrom(backgroundColor: _a(C.red, 0.06), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
          child: const Text("C  Effacer", style: TextStyle(color: C.red, fontWeight: FontWeight.w700, fontSize: 13)))),
      ],
      // Category
      if (!widget.isEdit && widget.cats != null) ...[
        const SizedBox(height: 10),
        Container(width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5)),
          child: DropdownButtonHideUnderline(child: DropdownButton<String>(hint: const Text("Catégorie"), value: cat, isExpanded: true, isDense: true,
            items: widget.cats!.where((d) => safeStr(d, 'nom_categorie').isNotEmpty).map((d) => DropdownMenuItem(value: d.id, child: Text(safeStr(d, 'nom_categorie')))).toList(),
            onChanged: (v) { setState(() { cat = v; }); }))),
      ],
      const SizedBox(height: 16),
      Row(children: [
        Expanded(child: OutlinedButton(onPressed: () { Navigator.pop(ctx); }, style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))), child: const Text("Annuler"))),
        const SizedBox(width: 10),
        Expanded(child: FilledButton(onPressed: _submit, style: FilledButton.styleFrom(backgroundColor: C.accent, padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
          child: Text(widget.isEdit ? "Enregistrer" : "Ajouter"))),
      ]),
    ]);

    final dialog = Dialog(insetPadding: const EdgeInsets.all(16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(padding: const EdgeInsets.all(20), child: SingleChildScrollView(child: content))));

    if (widget.isMobile) { return dialog; }
    return KeyboardListener(focusNode: _df, onKeyEvent: _kbHandler, child: dialog);
  }

  Widget _fBox(String f, String l, String v, IconData ic, bool dt) {
    final a = af == f && !txtFocus;
    return Expanded(child: GestureDetector(
      onTap: () { _tf.unfocus(); setState(() { af = f; txtFocus = false; }); Future.delayed(const Duration(milliseconds: 50), () { if (mounted) { _df.requestFocus(); } }); },
      child: AnimatedContainer(duration: const Duration(milliseconds: 150), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: a ? C.accent : const Color(0xFFE2E8F0), width: a ? 2.5 : 1.5), color: a ? _a(C.accent, 0.04) : Colors.white),
        child: Row(children: [
          Icon(ic, size: 16, color: a ? C.accent : C.t3), const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: a ? C.accent : C.t3)),
            Text(v.isEmpty ? "0" : v, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: v.isEmpty ? _a(C.t2, 0.3) : (a ? C.accent : C.dark)))])),
          if (dt) const Text("DT", style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.t3)),
          if (a) Container(margin: const EdgeInsets.only(left: 6), width: 7, height: 7, decoration: const BoxDecoration(shape: BoxShape.circle, color: C.accent)),
        ]))));
  }
}

// ══════════════════
// 3. CAISSE
// ══════════════════
class CaisseScreen extends StatefulWidget {
  const CaisseScreen({super.key});
  @override
  State<CaisseScreen> createState() => _CaisseState();
}

class _CaisseState extends State<CaisseScreen> {
  final _db = FirebaseFirestore.instance;
  final _fn = FocusNode();
  List<Map<String, dynamic>> panier = [];
  String qte = "";
  String? selCat;
  bool flash = false, showCart = false;
  String search = "";
  List<QueryDocumentSnapshot>? _catDocs;
  String _barBuf = "";
  DateTime _lastKey = DateTime.now();

  double get total => panier.fold(0.0, (t, i) => t + ((i['prix'] as num) * (i['qty'] as num)));
  @override
  void dispose() { _fn.dispose(); super.dispose(); }

  void _logout() { Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const AuthScreen())); }

  // ── Scan button handler ──
  void _openScan() {
    final mob = isMobile(context);
    if (mob) {
      // Camera scanner on mobile
      showDialog(context: context, builder: (_) => _CameraScanDialog(onScanned: (code) { _lookupBarcode(code); }));
    } else {
      // Manual input on desktop (USB scanner auto-fills)
      final ctrl = TextEditingController();
      showDialog(context: context, builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(children: [
          Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: _a(C.greenDk, 0.1), borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.qr_code_scanner_rounded, color: C.greenDk, size: 22)),
          const SizedBox(width: 12),
          const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text("Scanner", style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            Text("USB ou saisie manuelle", style: TextStyle(fontSize: 11, color: C.t3)),
          ])]),
        content: TextField(controller: ctrl, autofocus: true,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: 2),
          decoration: _deco("Code-barre").copyWith(prefixIcon: const Icon(Icons.qr_code_rounded, size: 20, color: C.greenDk)),
          onSubmitted: (v) { if (v.trim().isNotEmpty) { Navigator.pop(ctx); _lookupBarcode(v.trim()); } }),
        actions: [TextButton(onPressed: () { Navigator.pop(ctx); }, child: const Text("Annuler")),
          FilledButton.icon(onPressed: () { if (ctrl.text.trim().isNotEmpty) { Navigator.pop(ctx); _lookupBarcode(ctrl.text.trim()); } },
            icon: const Icon(Icons.search_rounded, size: 18), label: const Text("Rechercher"),
            style: FilledButton.styleFrom(backgroundColor: C.greenDk))]));
    }
  }

  Future<void> _lookupBarcode(String code) async {
    final snap = await _db.collection('produits').where('code_barre', isEqualTo: code).limit(1).get();
    if (!mounted) { return; }
    if (snap.docs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("❌ Code inconnu: $code"), backgroundColor: C.red, behavior: SnackBarBehavior.floating, margin: const EdgeInsets.all(16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))));
      return;
    }
    final doc = snap.docs.first; final p = doc.data();
    final nom = sMs(p, 'nom_produit'); final prix = sMn(p, 'prix_produit').toDouble(); final stk = sMn(p, 'quantite').toInt();
    if (stk <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("⚠️ $nom en rupture!"), backgroundColor: C.red, behavior: SnackBarBehavior.floating, margin: const EdgeInsets.all(16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))));
      return;
    }
    final qty = qte.isEmpty ? 1 : (int.tryParse(qte) ?? 1);
    _addToCart(doc.id, nom, prix, qty > stk ? stk : qty, stk);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("✅ $nom ajouté"), backgroundColor: C.greenDk, behavior: SnackBarBehavior.floating, duration: const Duration(seconds: 2), margin: const EdgeInsets.all(16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))));
  }

  void _addToCart(String id, String nom, double prix, int qty, int stk) {
    final ex = panier.indexWhere((x) => x['id'] == id);
    setState(() {
      if (ex >= 0) { final nq = (panier[ex]['qty'] as int) + qty; if (nq > stk) { return; } panier[ex] = {...panier[ex], 'qty': nq}; }
      else { panier.add({'id': id, 'nom': nom, 'prix': prix, 'qty': qty}); }
      qte = "";
    });
    final remaining = stk - qty;
    if (remaining <= 5 && remaining > 0) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("⚠️ $nom: $remaining restants"), backgroundColor: C.amber, behavior: SnackBarBehavior.floating, duration: const Duration(seconds: 3), margin: const EdgeInsets.all(16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))));
    }
  }

  @override
  Widget build(BuildContext ctx) {
    final mob = isMobile(ctx);
    WidgetsBinding.instance.addPostFrameCallback((_) { if (!mob && !_fn.hasFocus && search.isEmpty) { _fn.requestFocus(); } });
    if (mob) { return _buildMob(ctx); }
    return KeyboardListener(focusNode: _fn, onKeyEvent: _kh,
      child: Scaffold(backgroundColor: C.surface, body: Stack(children: [
        Row(children: [SizedBox(width: 340, child: _cart(false)), Expanded(child: Column(children: [_bar(false), Expanded(child: _grid(false))])), SizedBox(width: 100, child: _catSide())]),
        if (flash) _flashW()])));
  }

  Widget _buildMob(BuildContext ctx) => Scaffold(backgroundColor: C.surface,
    appBar: AppBar(backgroundColor: C.sidebar, foregroundColor: C.t1,
      title: Text(showCart ? "Panier (${panier.length})" : "Caisse", style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
      leading: IconButton(icon: const Icon(Icons.logout_rounded, size: 18), onPressed: _logout),
      actions: [
        if (!showCart) ...[
          IconButton(icon: const Icon(Icons.qr_code_scanner_rounded, size: 20), tooltip: "Scanner", onPressed: _openScan),
          PopupMenuButton<String?>(icon: const Icon(Icons.filter_list_rounded, size: 20), onSelected: (v) { setState(() { selCat = v; }); },
            itemBuilder: (_) => [const PopupMenuItem(value: null, child: Text("Tous")), ...(_catDocs ?? []).map((d) { final n = safeStr(d, 'nom_categorie'); return PopupMenuItem(value: d.id, child: Text(n.isEmpty ? "?" : n)); })]),
        ],
        Stack(children: [
          IconButton(icon: Icon(showCart ? Icons.grid_view_rounded : Icons.shopping_cart_rounded, size: 20), onPressed: () { setState(() { showCart = !showCart; }); }),
          if (panier.isNotEmpty && !showCart) Positioned(right: 6, top: 6, child: Container(padding: const EdgeInsets.all(3), decoration: const BoxDecoration(color: C.red, shape: BoxShape.circle),
            child: Text("${panier.length}", style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w700))))]),
      ]),
    body: SafeArea(child: Stack(children: [if (showCart) _cart(true) else Column(children: [_bar(true), Expanded(child: _grid(true))]), if (flash) _flashW()])),
    bottomNavigationBar: showCart ? _mobPay() : null);

  Widget _flashW() => Container(color: _a(C.green, 0.12), alignment: Alignment.center, child: const Icon(Icons.check_circle_rounded, color: C.green, size: 64));

  Widget _bar(bool mob) => Padding(padding: EdgeInsets.fromLTRB(mob ? 12 : 16, mob ? 8 : 12, mob ? 12 : 16, 0),
    child: Row(children: [
      Expanded(child: TextField(onChanged: (v) { setState(() { search = v.toLowerCase(); }); },
        decoration: InputDecoration(hintText: "Rechercher...", hintStyle: TextStyle(color: _a(C.t2, 0.6), fontSize: 14),
          prefixIcon: Icon(Icons.search_rounded, color: _a(C.t3, 0.5), size: 20),
          suffixIcon: search.isNotEmpty ? IconButton(icon: const Icon(Icons.clear, size: 18), onPressed: () { setState(() { search = ""; }); }) : null,
          filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none), contentPadding: const EdgeInsets.symmetric(vertical: 10)))),
      const SizedBox(width: 8),
      SizedBox(height: 44, child: FilledButton.icon(onPressed: _openScan,
        icon: const Icon(Icons.qr_code_scanner_rounded, size: 20),
        label: Text(mob ? "" : "Scanner", style: const TextStyle(fontSize: 12)),
        style: FilledButton.styleFrom(backgroundColor: C.greenDk, padding: EdgeInsets.symmetric(horizontal: mob ? 10 : 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))))),
    ]));

  Widget _cart(bool mob) => Container(color: Colors.white, child: Column(children: [
    if (!mob) Container(width: double.infinity, padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
      decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF0F172A), Color(0xFF1E293B)])),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text("TOTAL", style: TextStyle(color: C.t3, fontSize: 9, letterSpacing: 2, fontWeight: FontWeight.w600)), const SizedBox(height: 2),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text("${total.toStringAsFixed(3)} DT", style: const TextStyle(color: C.green, fontSize: 34, fontWeight: FontWeight.w800)))])),
    if (mob) Container(width: double.infinity, padding: const EdgeInsets.all(14), color: C.surfaceAlt,
      child: Text("Total: ${total.toStringAsFixed(3)} DT", style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: C.accent))),
    Expanded(child: panier.isEmpty ? const Center(child: Text("Panier vide", style: TextStyle(color: C.t2, fontSize: 13)))
      : ListView.builder(itemCount: panier.length, padding: const EdgeInsets.symmetric(vertical: 4), itemBuilder: (_, i) {
          final it = panier[i]; final sub = (it['prix'] as num).toDouble() * (it['qty'] as num).toDouble();
          return Dismissible(key: ValueKey("${it['id']}_$i"), direction: DismissDirection.endToStart, onDismissed: (_) { setState(() { panier.removeAt(i); }); },
            background: Container(color: _a(C.red, 0.1), alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 16), child: const Icon(Icons.delete, color: C.red, size: 18)),
            child: ListTile(dense: true, visualDensity: VisualDensity.compact,
              title: Text(it['nom'], style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              subtitle: Text("${it['qty']}×${(it['prix'] as num).toStringAsFixed(3)}=${sub.toStringAsFixed(3)}", style: const TextStyle(color: C.t3, fontSize: 11)),
              trailing: GestureDetector(onTap: () { setState(() { panier.removeAt(i); }); },
                child: Container(width: 24, height: 24, decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), color: const Color(0xFFFEF2F2)),
                  alignment: Alignment.center, child: const Icon(Icons.close, color: C.red, size: 12))))); })),
    if (!mob) _numpad(),
    if (!mob) InkWell(onTap: _logout, child: Container(padding: const EdgeInsets.symmetric(vertical: 10), decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFE2E8F0)))),
      child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [Text("↩ Déconnexion", style: TextStyle(color: C.t2, fontSize: 11, fontWeight: FontWeight.w600))]))),
  ]));

  Widget _mobPay() => SafeArea(child: Container(padding: const EdgeInsets.all(10), color: Colors.white,
    child: Row(children: [
      Expanded(child: FilledButton(onPressed: () { setState(() { panier.clear(); qte = ""; }); },
        style: FilledButton.styleFrom(backgroundColor: C.red, padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))), child: const Text("VIDER"))),
      const SizedBox(width: 8),
      Expanded(flex: 2, child: FilledButton(onPressed: _pay,
        style: FilledButton.styleFrom(backgroundColor: panier.isNotEmpty ? C.greenDk : C.t2, padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
        child: Text("PAYER ${total.toStringAsFixed(3)}"))),
    ])));

  Widget _numpad() {
    final keys = ["7","8","9","C","4","5","6","⌫","1","2","3","0"];
    return Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: const Color(0xFFFAFBFC), border: Border(top: BorderSide(color: Colors.grey.shade200))),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text("Qté: ${qte.isEmpty ? '1' : qte}", style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: qte.isNotEmpty ? C.accent : C.t2)),
        const SizedBox(height: 4),
        GridView.count(shrinkWrap: true, crossAxisCount: 4, mainAxisSpacing: 4, crossAxisSpacing: 4, childAspectRatio: 2.4, physics: const NeverScrollableScrollPhysics(),
          children: keys.map((k) {
            Color fg = C.card, bg = Colors.white;
            if (k == "C") { fg = C.red; bg = const Color(0xFFFEF2F2); }
            if (k == "⌫") { fg = C.amber; }
            return InkWell(borderRadius: BorderRadius.circular(6), onTap: () { setState(() { if (k == "C") { qte = ""; } else if (k == "⌫") { if (qte.isNotEmpty) { qte = qte.substring(0, qte.length - 1); } } else { qte += k; } }); },
              child: Container(decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6), border: Border.all(color: const Color(0xFFE2E8F0))),
                alignment: Alignment.center, child: Text(k, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: fg))));
          }).toList()),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(child: SizedBox(height: 40, child: FilledButton(onPressed: () { setState(() { panier.clear(); qte = ""; }); },
            style: FilledButton.styleFrom(backgroundColor: C.red, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))), child: const Text("VIDER", style: TextStyle(fontWeight: FontWeight.w800))))),
          const SizedBox(width: 6),
          Expanded(flex: 2, child: SizedBox(height: 40, child: FilledButton(onPressed: _pay,
            style: FilledButton.styleFrom(backgroundColor: panier.isNotEmpty ? C.greenDk : C.t2, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
            child: const Text("💳 PAYER", style: TextStyle(fontWeight: FontWeight.w800))))),
        ])]));
  }

  Widget _grid(bool mob) {
    Query q = _db.collection('produits');
    if (selCat != null) { q = q.where('id_categorie', isEqualTo: selCat); }
    return StreamBuilder<QuerySnapshot>(stream: q.snapshots(), builder: (_, snap) {
      if (!snap.hasData) { return const Center(child: CircularProgressIndicator(color: C.accent)); }
      var docs = snap.data!.docs;
      if (search.isNotEmpty) { docs = docs.where((d) => sMs(d.data() as Map<String, dynamic>, 'nom_produit').toLowerCase().contains(search)).toList(); }
      if (docs.isEmpty) { return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.search_off_rounded, size: 40, color: _a(C.t2, 0.4)), const SizedBox(height: 8), const Text("Aucun produit", style: TextStyle(color: C.t2))])); }
      return LayoutBuilder(builder: (_, cst) {
        final cols = mob ? 2 : (cst.maxWidth > 600 ? 4 : 3);
        return GridView.builder(padding: EdgeInsets.all(mob ? 10 : 14),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: cols, mainAxisSpacing: mob ? 8 : 10, crossAxisSpacing: mob ? 8 : 10, childAspectRatio: mob ? 0.9 : 0.85),
          itemCount: docs.length, itemBuilder: (_, i) {
            final doc = docs[i]; final p = doc.data() as Map<String, dynamic>;
            final stk = sMn(p, 'quantite').toInt(); final out = stk <= 0; final low = stk > 0 && stk < 5;
            final nom = sMs(p, 'nom_produit'); final prix = sMn(p, 'prix_produit').toDouble();
            return _PC(nom: nom, prix: prix, stk: stk, out: out, low: low, mob: mob, onTap: () {
              if (out) { ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("⚠️ $nom en rupture!"), backgroundColor: C.red, behavior: SnackBarBehavior.floating, margin: const EdgeInsets.all(16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)))); return; }
              if (mob) { _mobAdd(doc, nom, prix, stk); return; }
              final qty = qte.isEmpty ? 1 : (int.tryParse(qte) ?? 1);
              if (qty <= 0 || qty > stk) { return; }
              _addToCart(doc.id, nom, prix, qty, stk);
            });
          });
      });
    });
  }

  void _mobAdd(DocumentSnapshot doc, String nom, double prix, int max) {
    int qty = 1;
    showModalBottomSheet(context: context, shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (ctx) => StatefulBuilder(builder: (_, ss) => Padding(padding: const EdgeInsets.all(20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(nom, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)), const SizedBox(height: 2),
          Text("${prix.toStringAsFixed(3)} DT", style: const TextStyle(color: C.accent, fontWeight: FontWeight.w700, fontSize: 15)),
          const SizedBox(height: 16),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton.filled(onPressed: qty > 1 ? () { ss(() { qty--; }); } : null, icon: const Icon(Icons.remove, size: 18)),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Text("$qty", style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800))),
            IconButton.filled(onPressed: qty < max ? () { ss(() { qty++; }); } : null, icon: const Icon(Icons.add, size: 18)),
          ]),
          Text("Max: $max", style: const TextStyle(color: C.t3, fontSize: 11)), const SizedBox(height: 16),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: () { _addToCart(doc.id, nom, prix, qty, max); Navigator.pop(ctx); },
            style: FilledButton.styleFrom(backgroundColor: C.accent, padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            child: Text("Ajouter $qty"))),
        ]))));
  }

  Widget _catSide() => Container(color: C.sidebar, child: Column(children: [
    Container(padding: const EdgeInsets.symmetric(vertical: 12), decoration: BoxDecoration(border: Border(bottom: BorderSide(color: _a(C.border, 0.3)))),
      child: const Center(child: Text("FILTRES", style: TextStyle(color: C.t3, fontSize: 8, letterSpacing: 2, fontWeight: FontWeight.w600)))),
    Expanded(child: StreamBuilder<QuerySnapshot>(stream: _db.collection('categories').snapshots(), builder: (_, snap) {
      if (!snap.hasData) { return const SizedBox(); } _catDocs = snap.data!.docs;
      return ListView(children: [
        _cB("TOUS", selCat == null, () { setState(() { selCat = null; }); }),
        ...snap.data!.docs.map((d) { final n = safeStr(d, 'nom_categorie'); if (n.isEmpty) { return const SizedBox.shrink(); }
          return _cB(n.toUpperCase(), selCat == d.id, () { setState(() { selCat = d.id; }); }); })]); }))]));

  Widget _cB(String l, bool a, VoidCallback t) => InkWell(onTap: t,
    child: Container(padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
      decoration: BoxDecoration(color: a ? _a(C.accent, 0.15) : Colors.transparent, border: Border(left: BorderSide(color: a ? C.accent : Colors.transparent, width: 3))),
      child: Text(l, style: TextStyle(color: a ? C.accentSoft : C.t3, fontSize: 9, fontWeight: FontWeight.w700), textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, maxLines: 2)));

  void _kh(KeyEvent e) {
    if (e is! KeyDownEvent) { return; }
    final now = DateTime.now(); final gap = now.difference(_lastKey).inMilliseconds; _lastKey = now;
    final ch = e.character;
    if (ch != null && ch.length == 1 && gap < 60) { _barBuf += ch; return; }
    if ((e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.numpadEnter) && _barBuf.length >= 4) {
      final code = _barBuf; _barBuf = ""; _lookupBarcode(code); return;
    }
    if (gap >= 60) { _barBuf = ""; }
    final d = getDigit(e);
    if (d != null) { setState(() { qte += d; }); }
    else if (e.logicalKey == LogicalKeyboardKey.backspace && qte.isNotEmpty) { setState(() { qte = qte.substring(0, qte.length - 1); }); }
    else if (e.logicalKey == LogicalKeyboardKey.escape) { setState(() { qte = ""; }); }
    else if (e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.numpadEnter) { _pay(); }
    else if (e.logicalKey == LogicalKeyboardKey.numpadAdd) { final c = int.tryParse(qte) ?? 1; setState(() { qte = "${c + 1}"; }); }
    else if (e.logicalKey == LogicalKeyboardKey.numpadSubtract) { final c = int.tryParse(qte) ?? 1; if (c > 1) { setState(() { qte = "${c - 1}"; }); } }
  }

  void _pay() async {
    if (panier.isEmpty) { return; }
    final b = _db.batch();
    b.set(_db.collection('ventes').doc(), {'date_ventes': FieldValue.serverTimestamp(), 'prix_ventes': total, 'produits': panier});
    for (var i in panier) { b.update(_db.collection('produits').doc(i['id']), {'quantite': FieldValue.increment(-(i['qty'] as int))}); }
    await b.commit();
    setState(() { panier.clear(); flash = true; showCart = false; });
    Future.delayed(const Duration(milliseconds: 900), () { if (mounted) { setState(() { flash = false; }); } });
  }
}

// ── Product Card ──
class _PC extends StatefulWidget {
  final String nom; final double prix; final int stk; final bool out, low, mob; final VoidCallback onTap;
  const _PC({required this.nom, required this.prix, required this.stk, required this.out, required this.low, required this.mob, required this.onTap});
  @override
  State<_PC> createState() => _PCState();
}

class _PCState extends State<_PC> {
  bool p = false;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) { setState(() { p = true; }); },
      onTapUp: (_) { setState(() { p = false; }); widget.onTap(); },
      onTapCancel: () { setState(() { p = false; }); },
      child: AnimatedScale(scale: p ? 0.97 : 1.0, duration: const Duration(milliseconds: 80),
        child: AnimatedContainer(duration: const Duration(milliseconds: 80), padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: widget.out ? C.surfaceAlt : widget.low ? _a(C.red, 0.05) : (p ? _a(C.accent, 0.04) : Colors.white),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: p ? _a(C.accent, 0.5) : widget.low ? _a(C.red, 0.25) : _a(Colors.black, 0.04), width: 1.5),
            boxShadow: [BoxShadow(color: _a(Colors.black, p ? 0.06 : 0.03), blurRadius: p ? 8 : 5, offset: Offset(0, p ? 2 : 1))]),
          child: Opacity(opacity: widget.out ? 0.45 : 1,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(widget.out ? Icons.block_rounded : Icons.inventory_2_rounded, color: widget.out ? C.t2 : (widget.low ? C.red : C.accent), size: widget.mob ? 18 : 22),
              const SizedBox(height: 4),
              Expanded(child: Center(child: Text(widget.nom, style: TextStyle(fontWeight: FontWeight.w700, fontSize: widget.mob ? 11 : 12, height: 1.2),
                textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis))),
              FittedBox(fit: BoxFit.scaleDown, child: Text("${widget.prix.toStringAsFixed(3)} DT",
                style: TextStyle(fontWeight: FontWeight.w800, color: widget.low ? C.red : C.accent, fontSize: widget.mob ? 13 : 14))),
              const SizedBox(height: 2),
              Text(widget.out ? "Rupture" : "Stock: ${widget.stk}",
                style: TextStyle(fontSize: widget.mob ? 9 : 10, fontWeight: FontWeight.w700, color: widget.out ? C.red : (widget.low ? C.red : C.t2))),
            ])))));
  }
}