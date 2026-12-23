// ignore_for_file: unused_local_variable, prefer_const_literals_to_create_immutables

import 'dart:async';
import 'package:flutter/material.dart';
import '../data/app_state.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../widgets/product_card.dart';
import '../widgets/shop_logo.dart';
import 'product_detail_screen.dart';
import 'shop_info_screen.dart';
import 'other_screens.dart' show NotificationPanel, WishlistScreen;
import 'explore_screen.dart';
import 'profile_screen.dart';

class HomeScreen extends StatefulWidget {
  final AppState appState;
  final ValueChanged<String>? onCategorySelected;
  const HomeScreen({
    super.key,
    required this.appState,
    this.onCategorySelected,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const int _bannerSeedMultiplier = 1000;
  int _bannerIndex = 0;
  late int _bannerPage;
  String _selectedCategory = 'All';
  late PageController _bannerController;
  late ScrollController _categoryScrollController;
  Timer? _bannerTimer;
  Timer? _categoryTimer;
  bool _isCategoryUserInteracting = false;

  @override
  void initState() {
    super.initState();
    final initialBannerCount = widget.appState.activeBanners.length;
    _bannerPage =
        initialBannerCount > 0 ? initialBannerCount * _bannerSeedMultiplier : 0;
    _bannerController = PageController(
      initialPage: _bannerPage,
      viewportFraction: 0.92,
    );
    _categoryScrollController = ScrollController();
    _startBannerAutoplay();
    _startCategoryAutoplay();
  }

  void _startBannerAutoplay() {
    _bannerTimer?.cancel();
    _bannerTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (mounted && _bannerController.hasClients && _banners.isNotEmpty) {
        _bannerController.animateToPage(
          _bannerPage + 1,
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeInOut,
        );
      }
    });
  }

  void _startCategoryAutoplay() {
    _categoryTimer?.cancel();
    _categoryTimer = Timer.periodic(const Duration(milliseconds: 30), (_) {
      if (!mounted ||
          _isCategoryUserInteracting ||
          !_categoryScrollController.hasClients) {
        return;
      }
      final pos = _categoryScrollController.position;
      if (!pos.hasContentDimensions) return;
      _categoryScrollController.jumpTo(pos.pixels + 0.8);
    });
  }

  @override
  void dispose() {
    _bannerTimer?.cancel();
    _categoryTimer?.cancel();
    _bannerController.dispose();
    _categoryScrollController.dispose();
    super.dispose();
  }

