import 'package:flutter/material.dart';

/// 3.0.0 (Apple TV redesign): colours taken from a poster, so a page
/// glows in the colour of the anime on it — like the Apple TV app.
class PosterTint {
  static final Map<String, Color> _cache = <String, Color>{};
  static final Map<String, Future<Color?>> _pending =
      <String, Future<Color?>>{};

  /// The poster's dominant colour, toned for a dark page. Null when
  /// there is no poster or it cannot be read. Cached per URL.
  static Future<Color?> of(String? url) {
    if (url == null || url.isEmpty) return Future<Color?>.value();
    final Color? hit = _cache[url];
    if (hit != null) return Future<Color?>.value(hit);
    return _pending[url] ??= _load(url);
  }

  /// Already-known colour for [url], without waiting.
  static Color? cached(String? url) => url == null ? null : _cache[url];

  static Future<Color?> _load(String url) async {
    try {
      final ColorScheme scheme = await ColorScheme.fromImageProvider(
        provider: ResizeImage(NetworkImage(url), width: 96),
        brightness: Brightness.dark,
      );
      final Color c = scheme.primaryContainer;
      _cache[url] = c;
      return c;
    } catch (_) {
      return null;
    } finally {
      _pending.remove(url);
    }
  }
}

/// A soft glow in the poster's colour at the top of a page, fading to
/// the page background. Animates when [posterUrl] changes.
class PosterGlow extends StatefulWidget {
  const PosterGlow({super.key, required this.posterUrl, this.height = 760});

  final String? posterUrl;
  final double height;

  @override
  State<PosterGlow> createState() => _PosterGlowState();
}

class _PosterGlowState extends State<PosterGlow> {
  Color? _color;

  @override
  void initState() {
    super.initState();
    _color = PosterTint.cached(widget.posterUrl);
    _resolve();
  }

  @override
  void didUpdateWidget(covariant PosterGlow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.posterUrl != widget.posterUrl) _resolve();
  }

  Future<void> _resolve() async {
    final String? url = widget.posterUrl;
    final Color? c = await PosterTint.of(url);
    if (!mounted || url != widget.posterUrl || c == null) return;
    setState(() => _color = c);
  }

  @override
  Widget build(BuildContext context) {
    final Color base = _color ?? Colors.black;
    return IgnorePointer(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeOutCubic,
        height: widget.height,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              base.withValues(alpha: 0.9),
              base.withValues(alpha: 0.45),
              Colors.black.withValues(alpha: 0),
            ],
            stops: const <double>[0.0, 0.55, 1.0],
          ),
        ),
      ),
    );
  }
}
