import 'package:flutter/material.dart';

Color hexColor(String h, Color fallback) {
  try {
    var s = h.replaceFirst('#', '');
    if (s.length == 3) s = s.split('').map((c) => '$c$c').join();
    return Color(int.parse('FF$s', radix: 16));
  } catch (_) {
    return fallback;
  }
}

class AppConfig {
  AppConfig(this.j);
  final Map<String, dynamic> j;

  String? _s(dynamic v) {
    if (v == null) return null;
    final s = v.toString().trim();
    return s.isEmpty ? null : s;
  }

  Map<String, dynamic> _m(String k) {
    final v = j[k];
    return v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
  }

  bool _b(dynamic v, [bool d = false]) {
    if (v is bool) return v;
    if (v is num) return v != 0;
    if (v is String) return v == '1' || v.toLowerCase() == 'true';
    return d;
  }

  String get name => _s(j['name']) ?? 'App';
  String get url => _s(j['url']) ?? 'https://example.com';
  String? get configUrl => _s(j['config_url']);
  String? get pingUrl => _s(j['ping_url']);
  int get buildId => int.tryParse('${j['build_id'] ?? 0}') ?? 0;
  Color get primary => hexColor(_m('colors')['primary']?.toString() ?? '', const Color(0xFF007AFF));
  Color get accent => hexColor(_m('colors')['accent']?.toString() ?? '', const Color(0xFF34C759));
  Color get splash => hexColor(_m('colors')['splash']?.toString() ?? '', const Color(0xFF1C1C1E));
  bool get pull => _b(j['pull_to_refresh'], true);
  bool get loader => _b(j['show_loader'], true);
  List<Map<String, dynamic>> get tabs => ((j['tabs'] is List ? j['tabs'] : []) as List)
      .whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .where((e) => _s(e['url']) != null)
      .toList();

  bool get permCamera => _b(_m('permissions')['camera']);
  bool get permLocation => _b(_m('permissions')['location']);
  bool get permMic => _b(_m('permissions')['microphone']);
  bool get permFiles => _b(_m('permissions')['files']);

  List<String> get allowlist => ((j['allowlist'] is List ? j['allowlist'] : []) as List)
      .map((e) => e.toString().trim().toLowerCase())
      .where((e) => e.isNotEmpty)
      .toList();
  String? get customCss => _s(j['custom_css']);
  String? get customJs => _s(j['custom_js']);
  String? get whatsapp {
    final d = (_s(j['whatsapp']) ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    return d.isEmpty ? null : d;
  }

  bool get shareButton => _b(j['share_button']);
  String? get splashMediaType => _s(_m('splash_media')['type'])?.toLowerCase();
  String? get splashMediaUrl => _s(_m('splash_media')['url']);
  String? get offlineHtml => _s(j['offline_html']);
  String? get admobBanner => _s(_m('admob')['banner_id']);
  String? get onesignalAppId => _s(j['onesignal_app_id']);

  /// Uygulamanın kendi içinde açılabilen host'lar: ana url, sekmeler ve izin listesi.
  Set<String> get ownHosts {
    final s = <String>{};
    for (final u in [url, ...tabs.map((t) => t['url'].toString())]) {
      final h = Uri.tryParse(u)?.host.toLowerCase();
      if (h != null && h.isNotEmpty) s.add(h);
    }
    return s;
  }

  bool hostAllowed(String host) {
    final h = host.toLowerCase();
    if (h.isEmpty) return true;
    bool match(String a) {
      final base = a.startsWith('www.') ? a.substring(4) : a;
      final hh = h.startsWith('www.') ? h.substring(4) : h;
      return hh == base || hh.endsWith('.$base');
    }
    return ownHosts.any(match) || allowlist.any((a) => match(a.replaceFirst('*.', '')));
  }
}