  List<Product> get _filteredProducts {
    if (_selectedCategory == 'All') return widget.appState.products;
    return widget.appState.products
        .where((p) => p.category == _selectedCategory)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: CustomScrollView(
        slivers: [
          _buildAppBar(),
          SliverToBoxAdapter(child: _buildBannerSection()),
          SliverToBoxAdapter(child: _buildCategoriesSection()),
          SliverToBoxAdapter(child: _buildFeaturedSection()),
          SliverToBoxAdapter(child: _buildSectionHeader('All Products')),
          _buildProductGrid(),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }

  Widget _buildAppBar() {
    return SliverAppBar(
      floating: true,
      snap: true,
      backgroundColor: AppTheme.primaryDark,
      titleSpacing: 0,
      elevation: 2,
      centerTitle: true,
      automaticallyImplyLeading: false,
      // ── Logo top-left ──────────────────────────────────────────────────
      leading: Padding(
        padding: const EdgeInsets.all(6),
        child: GestureDetector(
          onTap: () => Navigator.push(
            context,
            PageRouteBuilder(
              pageBuilder: (_, anim, __) =>
                  ShopInfoScreen(appState: widget.appState),
              transitionsBuilder: (_, anim, __, child) =>
                  FadeTransition(opacity: anim, child: child),
              transitionDuration: const Duration(milliseconds: 300),
            ),
          ),
          child: const ShopLogoImage(size: 42),
        ),
      ),
      // ── Brand name center ──────────────────────────────────────────────
      title: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ShaderMask(
            shaderCallback: (bounds) => const LinearGradient(
              colors: [Color(0xFFFFD700), Color(0xFFFFF8DC), Color(0xFFFFD700)],
            ).createShader(bounds),
            child: const Text(
              'SIVA SILKS',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                letterSpacing: 3,
                fontSize: 17,
              ),
            ),
          ),
          const FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              "Muniyappan kovil's Finest Fashion",
              style: TextStyle(
                color: Color(0xFFB8D4FF),
                fontSize: 9,
                letterSpacing: 1.1,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.search_rounded, color: Colors.white),
          tooltip: 'Search catalogue',
          onPressed: () => Navigator.push(
            context,
            PageRouteBuilder(
              pageBuilder: (_, anim, __) =>
                  _WhiteSearchScreen(appState: widget.appState),
              transitionsBuilder: (_, anim, __, child) => FadeTransition(
                opacity: anim,
                child: child,
              ),
              transitionDuration: const Duration(milliseconds: 200),
            ),
          ),
        ),
        ListenableBuilder(
          listenable: widget.appState,
          builder: (context, _) {
            final unread = widget.appState.unreadNotificationCount;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                IconButton(
                  icon: const Icon(Icons.notifications_outlined,
                      color: Colors.white),
                  tooltip: 'Notifications',
                  onPressed: () => showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    shape: const RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.vertical(top: Radius.circular(20)),
                    ),
                    builder: (_) => NotificationPanel(
                      appState: widget.appState,
                      onViewOffers: () => _openBannerOffers(-1),
                    ),
                  ),
                ),
                if (unread > 0)
                  Positioned(
                    right: 6,
                    top: 6,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE53935),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                              color: AppTheme.primaryDark, width: 1.2),
                        ),
                        child: Text(
                          unread > 9 ? '9+' : '$unread',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  List<Map<String, dynamic>> get _banners => widget.appState.activeBanners;

  Widget _buildBannerSection() {
    final screenW = MediaQuery.sizeOf(context).width;
    final bannerW = (screenW * 0.92 - 12).clamp(240.0, 560.0);
    final bannerH = (bannerW / (16 / 9) + 22).clamp(185.0, 260.0);
    return ListenableBuilder(
      listenable: widget.appState,
      builder: (context, _) {
        final activeBannersList = _banners;
        if (activeBannersList.isEmpty) {
          return const SizedBox.shrink();
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: bannerH,
              child: PageView.builder(
                controller: _bannerController,
                onPageChanged: (i) {
                  setState(() {
                    _bannerPage = i;
                    _bannerIndex = i % activeBannersList.length;
                  });
                },
                itemBuilder: (_, i) {
                  final bannerIdx = i % activeBannersList.length;
                  final b = activeBannersList[bannerIdx];
                  final layout = b['layout'] as String? ?? 'minimalBottom';
                  Widget card;
                  switch (layout) {
                    case 'popOut':
                      card = _buildLehengaPopOutBanner(b, bannerIdx);
                      break;
                    case 'diagonal':
                      card = Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: _buildMensDiagonalBanner(b, bannerIdx),
                      );
                      break;
                    case 'winterEditorial':
                    case 'sareeEditorial':
                    case 'cobaltSunburst':
                    case 'skyEditorial':
                    case 'splitPinkLeft':
                      card = Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: _buildLeftSpaceEditorialBanner(
                            b, bannerIdx, layout),
                      );
                      break;
                    case 'rightAlignedStudio':
                    case 'rightAlignedMahogany':
                      card = Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child:
                            _buildRightSpaceStudioBanner(b, bannerIdx, layout),
                      );
                      break;
                    case 'charcoalFlame':
                      card = Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: _buildCharcoalFlameBanner(b, bannerIdx),
                      );
                      break;
                    case 'espressoCurator':
                    case 'alabasterEditorial':
                      card = Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child:
                            _buildEditorialSuitBanner(b, bannerIdx, layout),
                      );
                      break;
                    case 'topLeftPastel':
                    case 'topLeftLinen':
                      card = Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: _buildTopLeftPastelBanner(b, bannerIdx, layout),
                      );
                      break;
                    default:
                      card = Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: _buildMinimalPhotoBanner(b, bannerIdx),
                      );
                  }
                  return GestureDetector(
                    onTap: () => _openBannerOffers(bannerIdx),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
                      child: card,
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                activeBannersList.length,
                (i) => AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  width: (_bannerIndex % activeBannersList.length) == i
                      ? 14
                      : 4,
                  height: 4,
                  decoration: BoxDecoration(
                    color: (_bannerIndex % activeBannersList.length) == i
                        ? AppTheme.primary
                        : AppTheme.divider,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// Editorial left-negative-space banner (Saree Collection / Cobalt Sneakers / Kids Casuals)
  Widget _buildLeftSpaceEditorialBanner(
    Map<String, dynamic> b,
    int bannerIdx,
    String layout,
  ) {
    final img = b['image'] as String? ?? '';
    final title = (b['title'] as String).replaceFirst(' ', '\n');
    final offerBadge = b['offerBadge'] as String? ?? 'SPECIAL OFFER';
    final subtitle = b['subtitle'] as String? ?? '';
    final isWinter = layout == 'winterEditorial';
    final isSaree = layout == 'sareeEditorial';
    final isSneaker = layout == 'cobaltSunburst';
    final isSplitPink = layout == 'splitPinkLeft';

    final Color badgeBg = isWinter
        ? const Color(0xFFE0F2FE)
        : isSaree
            ? const Color(0xFFB51D37)
            : isSplitPink
                ? const Color(0xFFD81B60)
                : (isSneaker
                    ? const Color(0xFFFFD426)
                    : const Color(0xFFFF4081));
    final Color badgeFg = (isWinter || isSneaker)
        ? const Color(0xFF0A2156)
        : Colors.white;
    final Color titleColor = isWinter
        ? Colors.white
        : isSaree
            ? const Color(0xFF7D1120)
            : isSplitPink
                ? const Color(0xFF7A1238)
                : (isSneaker ? const Color(0xFFFFE15A) : Colors.white);
    final Color subtitleColor = isWinter
        ? const Color(0xFFBAE6FD)
        : (isSaree || isSplitPink)
            ? const Color(0xFF5A2B26)
            : Colors.white.withValues(alpha: 0.92);
    final Color ctaBg = isWinter
        ? const Color(0xFFFFD54F)
        : isSaree
            ? const Color(0xFF9E1B32)
            : isSplitPink
                ? const Color(0xFFC2185B)
                : (isSneaker
                    ? const Color(0xFFFFD426)
                    : const Color(0xFFFFD54F));
    final Color ctaFg = isWinter
        ? const Color(0xFF0A1628)
        : (isSaree || isSplitPink)
            ? Colors.white
            : (isSneaker ? const Color(0xFF09225C) : const Color(0xFF0D2D5E));

    return Container(
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: AppTheme.sand,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: badgeBg.withValues(alpha: 0.22),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          _buildBannerImage(img, alignment: Alignment.centerRight),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                stops: const [0.0, 0.48, 0.78],
                colors: isWinter
                    ? [
                        const Color(0xFF0A1628).withValues(alpha: 0.92),
                        const Color(0xFF142847).withValues(alpha: 0.56),
                        Colors.transparent,
                      ]
                    : isSaree
                        ? [
                            const Color(0xFFFFE6CE).withValues(alpha: 0.94),
                            const Color(0xFFFCE2CB).withValues(alpha: 0.65),
                            Colors.transparent,
                          ]
                        : isSplitPink
                            ? [
                                const Color(0xFFFFF5F8).withValues(alpha: 0.94),
                                const Color(0xFFFCE4EC).withValues(alpha: 0.62),
                                Colors.transparent,
                              ]
                            : isSneaker
                                ? [
                                    const Color(0xFF091E52).withValues(alpha: 0.84),
                                    const Color(0xFF1547AD).withValues(alpha: 0.42),
                                    Colors.transparent,
                                  ]
                                : [
                                    const Color(0xFF0B488C).withValues(alpha: 0.78),
                                    const Color(0xFF1B86D6).withValues(alpha: 0.32),
                                    Colors.transparent,
                                  ],
              ),
            ),
          ),
          Positioned(
            left: 16,
            top: 8,
            bottom: 8,
            width: 170,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: 170,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        offerBadge,
                        style: TextStyle(
                          color: badgeFg,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.7,
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      title,
                      style: TextStyle(
                        color: titleColor,
                        fontSize: 18.5,
                        fontWeight: FontWeight.w900,
                        height: 1.06,
                        shadows: (isSaree || isSplitPink)
                            ? null
                            : const [
                                Shadow(
                                  color: Colors.black38,
                                  blurRadius: 6,
                                  offset: Offset(0, 2),
                                ),
                              ],
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: subtitleColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                    GestureDetector(
                      onTap: () => _openBannerOffers(bannerIdx),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 13, vertical: 6),
                        decoration: BoxDecoration(
                          color: ctaBg,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.16),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Text(
                          'Shop Offers →',
                          style: TextStyle(
                            color: ctaFg,
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Right-negative-space studio banner (Formal Footwear & Bridal Mahogany Duo)
  Widget _buildRightSpaceStudioBanner(
    Map<String, dynamic> b,
    int bannerIdx,
    String layout,
  ) {
    final img = b['image'] as String? ?? '';
    final offerBadge = b['offerBadge'] as String? ?? 'SAVE 35% OFF';
    final subtitle = b['subtitle'] as String? ?? '';
    final isMahogany = layout == 'rightAlignedMahogany';

    final baseColor =
        isMahogany ? const Color(0xFF2D120B) : const Color(0xFF47250D);
    final midColor =
        isMahogany ? const Color(0xFF5D2618) : const Color(0xFF7D451B);
    final pillColor =
        isMahogany ? const Color(0xFFB51D37) : const Color(0xFFFFB74D);
    final pillFg = isMahogany ? Colors.white : const Color(0xFF3E1F0B);
    final ctaBg =
        isMahogany ? const Color(0xFFFFD54F) : const Color(0xFFFFD180);

    return Container(
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: baseColor,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: midColor.withValues(alpha: 0.28),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          _buildBannerImage(img, alignment: Alignment.centerLeft),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerRight,
                end: Alignment.centerLeft,
                stops: const [0.0, 0.48, 0.76],
                colors: [
                  baseColor.withValues(alpha: 0.94),
                  midColor.withValues(alpha: 0.58),
                  Colors.transparent,
                ],
              ),
            ),
          ),
          Positioned(
            right: 16,
            top: 8,
            bottom: 8,
            width: 162,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: SizedBox(
                width: 162,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(
                        color: pillColor,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        offerBadge,
                        style: TextStyle(
                          color: pillFg,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.7,
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      (b['title'] as String).replaceFirst(' ', '\n'),
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18.5,
                        fontWeight: FontWeight.w900,
                        height: 1.08,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.88),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                    GestureDetector(
                      onTap: () => _openBannerOffers(bannerIdx),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 13, vertical: 6),
                        decoration: BoxDecoration(
                          color: ctaBg,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          'Shop Offers →',
                          style: TextStyle(
                            color: Color(0xFF3B1E0A),
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Dark charcoal & fiery amber footwear banner (High-Top Streetwear)
  Widget _buildCharcoalFlameBanner(Map<String, dynamic> b, int bannerIdx) {
    final img = b['image'] as String? ?? '';
    final offerBadge = b['offerBadge'] as String? ?? 'NEW ARRIVAL 25%';
    return Container(
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: const Color(0xFF141518),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFE65100).withValues(alpha: 0.28),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          _buildBannerImage(img, alignment: const Alignment(0.35, 0.2)),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                stops: const [0.0, 0.48, 0.78],
                colors: [
                  const Color(0xFF121316).withValues(alpha: 0.90),
                  const Color(0xFF1C1D22).withValues(alpha: 0.48),
                  Colors.transparent,
                ],
              ),
            ),
          ),
          Positioned(
            left: 16,
            top: 8,
            bottom: 8,
            width: 164,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: 164,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFFF8F00), Color(0xFFFF3D00)],
                        ),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        offerBadge,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.7,
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      (b['title'] as String).replaceFirst(' ', '\n'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18.5,
                        fontWeight: FontWeight.w900,
                        height: 1.08,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      b['subtitle'] as String? ?? '25% Off Limited Edition',
                      style: const TextStyle(
                        color: Color(0xFFFFCC80),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                    GestureDetector(
                      onTap: () => _openBannerOffers(bannerIdx),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 13, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF8F00),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          'Shop Offers →',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Editorial Suit & Luxury Boutique Banners (Espresso Curator / Alabaster Tailoring)
  Widget _buildEditorialSuitBanner(
    Map<String, dynamic> b,
    int bannerIdx,
    String layout,
  ) {
    final img = b['image'] as String? ?? '';
    final offerBadge = b['offerBadge'] as String? ?? 'CURATED • 30% OFF';
    final subtitle = b['subtitle'] as String? ?? '';
    final isEspresso = layout == 'espressoCurator';

    final bgColor =
        isEspresso ? const Color(0xFF1A0D08) : const Color(0xFFF6F3EF);
    final shadowColor =
        isEspresso ? const Color(0xFF3E2216) : const Color(0xFF6B1426);
    final pillColors = isEspresso
        ? const [Color(0xFFC25E3A), Color(0xFF8C3B22)]
        : const [Color(0xFF7D162E), Color(0xFF4F0B1B)];
    final titleColor = isEspresso ? Colors.white : const Color(0xFF2B0A12);
    final subColor = isEspresso
        ? const Color(0xFFE7CEBE)
        : const Color(0xFF6B3A42);
    final ctaBg =
        isEspresso ? Colors.white : const Color(0xFF6B1426);
    final ctaFg =
        isEspresso ? const Color(0xFF2B150D) : Colors.white;

    return Container(
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: shadowColor.withValues(alpha: 0.24),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          _buildBannerImage(
            img,
            alignment: Alignment(isEspresso ? 0.65 : 0.72, -0.35),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                stops: const [0.0, 0.48, 0.76],
                colors: isEspresso
                    ? [
                        const Color(0xFF1A0D08).withValues(alpha: 0.94),
                        const Color(0xFF321A10).withValues(alpha: 0.56),
                        Colors.transparent,
                      ]
                    : [
                        const Color(0xFFF7F4F0).withValues(alpha: 0.96),
                        const Color(0xFFF2ECE6).withValues(alpha: 0.68),
                        Colors.transparent,
                      ],
              ),
            ),
          ),
          Positioned(
            left: 16,
            top: 8,
            bottom: 8,
            width: 168,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: 168,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: pillColors),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        offerBadge,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.7,
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      isEspresso
                          ? 'Dress With\nIntention.'
                          : 'ELEGANT\nTAILORING',
                      style: TextStyle(
                        color: titleColor,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        height: 1.06,
                        letterSpacing: isEspresso ? 0.2 : 1.0,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: subColor,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                    GestureDetector(
                      onTap: () => _openBannerOffers(bannerIdx),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 13, vertical: 6),
                        decoration: BoxDecoration(
                          color: ctaBg,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.14),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Text(
                          'Shop Offers →',
                          style: TextStyle(
                            color: ctaFg,
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Upper-left-negative-space studio banner (Kids Footwear & Moccasins)
  Widget _buildTopLeftPastelBanner(
    Map<String, dynamic> b,
    int bannerIdx,
    String layout,
  ) {
    final img = b['image'] as String? ?? '';
    final offerBadge = b['offerBadge'] as String? ?? 'FLAT 40% OFF';
    final isLinen = layout == 'topLeftLinen';
    return Container(
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: isLinen ? const Color(0xFFEDE2D3) : const Color(0xFFF6DFC9),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: (isLinen
                    ? const Color(0xFF1E3A5F)
                    : const Color(0xFFD81B60))
                .withValues(alpha: 0.2),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          _buildBannerImage(img, alignment: Alignment.bottomCenter),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.center,
                colors: [
                  (isLinen
                          ? const Color(0xFFD7C8B4)
                          : const Color(0xFFFFC1B6))
                      .withValues(alpha: 0.65),
                  Colors.transparent,
                ],
              ),
            ),
          ),
          Positioned(
            left: 16,
            top: 8,
            bottom: 8,
            right: 16,
            child: Align(
              alignment: Alignment.topLeft,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2.5),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: isLinen
                                  ? const [Color(0xFF1E3A5F), Color(0xFF2E5B8A)]
                                  : const [Color(0xFFD81B60), Color(0xFFFF5722)],
                            ),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            offerBadge,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          b['title'] as String,
                          style: TextStyle(
                            color: isLinen
                                ? const Color(0xFF1E2D40)
                                : const Color(0xFF6E1138),
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => _openBannerOffers(bannerIdx),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 13, vertical: 7),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: isLinen
                              ? const [Color(0xFF1E3A5F), Color(0xFF396191)]
                              : const [Color(0xFFC2185B), Color(0xFFE65100)],
                        ),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'Shop Offers →',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Photo banner with colorful festive bottom overlay & offer badge
  Widget _buildMinimalPhotoBanner(Map<String, dynamic> b, int bannerIdx) {
    final img = b['image'] as String? ?? '';
    final offerBadge = b['offerBadge'] as String? ?? 'SPECIAL 25% OFF';
    final subtitle = b['subtitle'] as String? ?? '';
    return Container(
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFC92848).withValues(alpha: 0.22),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          _buildBannerImage(img, alignment: const Alignment(0, -0.2)),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                stops: const [0.0, 0.45, 0.72],
                colors: [
                  const Color(0xFF7B0E28).withValues(alpha: 0.88),
                  const Color(0xFFB81D42).withValues(alpha: 0.42),
                  Colors.transparent,
                ],
              ),
            ),
          ),
          Positioned(
            left: 16,
            bottom: 10,
            right: 16,
            top: 8,
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2.5),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFD54F),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            offerBadge,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF5D0D1F),
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          b['title'] as String,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17.5,
                            fontWeight: FontWeight.w900,
                            height: 1.1,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          subtitle,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.9),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => _openBannerOffers(bannerIdx),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 13, vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFD54F),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'Shop Offers →',
                        style: TextStyle(
                          color: Color(0xFF5D0D1F),
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Banner 1: Pop-out 3D Subject Banner (model rises above rounded card top)
  Widget _buildLehengaPopOutBanner(Map<String, dynamic> b, int bannerIdx) {
    final offerBadge = b['offerBadge'] as String? ?? 'UP TO 30% OFF';
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Vibrant coral-orange festive banner card sitting slightly below top so cutout pops out
        Positioned(
          left: 0,
          right: 0,
          top: 22,
          bottom: 0,
          child: Container(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFFF3D54), Color(0xFFFF8F1F)],
              ),
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFF3D54).withValues(alpha: 0.32),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 124, 8),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: SizedBox(
                  width: 196,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFE57F),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          offerBadge,
                          style: const TextStyle(
                            color: Color(0xFF7A141E),
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.7,
                          ),
                        ),
                      ),
                      const SizedBox(height: 5),
                      const Text(
                        'Festive Lehengas\nBridal Deals!',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 17.5,
                          fontWeight: FontWeight.w900,
                          height: 1.12,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        b['subtitle'] as String? ?? 'Extra 15% Off on Bridal',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.92),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 7),
                      GestureDetector(
                        onTap: () => _openBannerOffers(bannerIdx),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 6.5),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(30),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.16),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: const Text(
                            'Shop Offers →',
                            style: TextStyle(
                              color: Color(0xFFD92638),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        // Cutout model popping above the top border & aligning cleanly with bottom card edge
        Positioned(
          right: 6,
          top: 0,
          bottom: 0,
          width: 124,
          child: ClipRRect(
            borderRadius: const BorderRadius.only(
              bottomRight: Radius.circular(22),
            ),
            child: Image.asset(
              'assets/images/banner_lehenga_cutout.png',
              fit: BoxFit.contain,
              alignment: Alignment.bottomCenter,
              filterQuality: FilterQuality.high,
              isAntiAlias: true,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          ),
        ),
      ],
    );
  }

  /// Banner 2: Multi-Accent Royal Diagonal Split (Men's Ethnic)
  Widget _buildMensDiagonalBanner(Map<String, dynamic> b, int bannerIdx) {
    final img = b['image'] as String? ?? '';
    final offerBadge = b['offerBadge'] as String? ?? 'FESTIVE 20% OFF';
    const accentGold = Color(0xFFFFD54F);

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        // Diagonal starts at 0.57*w (top) and 0.50*w (bottom); keep content strictly left of 0.45*w
        final contentRightPad = w * 0.55;

        return Container(
          clipBehavior: Clip.hardEdge,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF0A3D62),
                Color(0xFF0E6F6C),
                Color(0xFF158A7E),
              ],
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0A6662).withValues(alpha: 0.30),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Stack(
            children: [
              // Subtle magenta-plum ambient glow in top-left corner for festive contrast
              Positioned(
                left: -34,
                top: -34,
                child: Container(
                  width: 130,
                  height: 130,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        const Color(0xFFD81B60).withValues(alpha: 0.42),
                        const Color(0xFFD81B60).withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: ClipPath(
                  clipper: _DiagonalRightBannerClipper(),
                  child: img.isNotEmpty
                      ? _buildBannerImage(
                          img,
                          alignment: const Alignment(0.72, -0.3),
                        )
                      : const SizedBox.shrink(),
                ),
              ),
              const Positioned.fill(
                child: CustomPaint(
                  painter: _DiagonalSeamPainter(color: accentGold),
                ),
              ),
              Positioned(
                left: 16,
                right: contentRightPad,
                top: 8,
                bottom: 8,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    width: (w - 16 - contentRightPad).clamp(110.0, 260.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFFFF512F), Color(0xFFDD2476)],
                            ),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: accentGold.withValues(alpha: 0.7),
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            offerBadge,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.7,
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          (b['title'] as String).replaceFirst(' ', '\n'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            height: 1.08,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          b['subtitle'] as String? ?? 'Silk Kurtas & Dhotis',
                          style: const TextStyle(
                            color: Color(0xFFFFE082),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 8),
                        GestureDetector(
                          onTap: () => _openBannerOffers(bannerIdx),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 13, vertical: 6),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFFFFD54F), Color(0xFFFFA726)],
                              ),
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.18),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: const Text(
                              'Shop Offers →',
                              style: TextStyle(
                                color: Color(0xFF063438),
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCategoriesSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
          child: Text('Categories',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                  )),
        ),
        SizedBox(
          height: 40,
          child: ListenableBuilder(
            listenable: widget.appState,
            builder: (context, _) {
              final allCats = widget.appState.allCategories;
              return Listener(
                onPointerDown: (_) => _isCategoryUserInteracting = true,
                onPointerUp: (_) => _isCategoryUserInteracting = false,
                onPointerCancel: (_) => _isCategoryUserInteracting = false,
                child: ListView.builder(
                  controller: _categoryScrollController,
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemBuilder: (_, i) {
                    final cat = allCats[i % allCats.length];
                    final selected = cat == _selectedCategory;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () {
                          setState(() => _selectedCategory = cat);
                          if (widget.onCategorySelected != null) {
                            widget.onCategorySelected!(cat);
                          } else {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ExploreScreen(
                                  appState: widget.appState,
                                  initialCategory: cat,
                                ),
                              ),
                            );
                          }
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(
                            color: selected ? AppTheme.primary : AppTheme.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                                color: selected
                                    ? AppTheme.primary
                                    : AppTheme.divider),
                          ),
                          child: Text(
                            cat,
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: selected
                                  ? Colors.white
                                  : AppTheme.textSecondary,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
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
        ),
      ],
    );
  }

  Widget _buildFeaturedSection() {
    final featured = widget.appState.products.where((p) => p.isFeatured).take(5).toList();
    if (featured.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader('Featured'),
        SizedBox(
          height: 316,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: featured.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) => SizedBox(
              width: 168,
              child: ProductCard(
                product: featured[i],
                appState: widget.appState,
                onTap: () => _openProduct(featured[i]),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                  )),
          TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ExploreWithNav(appState: widget.appState),
              ),
            ),
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('See All',
                style: TextStyle(
                    color: AppTheme.secondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  Widget _buildProductGrid() {
    final products = _filteredProducts;
    if (products.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
          child: Center(
            child: widget.appState.isLoadingProducts &&
                    !widget.appState.isProductsLoaded
                ? const CircularProgressIndicator(color: AppTheme.primary)
                : const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.checkroom_outlined,
                        size: 46,
                        color: AppTheme.textLight,
                      ),
                      SizedBox(height: 10),
                      Text(
                        'No products added yet',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'New dresses uploaded by the store will appear here.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverGrid(
        delegate: SliverChildBuilderDelegate(
          (_, i) => ProductCard(
            product: products[i],
            appState: widget.appState,
            onTap: () => _openProduct(products[i]),
          ),
          childCount: products.length,
        ),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.51,
        ),
      ),
    );
  }

  void _openBannerOffers(int bannerIndex) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BannerOffersScreen(
          appState: widget.appState,
          initialBannerIndex: bannerIndex,
        ),
      ),
    );
  }

  void _openProduct(Product product) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ProductDetailScreen(product: product, appState: widget.appState),
      ),
    );
  }
}

