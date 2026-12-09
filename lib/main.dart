import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:app_links/app_links.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:share_plus/share_plus.dart';

import 'config.dart';
import 'services.dart';
import 'splash.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final raw = await rootBundle.loadString('assets/app_config.json');
  final cfg = AppConfig(Map<String, dynamic>.from(jsonDecode(raw) as Map));
  if (cfg.admobBanner != null) {
    try {
      await MobileAds.instance.initialize();
    } catch (_) {}
  }
  runApp(WebApp(cfg));
}

class WebApp extends StatelessWidget {
  const WebApp(this.cfg, {super.key});
  final AppConfig cfg;
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: cfg.name,
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(seedColor: cfg.primary, primary: cfg.primary, secondary: cfg.accent),
        ),
        home: Shell(cfg),
      );
}

class Shell extends StatefulWidget {
  const Shell(this.cfg, {super.key});
  final AppConfig cfg;
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int index = 0;
  bool showSplash = true;
  bool offline = false;
  late final List<String> urls;
  final Map<int, InAppWebViewController> ctrls = {};
  final Map<int, double> progress = {};
  StreamSubscription<List<ConnectivityResult>>? _connSub;
  StreamSubscription<Uri>? _linkSub;
  BannerAd? _banner;
  bool _bannerLoaded = false;

  AppConfig get cfg => widget.cfg;

  @override
  void initState() {
    super.initState();
    final t = cfg.tabs;
    urls = t.isEmpty ? [cfg.url] : t.map((e) => e['url'].toString()).toList();
    _initConnectivity();
    initOneSignal(cfg);
    dailyPing(cfg);
    _loadBanner();
    _initDeepLinks();
  }

  Future<void> _initDeepLinks() async {
    try {
      final al = AppLinks();
      final first = await al.getInitialLink();
      if (first != null) _openLink(first);
      _linkSub = al.uriLinkStream.listen(_openLink);
    } catch (_) {}
  }

  void _openLink(Uri u) {
    if (u.scheme != 'https' && u.scheme != 'http') return;
    if (!cfg.hostAllowed(u.host)) return;
    final c = ctrls[0];
    if (c != null) c.loadUrl(urlRequest: URLRequest(url: WebUri(u.toString())));
  }

  bool _isOffline(List<ConnectivityResult> r) => r.isEmpty || r.every((e) => e == ConnectivityResult.none);

  Future<void> _initConnectivity() async {
    try {
      final r = await Connectivity().checkConnectivity();
      if (mounted) setState(() => offline = _isOffline(r));
    } catch (_) {}
    _connSub = Connectivity().onConnectivityChanged.listen((r) {
      final off = _isOffline(r);
      if (!mounted || off == offline) return;
      setState(() => offline = off);
      if (!off) ctrls[index]?.reload();
    });
  }

