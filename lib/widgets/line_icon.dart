import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// 2.4.0 (redesign): the Yoru icon set — simple 24×24 line (or
/// filled) glyphs drawn from SVG path data, so the app uses exactly
/// the icons of the approved design. [YoruIcons] holds the paths.
class LineIcon extends StatelessWidget {
  const LineIcon(
    this.path, {
    super.key,
    this.size = 22,
    this.color,
    this.strokeWidth = 2,
    this.filled = false,
  });

  final String path;
  final double size;
  final Color? color;
  final double strokeWidth;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final Color c = color ?? IconTheme.of(context).color ?? Colors.white;
    final String paint = filled
        ? 'fill="#ffffff" stroke="none"'
        : 'fill="none" stroke="#ffffff" stroke-width="$strokeWidth" '
              'stroke-linecap="round" stroke-linejoin="round"';
    final String svg =
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" '
        '$paint><path d="$path"/></svg>';
    return SvgPicture.string(
      svg,
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(c, BlendMode.srcIn),
    );
  }
}

/// Path data for [LineIcon] (24×24 viewBox).
class YoruIcons {
  static const String back = 'M19 12H5M11 6l-6 6 6 6';
  static const String list = 'M4 6h16M4 12h16M4 18h16';
  static const String pip = 'M3 5h18v14H3zM12 12h7v5h-7z';
  static const String cast =
      'M3 7V5h18v14h-6M3 11a8 8 0 0 1 8 8M3 15a4 4 0 0 1 4 4';
  static const String replay = 'M4 12a8 8 0 1 0 3-6.2M4 4v4h4';
  static const String forward = 'M20 12a8 8 0 1 1-3-6.2M20 4v4h-4';
  // Filled glyphs.
  static const String play = 'M8 5v14l11-7z';
  static const String pause = 'M6 5h4v14H6zM14 5h4v14h-4z';
  static const String skip = 'M4 6v12l8-6zM12 6v12l8-6z';
  static const String next = 'M6 5v14l9-7zM16 5h2v14h-2z';
  // Player controls row.
  static const String subtitles = 'M3 6h18v12H3zM7 11h4M13 11h4M7 14h8';
  static const String audio = 'M4 10v4M8 7v10M12 4v16M16 8v8M20 11v2';
  static const String quality =
      'M3 6h18v12H3zM7 9v6M7 12h3M10 9v6M14 9h2a3 3 0 0 1 0 6h-2z';
  static const String server = 'M4 5h16v5H4zM4 14h16v5H4zM8 7.5h.01M8 16.5h.01';
  static const String speed = 'M12 13l4-4M4 18a8 8 0 1 1 16 0';
  static const String volume = 'M4 9v6h4l5 4V5L8 9zM16 9a4 4 0 0 1 0 6';
  static const String timer = 'M20 14A8 8 0 1 1 10 4a6 6 0 0 0 10 10z';
  static const String aspect = 'M4 8V4h4M20 8V4h-4M4 16v4h4M20 16v4h-4';
  static const String lock = 'M6 11h12v9H6zM8 11V8a4 4 0 0 1 8 0v3';
}