// ── White Search Screen ───────────────────────────────────────────────────────

class _WhiteSearchScreen extends StatefulWidget {
  final AppState appState;
  const _WhiteSearchScreen({required this.appState});
  @override
  State<_WhiteSearchScreen> createState() => _WhiteSearchScreenState();
}

class _WhiteSearchScreenState extends State<_WhiteSearchScreen> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  String _query = '';
  Timer? _placeholderTimer;

  // Product name suggestions for placeholder cycling
  static const List<String> _suggestions = [
    'Kanjivaram Silk Saree',
    'Bridal Lehenga',
    'Block Print Kurti',
    'Silk Dhoti Set',
    'Kolhapuri Sandal',
    'Kundan Necklace',
    'Anarkali Suit',
    'Kids Pavadai',
  ];
  int _placeholderIdx = 0;

  @override
  void initState() {
    super.initState();
    _focus.requestFocus();
    _placeholderTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (mounted && _query.isEmpty) {
        setState(() =>
            _placeholderIdx = (_placeholderIdx + 1) % _suggestions.length);
      }
    });
  }

  @override
  void dispose() {
    _placeholderTimer?.cancel();
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _clearSearch() {
    _ctrl.clear();
    setState(() => _query = '');
    _focus.requestFocus();
  }

  List<Product> get _results => _query.isEmpty
      ? widget.appState.products.where((p) => p.isFeatured || p.isNew).take(12).toList()
      : widget.appState.products
          .where((p) =>
              p.name.toLowerCase().contains(_query.toLowerCase()) ||
              p.category.toLowerCase().contains(_query.toLowerCase()) ||
              p.brand.toLowerCase().contains(_query.toLowerCase()) ||
              p.tags.any((t) => t.toLowerCase().contains(_query.toLowerCase())))
          .toList();

  Widget _buildSearchHeader(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.primaryDark,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 10, 14, 14),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: Colors.white,
                  size: 20,
                ),
                onPressed: () => Navigator.pop(context),
                tooltip: 'Back',
              ),
              Expanded(
                child: Container(
                  height: 46,
                  decoration: BoxDecoration(
                    color: AppTheme.surface,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      const SizedBox(width: 14),
                      const Icon(
                        Icons.search_rounded,
                        color: AppTheme.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Stack(
                          alignment: Alignment.centerLeft,
                          children: [
                            if (_query.isEmpty)
                              IgnorePointer(
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 300),
                                  child: Align(
                                    key: ValueKey(_placeholderIdx),
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      'Search "${_suggestions[_placeholderIdx]}"...',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        color: AppTheme.textLight,
                                        fontWeight: FontWeight.w400,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            TextField(
                              controller: _ctrl,
                              focusNode: _focus,
                              textInputAction: TextInputAction.search,
                              onChanged: (v) => setState(() => _query = v),
                              style: const TextStyle(
                                fontSize: 14,
                                color: AppTheme.textPrimary,
                                fontWeight: FontWeight.w500,
                              ),
                              decoration: const InputDecoration(
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                filled: false,
                                isDense: true,
                                contentPadding:
                                    EdgeInsets.symmetric(vertical: 10),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_query.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: GestureDetector(
                            onTap: _clearSearch,
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: const BoxDecoration(
                                color: AppTheme.surfaceVariant,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.close_rounded,
                                size: 16,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ),
                        )
                      else
                        const SizedBox(width: 14),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSearchHeader(context),
          if (_query.isEmpty) ...[
            // Quick category chips
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Text(
                'Browse Categories',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textSecondary,
                  letterSpacing: 0.8,
                ),
              ),
            ),
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: widget.appState.allCategories
                    .skip(1)
                    .map((cat) => GestureDetector(
                          onTap: () {
                            _ctrl.text = cat;
                            _ctrl.selection = TextSelection.collapsed(
                              offset: cat.length,
                            );
                            setState(() => _query = cat);
                          },
                          child: Container(
                            margin: const EdgeInsets.only(right: 8),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 7),
                            decoration: BoxDecoration(
                              color: AppTheme.surface,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: AppTheme.divider),
                            ),
                            child: Text(cat,
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 12,
                                    color: AppTheme.primary,
                                    fontWeight: FontWeight.w600)),
                          ),
                        ))
                    .toList(),
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
              child: Row(
                children: [
                  const Text(
                    'Featured & New',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textSecondary,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${results.length} items',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTheme.textLight,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ] else
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${results.length} results for "$_query"',
                      style: const TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.textSecondary,
                          fontWeight: FontWeight.w600),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  GestureDetector(
                    onTap: _clearSearch,
                    child: const Text(
                      'Clear',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: results.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 72,
                            height: 72,
                            decoration: const BoxDecoration(
                              color: AppTheme.surface,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.search_off_rounded,
                                size: 36, color: AppTheme.textLight),
                          ),
                          const SizedBox(height: 14),
                          Text('No results for "$_query"',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                  color: AppTheme.textPrimary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15)),
                          const SizedBox(height: 6),
                          const Text(
                            'Try searching for sarees, kurtis, footwear, or brands.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                color: AppTheme.textSecondary, fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      childAspectRatio: 0.51,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                    ),
                    itemCount: results.length,
                    itemBuilder: (_, i) => ProductCard(
                      product: results[i],
                      appState: widget.appState,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ProductDetailScreen(
                            product: results[i],
                            appState: widget.appState,
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

// ── Banner Offers Page ────────────────────────────────────────────────────────
// Displays products curated for the tapped home banner (plus All Offers view)

class BannerOffersScreen extends StatefulWidget {
  final AppState appState;
  final int initialBannerIndex;

  const BannerOffersScreen({
    super.key,
    required this.appState,
    this.initialBannerIndex = 0,
  });

  @override
  State<BannerOffersScreen> createState() => _BannerOffersScreenState();
}

class _BannerOffersScreenState extends State<BannerOffersScreen> {
  // -1 = All Offers across categories; 0..banners.length-1 = specific banner
  late int _selectedBannerIndex;
  bool _onlyDiscounted = false;

  List<Map<String, dynamic>> get _banners => widget.appState.activeBanners;

  @override
  void initState() {
    super.initState();
    _selectedBannerIndex = _banners.isEmpty
        ? -1
        : widget.initialBannerIndex.clamp(-1, _banners.length - 1);
  }

  Map<String, dynamic> get _activeBanner {
    return _selectedBannerIndex >= 0 && _selectedBannerIndex < _banners.length
        ? _banners[_selectedBannerIndex]
        : {
            'title': 'Special Offers',
            'subtitle': 'Best discounts across every collection',
            'tag': 'ALL OFFERS',
            'category': 'All',
            'gradient': const [Color(0xFF2E5B8A), Color(0xFF1C3F66)],
            'image': 'assets/images/banner_kanjivaram.jpg',
          };
  }

  static bool _isWinterProduct(Product p) {
    final hay = '${p.name} ${p.description} ${p.tags.join(' ')}'.toLowerCase();
    const keywords = [
      'winter',
      'sweater',
      'hoodie',
      'sweatshirt',
      'shawl',
      'pashmina',
      'jacket',
      'blazer',
      'velvet',
      'boots',
    ];
    return keywords.any(hay.contains);
  }

  List<Product> get _offerProducts {
    final all = widget.appState.products;
    List<Product> filtered;
    Map<String, dynamic>? activeMeta;

    if (_selectedBannerIndex < 0 || _selectedBannerIndex >= _banners.length) {
      filtered = all.where((p) => p.isOnSale).toList();
    } else {
      final b = _banners[_selectedBannerIndex];
      activeMeta = b;
      final isWinterBanner =
          (b['tag'] as String? ?? '').toUpperCase() == 'WINTER' ||
              (b['layout'] as String? ?? '') == 'winterEditorial';
      final targetCategory = b['category'] as String? ?? 'All';
      filtered = all.where((p) {
        final matchCategory = isWinterBanner
            ? _isWinterProduct(p)
            : (targetCategory == 'All' || p.category == targetCategory);
        final matchDiscount = !_onlyDiscounted || p.isOnSale;
        return matchCategory && matchDiscount;
      }).toList();
      if (isWinterBanner && filtered.isEmpty) {
        filtered = all.where((p) => !_onlyDiscounted || p.isOnSale).toList();
      }
    }

    filtered.sort((a, b) {
      // Prioritize discounted products first, then featured/new, then rating
      final aSale = a.isOnSale ? 1 : 0;
      final bSale = b.isOnSale ? 1 : 0;
      if (aSale != bSale) return bSale.compareTo(aSale);

      if (a.isOnSale && b.isOnSale) {
        final discCmp = b.discountPercentage.compareTo(a.discountPercentage);
        if (discCmp != 0) return discCmp;
      }

      if ((activeMeta?['title'] as String? ?? '') == 'Saree Collection') {
        final aKanji =
            a.name.toLowerCase().contains('kanjivaram') ||
                    a.tags.contains('kanjivaram')
                ? 1
                : 0;
        final bKanji =
            b.name.toLowerCase().contains('kanjivaram') ||
                    b.tags.contains('kanjivaram')
                ? 1
                : 0;
        if (aKanji != bKanji) return bKanji.compareTo(aKanji);
      }

      final aBoost = (a.isFeatured || a.isNew) ? 1 : 0;
      final bBoost = (b.isFeatured || b.isNew) ? 1 : 0;
      if (aBoost != bBoost) return bBoost.compareTo(aBoost);

      return b.rating.compareTo(a.rating);
    });

    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.appState,
      builder: (context, _) {
        final banner = _activeBanner;
        final products = _offerProducts;
        final gradient = List<Color>.from(banner['gradient']);

        return Scaffold(
          backgroundColor: AppTheme.background,
          body: CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: true,
                expandedHeight: 165,
                backgroundColor: AppTheme.primaryDark,
                leading: IconButton(
                  icon: const Icon(
                    Icons.arrow_back_ios_new_rounded,
                    color: Colors.white,
                    size: 19,
                  ),
                  onPressed: () => Navigator.pop(context),
                ),
                title: Text(
                  banner['title'] as String,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
                flexibleSpace: FlexibleSpaceBar(
                  background: Builder(
                    builder: (context) {
                      final isBridalRightImage =
                          (banner['layout'] as String? ?? '') ==
                                  'rightAlignedMahogany' ||
                              (banner['title'] as String? ?? '') ==
                                  'Bridal Saree Edit';
                      final imgPath = banner['image'] as String? ?? '';
                      final rightImgWidth =
                          (MediaQuery.sizeOf(context).width * 0.48)
                              .clamp(150.0, 220.0);

                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: gradient,
                              ),
                            ),
                          ),
                          if (imgPath.isNotEmpty && isBridalRightImage)
                            Positioned(
                              top: 0,
                              bottom: 0,
                              right: 0,
                              width: rightImgWidth,
                              child: ClipRect(
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    _buildBannerImage(
                                      imgPath,
                                      alignment: Alignment.centerLeft,
                                    ),
                                    DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.centerLeft,
                                          end: Alignment.centerRight,
                                          stops: const [0.0, 0.28, 1.0],
                                          colors: [
                                            gradient.last,
                                            gradient.last.withValues(alpha: 0.3),
                                            Colors.transparent,
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          else if (imgPath.isNotEmpty) ...[
                            _buildBannerImage(
                              imgPath,
                              alignment: Alignment.centerRight,
                            ),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.centerLeft,
                                  end: Alignment.centerRight,
                                  stops: const [0.0, 0.45, 0.8, 1.0],
                                  colors: [
                                    gradient.last.withValues(alpha: 0.94),
                                    gradient.last.withValues(alpha: 0.72),
                                    gradient.first.withValues(alpha: 0.25),
                                    gradient.first.withValues(alpha: 0.08),
                                  ],
                                ),
                              ),
                            ),
                          ],
                          SafeArea(
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                20,
                                48,
                                isBridalRightImage ? rightImgWidth + 10 : 130,
                                14,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.white.withValues(alpha: 0.22),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: Colors.white
                                            .withValues(alpha: 0.35),
                                      ),
                                    ),
                                    child: Text(
                                      banner['tag'] as String,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 1.8,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    banner['subtitle'] as String,
                                    style: TextStyle(
                                      color:
                                          Colors.white.withValues(alpha: 0.92),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 38,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: const Text('All Offers'),
                              selected: _selectedBannerIndex == -1,
                              onSelected: (_) => setState(() {
                                _selectedBannerIndex = -1;
                                _onlyDiscounted = false;
                              }),
                              selectedColor: AppTheme.secondary,
                              backgroundColor: AppTheme.surface,
                              labelStyle: TextStyle(
                                color: _selectedBannerIndex == -1
                                    ? Colors.white
                                    : AppTheme.textSecondary,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                              side: BorderSide(
                                color: _selectedBannerIndex == -1
                                    ? AppTheme.secondary
                                    : AppTheme.divider,
                              ),
                              showCheckmark: false,
                            ),
                          ),
                          ...List.generate(_banners.length, (idx) {
                            final selected = _selectedBannerIndex == idx;
                            final title = _banners[idx]['title'] as String;
                            return Padding(
                              padding: EdgeInsets.only(
                                right: idx == _banners.length - 1 ? 0 : 8,
                              ),
                              child: ChoiceChip(
                                label: Text(title),
                                selected: selected,
                                onSelected: (_) => setState(() {
                                  _selectedBannerIndex = idx;
                                }),
                                selectedColor: AppTheme.primary,
                                backgroundColor: AppTheme.surface,
                                labelStyle: TextStyle(
                                  color: selected
                                      ? Colors.white
                                      : AppTheme.textSecondary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                                side: BorderSide(
                                  color: selected
                                      ? AppTheme.primary
                                      : AppTheme.divider,
                                ),
                                showCheckmark: false,
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                      child: Row(
                        children: [
                          Text(
                            '${products.length} Products',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          const Spacer(),
                          if (_selectedBannerIndex >= 0)
                            FilterChip(
                              label: const Text('Deals Only'),
                              selected: _onlyDiscounted,
                              onSelected: (v) =>
                                  setState(() => _onlyDiscounted = v),
                              selectedColor:
                                  AppTheme.secondary.withValues(alpha: 0.16),
                              backgroundColor: AppTheme.surface,
                              checkmarkColor: AppTheme.secondary,
                              labelStyle: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: _onlyDiscounted
                                    ? AppTheme.secondary
                                    : AppTheme.textSecondary,
                              ),
                              side: BorderSide(
                                color: _onlyDiscounted
                                    ? AppTheme.secondary
                                    : AppTheme.divider,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (products.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Text(
                      'No offer products found for this filter.',
                      style: TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  sliver: SliverGrid(
                    delegate: SliverChildBuilderDelegate(
                      (_, i) => ProductCard(
                        product: products[i],
                        appState: widget.appState,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ProductDetailScreen(
                              product: products[i],
                              appState: widget.appState,
                            ),
                          ),
                        ),
                      ),
                      childCount: products.length,
                    ),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 0.51,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

// ── Explore with bottom nav wrapper ──────────────────────────────────────────
// Wraps ExploreScreen with the same bottom navigation so user can navigate away

class ExploreWithNav extends StatefulWidget {
  final AppState appState;

  const ExploreWithNav({super.key, required this.appState});

  @override
  State<ExploreWithNav> createState() => ExploreWithNavState();
}

class ExploreWithNavState extends State<ExploreWithNav> {
  int _currentIndex = 0; // Home tab default
  String _exploreCategory = 'All';
  int _exploreSelectionVersion = 0;

  bool _wishlistBadge = false;
  int _lastWishlistCount = 0;

  @override
  void initState() {
    super.initState();
    widget.appState.addListener(_onStateChanged);
    _lastWishlistCount = widget.appState.wishlistProducts.length;
  }

  void _onStateChanged() {
    final count = widget.appState.wishlistProducts.length;
    if (count > _lastWishlistCount) {
      setState(() {
        _wishlistBadge = true;
        _lastWishlistCount = count;
      });
    } else {
      setState(() {
        _lastWishlistCount = count;
        if (count == 0) _wishlistBadge = false;
      });
    }
  }

  @override
  void dispose() {
    widget.appState.removeListener(_onStateChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wishlistCount = widget.appState.wishlistProducts.length;

    final screens = [
      HomeScreen(
        appState: widget.appState,
        onCategorySelected: (cat) => setState(() {
          _exploreCategory = cat;
          _exploreSelectionVersion++;
          _currentIndex = 1;
        }),
      ),
      ExploreScreen(
        appState: widget.appState,
        initialCategory: _exploreCategory,
        selectionVersion: _exploreSelectionVersion,
      ),
      WishlistScreen(appState: widget.appState),
      ProfileScreen(appState: widget.appState),
    ];

    return Scaffold(
      body: IndexedStack(index: _currentIndex, children: screens),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (i) {
          setState(() {
            _currentIndex = i;
            if (i == 2 && _wishlistBadge) _wishlistBadge = false;
          });
        },
        items: [
          const BottomNavigationBarItem(
              icon: Icon(Icons.home_outlined),
              activeIcon: Icon(Icons.home),
              label: 'Home'),
          const BottomNavigationBarItem(
              icon: Icon(Icons.grid_view_outlined),
              activeIcon: Icon(Icons.grid_view),
              label: 'Explore'),
          const BottomNavigationBarItem(
              icon: Icon(Icons.favorite_outline),
              activeIcon: Icon(Icons.favorite),
              label: 'Wishlist'),
          const BottomNavigationBarItem(
              icon: Icon(Icons.person_outline),
              activeIcon: Icon(Icons.person),
              label: 'Profile'),
        ],
      ),
    );
  }
}

class _DiagonalRightBannerClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    return Path()
      ..moveTo(size.width * 0.57, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(size.width * 0.50, size.height)
      ..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class _DiagonalSeamPainter extends CustomPainter {
  final Color color;
  const _DiagonalSeamPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final topX = size.width * 0.57;
    final bottomX = size.width * 0.50;

    // Parallel coral-magenta festive accent stripe slightly left of the gold seam
    final coralPaint = Paint()
      ..color = const Color(0xFFFF4081).withValues(alpha: 0.72)
      ..strokeWidth = 3.2
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
      Offset(topX - 6, 0),
      Offset(bottomX - 6, size.height),
      coralPaint,
    );

    // Metallic saffron-gold seam dividing the banner cleanly
    final goldPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFFE57F), Color(0xFFFFA726)],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height))
      ..strokeWidth = 2.6
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
      Offset(topX, 0),
      Offset(bottomX, size.height),
      goldPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _DiagonalSeamPainter oldDelegate) =>
      oldDelegate.color != color;
}

Widget _buildBannerImage(
  String path, {
  Alignment alignment = Alignment.centerRight,
}) {
  if (path.isEmpty) return const SizedBox.shrink();
  if (path.startsWith('http://') || path.startsWith('https://')) {
    return Image.network(
      path,
      fit: BoxFit.cover,
      alignment: alignment,
      filterQuality: FilterQuality.high,
      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
    );
  }
  return Image.asset(
    path,
    fit: BoxFit.cover,
    alignment: alignment,
    filterQuality: FilterQuality.high,
    isAntiAlias: true,
    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
  );
}
