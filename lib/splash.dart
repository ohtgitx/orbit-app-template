import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import 'config.dart';

/// Açılış ekranı: görsel/gif/video veya renkli splash. En az 1.2 sn, en çok 6 sn.
class SplashView extends StatefulWidget {
  const SplashView({super.key, required this.cfg, required this.onDone});
  final AppConfig cfg;
  final VoidCallback onDone;
  @override
  State<SplashView> createState() => _SplashViewState();
}

class _SplashViewState extends State<SplashView> {
  static const _min = Duration(milliseconds: 1200);
  static const _max = Duration(seconds: 6);
  bool _minPassed = false;
  bool _ready = false; // medya hazır/bitti
  bool _done = false;
  bool _mediaOk = false;
  VideoPlayerController? _video;
  Timer? _minT, _maxT;

  String? get _type => widget.cfg.splashMediaType;
  String? get _url => widget.cfg.splashMediaUrl;

  @override
  void initState() {
    super.initState();
    _minT = Timer(_min, () {
      _minPassed = true;
      _tryFinish();
    });
    _maxT = Timer(_max, _finish);
    final t = _type, u = _url;
    if (u == null || t == null) {
      _ready = true;
    } else if (t == 'video') {
      _initVideo(u);
    } else {
      _mediaOk = true; // image / gif: Image.network yüklenince _ready olur
    }
  }

  Future<void> _initVideo(String u) async {
    try {
      final c = VideoPlayerController.networkUrl(Uri.parse(u));
      _video = c;
      await c.initialize();
      if (!mounted) return;
      await c.setVolume(0);
      await c.play();
      c.addListener(() {
        final v = c.value;
        if (v.isInitialized && v.duration > Duration.zero && v.position >= v.duration) {
          _ready = true;
          _tryFinish();
        }
      });
      setState(() => _mediaOk = true);
    } catch (_) {
      _ready = true;
      _tryFinish();
    }
  }

  void _tryFinish() {
    if (_minPassed && _ready) _finish();
  }

  void _finish() {
    if (_done) return;
    _done = true;
    if (mounted) widget.onDone();
  }

  @override
  void dispose() {
    _minT?.cancel();
    _maxT?.cancel();
    _video?.dispose();
    super.dispose();
  }

  Widget _fallback() => Center(
        child: Text(widget.cfg.name,
            style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w600)),
      );

  @override
  Widget build(BuildContext context) {
    Widget body = _fallback();
    if (_mediaOk) {
      if (_type == 'video' && _video != null && _video!.value.isInitialized) {
        body = SizedBox.expand(
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: _video!.value.size.width,
              height: _video!.value.size.height,
              child: VideoPlayer(_video!),
            ),
          ),
        );
      } else if (_type != 'video') {
        body = SizedBox.expand(
          child: Image.network(
            _url!,
            fit: BoxFit.cover,
            frameBuilder: (ctx, child, frame, sync) {
              if (frame != null && !_ready) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _ready = true;
                  _tryFinish();
                });
              }
              return frame == null ? _fallback() : child;
            },
            errorBuilder: (ctx, e, s) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _ready = true;
                _tryFinish();
              });
              return _fallback();
            },
          ),
        );
      }
    }
    return Scaffold(backgroundColor: widget.cfg.splash, body: body);
  }
}
