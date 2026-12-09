import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:reicon_flutter/reicon_flutter.dart';

import '../l10n.dart';
import '../theme.dart';
import 'motion.dart';
import 'reicon_icon.dart';

/// The bottom navigation pill — the ONLY liquid-glass surface in the app.
/// Dark mode cards everywhere else are solid; this pill is translucent blur.
/// Positioned talks directly to the Stack (never wrap in Transform/Padding).
///
/// [navStyle] (Settings → Appearance): 'glass' = Liquid Glass — the REAL
/// `liquid_glass_bottom_nav` 0.0.14 package (same forked package Zeus
/// uses, vendored at packages/liquid_glass_bottom_nav); 'blurry' = the
/// frosted BackdropFilter look. (0.2.12: 'glass' only copied the
/// package's blur/surface VALUES into a hand-rolled pill, so the phone
/// saw plain transparency — the liquid-glass look comes from the
/// package's shader refraction, not from values. 0.2.13 uses the
/// package itself.)
class GlassNavBar extends StatelessWidget {
  const GlassNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.accent,
    required this.isDark,
    this.navStyle = 'glass',
    this.shrunk = false,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;
  final Color accent;
  final bool isDark;
  final String navStyle;

  /// 0.2.38 scroll-shrink nav (user reference video, design
  /// approved "nice"): false = expanded wide pill with icons +
  /// labels; true = compact centered pill, icons only, selected
  /// icon filled pink in a soft pink bubble. The shell drives
  /// this from scroll direction and animates the side insets;
  /// height animates here.
  final bool shrunk;

  /// Frosted design values — the blur sigma 4 of the 0.2.9–0.2.11
  /// 'glass' look, kept as the 'blurry' option (the default). The
  /// old blurry (colour-matrix + blur 18 over 0x38) is retired.
  ///
  /// 0.2.15: the dark surface is FULLY OPAQUE (0xFF181C20 — same
  /// RGB as the old 0x0A181C20, alpha 1.0). The user reported the
  /// poster grid bleeding through the pill behind the nav icons
  /// ("navigation k andar k icon ka reflect naho") — the old 4%
  /// fill let scrolling content show through. Readability wins
  /// over the see-through effect: no content may show behind the
  /// icons in either style.
  static const double blurryBlurSigma = 4.0;
  static const Color blurrySurfaceDark = Color(0xFF181C20);

  /// Pill geometry, shared by both styles so switching nav styles
  /// never moves the pill. 0.2.37 (user: "navigation chaaro taraf
  /// se size chota karo thoda"): 56 pt tall (was 63/64), radius 28
  /// (stadium at this height), 28 pt side margins from the app
  /// shell's Positioned (was 16), icons 22 (was 24), labels 10
  /// (was 11). The vendored package bar height is patched to
  /// match (63 -> 56).
  ///
  /// 0.2.38 scroll-shrink: expanded stays 56/radius 28; shrunk is
  /// 48 tall (radius 24), icons only, shell insets 28 -> 72 so the
  /// pill is compact and centered. Height animates between the
  /// two; radius follows height/2 (stadium in both states).
  static const double pillRadius = 28.0;

  /// Height of the Liquid Glass pill expanded — the package bar's
  /// height. The glass branch is built on a SizedBox of exactly
  /// the animated height (0.2.14) so the nav can NEVER collapse
  /// to zero height.
  static const double glassPillHeight = 56.0;

  /// Shrunk pill height (0.2.38 scroll-shrink).
  static const double shrunkPillHeight = 48.0;

  /// Morph duration for height (shell insets use the same).
  static const Duration morphDuration = AppMotion.enter;

  // Navigation icons are Reicon (reicon.dev, MIT) — outline for
  // unselected, filled for the selected tab (0.2.38 reference
  // look: selected filled pink). No generic Material icons.
  static final List<_NavItem> _items = <_NavItem>[
    _NavItem(Reicon.outline.home, Reicon.filled.home, 'Home'),
    _NavItem(Reicon.outline.search, Reicon.filled.search, 'Search'),
    _NavItem(Reicon.outline.bookmark, Reicon.filled.bookmark, 'Collection'),
    _NavItem(Reicon.outline.download, Reicon.filled.download, 'Downloads'),
    _NavItem(Reicon.outline.settings, Reicon.filled.settings, 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    // 3.1.0: one frosted full-width bar (the old pill styles and
    // the liquid-glass package are gone).
    return _buildBar(context);
  }

  /// Modern bar: full-width solid black strip with a hairline
  /// top border, icon + label per tab, accent for the active tab,
  /// clear of the home indicator.
  Widget _buildBar(BuildContext context) {
    final double bottomInset = MediaQuery.of(context).padding.bottom;
    final Color barColor = isDark
        ? const Color(0xB3121214)
        : const Color(0xCCFFFFFF);
    final Color idle = isDark
        ? AppTheme.textSecondaryDark
        : AppTheme.textSecondaryLight;
    // 3.0.0 (Apple TV redesign): frosted, translucent bar.
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
      padding: EdgeInsets.only(top: 8, bottom: bottomInset > 0 ? bottomInset - 6 : 10),
      decoration: BoxDecoration(
        color: barColor,
        border: Border(
          top: BorderSide(
            color: isDark ? const Color(0x1AFFFFFF) : const Color(0x14000000),
          ),
        ),
      ),
      child: Row(
        children: <Widget>[
          for (int i = 0; i < _items.length; i++)
            Expanded(
              child: InkResponse(
                onTap: () => onTap(i),
                radius: 36,
                child: SizedBox(
                  height: 50,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      AnimatedContainer(
                        duration: AppMotion.enter,
                        width: 42,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: i == currentIndex
                              ? accent.withValues(alpha: 0.16)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(AppRadius.control),
                        ),
                        child: ReiconIcon(
                          i == currentIndex
                              ? _items[i].filledIcon
                              : _items[i].icon,
                          size: 22,
                          color: i == currentIndex ? accent : idle,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        t(_items[i].label),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: i == currentIndex ? accent : idle,
                          fontSize: 10.5,
                          fontWeight: i == currentIndex
                              ? FontWeight.w800
                              : FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
        ),
      ),
    );
  }

}

class _NavItem {
  const _NavItem(this.icon, this.filledIcon, this.label);

  /// Reicon outline path data (unselected; see Reicon.outline.*).
  final String icon;

  /// Reicon filled path data (selected tab; see Reicon.filled.*).
  final String filledIcon;
  final String label;
}

/// Scroll-shrink decision (pure — unit-tested). 0.2.38 shrank
/// only past 80 px and expanded at <= 40 px, so the pill stayed
/// wide for the first stretch of a downward scroll (user video:
/// "navigation start se hi chota nhi hota neeche scroll pe").
/// 0.2.39: shrink IMMEDIATELY when downward (reverse) scrolling
/// begins — the only threshold is a few px past the top, just
/// enough to ignore bounce/jitter at pixels ~0 — and expand
/// immediately on forward scroll or back near the top. The
/// decision is direction-based, so it cannot flicker mid-scroll.
bool navShrunkForScroll({
  required bool current,
  required ScrollDirection direction,
  required double pixels,
}) {
  if (pixels <= 8) return false;
  if (direction == ScrollDirection.reverse) return true;
  if (direction == ScrollDirection.forward) return false;
  return current;
}
