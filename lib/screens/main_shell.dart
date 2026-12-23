import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import '../data/app_state.dart';
import '../services/deep_link_service.dart';
import '../theme/app_theme.dart';
import 'home_screen.dart';
import 'explore_screen.dart';
import 'other_screens.dart' show WishlistScreen;
import 'product_detail_screen.dart';
import 'profile_screen.dart';
import 'auth_screen.dart';
import 'welcome_showcase_screen.dart';
import 'admin/admin_shell_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 0;
  String _exploreCategory = 'All';
  int _exploreSelectionVersion = 0;
  late AppState _appState;
  late PageController _pageController;

  // Lazy loading — only build screens when first visited
  final Set<int> _builtScreens = {0};
  final List<int> _tabHistory = [];
  DateTime? _lastBackPressedAt;

  int _lastWishlistCount = 0;
  bool _showWishlistBadge = false;
  bool _wasHasSession = false;
  bool _wasAdmin = false;
  bool _showingAdminWorkspace = false;
  bool _showWelcomeShowcase = true;
  bool _handlingDeepLink = false;

  @override
  void initState() {
    super.initState();
    _appState = AppState();
    _wasHasSession = _appState.hasSession;
    _wasAdmin = _appState.isAdmin;
    _showingAdminWorkspace = _appState.isAdmin;
    _pageController = PageController(initialPage: 0);
    _appState.addListener(_onStateChanged);
    DeepLinkService.instance.addListener(_onPendingDeepLink);
    DeepLinkService.instance.init().then((_) => _checkPendingDeepLink());
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkPendingDeepLink());
  }

  void _onPendingDeepLink() {
    if (!mounted) return;
    _checkPendingDeepLink();
  }

  Future<void> _checkPendingDeepLink() async {
    if (_handlingDeepLink || !mounted) return;
    final productId = DeepLinkService.instance.consumePendingProductId();
    if (productId == null || productId.isEmpty) return;
    _handlingDeepLink = true;
    try {
      final product = await _appState.findOrFetchProductById(productId);
      if (!mounted) return;
      if (product != null) {
        if (!_appState.hasSession && _showWelcomeShowcase) {
          setState(() => _showWelcomeShowcase = false);
        }
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ProductDetailScreen(
              product: product,
              appState: _appState,
            ),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Shared product is no longer available.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      _handlingDeepLink = false;
      if (mounted && DeepLinkService.instance.pendingProductId != null) {
        _checkPendingDeepLink();
      }
    }
  }

  void _onStateChanged() {
    if (!mounted) return;

    // When admin signs in, always show Admin Studio contents first.
    if (_appState.isAdmin && !_wasAdmin) {
      _showingAdminWorkspace = true;
    } else if (!_appState.isAdmin) {
      _showingAdminWorkspace = false;
    }
    _wasAdmin = _appState.isAdmin;

    // Reset navigation only on an actual logout transition (session -> logged-out).
    final hasNowSession = _appState.hasSession;
    if (_wasHasSession && !hasNowSession) {
      _showWelcomeShowcase = true;
      _tabHistory.clear();
      if (_currentIndex != 0) {
        _currentIndex = 0;
        _builtScreens.clear();
        _builtScreens.add(0);
        _pageController.dispose();
        _pageController = PageController(initialPage: 0);
      }
    }
    _wasHasSession = hasNowSession;
    
    final currentCount = _appState.wishlistProducts.length;
    void applyState() {
      if (!mounted) return;
      setState(() {
        if (currentCount > _lastWishlistCount) _showWishlistBadge = true;
        if (currentCount == 0) _showWishlistBadge = false;
        _lastWishlistCount = currentCount;
      });
    }

    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => applyState());
    } else {
      applyState();
    }
  }

  void _onTabTapped(int index) {
    if (_currentIndex == index) return;
    setState(() {
      if (_tabHistory.isEmpty || _tabHistory.last != _currentIndex) {
        _tabHistory.add(_currentIndex);
      }
      _currentIndex = index;
      _builtScreens.add(index);
      if (index == 2 && _showWishlistBadge) _showWishlistBadge = false;
    });
    _pageController.jumpToPage(index);
  }

  void _openExploreCategory(String category) {
    setState(() {
      if (_currentIndex != 1 &&
          (_tabHistory.isEmpty || _tabHistory.last != _currentIndex)) {
        _tabHistory.add(_currentIndex);
      }
      _exploreCategory = category;
      _exploreSelectionVersion++;
      _currentIndex = 1;
      _builtScreens.add(1);
    });
    _pageController.jumpToPage(1);
  }

  void _handleExitPrompt() {
    final now = DateTime.now();
    if (_lastBackPressedAt != null &&
        now.difference(_lastBackPressedAt!) < const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return;
    }
    _lastBackPressedAt = now;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Press back again to exit'),
          duration: Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  void dispose() {
    DeepLinkService.instance.removeListener(_onPendingDeepLink);
    _appState.removeListener(_onStateChanged);
    _appState.dispose();
    _pageController.dispose();
    super.dispose();
  }

  Widget _buildScreen(int index) {
    if (!_builtScreens.contains(index)) return const SizedBox.shrink();
    switch (index) {
      case 0:
        return HomeScreen(
          appState: _appState,
          onCategorySelected: _openExploreCategory,
        );
      case 1:
        return ExploreScreen(
          appState: _appState,
          initialCategory: _exploreCategory,
          selectionVersion: _exploreSelectionVersion,
        );
      case 2:
        return WishlistScreen(appState: _appState);
      case 3:
        return ProfileScreen(
          appState: _appState,
          onOpenAdminStudio: _appState.isAdmin
              ? () => setState(() => _showingAdminWorkspace = true)
              : null,
        );
      default:
        return const SizedBox.shrink();
    }
  }

  // ── Wishlist badge ────────────────────────────────────────────────────────
  Widget _wishlistBadge(Widget icon, int count) {
    if (count == 0) return icon;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        icon,
        Positioned(
          right: -8, top: -6,
          child: Container(
            padding: const EdgeInsets.all(3),
            decoration: const BoxDecoration(
              color: AppTheme.secondary,
              shape: BoxShape.circle,
            ),
            constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
            child: Text(
              '$count',
              style: const TextStyle(
                color: AppTheme.primaryDark,
                fontSize: 9,
                fontWeight: FontWeight.w800,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_appState.hasSession) {
      if (_showWelcomeShowcase) {
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _handleExitPrompt();
          },
          child: WelcomeShowcaseScreen(
            onContinueToLogin: () =>
                setState(() => _showWelcomeShowcase = false),
          ),
        );
      }
      return AuthGateScreen(
        appState: _appState,
        onBack: () => setState(() => _showWelcomeShowcase = true),
      );
    }

    if (_appState.isAdmin && _showingAdminWorkspace) {
      return AdminShellScreen(
        appState: _appState,
        onOpenStorefront: () => setState(() {
          _showingAdminWorkspace = false;
          _tabHistory.clear();
          _currentIndex = 0;
          _builtScreens.add(0);
          _pageController.dispose();
          _pageController = PageController(initialPage: 0);
        }),
      );
    }

    final wishlistCount = _appState.wishlistProducts.length;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_tabHistory.isNotEmpty) {
          final prevTab = _tabHistory.removeLast();
          setState(() {
            _currentIndex = prevTab;
            _builtScreens.add(prevTab);
          });
          _pageController.jumpToPage(prevTab);
          return;
        }
        if (_currentIndex != 0) {
          setState(() => _currentIndex = 0);
          _pageController.jumpToPage(0);
          return;
        }
        if (_appState.isAdmin && !_showingAdminWorkspace) {
          setState(() => _showingAdminWorkspace = true);
          return;
        }
        _handleExitPrompt();
      },
      child: Scaffold(
      body: PageView.builder(
        controller: _pageController,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: 4,
        itemBuilder: (_, index) => _buildScreen(index),
      ),

      // ── Bottom navigation bar ─────────────────────────────────────────────
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 20,
              offset: const Offset(0, -5),
            ),
          ],
        ),
        child: BottomNavigationBar(
          currentIndex: _currentIndex,
          onTap: _onTabTapped,
          items: [
            const BottomNavigationBarItem(
              icon: Icon(Icons.home_outlined),
              activeIcon: Icon(Icons.home_rounded),
              label: 'Home',
            ),
            const BottomNavigationBarItem(
              icon: Icon(Icons.grid_view_outlined),
              activeIcon: Icon(Icons.grid_view_rounded),
              label: 'Explore',
            ),
            BottomNavigationBarItem(
              icon: _wishlistBadge(
                const Icon(Icons.favorite_outline_rounded),
                wishlistCount,
              ),
              activeIcon: _wishlistBadge(
                const Icon(Icons.favorite_rounded),
                wishlistCount,
              ),
              label: 'Wishlist',
            ),
            const BottomNavigationBarItem(
              icon: Icon(Icons.person_outline_rounded),
              activeIcon: Icon(Icons.person_rounded),
              label: 'Profile',
            ),
          ],
        ),
      ),
      ),
    );
  }
} // end _MainShellState
