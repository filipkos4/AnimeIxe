import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:reicon_flutter/reicon_flutter.dart';

import '../l10n.dart';
import '../models.dart';
import 'collection_screen.dart';
import '../services/airing_notifications.dart';
import '../services/airing_service.dart';
import '../services/anilist_service.dart';
import '../services/poster_cache.dart';
import '../settings_store.dart';
import '../theme.dart';
import '../widgets/poster_tint.dart';
import '../widgets/motion.dart';
import '../widgets/polish.dart';
import '../widgets/poster.dart';
import '../widgets/premium_picker.dart';
import '../widgets/reicon_icon.dart';
import '../widgets/top_notification.dart';

/// Home — Anilili layout (ref anilili-home-reference.jpg), AniBee
/// branding (name, Frost Glass dark design, Settings accent color).
///
/// Header (AniBee wordmark + bell + search) -> genre chips -> hero
/// carousel (EP badge, page indicator, meta, title, genre pill,
/// Details / Watch Now, dots) -> Continue Watching (long-press hint +
/// cards) -> NEWEST / POPULAR / TRENDING / TOP RATED tab bar -> poster
/// grid with score badges. Genre chips + tabs filter the grid.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.store,
    required this.anilist,
    this.airing,
    this.airingNotifications,
    required this.onOpenAnime,
    required this.onWatchNow,
  });

  final SettingsStore store;
  final AniListService anilist;

  /// Upcoming-airing service (0.2.10). Null in tests / when not
  /// wired — Home builds a default one from [anilist].
  final AiringService? airing;

  /// Local airing alerts (0.2.10). Null in tests — no permission
  /// prompt and no scheduling there.
  final AiringNotifications? airingNotifications;

  final ValueChanged<Anime> onOpenAnime;

  /// Hero "Watch Now" opens the Detail screen straight into the player.
  final ValueChanged<Anime> onWatchNow;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const List<String> _tabs = <String>[
    'NEWEST',
    'POPULAR',
    'TRENDING',
    'TOP RATED',
  ];

  final PageController _pageController = PageController();
  Timer? _autoTimer;

  /// Hero page — a notifier, not setState: a page change used to
  /// rebuild the WHOLE Home (grid, rows, everything) just to move
  /// the dots. Now only the dots row rebuilds.
  final ValueNotifier<int> _page = ValueNotifier<int>(0);

  /// Minute tick for airing countdowns — isolated the same way
  /// (was a whole-Home setState every minute).
  final ValueNotifier<int> _countdownTick = ValueNotifier<int>(0);
  String _genre = 'All';
  int _tab = 2; // TRENDING, like the reference.

  /// MOVIES row (0.2.9, last section on Home): starts on the bundled
  /// list so the row is never blank, then swaps in the live AniList
  /// popular movies when the query answers. Fixed bottom section —
  /// it ignores the genre chips and the tab bar.
  List<Anime> _movies = mockMovies();

  /// 2.6.0: live AniList rows (empty until loaded → bundled lists).
  List<Anime> _liveTrending = <Anime>[];
  List<Anime> _livePopular = <Anime>[];
  List<Anime> _liveTop = <Anime>[];
  List<Anime> _liveNewest = <Anime>[];
  List<({Anime anime, int episode, int airingAt})> _today =
      <({Anime anime, int episode, int airingAt})>[];
  List<Anime> _forYou = <Anime>[];
  String? _forYouTitle;

  /// AIRING SOON (0.2.10): upcoming episodes for followed titles
  /// (AniList list when connected, Continue Watching ids, else
  /// trending airing). Hidden when empty.
  List<AiringEntry> _airing = <AiringEntry>[];

  /// Ticks the countdown text once a minute while airings show.
  Timer? _countdownTimer;

  /// AniList-connected state at the last airing load — a login /
  /// logout flips the airing source, so reload then.
  bool _wasConnected = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadMovies());
    unawaited(_loadLiveRows());
    unawaited(_loadAiring());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _precacheHomePosters();
    });
    _wasConnected = widget.store.anilistConnected;
    widget.store.addListener(_onStoreChanged);
    _countdownTimer = Timer.periodic(const Duration(minutes: 1), (Timer t) {
      if (!mounted || _airing.isEmpty) return;
      _countdownTick.value++;
    });
    _autoTimer = Timer.periodic(const Duration(seconds: 5), (Timer t) {
      if (!mounted || !_pageController.hasClients) return;
      // Never fight the user's finger, and don't animate the
      // carousel while another tab / a pushed route covers Home.
      if (_pageController.position.isScrollingNotifier.value) return;
      if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
      final int next = (_page.value + 1) % _heroItems.length;
      _pageController.animateToPage(
        next,
        duration: AppMotion.carousel,
        curve: AppMotion.enterCurve,
      );
    });
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    _countdownTimer?.cancel();
    widget.store.removeListener(_onStoreChanged);
    _page.dispose();
    _countdownTick.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _onStoreChanged() {
    if (!mounted) return;
    if (widget.store.anilistConnected != _wasConnected) {
      _wasConnected = widget.store.anilistConnected;
      unawaited(_loadAiring());
    }
  }

  /// Upcoming airings for this user (0.2.10): AniList list when
  /// connected, else the Continue Watching AniList ids, else
  /// trending airing titles. Empty on failure — the row hides.
  Future<void> _loadAiring() async {
    final AiringService svc =
        widget.airing ?? AiringService(anilist: widget.anilist);
    final List<int> followed = widget.store.watchHistory
        .map((WatchEntry e) => e.anilistId)
        .whereType<int>()
        .toList();
    final List<AiringEntry> entries = await svc.fetchAiring(
      token: widget.store.anilistToken,
      followedIds: followed,
    );
    if (!mounted) return;
    setState(() => _airing = entries);
    unawaited(_maybeScheduleAiring());
  }

  /// After a fresh airing fetch: ask the iOS notification
  /// permission ONCE at first use (never on every launch), then
  /// schedule the alerts. Only when AniList is connected and the
  /// toggle is on; the bell in the section header re-asks manually.
  Future<void> _maybeScheduleAiring() async {
    final AiringNotifications? notifications = widget.airingNotifications;
    if (notifications == null ||
        _airing.isEmpty ||
        !widget.store.anilistConnected ||
        !widget.store.airingNotifications) {
      return;
    }
    if (!widget.store.airingPermissionAsked) {
      await widget.store.setAiringPermissionAsked(true);
      final bool granted = await notifications.requestPermission();
      if (!granted || !mounted) return;
    }
    await notifications.scheduleAiring(_airing);
  }

  /// Bell in the AIRING SOON header: (re-)ask permission and
  /// schedule the alerts, with a short banner as confirmation.
  Future<void> _onAiringBell() async {
    final AiringNotifications? notifications = widget.airingNotifications;
    if (notifications == null || !mounted) return;
    if (!widget.store.anilistConnected) {
      TopNotification.show(
        context,
        t('Connect AniList to get airing alerts'),
        neutral: true,
      );
      return;
    }
    final bool granted = await notifications.requestPermission();
    if (!mounted) return;
    if (granted) {
      await widget.store.setAiringNotifications(true);
      await notifications.scheduleAiring(_airing);
      if (!mounted) return;
      TopNotification.show(
        context,
        t('Airing alerts on — 15 min before each episode'),
        success: true,
      );
    } else {
      TopNotification.show(
        context,
        t('Notifications are off — enable them in iOS Settings'),
        neutral: true,
      );
    }
  }

  List<Anime> get _catalogue => mockCatalogue();

  List<Anime> get _heroItems => _liveTrending.length >= 6
      ? _liveTrending.sublist(0, 6)
      : _catalogue.sublist(0, 6);

  List<String> get _genres {
    final List<String> out = <String>['All'];
    for (final Anime a in _catalogue) {
      for (final String g in a.genres) {
        if (!out.contains(g)) out.add(g);
      }
    }
    return out.take(13).toList();
  }

  /// 2.1.0 (redesign): the Home poster rows, in order.
  List<(String, List<Anime>)> get _rows {
    final List<Anime> byRating = List<Anime>.of(_catalogue)
      ..sort((Anime a, Anime b) => b.rating.compareTo(a.rating));
    final List<Anime> byYear = List<Anime>.of(_catalogue)
      ..sort((Anime a, Anime b) => b.year.compareTo(a.year));
    return <(String, List<Anime>)>[
      ('Trending',
          _liveTrending.isNotEmpty ? _liveTrending : _catalogue.sublist(1, 13)),
      ('Popular',
          _livePopular.isNotEmpty ? _livePopular : _catalogue.sublist(13, 25)),
      ('Top Rated',
          _liveTop.isNotEmpty ? _liveTop : byRating.take(12).toList()),
      ('Newest',
          _liveNewest.isNotEmpty ? _liveNewest : byYear.take(12).toList()),
    ];
  }

  List<Anime> get _gridItems {
    List<Anime> list;
    switch (_tab) {
      case 0: // NEWEST
        list = List<Anime>.of(_catalogue)
          ..sort((Anime a, Anime b) => b.year.compareTo(a.year));
      case 1: // POPULAR
        list = _catalogue.sublist(13, 25);
      case 3: // TOP RATED
        list = List<Anime>.of(_catalogue)
          ..sort((Anime a, Anime b) => b.rating.compareTo(a.rating));
      case 2: // TRENDING
      default:
        list = _catalogue.sublist(1, 13);
    }
    if (_genre != 'All') {
      list = list.where((Anime a) => a.genres.contains(_genre)).toList();
    }
    return list;
  }

  /// 2.4.1: warm the disk cache for the posters Home is about to
  /// show (hero + grid catalogue), so a cold launch doesn't meet
  /// every poster as a fresh download. No-op for posters that are
  /// already cached.
  void _precacheHomePosters() {
    final List<String> urls = <String>[
      for (final Anime anime in _catalogue)
        if (anime.posterUrl != null) anime.posterUrl!,
    ];
    unawaited(PosterCache.instance.precacheUrls(urls));
  }

  /// 2.6.0: live Home rows from AniList, all in parallel. A failed
  /// query leaves its row on the bundled list.
  Future<void> _loadLiveRows() async {
    final DateTime now = DateTime.now();
    final int dayStart =
        DateTime(now.year, now.month, now.day).millisecondsSinceEpoch ~/ 1000;
    final AniListService al = widget.anilist;
    final List<Future<List<Anime>>> lists = <Future<List<Anime>>>[
      al.fetchBrowse(sort: 'TRENDING_DESC', perPage: 15),
      al.fetchBrowse(
        sort: 'POPULARITY_DESC',
        filter: ',status:RELEASING',
        perPage: 15,
      ),
      al.fetchBrowse(sort: 'SCORE_DESC', perPage: 15),
      al.fetchBrowse(
        sort: 'START_DATE_DESC',
        filter: ',status_in:[RELEASING,FINISHED],format_in:[TV,ONA]',
        perPage: 15,
      ),
    ];
    final Future<List<({Anime anime, int episode, int airingAt})>> today =
        al.fetchSchedule(from: dayStart, to: dayStart + 86400);
    final List<List<Anime>> got = await Future.wait(lists);
    final List<({Anime anime, int episode, int airingAt})> sched = await today;
    if (!mounted) return;
    setState(() {
      if (got[0].isNotEmpty) _liveTrending = got[0];
      if (got[1].isNotEmpty) _livePopular = got[1];
      if (got[2].isNotEmpty) _liveTop = got[2];
      if (got[3].isNotEmpty) _liveNewest = got[3];
      _today = sched;
    });
    unawaited(PosterCache.instance.precacheUrls(<String>[
      for (final List<Anime> l in got)
        for (final Anime a in l)
          if (a.posterUrl != null) a.posterUrl!,
    ]));
    unawaited(_loadForYou());
  }

  /// 2.6.0 "For you": recommendations for the most recent title in
  /// Continue Watching that has an AniList id.
  Future<void> _loadForYou() async {
    WatchEntry? seed;
    for (final WatchEntry e in widget.store.watchHistory) {
      if (e.anilistId != null) {
        seed = e;
        break;
      }
    }
    if (seed == null) return;
    final List<Anime> recs = await widget.anilist.fetchRecommendations(
      seed.anilistId!,
    );
    if (!mounted || recs.isEmpty) return;
    setState(() {
      _forYou = recs;
      _forYouTitle = seed!.title;
    });
  }

  /// Live popular movies from AniList (0.2.9). A failed or empty
  /// query keeps the bundled list — the row never goes blank.
  Future<void> _loadMovies() async {
    final List<Anime> live = await widget.anilist.fetchMovies();
    if (!mounted || live.isEmpty) return;
    setState(() => _movies = live);
    unawaited(PosterCache.instance.precacheUrls(
      _movies
          .where((Anime anime) => anime.posterUrl != null)
          .map((Anime anime) => anime.posterUrl!),
    ));
  }

  Future<void> _confirmClearWatchHistory() async {
    final bool? confirmed = await showAppDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        // Theme dialog (0.2.39): was hardcoded dark + white text,
        // which clashed in light mode.
        return AlertDialog(
          title: Text(t('Clear Continue Watching?')),
          content: Text(
            t('This removes all your saved watch progress from the Home row.'),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(t('Cancel')),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(
                t('Clear All'),
                style: const TextStyle(
                  color: Colors.redAccent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        );
      },
    );
    if (confirmed == true) {
      await widget.store.clearWatchHistory();
    }
  }

  /// Value of the "Remove from Continue Watching" picker row (0.2.17).
  static const String _removeFromContinueWatching = 'remove-cw';

  /// Value of the "Open Anime" picker row (0.2.34): opens the
  /// Detail screen without playing.
  static const String _openAnime = 'open-anime';

  Future<void> _showListSheet(WatchEntry entry) async {
    final Anime anime = entry.toAnime();
    final String? current = widget.store.statusOf(anime);
    final String? picked = await showPremiumPicker<String>(
      context: context,
      title: anime.title,
      selected: current,
      options: <PremiumPickerOption<String>>[
        // 0.2.34: open the Detail screen (episode list) without
        // playing — tapping a Continue Watching card resumes
        // playback, so this is the only way to reach the list
        // from Continue Watching.
        PremiumPickerOption(value: _openAnime, label: t('Open Anime')),
        PremiumPickerOption(value: 'watching', label: t('Move to Watching')),
        PremiumPickerOption(value: 'finished', label: t('Move to Finished')),
        PremiumPickerOption(value: 'plan', label: t('Move to To Be Watched')),
        PremiumPickerOption(
          value: '',
          label: t('Remove from list'),
          destructive: true,
        ),
        // 0.2.17: per-item removal from Continue Watching. Until
        // now the only way out was "Clear All" — "Remove from list"
        // only clears the list status, NOT the watch-history entry,
        // so the card stayed in the row (user report 2026-11-24).
        // This row removes the history entry, so the card leaves
        // the row immediately and stays gone after a restart.
        PremiumPickerOption(
          value: _removeFromContinueWatching,
          label: t('Remove from Continue Watching'),
          destructive: true,
        ),
      ],
    );
    if (picked == null) return;
    if (picked == _openAnime) {
      widget.onOpenAnime(anime);
      return;
    }
    if (picked == _removeFromContinueWatching) {
      await widget.store.removeWatchEntry(entry.key);
      return;
    }
    if (picked.isEmpty) {
      await widget.store.setListStatus(anime, null);
    } else {
      await widget.store.setListStatus(anime, picked);
    }
  }

  /// 2.6.0: bold section title used by every Home row.
  Widget _sectionTitle(String text, Color primaryText) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: primaryText,
          fontSize: 19,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }

  /// A titled horizontal poster row (2.1.0 look).
  List<Widget> _posterRow(
    String title,
    List<Anime> items,
    Color primaryText, {
    bool translate = true,
  }) {
    if (items.isEmpty) return const <Widget>[];
    return <Widget>[
      _sectionTitle(translate ? t(title) : title, primaryText),
      const SizedBox(height: 12),
      SizedBox(
        height: 212,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          scrollCacheExtent: const ScrollCacheExtent.pixels(400),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (BuildContext context, int index) {
            final Anime anime = items[index];
            return SizedBox(
              width: 120,
              child: _GridCard(
                anime: anime,
                onTap: () => widget.onOpenAnime(anime),
              ),
            );
          },
        ),
      ),
      const SizedBox(height: 24),
    ];
  }

  /// 2.6.0 "My List": titles marked Watching or To Be Watched.
  List<Widget> _myListSection(Color primaryText) {
    final List<Anime> catalogue = CollectionScreen.mergeCatalogue(
      mockCatalogue(),
      widget.store.syncedAnimeList,
    );
    final List<Anime> mine = <Anime>[
      ...catalogue.where((Anime a) => widget.store.statusOf(a) == 'watching'),
      ...catalogue.where((Anime a) => widget.store.statusOf(a) == 'plan'),
    ];
    return _posterRow('My List', mine, primaryText);
  }

  /// 2.6.0 "Top 10 today": big outlined rank numbers beside posters.
  List<Widget> _top10Section(Color primaryText, Color accent) {
    final List<Anime> top = (_liveTrending.isNotEmpty
            ? _liveTrending
            : _catalogue.sublist(1, 13))
        .take(10)
        .toList();
    if (top.isEmpty) return const <Widget>[];
    return <Widget>[
      _sectionTitle(t('Top 10 today'), primaryText),
      const SizedBox(height: 12),
      SizedBox(
        height: 180,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: top.length,
          separatorBuilder: (_, _) => const SizedBox(width: 6),
          itemBuilder: (BuildContext context, int i) {
            final Anime anime = top[i];
            return PressScale(
              child: GestureDetector(
                onTap: () => widget.onOpenAnime(anime),
                child: SizedBox(
                  width: i == 9 ? 196 : 170,
                  child: Stack(
                    children: <Widget>[
                      Positioned(
                        left: 0,
                        bottom: -14,
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            fontSize: 118,
                            height: 1,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -8,
                            foreground: Paint()
                              ..style = PaintingStyle.stroke
                              ..strokeWidth = 3
                              ..color = accent,
                          ),
                        ),
                      ),
                      Positioned(
                        right: 0,
                        top: 0,
                        bottom: 0,
                        width: 118,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: PosterArt(
                            anime: anime,
                            borderRadius: 0,
                            showTitle: false,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
      const SizedBox(height: 24),
    ];
  }

  /// 2.6.0 "Airing today": today's episodes with local air times.
  List<Widget> _todaySection(
    Color primaryText,
    Color secondaryText,
    Color accent,
  ) {
    if (_today.isEmpty) return const <Widget>[];
    return <Widget>[
      _sectionTitle(t('Airing today'), primaryText),
      const SizedBox(height: 12),
      SizedBox(
        height: 232,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: _today.length,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (BuildContext context, int i) {
            final ({Anime anime, int episode, int airingAt}) e = _today[i];
            final DateTime at = DateTime.fromMillisecondsSinceEpoch(
              e.airingAt * 1000,
            );
            final bool aired = at.isBefore(DateTime.now());
            final String time =
                '${at.hour.toString().padLeft(2, '0')}:'
                '${at.minute.toString().padLeft(2, '0')}';
            return PressScale(
              child: GestureDetector(
                onTap: () => widget.onOpenAnime(e.anime),
                child: SizedBox(
                  width: 120,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: Stack(
                          fit: StackFit.expand,
                          children: <Widget>[
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: PosterArt(
                                anime: e.anime,
                                borderRadius: 0,
                                showTitle: false,
                              ),
                            ),
                            Positioned(
                              left: 6,
                              top: 6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: aired
                                      ? Colors.black.withValues(alpha: 0.7)
                                      : accent,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  time,
                                  style: TextStyle(
                                    color: aired
                                        ? Colors.white
                                        : AppTheme.onAccent(accent),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        e.anime.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: primaryText,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${t('Episode')} ${e.episode}',
                        style: TextStyle(
                          color: secondaryText,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
      const SizedBox(height: 24),
    ];
  }

  static const List<String> _genreTiles = <String>[
    'Action', 'Romance', 'Comedy', 'Fantasy', 'Sci-Fi',
    'Slice of Life', 'Mystery', 'Sports', 'Horror', 'Drama',
  ];

  List<Widget> _genreSection(Color primaryText) {
    return <Widget>[
      _sectionTitle(t('Browse by genre'), primaryText),
      const SizedBox(height: 12),
      SizedBox(
        height: 106,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: _genreTiles.length,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (BuildContext context, int i) {
            final String genre = _genreTiles[i];
            return PressScale(
              child: GestureDetector(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (BuildContext context) => _GenrePage(
                      genre: genre,
                      anilist: widget.anilist,
                      onOpenAnime: widget.onOpenAnime,
                    ),
                  ),
                ),
                child: Container(
                  width: 212,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.card),
                    image: _genreArt(genre),
                  ),
                  alignment: Alignment.bottomLeft,
                  child: Text(
                    t(genre),
                    maxLines: 2,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      height: 1.1,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
      const SizedBox(height: 24),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color accent = Theme.of(context).colorScheme.primary;
    final Color primaryText = isDark
        ? AppTheme.textPrimaryDark
        : AppTheme.textPrimaryLight;
    final Color secondaryText = isDark
        ? AppTheme.textSecondaryDark
        : AppTheme.textSecondaryLight;
    final Color card = isDark ? AppTheme.cardDark : AppTheme.cardLight;

    // 2.1.0 (redesign): the hero runs full-bleed from the very
    // top; the wordmark + bell float over it on a fading scrim.
    return Stack(
      children: <Widget>[
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: ValueListenableBuilder<int>(
            valueListenable: _page,
            builder: (BuildContext context, int page, Widget? _) {
              final List<Anime> hero = _heroItems;
              return PosterGlow(
                posterUrl: hero.isEmpty
                    ? null
                    : hero[page % hero.length].posterUrl,
                height: 900,
              );
            },
          ),
        ),
        Positioned.fill(
          child: ListView(
            // Build a little further ahead so fast scrolls don't
            // hit unbuilt poster rows mid-fling.
            scrollCacheExtent: const ScrollCacheExtent.pixels(900),
            padding: const EdgeInsets.only(bottom: 110),
            children: <Widget>[
              // Hero carousel.
              SizedBox(
                height: (MediaQuery.sizeOf(context).height * 0.62)
                    .clamp(410.0, 620.0)
                    .toDouble(),
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: _heroItems.length,
                  onPageChanged: (int i) => _page.value = i,
                  itemBuilder: (BuildContext context, int index) {
                    final Anime anime = _heroItems[index];
                    return _HeroPage(
                      anime: anime,
                      index: index,
                      total: _heroItems.length,
                      accent: accent,
                      onDetails: () => widget.onOpenAnime(anime),
                      onWatchNow: () => widget.onWatchNow(anime),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              // Carousel dots — only this row rebuilds on page change.
              ValueListenableBuilder<int>(
                valueListenable: _page,
                builder: (BuildContext context, int page, Widget? _) {
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      for (int i = 0; i < _heroItems.length; i++)
                        AnimatedContainer(
                          duration: AppMotion.enter,
                          curve: AppMotion.enterCurve,
                          width: i == page ? 16 : 6,
                          height: 6,
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          decoration: BoxDecoration(
                            color: i == page
                                ? accent
                                : (isDark
                                      ? AppTheme.trackDark
                                      : AppTheme.trackLight),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 24),
              // Continue Watching — driven by REAL persisted progress
              // (0.2.3): the mock catalogue's currentEpisode/minutesLeft
              // no longer feed this row. Hidden when nothing was
              // watched yet. Tapping a card resumes that episode at
              // the saved position.
              ListenableBuilder(
                listenable: widget.store,
                builder: (BuildContext context, Widget? _) {
                  final List<WatchEntry> history = widget.store.watchHistory;
                  if (history.isEmpty) return const SizedBox.shrink();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: <Widget>[
                            Text(
                              t('Continue Watching'),
                              style: TextStyle(
                                color: primaryText,
                                fontSize: 19,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const Spacer(),
                            TextButton.icon(
                              onPressed: _confirmClearWatchHistory,
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 18,
                                color: Colors.redAccent,
                              ),
                              label: Text(
                                t('Clear All'),
                                style: TextStyle(
                                  color: Colors.redAccent,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 158,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          scrollCacheExtent: const ScrollCacheExtent.pixels(
                            600,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: history.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 12),
                          itemBuilder: (BuildContext context, int index) {
                            final WatchEntry entry = history[index];
                            return _ContinueWatchingCard(
                              entry: entry,
                              accent: accent,
                              onTap: () => widget.onWatchNow(entry.toAnime()),
                              onLongPress: () => _showListSheet(entry),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                  );
                },
              ),
              // 2.6.0 Home order: My List, Top 10, Airing today,
              // Trending, For you, Popular, Genres, Top Rated, Newest.
              ..._myListSection(primaryText),
              ..._top10Section(primaryText, accent),
              ..._todaySection(primaryText, secondaryText, accent),
              ..._posterRow(_rows[0].$1, _rows[0].$2, primaryText),
              if (_forYou.isNotEmpty && _forYouTitle != null)
                ..._posterRow(
                  '${t('Because you watched')} $_forYouTitle',
                  _forYou,
                  primaryText,
                  translate: false,
                ),
              ..._posterRow(_rows[1].$1, _rows[1].$2, primaryText),
              ..._genreSection(primaryText),
              ..._posterRow(_rows[2].$1, _rows[2].$2, primaryText),
              ..._posterRow(_rows[3].$1, _rows[3].$2, primaryText),
              // AIRING SOON (0.2.10): upcoming episodes for followed
              // titles, soonest first, with a live countdown. Same
              // header style as MOVIES; the bell asks the iOS
              // notification permission / schedules the alerts.
              // Hidden when there is nothing airing. Sits above
              // MOVIES, below the poster grid.
              if (_airing.isNotEmpty) ...<Widget>[
                const SizedBox(height: 24),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: <Widget>[
                      Text(
                        t('Airing Soon'),
                        style: TextStyle(
                          color: primaryText,
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: ReiconIcon(
                          Reicon.outline.bell,
                          size: 20,
                          color: secondaryText,
                        ),
                        tooltip: t('Airing alerts'),
                        onPressed: _onAiringBell,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // Only this row rebuilds on the minute countdown tick.
                ValueListenableBuilder<int>(
                  valueListenable: _countdownTick,
                  builder: (BuildContext context, int tick, Widget? _) {
                    return SizedBox(
                      height: 212,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        scrollCacheExtent: const ScrollCacheExtent.pixels(400),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: _airing.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (BuildContext context, int index) {
                          final AiringEntry entry = _airing[index];
                          return SizedBox(
                            width: 120,
                            child: _AiringCard(
                              entry: entry,
                              // 0.2.13: the airing info travels WITH the
                              // Anime into Detail — before, episodeCount
                              // was AniList `episodes` (null while a
                              // series airs → 0) and the next EP + air
                              // date were dropped, so Detail showed the
                              // generic "No episodes available yet" with
                              // no upcoming episode and no synopsis.
                              // Aired count = next episode - 1 (EP 9
                              // airs next → 8 aired; EP 1 next → 0).
                              onTap: () => widget.onOpenAnime(
                                Anime(
                                  id: 'anilist-${entry.anilistId}',
                                  anilistId: entry.anilistId,
                                  title: entry.title,
                                  rating: 0,
                                  year: 0,
                                  episodeCount: entry.airedCount,
                                  genres: const <String>[],
                                  synopsis: '',
                                  gradient: const <Color>[
                                    Color(0xFF3B2A6B),
                                    Color(0xFF120E24),
                                  ],
                                  posterUrl: entry.posterUrl,
                                  nextEpisode: entry.episode,
                                  nextEpisodeIn: formatAiringCountdown(
                                    entry.airingAt,
                                  ),
                                  nextEpisodeAt: formatAiringDate(
                                    entry.airingAt,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),
              ],
              // MOVIES (0.2.9): fixed last section on Home, below the
              // grid — it ignores the genre chips and the tab bar.
              // Horizontal poster row, same PosterCard style as the
              // grid; a tap opens the normal Detail screen and the
              // movie plays as a single episode.
              const SizedBox(height: 24),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: <Widget>[
                    Text(
                      t('Movies'),
                      style: TextStyle(
                        color: primaryText,
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 212,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: _movies.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (BuildContext context, int index) {
                    final Anime movie = _movies[index];
                    return SizedBox(
                      width: 120,
                      child: _MovieCard(
                        anime: movie,
                        onTap: () => widget.onOpenAnime(movie),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  Colors.black.withValues(alpha: 0.65),
                  Colors.black.withValues(alpha: 0.0),
                ],
              ),
            ),
            child:
Padding(
              padding: const EdgeInsets.fromLTRB(16, 56, 16, 12),
              child: Row(
                children: <Widget>[
                  Text.rich(
                    TextSpan(
                      children: <TextSpan>[
                        TextSpan(
                          text: 'Yo',
                          style: TextStyle(
                            color: primaryText,
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        TextSpan(
                          text: 'ru',
                          style: TextStyle(
                            color: accent,
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: ReiconIcon(
                      Reicon.outline.bell,
                      size: 24,
                      color: secondaryText,
                    ),
                    tooltip: t('Notifications'),
                    onPressed: () {
                      // 0.2.9: an empty state is not a warning — neutral
                      // banner (grey info icon), never the yellow error.
                      TopNotification.show(
                        context,
                        t('No notifications yet'),
                        neutral: true,
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HeroPage extends StatelessWidget {
  const _HeroPage({
    required this.anime,
    required this.index,
    required this.total,
    required this.accent,
    required this.onDetails,
    required this.onWatchNow,
  });

  final Anime anime;
  final int index;
  final int total;
  final Color accent;
  final VoidCallback onDetails;
  final VoidCallback onWatchNow;

  @override
  Widget build(BuildContext context) {
    final String epBadge = anime.nextEpisode != null
        ? 'EP ${anime.nextEpisode} ${(anime.nextEpisodeIn ?? '').toUpperCase()}'
        : (anime.currentEpisode ?? anime.episodeCount) > 0
        ? 'EP ${anime.currentEpisode ?? anime.episodeCount}'
        : t('NEW');
    final String meta = <String>[
      if (anime.year > 0) anime.year.toString(),
      if (anime.rating > 0) '★ ${anime.rating.toStringAsFixed(1)}',
      ...anime.genres.take(3).map(t),
    ].join('  •  ');

    // 1.1.0 Crunchyroll-style hero: full-bleed art fading into the
    // black page, left-aligned title block, orange rectangular
    // START WATCHING + outlined info button.
    final Color onAccent = AppTheme.onAccent(accent);
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        ShaderMask(
          // 3.0.0 (Apple TV redesign): the art itself fades out, so
          // the poster-colour glow behind shows through.
          shaderCallback: (Rect r) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[Colors.white, Colors.white, Colors.transparent],
            stops: <double>[0.0, 0.5, 1.0],
          ).createShader(r),
          blendMode: BlendMode.dstIn,
          child: PosterArt(anime: anime, borderRadius: 0, showTitle: false),
        ),
        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[
                Colors.black.withValues(alpha: 0.3),
                Colors.transparent,
              ],
              stops: const <double>[0.0, 0.3],
            ),
          ),
        ),
        Positioned(
          left: 20,
          right: 20,
          bottom: 18,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                epBadge,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: accent,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                anime.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  letterSpacing: -1.2,
                  fontSize: 36,
                  fontWeight: FontWeight.w900,
                  height: 1.03,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                meta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppTheme.textSecondaryDark,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: onWatchNow,
                      icon: Icon(
                        Icons.play_arrow_rounded,
                        size: 22,
                        color: onAccent,
                      ),
                      label: Text(
                        t('Play'),
                        style: TextStyle(
                          color: onAccent,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: onAccent,
                        minimumSize: const Size(0, 48),
                        // 3.0.0 (Apple TV): pill buttons.
                        shape: const StadiumBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: OutlinedButton(
                      onPressed: onDetails,
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(48, 48),
                        foregroundColor: Colors.white,
                        backgroundColor: Colors.white.withValues(alpha: 0.18),
                        side: BorderSide.none,
                        shape: const CircleBorder(),
                      ),
                      child: const Icon(Icons.info_outline_rounded, size: 22),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Continue Watching card (0.2.3, Zeus Home reference): wide
/// LANDSCAPE card over the poster — position/total badge top-right,
/// accent circular play button bottom-left, title + "Resume · X left"
/// next to it, accent progress bar along the bottom edge. The
/// reference's gold is Zeus's accent; here the button/bar use
/// AniBee's Settings accent.
class _ContinueWatchingCard extends StatelessWidget {
  const _ContinueWatchingCard({
    required this.entry,
    required this.accent,
    required this.onTap,
    required this.onLongPress,
  });

  final WatchEntry entry;
  final Color accent;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  String _clock(int seconds) {
    final int h = seconds ~/ 3600;
    final int m = (seconds % 3600) ~/ 60;
    final int s = seconds % 60;
    final String mm = m.toString().padLeft(2, '0');
    final String ss = s.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
  }

  String _total(int seconds) {
    final int h = seconds ~/ 3600;
    final int m = (seconds % 3600) ~/ 60;
    if (h > 0) return '${h}h ${m}m';
    if (m > 0) return '${m}m';
    return '${seconds}s';
  }

  String _left(int minutesLeft) {
    if (minutesLeft >= 60) {
      return '${minutesLeft ~/ 60}h ${minutesLeft % 60}m ${t('left')}';
    }
    return '${minutesLeft}m ${t('left')}';
  }

  @override
  Widget build(BuildContext context) {
    final Anime anime = entry.toAnime();
    final int posSeconds = entry.positionSeconds.round();
    final int durSeconds = entry.durationSeconds.round();
    return PressScale(
      child: GestureDetector(
        onTap: onTap,
        onLongPress: onLongPress,
        child: SizedBox(
          width: 280,
          height: 158,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                PosterArt(anime: anime, borderRadius: 0, showTitle: false),
                Container(color: Colors.black.withValues(alpha: 0.28)),
                // Position / total badge, top-right.
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${_clock(posSeconds)} / ${_total(durSeconds)}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                // Play button + title + resume, bottom-left.
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 14,
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: accent,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.play_arrow_rounded,
                          color: AppTheme.onAccent(accent),
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              entry.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${t('Episode')} ${entry.episode} · ${t('Resume')} · ${_left(entry.minutesLeft)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                // Progress bar along the bottom edge.
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: LinearProgressIndicator(
                    value: entry.progress.clamp(0, 1),
                    backgroundColor: Colors.white24,
                    valueColor: AlwaysStoppedAnimation<Color>(accent),
                    minHeight: 3,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GridCard extends StatelessWidget {
  const _GridCard({required this.anime, required this.onTap});

  final Anime anime;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    // 2.4.7: rating is AniList averageScore/20 (0-5) — the old
    // badge showed (rating*10)% ("43%" for a 4.3 title). Star
    // rating, one decimal, same as Detail and the Home hero.
    final String score = anime.rating.toStringAsFixed(1);
    return PressScale(
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    PosterArt(anime: anime, borderRadius: 0, showTitle: false),
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            const Icon(
                              Icons.star_rounded,
                              color: Colors.white,
                              size: 13,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              score,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              anime.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isDark
                    ? AppTheme.textPrimaryDark
                    : AppTheme.textPrimaryLight,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '${anime.year} • ${anime.episodeCount} eps',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isDark
                    ? AppTheme.textSecondaryDark
                    : AppTheme.textSecondaryLight,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// MOVIES row card (0.2.9): same PosterCard style as the grid card
/// (poster + score badge + title) — the meta line says "Movie"
/// instead of an episode count, since a movie is one episode.
class _MovieCard extends StatelessWidget {
  const _MovieCard({required this.anime, required this.onTap});

  final Anime anime;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final String score = anime.rating.toStringAsFixed(1);
    return PressScale(
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    PosterArt(anime: anime, borderRadius: 0, showTitle: false),
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            const Icon(
                              Icons.star_rounded,
                              color: Colors.white,
                              size: 13,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              score,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              anime.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isDark
                    ? AppTheme.textPrimaryDark
                    : AppTheme.textPrimaryLight,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '${anime.year} • Movie',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isDark
                    ? AppTheme.textSecondaryDark
                    : AppTheme.textSecondaryLight,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// AIRING SOON card (0.2.10): same PosterCard shape as the MOVIES
/// row — poster + title — with an accent "EP n · in 2d 4h" countdown
/// line instead of a score. Tap opens the normal Detail screen.
class _AiringCard extends StatelessWidget {
  const _AiringCard({required this.entry, required this.onTap});

  final AiringEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color accent = Theme.of(context).colorScheme.primary;
    final Anime anime = Anime(
      id: 'anilist-${entry.anilistId}',
      anilistId: entry.anilistId,
      title: entry.title,
      rating: 0,
      year: 0,
      episodeCount: entry.episodeCount,
      genres: const <String>[],
      synopsis: '',
      gradient: const <Color>[Color(0xFF3B2A6B), Color(0xFF120E24)],
      posterUrl: entry.posterUrl,
    );
    return PressScale(
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: PosterArt(
                  anime: anime,
                  borderRadius: 0,
                  showTitle: false,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              entry.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isDark
                    ? AppTheme.textPrimaryDark
                    : AppTheme.textPrimaryLight,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'EP ${entry.episode} · ${formatAiringCountdown(entry.airingAt)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: accent,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}


DecorationImage _genreArt(String genre) {
  final String slug = genre.toLowerCase().replaceAll(' ', '-');
  return DecorationImage(
    image: AssetImage('assets/genres/$slug.webp'),
    fit: BoxFit.cover,
    colorFilter: const ColorFilter.mode(Color(0x55000000), BlendMode.darken),
  );
}

/// 2.6.0: all popular titles of one genre (from the Home genre tiles).
class _GenrePage extends StatefulWidget {
  const _GenrePage({
    required this.genre,
    required this.anilist,
    required this.onOpenAnime,
  });

  final String genre;
  final AniListService anilist;
  final ValueChanged<Anime> onOpenAnime;

  @override
  State<_GenrePage> createState() => _GenrePageState();
}

class _GenrePageState extends State<_GenrePage> {
  List<Anime>? _items;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final List<Anime> got = await widget.anilist.fetchBrowse(
      sort: 'POPULARITY_DESC',
      filter: ',genre:"${widget.genre}"',
      perPage: 45,
    );
    if (!mounted) return;
    setState(() => _items = got);
  }

  @override
  Widget build(BuildContext context) {
    final List<Anime>? items = _items;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 128,
        foregroundColor: Colors.white,
        title: Text(t(widget.genre), style: const TextStyle(fontWeight: FontWeight.w900)),
        flexibleSpace: DecoratedBox(
          decoration: BoxDecoration(image: _genreArt(widget.genre)),
        ),
      ),
      body: items == null
          ? const Center(child: CircularProgressIndicator())
          : items.isEmpty
          ? Center(child: Text(t('Nothing here yet')))
          : GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 16,
                crossAxisSpacing: 10,
                childAspectRatio: 0.56,
              ),
              itemCount: items.length,
              itemBuilder: (BuildContext context, int i) => _GridCard(
                anime: items[i],
                onTap: () => widget.onOpenAnime(items[i]),
              ),
            ),
    );
  }
}
