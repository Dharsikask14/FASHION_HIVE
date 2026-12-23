import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/app_state.dart';
import '../../theme/app_theme.dart';
import '../../widgets/shop_logo.dart';
import '../shop_info_screen.dart';
import 'add_product_ai_screen.dart';
import 'admin_dashboard_screen.dart';
import 'admin_profile_screen.dart';
import 'admin_users_screen.dart';
import 'manage_catalog_screen.dart';

class AdminShellScreen extends StatefulWidget {
  final AppState appState;
  final int initialIndex;
  final VoidCallback? onOpenStorefront;

  const AdminShellScreen({
    super.key,
    required this.appState,
    this.initialIndex = 0,
    this.onOpenStorefront,
  });

  @override
  State<AdminShellScreen> createState() => _AdminShellScreenState();
}

class _AdminShellScreenState extends State<AdminShellScreen> {
  late int _currentIndex;
  bool _filterOutOfStockOnManage = false;
  final List<int> _tabHistory = [];
  DateTime? _lastBackPressedAt;

  static const List<String> _titles = [
    'Admin Dashboard',
    'Add New Dress',
    'Manage Catalog',
    'Registered Users',
  ];

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, 3);
    if (widget.appState.isAdmin) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.appState.isAdmin) {
          widget.appState.fetchAdminUsers();
        }
      });
    }
  }

  void _goToTab(int index, {bool outOfStockOnly = false}) {
    setState(() {
      if (_currentIndex != index &&
          (_tabHistory.isEmpty || _tabHistory.last != _currentIndex)) {
        _tabHistory.add(_currentIndex);
      }
      _filterOutOfStockOnManage = outOfStockOnly;
      _currentIndex = index;
    });
  }

  void _handleAdminBack() {
    if (_tabHistory.isNotEmpty) {
      final prev = _tabHistory.removeLast();
      setState(() {
        _currentIndex = prev;
        _filterOutOfStockOnManage = false;
      });
      return;
    }
    if (_currentIndex != 0) {
      setState(() {
        _currentIndex = 0;
        _filterOutOfStockOnManage = false;
      });
      return;
    }
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
      return;
    }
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

  void _openStorefront() {
    if (widget.onOpenStorefront != null) {
      widget.onOpenStorefront!();
    } else if (Navigator.canPop(context)) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.appState.isAdmin) {
      return Scaffold(
        backgroundColor: AppTheme.background,
        appBar: AppBar(
          backgroundColor: AppTheme.primaryDark,
          foregroundColor: Colors.white,
          title: const Text('Restricted Access'),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline_rounded,
                    size: 52, color: AppTheme.error),
                const SizedBox(height: 12),
                const Text(
                  'Admin Access Only',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Only administrators can upload or manage product images and catalog items.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: 18),
                ElevatedButton(
                  onPressed: _openStorefront,
                  child: const Text('Return to Storefront'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final screens = [
      AdminDashboardScreen(
        appState: widget.appState,
        onAddNewDress: () => _goToTab(1),
        onOpenManageCatalog: () => _goToTab(2, outOfStockOnly: false),
        onOpenOutOfStock: () => _goToTab(2, outOfStockOnly: true),
        onOpenUsers: () => _goToTab(3),
        onOpenStorefront: _openStorefront,
      ),
      AddProductAiScreen(
        appState: widget.appState,
        onProductSaved: () => _goToTab(2, outOfStockOnly: false),
      ),
      ManageCatalogScreen(
        appState: widget.appState,
        initialOutOfStockFilter: _filterOutOfStockOnManage,
      ),
      AdminUsersScreen(appState: widget.appState),
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleAdminBack();
      },
      child: Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.primaryDark,
        foregroundColor: Colors.white,
        automaticallyImplyLeading: widget.onOpenStorefront == null,
        title: Row(
          children: [
            GestureDetector(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ShopInfoScreen(appState: widget.appState),
                ),
              ),
              child: Container(
                width: 36,
                height: 36,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppTheme.secondary.withValues(alpha: 0.8),
                    width: 1.2,
                  ),
                ),
                child: const ShopLogoImage(size: 26),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _titles[_currentIndex],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const Text(
                    'Siva Silks • Admin Studio',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: Color(0xFFFFE082),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: PopupMenuButton<String>(
              tooltip: 'Admin Options',
              offset: const Offset(0, 44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              color: AppTheme.surface,
              onSelected: (value) async {
                if (value == 'profile') {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => AdminProfileScreen(
                        appState: widget.appState,
                        onOpenStorefront: _openStorefront,
                      ),
                    ),
                  );
                } else if (value == 'storefront') {
                  _openStorefront();
                } else if (value == 'logout') {
                  await widget.appState.logout();
                }
              },
              itemBuilder: (_) {
                final adminName = widget.appState.userName.isNotEmpty
                    ? widget.appState.userName
                    : 'Store Admin';
                final adminEmail = widget.appState.userEmail.isNotEmpty
                    ? widget.appState.userEmail
                    : AppState.adminEmail;
                return [
                  PopupMenuItem<String>(
                    value: 'profile',
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 15,
                          backgroundColor:
                              AppTheme.primary.withValues(alpha: 0.14),
                          child: Text(
                            adminName[0].toUpperCase(),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primaryDark,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                adminName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              Text(
                                adminEmail,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.edit_outlined,
                          size: 15,
                          color: AppTheme.primary,
                        ),
                      ],
                    ),
                  ),
                  const PopupMenuDivider(height: 1),
                  const PopupMenuItem<String>(
                    value: 'storefront',
                    child: Row(
                      children: [
                        Icon(
                          Icons.storefront_outlined,
                          size: 19,
                          color: AppTheme.primaryDark,
                        ),
                        SizedBox(width: 10),
                        Text(
                          'Storefront',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const PopupMenuDivider(height: 1),
                  const PopupMenuItem<String>(
                    value: 'logout',
                    child: Row(
                      children: [
                        Icon(
                          Icons.logout_rounded,
                          size: 19,
                          color: AppTheme.error,
                        ),
                        SizedBox(width: 10),
                        Text(
                          'Logout',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.error,
                          ),
                        ),
                      ],
                    ),
                  ),
                ];
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.3),
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.account_circle_outlined,
                      size: 18,
                      color: Colors.white,
                    ),
                    SizedBox(width: 2),
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: Colors.white,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      body: IndexedStack(
        index: _currentIndex,
        children: screens,
      ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: _currentIndex,
        onTap: (i) => _goToTab(i, outOfStockOnly: false),
        selectedItemColor: AppTheme.primary,
        unselectedItemColor: AppTheme.textSecondary,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.dashboard_outlined),
            activeIcon: Icon(Icons.dashboard_rounded),
            label: 'Dashboard',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.add_box_outlined),
            activeIcon: Icon(Icons.add_box_rounded),
            label: 'Add Dress',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.inventory_2_outlined),
            activeIcon: Icon(Icons.inventory_2_rounded),
            label: 'Catalog',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.people_outline_rounded),
            activeIcon: Icon(Icons.people_rounded),
            label: 'Users',
          ),
        ],
      ),
      ),
    );
  }
}
