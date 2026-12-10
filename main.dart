import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sing_box/sing_box.dart';

const bg = Color(0xFF06111F);
const panel = Color(0xFF10243A);
const cyan = Color(0xFF12E6E3);
const muted = Color(0xFF9AB4CC);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SingBox.instance.initialize(const SingBoxOptions(
    android: SingBoxAndroidOptions(notificationTitle: 'NAEEM VPN'),
  ));
  runApp(const NaeemVpnApp());
}

class ServerProfile {
  final String link;
  final String name;
  const ServerProfile(this.link, this.name);
  Map<String, String> toMap() => {'link': link, 'name': name};
  factory ServerProfile.fromMap(Map<String, dynamic> map) =>
      ServerProfile(map['link'] as String, map['name'] as String);
}

class NaeemVpnApp extends StatelessWidget {
  const NaeemVpnApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'NAEEM VPN',
    theme: ThemeData.dark().copyWith(
      scaffoldBackgroundColor: bg,
      colorScheme: const ColorScheme.dark(primary: cyan, secondary: cyan, surface: panel),
      snackBarTheme: const SnackBarThemeData(backgroundColor: panel),
      inputDecorationTheme: InputDecorationTheme(
        filled: true, fillColor: const Color(0xFF0A1B2C),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFF24506A))),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFF24506A))),
      ),
    ),
    home: const HomePage(),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final List<ServerProfile> _servers = [];
  StreamSubscription<dynamic>? _statusSub;
  bool _connected = false;
  bool _busy = false;
  bool _serversExpanded = true;
  int _selected = -1;
  String _statusText = 'قطع اتصال';
  String _ping = '-- ms';
  String _error = '';

  @override
  void initState() {
    super.initState();
    _loadServers();
    _connected = SingBox.instance.status.isActive;
    _statusSub = SingBox.instance.watchConnectionStatus().listen((s) {
      if (!mounted) return;
      setState(() {
        _connected = SingBox.instance.status.isActive;
        _statusText = s.name;
      });
    });
  }

  @override
  void dispose() { _statusSub?.cancel(); super.dispose(); }

  Future<void> _loadServers() async {
    final prefs = await SharedPreferences.getInstance();
    final rows = prefs.getStringList('servers') ?? [];
    if (!mounted) return;
    setState(() {
      for (final row in rows) {
        final parts = row.split('\u001f');
        if (parts.length == 2) _servers.add(ServerProfile(parts[0], parts[1]));
      }
      if (_servers.isNotEmpty) _selected = 0;
    });
  }

  Future<void> _saveServers() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('servers', _servers.map((s) => '${s.link}\u001f${s.name}').toList());
  }

  String _guessName(String link) {
    final uri = Uri.tryParse(link.trim());
    final label = uri?.fragment;
    if (label != null && label.isNotEmpty) return Uri.decodeComponent(label);
    return (uri?.scheme.toUpperCase() ?? 'SERVER') + ' Server ${_servers.length + 1}';
  }

  Future<void> _addServer() async {
    final controller = TextEditingController();
    final nameController = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      backgroundColor: panel,
      title: const Text('افزودن سرور'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: nameController, decoration: const InputDecoration(labelText: 'نام سرور (اختیاری)')),
        const SizedBox(height: 12),
        TextField(controller: controller, minLines: 2, maxLines: 5,
          decoration: const InputDecoration(labelText: 'لینک کانفیگ', hintText: 'vless:// یا vmess:// یا trojan://')),
        const SizedBox(height: 8),
        const Text('لینک کانفیگ خصوصی است؛ آن را با دیگران به اشتراک نگذارید.', style: TextStyle(color: muted, fontSize: 11)),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لغو')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ذخیره'))],
    ));
    if (ok == true) {
      final link = controller.text.trim();
      final scheme = Uri.tryParse(link)?.scheme.toLowerCase();
      if (!['vless','vmess','trojan','ss','hysteria2','hysteria','tuic','wireguard','socks','http','https','anytls'].contains(scheme)) {
        _toast('لینک معتبر نیست یا پروتکل پشتیبانی نمی‌شود.');
      } else {
        setState(() { _servers.add(ServerProfile(link, nameController.text.trim().isEmpty ? _guessName(link) : nameController.text.trim())); _selected = _servers.length - 1; });
        await _saveServers();
        _toast('سرور اضافه شد.');
      }
    }
    controller.dispose(); nameController.dispose();
  }

  Future<void> _toggleVpn() async {
    if (_busy) return;
    if (_connected) {
      setState(() { _busy = true; _error = ''; });
      try { await SingBox.instance.disconnect(); }
      catch (e) { _toast('خطا در قطع اتصال: $e'); }
      finally { if (mounted) setState(() { _busy = false; _connected = false; }); }
      return;
    }
    if (_servers.isEmpty || _selected < 0) { _toast('ابتدا یک سرور اضافه و انتخاب کنید.'); return; }
    setState(() { _busy = true; _error = ''; _statusText = 'در حال اتصال…'; });
    try {
      await SingBox.instance.connect(_servers[_selected].link);
      if (mounted) setState(() { _connected = true; _statusText = 'متصل'; });
    } on SingBoxPermissionException {
      _toast('مجوز اتصال VPN داده نشد.');
    } on SingBoxException catch (e) {
      if (mounted) setState(() { _error = e.message; _statusText = 'خطا در اتصال'; });
      _toast('اتصال ناموفق: ${e.message}');
    } catch (e) { _toast('اتصال ناموفق: $e'); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _ping() async {
    if (_selected < 0 || _servers.isEmpty) { _toast('ابتدا سرور انتخاب کنید.'); return; }
    if (!_connected) { _toast('برای تست پینگ، ابتدا به سرور متصل شوید.'); return; }
    setState(() => _ping = '…');
    try {
      final result = await SingBox.instance.pingCurrentServer();
      if (mounted) setState(() => _ping = result.toString());
    } catch (e) { if (mounted) setState(() => _ping = 'ناموفق'); _toast('تست پینگ انجام نشد: $e'); }
  }

  void _toast(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    final current = _selected >= 0 && _selected < _servers.length ? _servers[_selected].name : 'انتخاب نشده';
    return Scaffold(
      body: SafeArea(child: Container(
        decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF071B2B), bg, Color(0xFF030A13)])),
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 24), children: [
          Row(children: [const Icon(Icons.menu_rounded, color: muted, size: 28), const Spacer(), const Icon(Icons.shield_moon_outlined, color: cyan), const SizedBox(width: 8), const Text('NAEEM VPN', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2, fontSize: 20)), const Spacer(), const Icon(Icons.more_vert, color: muted, size: 28)]),
          const SizedBox(height: 24),
          const Icon(Icons.shield_outlined, color: cyan, size: 62),
          const SizedBox(height: 4),
          const Text('NAEEM VPN', textAlign: TextAlign.center, style: TextStyle(fontSize: 31, fontWeight: FontWeight.w900, letterSpacing: 2, color: Colors.white)),
          const Text('SECURE  •  FAST  •  RELIABLE', textAlign: TextAlign.center, style: TextStyle(color: muted, letterSpacing: 2, fontSize: 11)),
          const SizedBox(height: 24),
          Container(padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 18), decoration: BoxDecoration(color: panel.withOpacity(.72), borderRadius: BorderRadius.circular(28), border: Border.all(color: cyan.withOpacity(.22))), child: Column(children: [Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.circle, size: 9, color: _connected ? Colors.greenAccent : Colors.orangeAccent), const SizedBox(width: 8), Text(_connected ? 'CONNECTED' : 'DISCONNECTED', style: const TextStyle(color: muted, letterSpacing: 1.5))]), const SizedBox(height: 5), Text(_connected ? 'اتصال برقرار است' : _statusText == 'در حال اتصال…' ? _statusText : 'برای اتصال ضربه بزنید', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)), if (_error.isNotEmpty) Text(_error, style: const TextStyle(color: Colors.redAccent, fontSize: 11), textAlign: TextAlign.center)])),
          const SizedBox(height: 18),
          Center(child: GestureDetector(onTap: _toggleVpn, child: AnimatedContainer(duration: const Duration(milliseconds: 250), width: 194, height: 194, decoration: BoxDecoration(shape: BoxShape.circle, gradient: const RadialGradient(colors: [Color(0xFF1D4B5B), Color(0xFF071725)]), border: Border.all(color: cyan, width: 5), boxShadow: [BoxShadow(color: cyan.withOpacity(.28), blurRadius: 28, spreadRadius: 7)]), child: Center(child: _busy ? const CircularProgressIndicator(color: cyan) : Icon(Icons.power_settings_new_rounded, color: cyan, size: 88))))),
          const SizedBox(height: 22),
          Row(children: [Expanded(child: _metric(Icons.bolt, 'PING', _ping)), const SizedBox(width: 12), Expanded(child: _metric(Icons.dns, 'SERVER', current))]),
          const SizedBox(height: 18),
          Container(decoration: BoxDecoration(color: panel.withOpacity(.85), borderRadius: BorderRadius.circular(20), border: Border.all(color: cyan.withOpacity(.45))), child: Column(children: [
            ListTile(leading: const Icon(Icons.dns, color: cyan), title: const Text('مدیریت سرورها', style: TextStyle(fontWeight: FontWeight.bold)), trailing: Icon(_serversExpanded ? Icons.expand_less : Icons.expand_more, color: muted), onTap: () => setState(() => _serversExpanded = !_serversExpanded)),
            if (_serversExpanded) ...[
              const Divider(height: 1, color: Color(0xFF29445B)),
              ...List.generate(_servers.length, (i) => RadioListTile<int>(dense: true, value: i, groupValue: _selected, activeColor: cyan, title: Text(_servers[i].name, maxLines: 1, overflow: TextOverflow.ellipsis), subtitle: Text(Uri.tryParse(_servers[i].link)?.scheme.toUpperCase() ?? 'SERVER', style: const TextStyle(color: muted, fontSize: 10)), onChanged: _connected ? null : (v) => setState(() => _selected = v ?? 0), secondary: IconButton(icon: const Icon(Icons.delete_outline, color: Colors.redAccent), onPressed: _connected ? null : () async { setState(() { _servers.removeAt(i); _selected = _servers.isEmpty ? -1 : 0; }); await _saveServers(); })) ),
              ListTile(leading: const Icon(Icons.add_circle_outline, color: cyan), title: const Text('افزودن سرور جدید'), onTap: _addServer),
              ListTile(leading: const Icon(Icons.speed, color: cyan), title: const Text('تست پینگ سرور انتخاب‌شده'), onTap: _ping),
            ]
          ])),
          const SizedBox(height: 22),
          Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: const [ _NavItem(Icons.query_stats, 'آمار اتصال'), _NavItem(Icons.home_rounded, 'خانه', active: true), _NavItem(Icons.settings_outlined, 'تنظیمات') ]),
          const SizedBox(height: 12),
          const Text('نسخه اولیه • اتصال واقعی از طریق sing-box', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF58758D), fontSize: 10)),
        ]),
      )),
    );
  }

  Widget _metric(IconData icon, String title, String value) => Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFF27536B))), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Row(children: [Icon(icon, color: cyan), const SizedBox(width: 8), Text(title, style: const TextStyle(color: muted, fontWeight: FontWeight.bold))]), const SizedBox(height: 8), Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold))]));
}

class _NavItem extends StatelessWidget {
  final IconData icon; final String label; final bool active;
  const _NavItem(this.icon, this.label, {this.active = false});
  @override
  Widget build(BuildContext context) => Column(children: [Icon(icon, color: active ? cyan : muted, size: 25), const SizedBox(height: 4), Text(label, style: TextStyle(color: active ? cyan : muted, fontSize: 11))]);
}