  void _loadBanner() {
    final id = cfg.admobBanner;
    if (id == null) return;
    _banner = BannerAd(
      adUnitId: id,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (_) => mounted ? setState(() => _bannerLoaded = true) : null,
        onAdFailedToLoad: (ad, _) {
          ad.dispose();
          if (mounted) setState(() => _banner = null);
        },
      ),
    )..load();
  }

  void _onSplashDone() {
    if (!mounted) return;
    setState(() => showSplash = false);
    requestConfiguredPermissions(cfg);
    // Diyalog için ilk karenin çizilmesini bekle.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) checkUpdate(context, cfg);
    });
  }

  @override
  void dispose() {
    _connSub?.cancel();
    _linkSub?.cancel();
    _banner?.dispose();
    super.dispose();
  }

  UnmodifiableListView<UserScript> _scripts() {
    final list = <UserScript>[];
    final css = cfg.customCss;
    if (css != null) {
      list.add(UserScript(
        source: "(function(){var s=document.createElement('style');s.textContent=${jsonEncode(css)};"
            "(document.head||document.documentElement).appendChild(s);})();",
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END,
      ));
    }
    final js = cfg.customJs;
    if (js != null) {
      list.add(UserScript(source: js, injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END));
    }
    return UnmodifiableListView(list);
  }

  Widget page(int i) => Stack(children: [
        InAppWebView(
          initialUrlRequest: URLRequest(url: WebUri(urls[i])),
          initialUserScripts: _scripts(),
          initialSettings: InAppWebViewSettings(
            javaScriptEnabled: true,
            mediaPlaybackRequiresUserGesture: false,
            allowsInlineMediaPlayback: true,
            useShouldOverrideUrlLoading: true,
            allowsBackForwardNavigationGestures: true,
            geolocationEnabled: cfg.permLocation,
            allowFileAccess: cfg.permFiles,
          ),
          pullToRefreshController: cfg.pull
              ? PullToRefreshController(
                  settings: PullToRefreshSettings(color: cfg.primary),
                  onRefresh: () async => ctrls[i]?.reload(),
                )
              : null,
          onWebViewCreated: (c) => ctrls[i] = c,
          onProgressChanged: (c, p) => setState(() => progress[i] = p / 100),
          onLoadStop: (c, _) => setState(() => progress[i] = 1),
          onPermissionRequest: (c, req) async {
            final ok = <PermissionResourceType>[
              if (cfg.permCamera) PermissionResourceType.CAMERA,
              if (cfg.permMic) PermissionResourceType.MICROPHONE,
              if (cfg.permCamera && cfg.permMic) PermissionResourceType.CAMERA_AND_MICROPHONE,
              if (cfg.permLocation) PermissionResourceType.GEOLOCATION,
            ];
            final granted = req.resources.where(ok.contains).toList();
            if (granted.length != req.resources.length || granted.isEmpty) {
              return PermissionResponse(resources: req.resources, action: PermissionResponseAction.DENY);
            }
            return PermissionResponse(resources: granted, action: PermissionResponseAction.GRANT);
          },
          onGeolocationPermissionsShowPrompt: (c, origin) async =>
              GeolocationPermissionShowPromptResponse(origin: origin, allow: cfg.permLocation, retain: true),
          shouldOverrideUrlLoading: (c, a) async {
            final uri = a.request.url;
            if (uri == null) return NavigationActionPolicy.ALLOW;
            final s = uri.scheme.toLowerCase();
            if (['about', 'file', 'data', 'blob', 'javascript'].contains(s)) return NavigationActionPolicy.ALLOW;
            if (s == 'http' || s == 'https') {
              if (!a.isForMainFrame || cfg.hostAllowed(uri.host)) return NavigationActionPolicy.ALLOW;
              openExternal(uri.toString());
              return NavigationActionPolicy.CANCEL;
            }
            // tel:, mailto:, intent:, whatsapp: vb. dış uygulamada açılır.
            openExternal(uri.toString());
            return NavigationActionPolicy.CANCEL;
          },
        ),
        if (cfg.loader && (progress[i] ?? 0) < 1)
          LinearProgressIndicator(value: progress[i], color: cfg.accent, minHeight: 2),
      ]);

  Widget _offlineView() {
    final html = cfg.offlineHtml;
    final retry = FilledButton.icon(
      onPressed: () async {
        final r = await Connectivity().checkConnectivity();
        if (!mounted) return;
        final off = _isOffline(r);
        setState(() => offline = off);
        if (!off) ctrls[index]?.reload();
      },
      icon: const Icon(Icons.refresh),
      label: const Text('Tekrar dene'),
    );
    if (html != null) {
      return Column(children: [
        Expanded(child: InAppWebView(initialData: InAppWebViewInitialData(data: html, mimeType: 'text/html', encoding: 'utf-8'))),
        Padding(padding: const EdgeInsets.all(12), child: retry),
      ]);
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.wifi_off, size: 56, color: Colors.grey),
          const SizedBox(height: 16),
          const Text('İnternet bağlantısı yok', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          const Text('Lütfen bağlantınızı kontrol edip tekrar deneyin.', textAlign: TextAlign.center),
          const SizedBox(height: 20),
          retry,
        ]),
      ),
    );
  }

  Widget _floating() {
    final wa = cfg.whatsapp;
    return Positioned(
      right: 16,
      bottom: 16,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (cfg.shareButton)
          FloatingActionButton.small(
            heroTag: 'share',
            backgroundColor: cfg.primary,
            foregroundColor: Colors.white,
            onPressed: () async {
              final u = await ctrls[index]?.getUrl();
              await Share.share((u ?? WebUri(urls[index])).toString());
            },
            child: const Icon(Icons.share),
          ),
        if (cfg.shareButton && wa != null) const SizedBox(height: 12),
        if (wa != null)
          FloatingActionButton(
            heroTag: 'wa',
            backgroundColor: const Color(0xFF25D366),
            foregroundColor: Colors.white,
            onPressed: () => openExternal('https://wa.me/$wa'),
            child: const Icon(Icons.chat),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tabs = cfg.tabs;
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.dark);
    if (showSplash) return SplashView(cfg: cfg, onDone: _onSplashDone);

    final nav = tabs.length > 1
        ? NavigationBar(
            selectedIndex: index,
            indicatorColor: cfg.accent.withOpacity(.25),
            onDestinationSelected: (i) => setState(() => index = i),
            destinations: [
              for (final t in tabs)
                NavigationDestination(
                    icon: const Icon(Icons.circle_outlined),
                    selectedIcon: const Icon(Icons.circle),
                    label: (t['title'] ?? '').toString())
            ],
          )
        : null;
    final banner = (_banner != null && _bannerLoaded)
        ? SizedBox(
            width: _banner!.size.width.toDouble(),
            height: _banner!.size.height.toDouble(),
            child: AdWidget(ad: _banner!),
          )
        : null;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await ctrls[index]?.canGoBack() ?? false) {
          ctrls[index]!.goBack();
        } else {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: Stack(children: [
            IndexedStack(index: index, children: List.generate(urls.length, page)),
            if (offline) Positioned.fill(child: Container(color: Colors.white, child: _offlineView())),
            if (!offline && (cfg.whatsapp != null || cfg.shareButton)) _floating(),
          ]),
        ),
        bottomNavigationBar: (nav == null && banner == null)
            ? null
            : SafeArea(
                top: false,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (banner != null) banner,
                  if (nav != null) nav,
                ]),
              ),
      ),
    );
  }
}
