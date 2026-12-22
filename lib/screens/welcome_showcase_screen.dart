import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class WelcomeShowcaseScreen extends StatefulWidget {
  final VoidCallback onContinueToLogin;

  const WelcomeShowcaseScreen({
    super.key,
    required this.onContinueToLogin,
  });

  @override
  State<WelcomeShowcaseScreen> createState() => _WelcomeShowcaseScreenState();
}

class _WelcomeShowcaseScreenState extends State<WelcomeShowcaseScreen>
    with SingleTickerProviderStateMixin {
  static const int _totalSlides = 9;
  static const int _seedMultiplier = 1000;
  static const double _orbitStagePhase = -0.24;

  late final PageController _pageController;
  late final PageController _sareeSubController;
  late final PageController _kidsSubController;
  late final PageController _footwearSubController;
  late final ScrollController _catMarqueeController;
  late final AnimationController _orbitController;

  Timer? _mainSlideTimer;
  Timer? _subBannerTimer;
  Timer? _catMarqueeTimer;

  int _currentPage = _totalSlides * _seedMultiplier;
  int _pageIndex = 0;
  int _sareeSubPage = 300;
  int _kidsSubPage = 300;
  int _footwearSubPage = 300;
  int _slideOneTicks = 0;
  bool _userTouchingMain = false;
  bool _userTouchingCat = false;

  double _orbitFromAngle = 0.0;
  double _orbitToAngle = 0.0;
  double _orbitAngle = 0.0;

  // 6 transparent full-body cutouts for Slide 1 3D Circular Orbit Carousel
  static const List<({
    String image,
    String title,
    String subtitle,
    Color accent,
    double heightFactor,
  })> _peopleModels = [
    (
      image: 'assets/images/people_woman_saree_cutout.png',
      title: 'Kanjivaram Sarees',
      subtitle: 'Bridal & Festive Weaves',
      accent: Color(0xFF0A6662),
      heightFactor: 1.0,
    ),
    (
      image: 'assets/images/people_teen_boy_formal_cutout.png',
      title: 'Teen Formals',
      subtitle: 'Blazers & Tailored Suits',
      accent: Color(0xFF1C3F66),
      heightFactor: 1.0,
    ),
    (
      image: 'assets/images/people_girl_frock_cutout.png',
      title: 'Party Frocks',
      subtitle: 'Pastel Tulle Editions',
      accent: Color(0xFFE91E63),
      heightFactor: 0.84,
    ),
    (
      image: 'assets/images/people_boy_casual_cutout.png',
      title: 'Boys Casual Shirts',
      subtitle: 'Everyday Comfort',
      accent: Color(0xFF1B86D6),
      heightFactor: 0.88,
    ),
    (
      image: 'assets/images/people_teen_girl_modern_cutout.png',
      title: 'Modern Shirts & Pants',
      subtitle: 'Contemporary Separates',
      accent: Color(0xFF5D4037),
      heightFactor: 0.98,
    ),
    (
      image: 'assets/images/people_girl_traditional_cutout.png',
      title: 'Silk Pattu Pavadai',
      subtitle: 'Girls Traditional Edit',
      accent: Color(0xFFC2185B),
      heightFactor: 0.86,
    ),
  ];

  // Portrait product images sized cleanly for vertical cards on Slide 2
  static const List<({String title, String image})> _dressCategories = [
    (title: 'Sarees', image: 'assets/images/saree_24.jpg'),
    (title: 'Lehengas', image: 'assets/images/lehenga_17.jpg'),
    (title: "Men's Ethnic", image: 'assets/images/ethnic_01.jpg'),
    (title: 'Suits', image: 'assets/images/suit_16.jpg'),
    (title: 'Kurtis', image: 'assets/images/kurti_01.jpg'),
    (title: 'Footwear', image: 'assets/images/footwear_01.jpg'),
  ];

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: _currentPage);
    _sareeSubController =
        PageController(initialPage: _sareeSubPage, viewportFraction: 0.90);
    _kidsSubController =
        PageController(initialPage: _kidsSubPage, viewportFraction: 0.90);
    _footwearSubController =
        PageController(initialPage: _footwearSubPage, viewportFraction: 0.90);
    _catMarqueeController = ScrollController();
    _orbitController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 620),
    )..addListener(() {
        if (!mounted) return;
        final t = Curves.easeInOutCubic.transform(_orbitController.value);
        setState(() {
          _orbitAngle =
              _orbitFromAngle + (_orbitToAngle - _orbitFromAngle) * t;
        });
      });

    _startAutoTimers();
  }

  void _stepOrbit(int delta) {
    if (!mounted) return;
    final step = (2 * math.pi) / _peopleModels.length;
    final currentNearest = (_orbitAngle / step).roundToDouble();
    _orbitFromAngle = _orbitAngle;
    _orbitToAngle = (currentNearest + delta) * step;
    _orbitController.forward(from: 0.0);
  }

  void _bringModelToFront(int modelIndex) {
    if (!mounted) return;
    final n = _peopleModels.length;
    final step = (2 * math.pi) / n;
    final currentStep = (_orbitAngle / step).round();
    final currentMod = ((currentStep % n) + n) % n;
    var diff = modelIndex - currentMod;
    if (diff > n / 2) diff -= n;
    if (diff < -n / 2) diff += n;
    if (diff == 0) {
      widget.onContinueToLogin();
      return;
    }
    _orbitFromAngle = _orbitAngle;
    _orbitToAngle = (currentStep + diff) * step;
    _orbitController.forward(from: 0.0);
  }

  int get _activePersonIndex {
    final n = _peopleModels.length;
    final step = (2 * math.pi) / n;
    final raw = (_orbitAngle / step).round();
    return ((raw % n) + n) % n;
  }

  void _startAutoTimers() {
    // 1. Main showcase slides advance forward (~13s on Slide 1 so all 6 models orbit cleanly, 5s on others)
    _mainSlideTimer?.cancel();
    _mainSlideTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!mounted || _userTouchingMain || !_pageController.hasClients) return;
      _slideOneTicks++;
      final threshold = _pageIndex == 0 ? 7 : 3;
      if (_slideOneTicks < threshold) return;
      _slideOneTicks = 0;
      _pageController.animateToPage(
        _currentPage + 1,
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeInOutCubic,
      );
    });

    // 2. 3D orbit (Slide 1) & multi-banner carousels inside Slides 5..7 glide continuously
    _subBannerTimer?.cancel();
    _subBannerTimer =
        Timer.periodic(const Duration(milliseconds: 2200), (_) {
      if (!mounted || _userTouchingMain) return;
      if (_pageIndex == 0 && !_orbitController.isAnimating) {
        _stepOrbit(1);
      } else if (_pageIndex == 4 && _sareeSubController.hasClients) {
        _sareeSubController.animateToPage(
          _sareeSubPage + 1,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOutCubic,
        );
      } else if (_pageIndex == 5 && _kidsSubController.hasClients) {
        _kidsSubController.animateToPage(
          _kidsSubPage + 1,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOutCubic,
        );
      } else if (_pageIndex == 6 && _footwearSubController.hasClients) {
        _footwearSubController.animateToPage(
          _footwearSubPage + 1,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOutCubic,
        );
      }
    });

    // 3. Smooth horizontal marquee for Slide 4 category dress strip
    _catMarqueeTimer?.cancel();
    _catMarqueeTimer = Timer.periodic(const Duration(milliseconds: 28), (_) {
      if (!mounted ||
          _userTouchingCat ||
          _pageIndex != 3 ||
          !_catMarqueeController.hasClients) {
        return;
      }
      final pos = _catMarqueeController.position;
      if (pos.hasContentDimensions) {
        _catMarqueeController.jumpTo(pos.pixels + 0.75);
      }
    });
  }

  @override
  void dispose() {
    _mainSlideTimer?.cancel();
    _subBannerTimer?.cancel();
    _catMarqueeTimer?.cancel();
    _orbitController.dispose();
    _pageController.dispose();
    _sareeSubController.dispose();
    _kidsSubController.dispose();
    _footwearSubController.dispose();
    _catMarqueeController.dispose();
    super.dispose();
  }

  Widget _slideAt(int idx) {
    switch (idx) {
      case 0:
        return _buildMovingPeopleCarouselSlide();
      case 1:
        return _buildWomenEditorialTemplateSlide();
      case 2:
        return _buildMenStyleCollageTemplateSlide();
      case 3:
        return _buildChampagneCategorySlide();
      case 4:
        return _buildSareeCarouselSlide();
      case 5:
        return _buildKidsCarouselSlide();
      case 6:
        return _buildFootwearSpotlightSlide();
      case 7:
        return _buildSignatureEditorialSlide();
      default:
        return _buildJuniorFootwearFinaleSlide();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDarkSlide = _pageIndex == 1 || _pageIndex == 6 || _pageIndex == 7;
    return Scaffold(
      body: Stack(
        children: [
          Listener(
            onPointerDown: (_) => _userTouchingMain = true,
            onPointerUp: (_) => _userTouchingMain = false,
            onPointerCancel: (_) => _userTouchingMain = false,
            child: PageView.builder(
              controller: _pageController,
              onPageChanged: (i) {
                setState(() {
                  _currentPage = i;
                  _pageIndex = i % _totalSlides;
                  _slideOneTicks = 0;
                });
              },
              itemBuilder: (_, i) => _slideAt(i % _totalSlides),
            ),
          ),
          // Uniform top overlay controls: dot indicators + Login button
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              child: Row(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(_totalSlides, (i) {
                      final active = _pageIndex == i;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        margin: const EdgeInsets.only(right: 5),
                        width: active ? 18 : 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: active
                              ? (isDarkSlide
                                  ? Colors.white
                                  : AppTheme.primaryDark)
                              : (isDarkSlide
                                  ? Colors.white.withValues(alpha: 0.35)
                                  : Colors.black.withValues(alpha: 0.18)),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      );
                    }),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Fit helper: ensures 16:9 card automatically scales down cleanly if screen height is tight
  Widget _fit16by9(Widget child) {
    return Flexible(
      child: Center(
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: child,
        ),
      ),
    );
  }

  /// Slide 1 (First Slide): 3D Circular Depth Orbit Carousel across all 6 looks
  Widget _buildMovingPeopleCarouselSlide() {
    final activeIdx = _activePersonIndex;
    final activePerson = _peopleModels[activeIdx];
    final n = _peopleModels.length;
    final stepRad = (2 * math.pi) / n;

    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0.0, -0.08),
          radius: 1.05,
          colors: [Color(0xFFFFFFFF), Color(0xFFF6F5F3)],
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 52, 0, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  children: [
                    Text(
                      'STYLES FOR EVERYONE',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xFF1D1F24),
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.7,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Traditional • Casual • Formal • Modern',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xFF6B6E75),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              // 3D circular elliptical depth orbit stage
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final stageW = constraints.maxWidth;
                    final stageH = constraints.maxHeight;
                    final cx = stageW * 0.5;
                    final rx = stageW * 0.355;
                    final frontFootY = stageH * 0.90;
                    final backFootY = stageH * 0.69;
                    final baseMaxH = stageH * 0.84;

                    // Compute projected 3D placement and sort back-to-front by cos(angle)
                    final entries = List.generate(n, (i) {
                      final angle =
                          (i * stepRad) - _orbitAngle + _orbitStagePhase;
                      final c = math.cos(angle);
                      final s = math.sin(angle);
                      final depthT = (c + 1.0) * 0.5;
                      final perspX = 0.85 + 0.15 * depthT;
                      final x = cx + rx * s * perspX;
                      final footY =
                          lerpDouble(backFootY, frontFootY, depthT)!;
                      final depthCurve = math.pow(depthT, 0.78).toDouble();
                      final modelH = baseMaxH *
                          lerpDouble(0.50, 1.0, depthCurve)! *
                          _peopleModels[i].heightFactor;
                      final opacity = depthT > 0.62
                          ? 1.0
                          : lerpDouble(0.35, 0.92, (depthT / 0.62).clamp(0, 1))!;
                      return (
                        index: i,
                        person: _peopleModels[i],
                        x: x,
                        footY: footY,
                        modelH: modelH,
                        opacity: opacity,
                        depth: c,
                      );
                    })
                      ..sort((a, b) => a.depth.compareTo(b.depth));

                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragStart: (_) {
                        _userTouchingMain = true;
                        _orbitController.stop();
                      },
                      onHorizontalDragUpdate: (details) {
                        setState(() {
                          _orbitAngle -=
                              (details.delta.dx / stageW) * math.pi * 1.1;
                        });
                      },
                      onHorizontalDragEnd: (details) {
                        final vx = details.velocity.pixelsPerSecond.dx;
                        final nudge =
                            vx.abs() > 260 ? (vx < 0 ? 1 : -1) : 0;
                        final nearest =
                            (_orbitAngle / stepRad).round() + nudge;
                        _orbitFromAngle = _orbitAngle;
                        _orbitToAngle = nearest * stepRad;
                        _orbitController.forward(from: 0.0);
                        _userTouchingMain = false;
                      },
                      onHorizontalDragCancel: () {
                        _userTouchingMain = false;
                      },
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          // Elliptical runway ring on the studio floor
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _OrbitFloorPainter(
                                centerX: cx,
                                radiusX: rx * 1.06,
                                frontFootY: frontFootY + 4,
                                backFootY: backFootY + 2,
                              ),
                            ),
                          ),
                          // Depth-sorted standing transparent cutouts
                          for (final item in entries)
                            Positioned(
                              left: item.x - (item.modelH * 0.48) * 0.5,
                              bottom: stageH - item.footY,
                              width: item.modelH * 0.48,
                              height: item.modelH,
                              child: GestureDetector(
                                onTap: () => _bringModelToFront(item.index),
                                child: Opacity(
                                  opacity: item.opacity,
                                  child: Image.asset(
                                    item.person.image,
                                    fit: BoxFit.contain,
                                    alignment: Alignment.bottomCenter,
                                    filterQuality: FilterQuality.high,
                                  ),
                                ),
                              ),
                            ),
                          // Subtle right circular arrow matching the reference orbit control
                          Positioned(
                            right: 12,
                            top: backFootY - 36,
                            child: GestureDetector(
                              onTap: () => _stepOrbit(1),
                              child: Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.94),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: const Color(0xFFE0DDD8),
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color:
                                          Colors.black.withValues(alpha: 0.08),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  Icons.chevron_right_rounded,
                                  size: 20,
                                  color: Color(0xFF2B2E35),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              // Minimalist centered dots matching the studio carousel reference
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_peopleModels.length, (i) {
                  final active = activeIdx == i;
                  return GestureDetector(
                    onTap: () => _bringModelToFront(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 240),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: active ? 7 : 5,
                      height: active ? 7 : 5,
                      decoration: BoxDecoration(
                        color: active
                            ? const Color(0xFF1D1F24)
                            : const Color(0xFFCFCDC8),
                        shape: BoxShape.circle,
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 8),
              // Subtle centered active style caption
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: Row(
                    key: ValueKey(activeIdx),
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: activePerson.accent,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          '${activePerson.title}  •  ${activePerson.subtitle}',
                          style: const TextStyle(
                            color: Color(0xFF2B2E35),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _ShowcasePrimaryButton(
                  label: 'Login',
                  backgroundColor: AppTheme.primaryDark,
                  foregroundColor: Colors.white,
                  onPressed: widget.onContinueToLogin,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Slide 2 (Women Editorial 3-Panel + Transparent Hero Cutout Template)
  Widget _buildWomenEditorialTemplateSlide() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFB68F75),
            Color(0xFFAC8367),
            Color(0xFF9B7154),
          ],
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 46, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.72),
                      width: 1.25,
                    ),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xFFC29B80),
                        Color(0xFFB1886C),
                        Color(0xFF966B4F),
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.16),
                        blurRadius: 20,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(23),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final w = constraints.maxWidth;
                        final h = constraints.maxHeight;
                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            // Subtle top hairline header label
                            Positioned(
                              top: 12,
                              left: 16,
                              right: 16,
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'WOMENSWEAR EDIT',
                                    style: TextStyle(
                                      color: Colors.white
                                          .withValues(alpha: 0.88),
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1.8,
                                    ),
                                  ),
                                  const CustomPaint(
                                    size: Size(14, 14),
                                    painter: _EditorialSparklePainter(
                                      color: Color(0xFFFFF3E4),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            // 3 staggered vertical portrait panels fading cleanly at bottom
                            Positioned(
                              top: 34,
                              left: 12,
                              right: 12,
                              height: h * 0.64,
                              child: ShaderMask(
                                shaderCallback: (rect) => const LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.white,
                                    Colors.white,
                                    Colors.transparent,
                                  ],
                                  stops: [0.0, 0.66, 1.0],
                                ).createShader(rect),
                                blendMode: BlendMode.dstIn,
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      flex: 31,
                                      child: Padding(
                                        padding: const EdgeInsets.only(top: 16),
                                        child: ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          child: AspectRatio(
                                            aspectRatio: 0.72,
                                            child: Image.asset(
                                              'assets/images/women_panel_left.jpg',
                                              fit: BoxFit.cover,
                                              alignment: Alignment.topCenter,
                                              filterQuality: FilterQuality.high,
                                              isAntiAlias: true,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 7),
                                    Expanded(
                                      flex: 38,
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(16),
                                        child: AspectRatio(
                                          aspectRatio: 0.72,
                                          child: Image.asset(
                                            'assets/images/women_panel_center.jpg',
                                            fit: BoxFit.cover,
                                            alignment: Alignment.topCenter,
                                            filterQuality: FilterQuality.high,
                                            isAntiAlias: true,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 7),
                                    Expanded(
                                      flex: 31,
                                      child: Padding(
                                        padding: const EdgeInsets.only(top: 16),
                                        child: ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          child: AspectRatio(
                                            aspectRatio: 0.72,
                                            child: Image.asset(
                                              'assets/images/women_panel_right.jpg',
                                              fit: BoxFit.cover,
                                              alignment: Alignment.topCenter,
                                              filterQuality: FilterQuality.high,
                                              isAntiAlias: true,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            // Foreground transparent hero cutout stepping ahead of the 3 panels
                            Positioned(
                              top: h * 0.16,
                              bottom: h * 0.11,
                              left: w * 0.16,
                              right: w * 0.16,
                              child: ShaderMask(
                                shaderCallback: (rect) => const LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.white,
                                    Colors.white,
                                    Colors.transparent,
                                  ],
                                  stops: [0.0, 0.80, 1.0],
                                ).createShader(rect),
                                blendMode: BlendMode.dstIn,
                                child: Image.asset(
                                  'assets/images/women_editorial_hero_cutout.png',
                                  fit: BoxFit.contain,
                                  alignment: Alignment.bottomCenter,
                                  filterQuality: FilterQuality.high,
                                  isAntiAlias: true,
                                ),
                              ),
                            ),
                            // Floating decorative sparkles around hero silhouette
                            Positioned(
                              top: h * 0.25,
                              left: 20,
                              child: const CustomPaint(
                                size: Size(16, 16),
                                painter: _EditorialSparklePainter(
                                  color: Color(0xFFFFF5EB),
                                ),
                              ),
                            ),
                            Positioned(
                              top: h * 0.42,
                              right: 22,
                              child: const CustomPaint(
                                size: Size(12, 12),
                                painter: _EditorialSparklePainter(
                                  color: Color(0xFFFFE6CE),
                                ),
                              ),
                            ),
                            // Lower mocha gradient scrim for crisp editorial typography
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              height: h * 0.42,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      const Color(0xFF966B4F)
                                          .withValues(alpha: 0.0),
                                      const Color(0xFF8C6145)
                                          .withValues(alpha: 0.82),
                                      const Color(0xFF7B5237)
                                          .withValues(alpha: 0.96),
                                    ],
                                    stops: const [0.0, 0.48, 1.0],
                                  ),
                                ),
                              ),
                            ),
                            // Editorial headline + "Confidence" / "Every Outfit" lockup
                            Positioned(
                              left: 18,
                              right: 18,
                              bottom: 18,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          'Make Every\nMoment Stylish',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 25,
                                            height: 1.08,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: -0.4,
                                          ),
                                        ),
                                      ),
                                      SizedBox(width: 8),
                                      Padding(
                                        padding: EdgeInsets.only(top: 6),
                                        child: CustomPaint(
                                          size: Size(18, 18),
                                          painter: _EditorialSparklePainter(
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      const Text(
                                        'Confidence',
                                        style: TextStyle(
                                          color: Color(0xFFFFEBD6),
                                          fontSize: 16,
                                          fontStyle: FontStyle.italic,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 11,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.white
                                              .withValues(alpha: 0.16),
                                          borderRadius:
                                              BorderRadius.circular(20),
                                          border: Border.all(
                                            color: Colors.white
                                                .withValues(alpha: 0.45),
                                          ),
                                        ),
                                        child: const Text(
                                          'Every Outfit',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: 0.4,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              _ShowcasePrimaryButton(
                label: 'Login',
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF5D3A24),
                onPressed: widget.onContinueToLogin,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Slide 3 (Men Style Collage: Tall Left Pill + 2 Right Circles)
  Widget _buildMenStyleCollageTemplateSlide() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFFFFFFF),
            Color(0xFFFAF7F3),
            Color(0xFFF3EEE7),
          ],
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 48, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Align(
                alignment: Alignment.center,
                child: Text(
                  'MENSWEAR STUDIO',
                  style: TextStyle(
                    color: Color(0xFF9B6434),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2.0,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final maxW = constraints.maxWidth;
                    final maxH = constraints.maxHeight;
                    final pillW = math.min(maxW * 0.47, maxH * 0.56);
                    final pillH = math.min(maxH * 0.94, pillW * 1.62);
                    final circleD = math.min(maxW * 0.43, (maxH - 16) * 0.46);

                    return Center(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          // Tall stadium-pill portrait on the left
                          Container(
                            width: pillW,
                            height: pillH,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: const Color(0xFFE7DFD3),
                                width: 2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.08),
                                  blurRadius: 20,
                                  offset: const Offset(0, 10),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: Image.asset(
                                'assets/images/men_pill_linen.jpg',
                                fit: BoxFit.cover,
                                alignment: Alignment.topCenter,
                                filterQuality: FilterQuality.high,
                                isAntiAlias: true,
                              ),
                            ),
                          ),
                          SizedBox(width: math.min(18, maxW * 0.045)),
                          // Stacked dual circular frames on the right
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: circleD,
                                height: circleD,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: const Color(0xFFE7DFD3),
                                    width: 2,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color:
                                          Colors.black.withValues(alpha: 0.08),
                                      blurRadius: 16,
                                      offset: const Offset(0, 8),
                                    ),
                                  ],
                                ),
                                child: ClipOval(
                                  child: Image.asset(
                                    'assets/images/men_circle_blazer.jpg',
                                    fit: BoxFit.cover,
                                    alignment: Alignment.topCenter,
                                    filterQuality: FilterQuality.high,
                                    isAntiAlias: true,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              Container(
                                width: circleD,
                                height: circleD,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: const Color(0xFFE7DFD3),
                                    width: 2,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color:
                                          Colors.black.withValues(alpha: 0.08),
                                      blurRadius: 16,
                                      offset: const Offset(0, 8),
                                    ),
                                  ],
                                ),
                                child: ClipOval(
                                  child: Image.asset(
                                    'assets/images/men_circle_ethnic.jpg',
                                    fit: BoxFit.cover,
                                    alignment: Alignment.topCenter,
                                    filterQuality: FilterQuality.high,
                                    isAntiAlias: true,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),
              RichText(
                textAlign: TextAlign.center,
                text: const TextSpan(
                  children: [
                    TextSpan(
                      text: 'Welcome to ',
                      style: TextStyle(
                        color: Color(0xFF1A1D22),
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                    TextSpan(
                      text: 'Siva Silks',
                      style: TextStyle(
                        color: Color(0xFF9B6434),
                        fontSize: 22,
                        fontStyle: FontStyle.italic,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14),
                child: Text(
                  'Tailored menswear and festive silk kurtas curated for effortless confidence.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xFF63666E),
                    fontSize: 12.5,
                    height: 1.35,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              _ShowcasePrimaryButton(
                label: 'Login',
                backgroundColor: AppTheme.primaryDark,
                foregroundColor: Colors.white,
                onPressed: widget.onContinueToLogin,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Slide 4 (Champagne Ribbon + Continuous Moving Dress Category Marquee)
  Widget _buildChampagneCategorySlide() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFF4E6CF),
            Color(0xFFEBD6B3),
            Color(0xFFDFC397),
          ],
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 54, 0, 18),
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  children: [
                    Text(
                      'Siva Silks Fashion',
                      style: TextStyle(
                        color: Color(0xFF7D5221),
                        fontSize: 22,
                        fontStyle: FontStyle.italic,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'UP TO 30% OFF',
                      style: TextStyle(
                        color: Color(0xFF4A2E12),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2.2,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: _ShowcaseWideBanner(
                    image: 'assets/images/banner_kanjivaram.jpg',
                    alignment: Alignment.centerRight,
                    overlayMode: _BannerOverlayMode.leftSide,
                    badge: 'SILK HERITAGE',
                    badgeColors: const [Color(0xFF8E1C28), Color(0xFFB51D37)],
                    title: 'Kanjivaram\nZari Sarees',
                    subtitle: 'Flat 25% Off Bridal Weaves',
                    washColor: const Color(0xFF12305A),
                    onTap: widget.onContinueToLogin,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Shop By Dress Category',
                    style: TextStyle(
                      color: Color(0xFF5A3916),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              // Continuous horizontal marquee of portrait garment category cards
              Expanded(
                child: Listener(
                  onPointerDown: (_) => _userTouchingCat = true,
                  onPointerUp: (_) => _userTouchingCat = false,
                  onPointerCancel: (_) => _userTouchingCat = false,
                  child: ListView.builder(
                    controller: _catMarqueeController,
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    itemBuilder: (_, i) {
                      final cat =
                          _dressCategories[i % _dressCategories.length];
                      return Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: GestureDetector(
                          onTap: widget.onContinueToLogin,
                          child: AspectRatio(
                            aspectRatio: 0.72,
                            child: Container(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border:
                                    Border.all(color: Colors.white, width: 2.5),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.14),
                                    blurRadius: 8,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(11),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    Image.asset(
                                      cat.image,
                                      fit: BoxFit.cover,
                                      alignment: Alignment.topCenter,
                                      filterQuality: FilterQuality.high,
                                      isAntiAlias: true,
                                      errorBuilder: (_, __, ___) =>
                                          Container(color: AppTheme.sand),
                                    ),
                                    Positioned(
                                      left: 0,
                                      right: 0,
                                      bottom: 0,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 7),
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.bottomCenter,
                                            end: Alignment.topCenter,
                                            colors: [
                                              Colors.black
                                                  .withValues(alpha: 0.76),
                                              Colors.transparent,
                                            ],
                                          ),
                                        ),
                                        child: Text(
                                          cat.title,
                                          textAlign: TextAlign.center,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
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
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _ShowcasePrimaryButton(
                  label: 'Login',
                  backgroundColor: const Color(0xFF9C6D38),
                  foregroundColor: Colors.white,
                  onPressed: widget.onContinueToLogin,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Slide 3 (Hero + Auto-Moving Saree & Lehenga Carousel)
  Widget _buildSareeCarouselSlide() {
    final carouselBanners = [
      (
        img: 'assets/images/banner_lehengas.jpg',
        title: 'Festive\nLehengas',
        badge: 'UP TO 30% OFF',
        sub: 'Extra 15% Off Bridal',
        wash: const Color(0xFF0A4D4E),
      ),
      (
        img: 'assets/images/banner_orig_bridal_duo.jpg',
        title: 'Bridal Silk\nEdit',
        badge: 'FESTIVE 20% OFF',
        sub: 'Handwoven Pure Silk',
        wash: const Color(0xFF4A1E15),
      ),
      (
        img: 'assets/images/banner_kanjivaram.jpg',
        title: 'Temple\nZari Weaves',
        badge: 'FLAT 25% OFF',
        sub: 'Pure Zari Collections',
        wash: const Color(0xFF15386B),
      ),
    ];

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFF8F3), Color(0xFFFDE6DC)],
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 54, 0, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  children: [
                    Text(
                      'Sarees & Bridal Specials',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppTheme.primaryDark,
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Curated silk sarees & bridal lehenga edits',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: _ShowcaseWideBanner(
                    image: 'assets/images/banner_orig_sarees.jpg',
                    alignment: Alignment.centerRight,
                    overlayMode: _BannerOverlayMode.leftLight,
                    badge: 'FLAT 25% OFF',
                    badgeColors: const [Color(0xFFB51D37), Color(0xFFD93848)],
                    title: 'Saree\nCollection',
                    subtitle: 'Silk Drapes from ₹1,999',
                    washColor: const Color(0xFFFFE6CE),
                    darkText: true,
                    onTap: widget.onContinueToLogin,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              // Auto-moving horizontal PageView for multi-banner category showcase
              Expanded(
                child: PageView.builder(
                  controller: _sareeSubController,
                  onPageChanged: (i) => _sareeSubPage = i,
                  itemBuilder: (_, i) {
                    final idx = i % carouselBanners.length;
                    final item = carouselBanners[idx];
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: 16 / 9,
                          child: _ShowcaseWideBanner(
                            image: item.img,
                            alignment: idx == 1
                                ? Alignment.centerLeft
                                : Alignment.centerRight,
                            overlayMode: idx == 1
                                ? _BannerOverlayMode.rightSide
                                : _BannerOverlayMode.leftSide,
                            badge: item.badge,
                            badgeColors: const [
                              Color(0xFFFF6A00),
                              Color(0xFFD81B60),
                            ],
                            title: item.title,
                            subtitle: item.sub,
                            washColor: item.wash,
                            onTap: widget.onContinueToLogin,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _ShowcasePrimaryButton(
                  label: 'Login',
                  backgroundColor: AppTheme.primaryDark,
                  foregroundColor: Colors.white,
                  onPressed: widget.onContinueToLogin,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Slide 4 (Juniors Hero + Auto-Moving Kids Casual & Festive Carousel)
  Widget _buildKidsCarouselSlide() {
    final kidsSlides = [
      (
        img: 'assets/images/banner_orig_kids_casual.jpg',
        title: 'Kids\nCasuals',
        badge: 'FLAT 30% OFF',
        sub: 'Buy 2 Save 30%',
        wash: const Color(0xFF0B488C),
        mode: _BannerOverlayMode.leftSide,
        badgeColors: const [Color(0xFFFF4081), Color(0xFFFF8F00)],
        badgeFg: Colors.white,
        align: Alignment.centerRight,
      ),
      (
        img: 'assets/images/banner_orig_kids_ethnic.jpg',
        title: 'Kids Festive',
        badge: 'SPECIAL 25% OFF',
        sub: 'Pattu & Kurta Sets',
        wash: const Color(0xFF7B0E28),
        mode: _BannerOverlayMode.bottomBar,
        badgeColors: const [Color(0xFFFFD54F), Color(0xFFFFA726)],
        badgeFg: const Color(0xFF5D0D1F),
        align: const Alignment(0, -0.25),
      ),
    ];

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF0F7FF), Color(0xFFFCE8F1)],
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 54, 0, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  'Kids & Juniors Edit',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xFF7A1238),
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: _ShowcaseWideBanner(
                    image: 'assets/images/banner_orig_juniors_pink.jpg',
                    alignment: Alignment.centerRight,
                    overlayMode: _BannerOverlayMode.leftLight,
                    badge: 'JUNIORS 30% OFF',
                    badgeColors: const [Color(0xFFD81B60), Color(0xFFFF4081)],
                    title: 'Juniors\nFashion',
                    subtitle: 'Denim & Stylish Dresses',
                    washColor: const Color(0xFFFFF5F8),
                    darkText: true,
                    onTap: widget.onContinueToLogin,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              // Auto-moving horizontal kids carousel
              Expanded(
                child: PageView.builder(
                  controller: _kidsSubController,
                  onPageChanged: (i) => _kidsSubPage = i,
                  itemBuilder: (_, i) {
                    final item = kidsSlides[i % kidsSlides.length];
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: 16 / 9,
                          child: _ShowcaseWideBanner(
                            image: item.img,
                            alignment: item.align,
                            overlayMode: item.mode,
                            badge: item.badge,
                            badgeColors: item.badgeColors,
                            badgeTextColor: item.badgeFg,
                            title: item.title,
                            subtitle: item.sub,
                            washColor: item.wash,
                            onTap: widget.onContinueToLogin,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _ShowcasePrimaryButton(
                  label: 'Login',
                  backgroundColor: const Color(0xFF880E4F),
                  foregroundColor: Colors.white,
                  onPressed: widget.onContinueToLogin,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Slide 5 (Dark Mode Auto-Moving Sneaker Carousel + Oak Formal Card)
  Widget _buildFootwearSpotlightSlide() {
    final sneakerCards = [
      (
        img: 'assets/images/banner_orig_sneakers.jpg',
        title: 'Sneaker\nDrop',
        badge: 'FLASH 50% OFF',
        sub: 'Active & Sports Wear',
        wash: const Color(0xFF091E52),
      ),
      (
        img: 'assets/images/banner_orig_hightop_orange.jpg',
        title: 'High-Top\nStreet',
        badge: 'NEW ARRIVAL 25%',
        sub: 'Suede Edition',
        wash: const Color(0xFF141518),
      ),
      (
        img: 'assets/images/banner_footwear.jpg',
        title: 'Classic\nFootwear',
        badge: 'FLAT 25% OFF',
        sub: 'Loafers & Ethnic',
        wash: const Color(0xFF0E2A47),
      ),
    ];

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0A1628), Color(0xFF15294A)],
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 54, 0, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  children: [
                    Text(
                      'Footwear & Street Drops',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Sneakers, high-tops & handcrafted leather shoes',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xFFA8C0E0),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              // Auto-moving horizontal 16:9 sneaker spotlight carousel
              Expanded(
                child: PageView.builder(
                  controller: _footwearSubController,
                  onPageChanged: (i) => _footwearSubPage = i,
                  itemBuilder: (_, i) {
                    final idx = i % sneakerCards.length;
                    final s = sneakerCards[idx];
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: 16 / 9,
                          child: _ShowcaseWideBanner(
                            image: s.img,
                            alignment: idx == 1
                                ? const Alignment(0.35, 0.2)
                                : Alignment.centerRight,
                            overlayMode: _BannerOverlayMode.leftSide,
                            badge: s.badge,
                            badgeColors: idx == 0
                                ? const [Color(0xFFFFD426), Color(0xFFFFAB00)]
                                : const [Color(0xFFFF8F00), Color(0xFFFF3D00)],
                            badgeTextColor: idx == 0
                                ? const Color(0xFF09225C)
                                : Colors.white,
                            title: s.title,
                            subtitle: s.sub,
                            washColor: s.wash,
                            onTap: widget.onContinueToLogin,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: _ShowcaseWideBanner(
                    image: 'assets/images/banner_orig_formal_shoes.jpg',
                    alignment: Alignment.centerLeft,
                    overlayMode: _BannerOverlayMode.rightSide,
                    badge: 'SAVE 35% OFF',
                    badgeColors: const [Color(0xFFFFB74D), Color(0xFFFF8A65)],
                    badgeTextColor: const Color(0xFF3E1F0B),
                    title: 'Formal\nFootwear',
                    subtitle: 'Derby, Oxford & Monk Straps',
                    washColor: const Color(0xFF47250D),
                    onTap: widget.onContinueToLogin,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _ShowcasePrimaryButton(
                  label: 'Login',
                  backgroundColor: Colors.white,
                  foregroundColor: AppTheme.primaryDark,
                  onPressed: widget.onContinueToLogin,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Slide 6 (Signature Espresso & Alabaster Tailoring — Inspired by Uploaded References)
  Widget _buildSignatureEditorialSlide() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1E100B), Color(0xFF381E14)],
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 54, 20, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Signature Tailoring',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Curated smart formals, blazers & chic separates',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFFE7CEBE),
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 14),
              _fit16by9(
                _ShowcaseWideBanner(
                  image: 'assets/images/banner_orig_espresso_curator.jpg',
                  alignment: const Alignment(0.65, -0.35),
                  overlayMode: _BannerOverlayMode.leftSide,
                  badge: 'CURATED • 30% OFF',
                  badgeColors: const [Color(0xFFC25E3A), Color(0xFF8C3B22)],
                  title: 'Dress With\nIntention.',
                  subtitle: 'Smart Formals & Suits',
                  washColor: const Color(0xFF1A0D08),
                  onTap: widget.onContinueToLogin,
                ),
              ),
              const SizedBox(height: 12),
              _fit16by9(
                _ShowcaseWideBanner(
                  image: 'assets/images/banner_orig_elegant_blazer.jpg',
                  alignment: const Alignment(0.72, -0.35),
                  overlayMode: _BannerOverlayMode.leftLight,
                  badge: 'NEW EDIT • 25% OFF',
                  badgeColors: const [Color(0xFF7D162E), Color(0xFF4F0B1B)],
                  title: 'ELEGANT\nTAILORING',
                  subtitle: 'Blazers & Silks',
                  washColor: const Color(0xFFF7F4F0),
                  darkText: true,
                  onTap: widget.onContinueToLogin,
                ),
              ),
              const SizedBox(height: 14),
              _ShowcasePrimaryButton(
                label: 'Login',
                backgroundColor: const Color(0xFFFFD54F),
                foregroundColor: const Color(0xFF2B150D),
                onPressed: widget.onContinueToLogin,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Slide 7 (Dual 16:9 Cozy Linen Finale)
  Widget _buildJuniorFootwearFinaleSlide() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFAF0E4), Color(0xFFF3DEC8)],
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 54, 20, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Junior Footwear & Comfort',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFF47250D),
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Soft suede moccasins, playful sandals & school loafers',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFF7A563C),
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 14),
              _fit16by9(
                _ShowcaseWideBanner(
                  image: 'assets/images/banner_orig_kids_moccasins.jpg',
                  alignment: Alignment.bottomCenter,
                  overlayMode: _BannerOverlayMode.topLeftPill,
                  badge: 'COZY 30% OFF',
                  badgeColors: const [Color(0xFF1E3A5F), Color(0xFF2E5B8A)],
                  title: 'Kids Moccasins',
                  washColor: const Color(0xFFD7C8B4),
                  darkText: true,
                  onTap: widget.onContinueToLogin,
                ),
              ),
              const SizedBox(height: 12),
              _fit16by9(
                _ShowcaseWideBanner(
                  image: 'assets/images/banner_orig_kids_footwear.jpg',
                  alignment: Alignment.bottomCenter,
                  overlayMode: _BannerOverlayMode.topLeftPill,
                  badge: 'FLAT 40% OFF',
                  badgeColors: const [Color(0xFFD81B60), Color(0xFFFF5722)],
                  title: 'Kids Footwear',
                  washColor: const Color(0xFFFFC1B6),
                  darkText: true,
                  onTap: widget.onContinueToLogin,
                ),
              ),
              const SizedBox(height: 14),
              _ShowcasePrimaryButton(
                label: 'Login',
                backgroundColor: AppTheme.primaryDark,
                foregroundColor: Colors.white,
                onPressed: widget.onContinueToLogin,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _BannerOverlayMode {
  leftSide,
  leftLight,
  rightSide,
  bottomBar,
  topLeftPill,
}

class _ShowcaseWideBanner extends StatelessWidget {
  final String image;
  final Alignment alignment;
  final _BannerOverlayMode overlayMode;
  final String badge;
  final List<Color> badgeColors;
  final Color badgeTextColor;
  final String title;
  final String? subtitle;
  final Color washColor;
  final bool darkText;
  final VoidCallback onTap;

  const _ShowcaseWideBanner({
    required this.image,
    this.alignment = Alignment.center,
    required this.overlayMode,
    required this.badge,
    required this.badgeColors,
    this.badgeTextColor = Colors.white,
    required this.title,
    this.subtitle,
    required this.washColor,
    this.darkText = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = darkText ? const Color(0xFF3A0D18) : Colors.white;
    final subColor = darkText
        ? const Color(0xFF5A2B26)
        : Colors.white.withValues(alpha: 0.9);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        clipBehavior: Clip.hardEdge,
        decoration: BoxDecoration(
          color: AppTheme.sand,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.8),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.14),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              image,
              fit: BoxFit.cover,
              alignment: alignment,
              filterQuality: FilterQuality.high,
              isAntiAlias: true,
              errorBuilder: (_, __, ___) => Container(color: AppTheme.sand),
            ),
            _buildGradientWash(),
            _buildPositionedText(textColor, subColor),
          ],
        ),
      ),
    );
  }

  Widget _buildGradientWash() {
    switch (overlayMode) {
      case _BannerOverlayMode.leftSide:
      case _BannerOverlayMode.leftLight:
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              stops: const [0.0, 0.48, 0.78],
              colors: [
                washColor.withValues(alpha: 0.92),
                washColor.withValues(alpha: 0.56),
                Colors.transparent,
              ],
            ),
          ),
        );
      case _BannerOverlayMode.rightSide:
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerRight,
              end: Alignment.centerLeft,
              stops: const [0.0, 0.48, 0.78],
              colors: [
                washColor.withValues(alpha: 0.92),
                washColor.withValues(alpha: 0.56),
                Colors.transparent,
              ],
            ),
          ),
        );
      case _BannerOverlayMode.bottomBar:
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              stops: const [0.0, 0.45, 0.72],
              colors: [
                washColor.withValues(alpha: 0.88),
                washColor.withValues(alpha: 0.4),
                Colors.transparent,
              ],
            ),
          ),
        );
      case _BannerOverlayMode.topLeftPill:
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.center,
              colors: [
                washColor.withValues(alpha: 0.62),
                Colors.transparent,
              ],
            ),
          ),
        );
    }
  }

  Widget _buildPositionedText(Color textColor, Color subColor) {
    final badgeChip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: badgeColors),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        badge,
        style: TextStyle(
          color: badgeTextColor,
          fontSize: 9,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.6,
        ),
      ),
    );

    switch (overlayMode) {
      case _BannerOverlayMode.leftSide:
      case _BannerOverlayMode.leftLight:
        return Positioned(
          left: 16,
          top: 8,
          bottom: 8,
          width: 158,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: 158,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  badgeChip,
                  const SizedBox(height: 5),
                  Text(
                    title,
                    style: TextStyle(
                      color: textColor,
                      fontSize: 17.5,
                      fontWeight: FontWeight.w900,
                      height: 1.08,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      subtitle!,
                      style: TextStyle(
                        color: subColor,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      case _BannerOverlayMode.rightSide:
        return Positioned(
          right: 16,
          top: 8,
          bottom: 8,
          width: 158,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: SizedBox(
              width: 158,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  badgeChip,
                  const SizedBox(height: 5),
                  Text(
                    title,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      color: textColor,
                      fontSize: 17.5,
                      fontWeight: FontWeight.w900,
                      height: 1.08,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      subtitle!,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        color: subColor,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      case _BannerOverlayMode.bottomBar:
        return Positioned(
          left: 14,
          right: 14,
          bottom: 10,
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
                      FittedBox(fit: BoxFit.scaleDown, child: badgeChip),
                      const SizedBox(height: 4),
                      Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w900,
                          height: 1.1,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.9),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      case _BannerOverlayMode.topLeftPill:
        return Positioned(
          left: 14,
          top: 12,
          right: 14,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: darkText ? const Color(0xFF1E2D40) : Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              badgeChip,
            ],
          ),
        );
    }
  }
}

class _OrbitFloorPainter extends CustomPainter {
  final double centerX;
  final double radiusX;
  final double frontFootY;
  final double backFootY;

  const _OrbitFloorPainter({
    required this.centerX,
    required this.radiusX,
    required this.frontFootY,
    required this.backFootY,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    const steps = 90;
    for (var s = 0; s <= steps; s++) {
      final t = (s / steps) * 2 * math.pi;
      final c = math.cos(t);
      final depthT = (c + 1.0) * 0.5;
      final perspX = 0.85 + 0.15 * depthT;
      final x = centerX + radiusX * math.sin(t) * perspX;
      final y = lerpDouble(backFootY, frontFootY, depthT)!;
      if (s == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();

    final paint = Paint()
      ..color = const Color(0xFFD5D2CC)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _OrbitFloorPainter oldDelegate) {
    return oldDelegate.centerX != centerX ||
        oldDelegate.radiusX != radiusX ||
        oldDelegate.frontFootY != frontFootY ||
        oldDelegate.backFootY != backFootY;
  }
}

class _EditorialSparklePainter extends CustomPainter {
  final Color color;

  const _EditorialSparklePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final cy = size.height * 0.5;
    final rx = size.width * 0.5;
    final ry = size.height * 0.5;
    final path = Path()
      ..moveTo(cx, 0)
      ..quadraticBezierTo(cx, cy, size.width, cy)
      ..quadraticBezierTo(cx, cy, cx, size.height)
      ..quadraticBezierTo(cx, cy, 0, cy)
      ..quadraticBezierTo(cx, cy, cx, 0)
      ..close();

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, paint);

    // Subtle inner highlight
    final glowPaint = Paint()
      ..color = color.withValues(alpha: 0.35)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, math.min(rx, ry) * 0.35);
    canvas.drawCircle(Offset(cx, cy), math.min(rx, ry) * 0.32, glowPaint);
  }

  @override
  bool shouldRepaint(covariant _EditorialSparklePainter oldDelegate) =>
      oldDelegate.color != color;
}

class _ShowcasePrimaryButton extends StatelessWidget {
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final VoidCallback onPressed;

  const _ShowcasePrimaryButton({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: backgroundColor,
        foregroundColor: foregroundColor,
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(30),
        ),
        elevation: 3,
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.arrow_forward_rounded, size: 17),
          ],
        ),
      ),
    );
  }
}
