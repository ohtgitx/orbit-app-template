import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:onesignal_flutter/onesignal_flutter.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'config.dart';

Future<bool> openExternal(String url) async {
  try {
    final u = Uri.parse(url);
    return await launchUrl(u, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

String _uuid() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  String h(int x) => x.toRadixString(16).padLeft(2, '0');
  final s = b.map(h).join();
  return '${s.substring(0, 8)}-${s.substring(8, 12)}-${s.substring(12, 16)}-${s.substring(16, 20)}-${s.substring(20)}';
}

/// İzinli özellikler için çalışma zamanı izinlerini ister.
Future<void> requestConfiguredPermissions(AppConfig cfg) async {
  final list = <Permission>[
    if (cfg.permCamera) Permission.camera,
    if (cfg.permMic) Permission.microphone,
    if (cfg.permLocation) Permission.locationWhenInUse,
  ];
  for (final p in list) {
    try {
      await p.request();
    } catch (_) {}
  }
}

Future<void> initOneSignal(AppConfig cfg) async {
  final id = cfg.onesignalAppId;
  if (id == null) return;
  try {
    OneSignal.initialize(id);
    await OneSignal.Notifications.requestPermission(true);
  } catch (_) {}
}

/// Günde en fazla bir kez ping_url'e device_id gönderir.
Future<void> dailyPing(AppConfig cfg) async {
  final url = cfg.pingUrl;
  if (url == null) return;
  try {
    final sp = await SharedPreferences.getInstance();
    var id = sp.getString('device_id');
    if (id == null) {
      id = _uuid();
      await sp.setString('device_id', id);
    }
    final now = DateTime.now();
    final today = '${now.year}-${now.month}-${now.day}';
    if (sp.getString('last_ping') == today) return;
    final res = await http.post(Uri.parse(url), body: {'device_id': id}).timeout(const Duration(seconds: 10));
    if (res.statusCode >= 200 && res.statusCode < 300) await sp.setString('last_ping', today);
  } catch (_) {}
}

/// Panelden güncel config'i çekip yeni sürüm varsa diyalog gösterir.
Future<void> checkUpdate(BuildContext context, AppConfig cfg) async {
  final url = cfg.configUrl;
  if (url == null) return;
  try {
    final res = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return;
    final data = jsonDecode(res.body);
    final u = data is Map ? data['update'] : null;
    if (u is! Map) return;
    final latest = int.tryParse('${u['latest_build'] ?? ''}');
    final link = u['url']?.toString();
    final force = u['force'] == true || u['force'] == 1 || u['force'] == '1';
    if (latest == null || link == null || link.isEmpty || latest <= cfg.buildId) return;
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: !force,
      builder: (ctx) => PopScope(
        canPop: !force,
        child: AlertDialog(
          title: const Text('Yeni sürüm mevcut'),
          content: Text(force
              ? 'Uygulamayı kullanmaya devam etmek için güncellemeniz gerekiyor.'
              : 'Uygulamanın yeni bir sürümü yayınlandı.'),
          actions: [
            if (!force) TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Sonra')),
            FilledButton(onPressed: () => openExternal(link), child: const Text('Güncelle')),
          ],
        ),
      ),
    );
  } catch (_) {}
}
