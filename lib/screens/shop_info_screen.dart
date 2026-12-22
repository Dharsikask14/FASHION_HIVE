import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import '../data/app_state.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../widgets/shop_logo.dart';
import 'store_location_map_screens.dart';

const List<String> _aboutCourtesyTitles = [
  'Tmt.',
  'Mr.',
  'Ms.',
  'Mrs.',
  'Dr.',
  'Sri',
  'Selvi',
  'None',
];

Future<bool> openEditAboutPage(BuildContext context, AppState appState) async {
  if (!appState.isAdmin) return false;
  final current = appState.shopAboutInfo;
  final liveProductCount = appState.isProductsLoaded
      ? appState.products.length
      : current.productsCount;
  final saved = await Navigator.push<bool>(
    context,
    MaterialPageRoute<bool>(
      fullscreenDialog: true,
      builder: (_) => _EditAboutPageScreen(
        appState: appState,
        initialInfo: current,
        liveProductCount: liveProductCount,
        courtesyTitles: _aboutCourtesyTitles,
        stripIndiaPrefix: (p) =>
            PhoneUtils.normalizeStoredPhone(p, source: 'shop_info_editor'),
      ),
    ),
  );
  if (saved == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('About page updated & saved to database!'),
        backgroundColor: AppTheme.success,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
  return saved == true;
}

class ShopInfoScreen extends StatefulWidget {
  final AppState? appState;
  final bool openEditorOnStart;

  const ShopInfoScreen({
    super.key,
    this.appState,
    this.openEditorOnStart = false,
  });

  @override
  State<ShopInfoScreen> createState() => _ShopInfoScreenState();
}

class _ShopInfoScreenState extends State<ShopInfoScreen>
    with TickerProviderStateMixin {
  late AnimationController _fadeCtrl;
  late AnimationController _slideCtrl;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  Timer? _counterTimer;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _fallbackSub;
  ShopAboutInfo _fallbackInfo = ShopAboutInfo.defaults();
  int? _fallbackLiveProductCount;

  // Animated counters
  int _animYears = 0;
  int _animCustomers = 0;
  int _animProducts = 0;
  double _animRating = 0.0;

  ShopAboutInfo get _info =>
      widget.appState?.shopAboutInfo ?? _fallbackInfo;

  int _effectiveProductsCount(ShopAboutInfo info) {
    if (info.useLiveProductsCount) {
      if (widget.appState != null) {
        return widget.appState!.isProductsLoaded
            ? widget.appState!.products.length
            : (_fallbackLiveProductCount ?? 0);
      }
      return _fallbackLiveProductCount ?? info.productsCount;
    }
    return info.productsCount;
  }

  static String _formatIndiaPhone(String raw) =>
      PhoneUtils.formatIndiaDisplay(raw);

  bool get _canEdit => widget.appState?.isAdmin == true;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 700));
    _slideCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 800));
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(
            begin: const Offset(0, 0.06), end: Offset.zero)
        .animate(CurvedAnimation(parent: _slideCtrl, curve: Curves.easeOutCubic));
    _fadeCtrl.forward();
    _slideCtrl.forward();

    if (widget.appState != null) {
      widget.appState!.addListener(_onAppStateChanged);
    } else {
      _listenAboutFallback();
    }

    _startCounters();

    if (widget.openEditorOnStart && _canEdit) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openEditAboutModal();
      });
    }
  }

  void _listenAboutFallback() {
    FirebaseFirestore.instance
        .collection('products')
        .count()
        .get()
        .then((agg) {
      if (!mounted) return;
      setState(() => _fallbackLiveProductCount = agg.count);
      _syncCountersInstant();
    }).catchError((_) {});

    _fallbackSub = FirebaseFirestore.instance
        .collection('banners')
        .doc('store_about')
        .snapshots()
        .listen((doc) {
      if (doc.exists && doc.data() != null && mounted) {
        setState(() {
          _fallbackInfo = ShopAboutInfo.fromMap(doc.data()!);
        });
        _startCounters();
      }
    });
  }

  void _onAppStateChanged() {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncCountersInstant();
      });
      return;
    }
    _syncCountersInstant();
  }

  void _syncCountersInstant() {
    final info = _info;
    final years = (DateTime.now().year - info.establishedYear).clamp(0, 999);
    setState(() {
      _animYears = years;
      _animCustomers = info.customersCount;
      _animProducts = _effectiveProductsCount(info);
      _animRating = info.rating;
    });
  }

  void _startCounters() {
    _counterTimer?.cancel();
    const duration = Duration(milliseconds: 1400);
    final startTime = DateTime.now();
    final info = _info;
    final yearsSinceEstablished =
        (DateTime.now().year - info.establishedYear).clamp(0, 999);

    _counterTimer = Timer.periodic(const Duration(milliseconds: 16), (timer) {
      final elapsed = DateTime.now().difference(startTime).inMilliseconds;
      final t = (elapsed / duration.inMilliseconds).clamp(0.0, 1.0);
      final ease = Curves.easeOut.transform(t);
      if (!mounted) {
        timer.cancel();
        return;
      }
      final latest = _info;
      final latestYears =
          (DateTime.now().year - latest.establishedYear).clamp(0, 999);
      final latestProducts = _effectiveProductsCount(latest);
      setState(() {
        _animYears = ((t >= 1.0 ? latestYears : yearsSinceEstablished) * ease).round();
        _animCustomers = (latest.customersCount * ease).round();
        _animProducts = (latestProducts * ease).round();
        _animRating = latest.rating * ease;
      });
      if (t >= 1.0) timer.cancel();
    });
  }

  @override
  void dispose() {
    _counterTimer?.cancel();
    _fallbackSub?.cancel();
    widget.appState?.removeListener(_onAppStateChanged);
    _fadeCtrl.dispose();
    _slideCtrl.dispose();
    super.dispose();
  }

  Future<void> _openEditAboutModal() async {
    if (!_canEdit || widget.appState == null) return;
    _counterTimer?.cancel();
    final saved = await openEditAboutPage(context, widget.appState!);
    if (saved && mounted) {
      _startCounters();
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: FadeTransition(
        opacity: _fadeAnim,
        child: SlideTransition(
          position: _slideAnim,
          child: CustomScrollView(
            slivers: [
              _buildHeroHeader(context, info),
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    const SizedBox(height: 28),
                    _buildQuickStats(),
                    const SizedBox(height: 28),
                    _buildSection('About Us', _buildAboutContent(info)),
                    const SizedBox(height: 20),
                    _buildSection('Shop Details', _buildShopDetails(info)),
                    const SizedBox(height: 20),
                    _buildSection('Our Team', _buildTeamSection(info)),
                    const SizedBox(height: 20),
                    _buildSection('Visit Us', _buildLocationSection(info)),
                    const SizedBox(height: 20),
                    _buildSection('Contact', _buildContactSection(info)),
                    const SizedBox(height: 40),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Hero Header ──────────────────────────────────────────────────────────

  Widget _buildHeroHeader(BuildContext context, ShopAboutInfo info) {
    return SliverAppBar(
      expandedHeight: 280,
      pinned: true,
      backgroundColor: AppTheme.primaryDark,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_ios_new_rounded,
            color: Colors.white, size: 18),
        onPressed: () => Navigator.pop(context),
      ),
      actions: [
        if (_canEdit)
          Padding(
            padding: const EdgeInsets.only(right: 12, top: 8, bottom: 8),
            child: TextButton.icon(
              onPressed: _openEditAboutModal,
              style: TextButton.styleFrom(
                backgroundColor: Colors.white.withValues(alpha: 0.16),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              icon: const Icon(Icons.edit_rounded, size: 16),
              label: const Text(
                'Edit',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
              ),
            ),
          ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppTheme.primaryDark,
                AppTheme.primary,
                AppTheme.textLight,
              ],
              stops: [0.0, 0.6, 1.0],
            ),
          ),
          child: SafeArea(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 20),
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.3),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: const ShopLogoImage(size: 110),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    info.shopName.toUpperCase(),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 4,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 20),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                    border:
                        Border.all(color: Colors.white.withValues(alpha: 0.3)),
                  ),
                  child: Text(
                    info.heroSubtitle,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Quick Stats ──────────────────────────────────────────────────────────

  Widget _buildQuickStats() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.symmetric(vertical: 20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.primaryDark, AppTheme.primary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primaryDark.withValues(alpha: 0.25),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _statItem('${_animYears}yrs', 'Experience'),
          _statDivider(),
          _statItem(
              _animCustomers >= 1000
                  ? '${(_animCustomers / 1000).toStringAsFixed(1)}K+'
                  : '$_animCustomers',
              'Customers'),
          _statDivider(),
          _statItem(
              _animProducts >= 1000
                  ? '${(_animProducts / 1000).toStringAsFixed(1)}K+'
                  : '$_animProducts',
              'Products'),
          _statDivider(),
          _statItem('${_animRating.toStringAsFixed(1)}★', 'Rating'),
        ],
      ),
    );
  }

  Widget _statItem(String value, String label) => Expanded(
        child: Column(
          children: [
            Text(value,
                style: const TextStyle(
                  color: Color(0xFFBF9430),
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                )),
            const SizedBox(height: 4),
            Text(label,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.75),
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                )),
          ],
        ),
      );

  Widget _statDivider() => Container(
        width: 1,
        height: 36,
        color: Colors.white.withValues(alpha: 0.2),
      );

  // ── Section Wrapper ──────────────────────────────────────────────────────

  Widget _buildSection(String title, Widget content) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 20,
                decoration: BoxDecoration(
                  color: AppTheme.primary,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.primaryDark,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          content,
        ],
      ),
    );
  }

  // ── About ────────────────────────────────────────────────────────────────

  Widget _buildAboutContent(ShopAboutInfo info) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.divider),
      ),
      child: Text(
        info.aboutText,
        style: const TextStyle(
          fontSize: 13.5,
          color: AppTheme.textSecondary,
          height: 1.7,
        ),
      ),
    );
  }

  // ── Shop Details ─────────────────────────────────────────────────────────

  Widget _buildShopDetails(ShopAboutInfo info) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.divider),
      ),
      child: Column(
        children: [
          _detailRow(Icons.store_rounded, 'Shop Name', info.shopName),
          _divider(),
          _detailRow(Icons.calendar_today_rounded, 'Established',
              '${info.establishedYear}'),
          _divider(),
          _detailRow(
              Icons.category_rounded, 'Category', info.categorySummary),
          _divider(),
          _detailRow(
              Icons.access_time_rounded,
              'Working Hours',
              info.workingHoursDisplay),
          _divider(),
          _detailRow(
              Icons.verified_rounded, 'GST Registered', info.gstNumber),
        ],
      ),
    );
  }

  Widget _detailRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppTheme.surfaceVariant,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: AppTheme.primary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.textLight,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.5)),
                const SizedBox(height: 3),
                Text(value,
                    style: const TextStyle(
                        fontSize: 13.5,
                        color: AppTheme.textPrimary,
                        fontWeight: FontWeight.w600,
                        height: 1.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _divider() =>
      const Divider(height: 1, color: AppTheme.divider, indent: 68);

  // ── Team ─────────────────────────────────────────────────────────────────

  Widget _buildTeamSection(ShopAboutInfo info) {
    final team = info.teamMembers;
    if (team.isEmpty) return const SizedBox.shrink();

    final ownerIndex = team.indexWhere((m) => m.isOwner);
    final owner = ownerIndex >= 0 ? team[ownerIndex] : team.first;
    final staff = <ShopTeamMember>[
      for (var i = 0; i < team.length; i++)
        if (i != (ownerIndex >= 0 ? ownerIndex : 0)) team[i],
    ];

    return Column(
      children: [
        _buildOwnerCard(owner),
        if (staff.isNotEmpty) ...[
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.65,
            ),
            itemCount: staff.length,
            itemBuilder: (_, i) => _buildStaffCard(staff[i]),
          ),
        ],
      ],
    );
  }

  Widget _buildOwnerCard(ShopTeamMember m) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF2E5B8A), Color(0xFF1C3F66)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2E5B8A).withValues(alpha: 0.3),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 70,
            height: 70,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.2),
              border: Border.all(
                  color: Colors.white.withValues(alpha: 0.5), width: 2.5),
            ),
            child: Center(
              child: Text(
                m.initials,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1,
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  m.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  m.role,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(Icons.business_rounded,
                        size: 12,
                        color: Colors.white.withValues(alpha: 0.7)),
                    const SizedBox(width: 4),
                    Text(
                      m.dept,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.7),
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Icon(Icons.schedule_rounded,
                        size: 12,
                        color: Colors.white.withValues(alpha: 0.7)),
                    const SizedBox(width: 4),
                    Text(
                      m.since,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.7),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStaffCard(ShopTeamMember m) {
    final color = Color(m.colorValue);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.divider),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: color.withValues(alpha: 0.12),
                child: Text(
                  m.initials,
                  style: TextStyle(
                    color: color,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      m.name,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                    Text(
                      m.role,
                      style: TextStyle(
                        fontSize: 9.5,
                        color: color,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Spacer(),
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  m.dept,
                  style: TextStyle(
                    fontSize: 9,
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                m.since,
                style: const TextStyle(
                  fontSize: 9,
                  color: AppTheme.textLight,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Location ─────────────────────────────────────────────────────────────

  Widget _buildLocationSection(ShopAboutInfo info) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.divider),
      ),
      child: Column(
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            child: _PinnedOsmMapCard(
              locationTitle: info.locationTitle,
              address: info.address,
              latitude: info.latitude,
              longitude: info.longitude,
              isAdmin: widget.appState?.isAdmin == true,
              onPinLocation: widget.appState?.isAdmin == true
                  ? () async {
                      await Navigator.push<LatLng>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => AdminPinLocationScreen(
                            initialLat: info.latitude,
                            initialLng: info.longitude,
                            locationTitle: info.locationTitle,
                            appState: widget.appState,
                            persistImmediately: true,
                          ),
                        ),
                      );
                    }
                  : null,
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                _locationRow(Icons.location_on_rounded, info.address),
                const SizedBox(height: 10),
                _locationRow(Icons.local_parking_rounded, info.parkingNote),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _locationRow(IconData icon, String text) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppTheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: const TextStyle(
                    fontSize: 13,
                    color: AppTheme.textSecondary,
                    height: 1.5)),
          ),
        ],
      );

  // ── Contact ──────────────────────────────────────────────────────────────

  Widget _buildContactSection(ShopAboutInfo info) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Contact Us',
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary)),
        const SizedBox(height: 10),
        _contactCard(
            Icons.phone_rounded,
            'Primary',
            '🇮🇳 ${_formatIndiaPhone(info.primaryPhone)}',
            const Color(0xFF2E5B8A)),
        const SizedBox(height: 8),
        _contactCard(
            Icons.phone_outlined,
            'Alternate',
            '🇮🇳 ${_formatIndiaPhone(info.alternatePhone)}',
            const Color(0xFF2A7A5A)),
      ],
    );
  }

  Widget _contactCard(
      IconData icon, String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.divider),
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(icon, size: 14, color: color),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(
                        fontSize: 9,
                        color: AppTheme.textLight,
                        fontWeight: FontWeight.w600)),
                Text(
                  value,
                  style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textPrimary,
                      fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
} // end _ShopInfoScreenState

// ─────────────────────────────────────────────────────────────────────────────
// Top-level helper — MUST remain outside _ShopInfoScreenState
// ─────────────────────────────────────────────────────────────────────────────

class _WorkingHoursGroupCard extends StatelessWidget {
  final String title;
  final String openTime24;
  final String closeTime24;
  final bool isClosed;
  final ValueChanged<bool> onClosedChanged;
  final VoidCallback onPickOpen;
  final VoidCallback onPickClose;

  const _WorkingHoursGroupCard({
    required this.title,
    required this.openTime24,
    required this.closeTime24,
    required this.isClosed,
    required this.onClosedChanged,
    required this.onPickOpen,
    required this.onPickClose,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surfaceVariant,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
              const Text(
                'Closed',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(width: 4),
              Switch.adaptive(
                value: isClosed,
                activeTrackColor: AppTheme.primary,
                onChanged: onClosedChanged,
              ),
            ],
          ),
          if (!isClosed) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _TimePickerBox(
                    label: 'Opening Time',
                    value: ShopAboutInfo.formatTime24To12(openTime24),
                    onTap: onPickOpen,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _TimePickerBox(
                    label: 'Closing Time',
                    value: ShopAboutInfo.formatTime24To12(closeTime24),
                    onTap: onPickClose,
                  ),
                ),
              ],
            ),
          ] else
            const Padding(
              padding: EdgeInsets.only(top: 4, bottom: 2),
              child: Text(
                'Marked as Closed for customers.',
                style: TextStyle(
                  fontSize: 11.5,
                  color: AppTheme.textSecondary,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TimePickerBox extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;

  const _TimePickerBox({
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.divider),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.access_time_rounded,
              size: 16,
              color: AppTheme.primary,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 10,
                      color: AppTheme.textLight,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.arrow_drop_down_rounded,
              size: 18,
              color: AppTheme.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

class _PinnedOsmMapCard extends StatefulWidget {
  final String locationTitle;
  final String address;
  final double latitude;
  final double longitude;
  final bool isAdmin;
  final VoidCallback? onPinLocation;

  const _PinnedOsmMapCard({
    required this.locationTitle,
    required this.address,
    required this.latitude,
    required this.longitude,
    this.isAdmin = false,
    this.onPinLocation,
  });

  @override
  State<_PinnedOsmMapCard> createState() => _PinnedOsmMapCardState();
}

class _PinnedOsmMapCardState extends State<_PinnedOsmMapCard> {
  final MapController _mapController = MapController();

  @override
  void didUpdateWidget(covariant _PinnedOsmMapCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.latitude != widget.latitude ||
        oldWidget.longitude != widget.longitude) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        try {
          _mapController.move(LatLng(widget.latitude, widget.longitude), 16.8);
        } catch (_) {}
      });
    }
  }

  Future<void> _openInMapsApp() async {
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=${widget.latitude},${widget.longitude}',
    );
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open Maps on this device.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to open Maps: $e')),
        );
      }
    }
  }

  void _openFullScreenUserMap() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => UserViewLocationScreen(
          savedLat: widget.latitude,
          savedLng: widget.longitude,
          locationTitle: widget.locationTitle,
          address: widget.address,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final LatLng adminLocation = LatLng(widget.latitude, widget.longitude);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final mapHeight =
                (constraints.maxWidth * 0.56).clamp(185.0, 260.0);
            return SizedBox(
              height: mapHeight,
              width: double.infinity,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _openFullScreenUserMap,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    IgnorePointer(
                      child: FlutterMap(
                        mapController: _mapController,
                      options: MapOptions(
                        initialCenter: adminLocation,
                        initialZoom: 16.8,
                        interactionOptions: const InteractionOptions(
                          flags: InteractiveFlag.none,
                        ),
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.example.fashion_app',
                        ),
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: adminLocation,
                              width: 50,
                              height: 50,
                              alignment: Alignment.topCenter,
                              child: const Icon(
                                Icons.location_pin,
                                color: Colors.red,
                                size: 45,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    ),
                    Positioned(
                      right: 10,
                      bottom: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.search_rounded,
                              size: 14,
                              color: Colors.white,
                            ),
                            SizedBox(width: 5),
                            Text(
                              'Search & explore map',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: const BoxDecoration(
            color: AppTheme.surfaceVariant,
            border: Border(bottom: BorderSide(color: AppTheme.divider)),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.location_pin,
                size: 18,
                color: Colors.red,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.locationTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    Text(
                      '${widget.latitude.toStringAsFixed(5)}, ${widget.longitude.toStringAsFixed(5)}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppTheme.textLight,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.isAdmin && widget.onPinLocation != null) ...[
                const SizedBox(width: 6),
                OutlinedButton.icon(
                  onPressed: widget.onPinLocation,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.primaryDark,
                    side: const BorderSide(color: AppTheme.primary),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 6,
                    ),
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.edit_location_alt_rounded, size: 14),
                  label: const Text(
                    'Pin',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
              const SizedBox(width: 6),
              OutlinedButton.icon(
                onPressed: _openInMapsApp,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.primaryDark,
                  side: const BorderSide(color: AppTheme.primary),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.directions_rounded, size: 15),
                label: const Text(
                  'Directions',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EditAboutPageScreen extends StatefulWidget {
  final AppState appState;
  final ShopAboutInfo initialInfo;
  final int liveProductCount;
  final List<String> courtesyTitles;
  final String Function(String) stripIndiaPrefix;

  const _EditAboutPageScreen({
    required this.appState,
    required this.initialInfo,
    required this.liveProductCount,
    required this.courtesyTitles,
    required this.stripIndiaPrefix,
  });

  @override
  State<_EditAboutPageScreen> createState() => _EditAboutPageScreenState();
}

class _EditAboutPageScreenState extends State<_EditAboutPageScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _shopNameCtrl;
  late final TextEditingController _subtitleCtrl;
  late final TextEditingController _yearCtrl;
  late final TextEditingController _customersCtrl;
  late final TextEditingController _productsCtrl;
  late final TextEditingController _ratingCtrl;
  late final TextEditingController _aboutCtrl;
  late final TextEditingController _categoryCtrl;
  late final TextEditingController _gstCtrl;
  late final TextEditingController _locTitleCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _mapLocationCtrl;
  late final TextEditingController _parkingCtrl;
  late final TextEditingController _phone1Ctrl;
  late final TextEditingController _phone2Ctrl;

  late bool _useLiveProductsCount;
  late String _weekdaysOpen;
  late String _weekdaysClose;
  late bool _weekdaysClosed;
  late String _weekendsOpen;
  late String _weekendsClose;
  late bool _weekendsClosed;
  late double _pinnedLat;
  late double _pinnedLng;
  late List<ShopTeamMember> _workingTeam;

  String? _hoursValidationError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final c = widget.initialInfo;
    _useLiveProductsCount = c.useLiveProductsCount;
    _shopNameCtrl = TextEditingController(text: c.shopName);
    _subtitleCtrl = TextEditingController(text: c.heroSubtitle);
    _yearCtrl = TextEditingController(text: c.establishedYear.toString());
    _customersCtrl = TextEditingController(text: c.customersCount.toString());
    _productsCtrl = TextEditingController(
      text: (_useLiveProductsCount ? widget.liveProductCount : c.productsCount)
          .toString(),
    );
    _ratingCtrl = TextEditingController(text: c.rating.toString());
    _aboutCtrl = TextEditingController(text: c.aboutText);
    _categoryCtrl = TextEditingController(text: c.categorySummary);
    _weekdaysOpen = c.weekdaysOpen;
    _weekdaysClose = c.weekdaysClose;
    _weekdaysClosed = c.weekdaysClosed;
    _weekendsOpen = c.weekendsOpen;
    _weekendsClose = c.weekendsClose;
    _weekendsClosed = c.weekendsClosed;
    _gstCtrl = TextEditingController(text: c.gstNumber);
    _locTitleCtrl = TextEditingController(text: c.locationTitle);
    _addressCtrl = TextEditingController(text: c.address);
    _pinnedLat = c.latitude;
    _pinnedLng = c.longitude;
    _mapLocationCtrl = TextEditingController(
      text: '${_pinnedLat.toStringAsFixed(6)}, ${_pinnedLng.toStringAsFixed(6)}',
    );
    _parkingCtrl = TextEditingController(text: c.parkingNote);
    _phone1Ctrl =
        TextEditingController(text: widget.stripIndiaPrefix(c.primaryPhone));
    _phone2Ctrl =
        TextEditingController(text: widget.stripIndiaPrefix(c.alternatePhone));
    _workingTeam = List<ShopTeamMember>.from(c.teamMembers);
  }

  @override
  void dispose() {
    _shopNameCtrl.dispose();
    _subtitleCtrl.dispose();
    _yearCtrl.dispose();
    _customersCtrl.dispose();
    _productsCtrl.dispose();
    _ratingCtrl.dispose();
    _aboutCtrl.dispose();
    _categoryCtrl.dispose();
    _gstCtrl.dispose();
    _locTitleCtrl.dispose();
    _addressCtrl.dispose();
    _mapLocationCtrl.dispose();
    _parkingCtrl.dispose();
    _phone1Ctrl.dispose();
    _phone2Ctrl.dispose();
    super.dispose();
  }

  TimeOfDay _parseTod(String hhmm, TimeOfDay fallback) {
    final mins = ShopAboutInfo.timeToMinutes(hhmm);
    if (mins == null) return fallback;
    return TimeOfDay(hour: mins ~/ 60, minute: mins % 60);
  }

  String _formatTod24(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  ({String title, String cleanName}) _parseMemberName(String fullName) {
    final trimmed = fullName.trim();
    for (final t in widget.courtesyTitles) {
      if (t == 'None') continue;
      final prefixNoDot = t.replaceAll('.', '');
      final match = RegExp(
        '^(${RegExp.escape(t)}|${RegExp.escape(prefixNoDot)})\\s+(.+)\$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (match != null) {
        return (title: t, cleanName: match.group(2)!.trim());
      }
    }
    return (title: 'None', cleanName: trimmed);
  }

  Future<void> _editMemberDialog({
    ShopTeamMember? existing,
    int? index,
  }) async {
    final parsed = existing != null
        ? _parseMemberName(existing.name)
        : (title: 'Mr.', cleanName: '');
    String selectedTitle = parsed.title;
    final nameCtrl = TextEditingController(text: parsed.cleanName);
    final roleCtrl = TextEditingController(text: existing?.role ?? '');
    final deptCtrl = TextEditingController(text: existing?.dept ?? 'Sales');
    final sinceCtrl = TextEditingController(
        text: existing?.since ?? 'Since ${DateTime.now().year}');
    bool isOwner = existing?.isOwner ?? false;
    final memberFormKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setDialogState) => AlertDialog(
          scrollable: true,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text(
            existing == null ? 'Add Team Member' : 'Edit Team Member',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          content: Form(
            key: memberFormKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 108,
                      child: DropdownButtonFormField<String>(
                        value: selectedTitle,
                        decoration:
                            const InputDecoration(labelText: 'Title *'),
                        items: widget.courtesyTitles
                            .map((t) =>
                                DropdownMenuItem(value: t, child: Text(t)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) {
                            setDialogState(() => selectedTitle = v);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: nameCtrl,
                        decoration: const InputDecoration(labelText: 'Name *'),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Enter name'
                            : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: roleCtrl,
                  decoration: const InputDecoration(labelText: 'Role *'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Enter role' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: deptCtrl,
                  decoration: const InputDecoration(labelText: 'Department'),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: sinceCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Since (e.g. Since 2015)',
                  ),
                ),
                const SizedBox(height: 6),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Highlight as Owner / Founder',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  value: isOwner,
                  onChanged: (v) => setDialogState(() => isOwner = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(minimumSize: const Size(86, 40)),
              onPressed: () {
                if (!memberFormKey.currentState!.validate()) return;
                final rawName = nameCtrl.text.trim();
                final fullName = selectedTitle == 'None'
                    ? rawName
                    : '$selectedTitle $rawName';
                final updatedMember = ShopTeamMember(
                  name: fullName,
                  role: roleCtrl.text.trim(),
                  dept: deptCtrl.text.trim().isEmpty
                      ? 'Team'
                      : deptCtrl.text.trim(),
                  since: sinceCtrl.text.trim().isEmpty
                      ? 'Since ${DateTime.now().year}'
                      : sinceCtrl.text.trim(),
                  colorValue: existing?.colorValue ?? 0xFF2E5B8A,
                  isOwner: isOwner,
                );
                setState(() {
                  if (isOwner) {
                    for (var i = 0; i < _workingTeam.length; i++) {
                      if (i != index && _workingTeam[i].isOwner) {
                        final prev = _workingTeam[i];
                        _workingTeam[i] = ShopTeamMember(
                          name: prev.name,
                          role: prev.role,
                          dept: prev.dept,
                          since: prev.since,
                          colorValue: prev.colorValue,
                          isOwner: false,
                        );
                      }
                    }
                  }
                  if (index != null) {
                    _workingTeam[index] = updatedMember;
                  } else if (isOwner) {
                    _workingTeam.insert(0, updatedMember);
                  } else {
                    _workingTeam.add(updatedMember);
                  }
                });
                Navigator.pop(dCtx);
              },
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );

    nameCtrl.dispose();
    roleCtrl.dispose();
    deptCtrl.dispose();
    sinceCtrl.dispose();
  }

  Future<void> _saveChanges() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;
    if (!_weekdaysClosed &&
        !ShopAboutInfo.isCloseAfterOpen(_weekdaysOpen, _weekdaysClose)) {
      setState(() {
        _hoursValidationError =
            'Weekdays closing time must be later than opening time.';
      });
      return;
    }
    if (!_weekendsClosed &&
        !ShopAboutInfo.isCloseAfterOpen(_weekendsOpen, _weekendsClose)) {
      setState(() {
        _hoursValidationError =
            'Weekends closing time must be later than opening time.';
      });
      return;
    }
    setState(() {
      _hoursValidationError = null;
      _saving = true;
    });

    final current = widget.initialInfo;
    final updated = ShopAboutInfo(
      shopName: _shopNameCtrl.text.trim(),
      heroSubtitle: _subtitleCtrl.text.trim(),
      establishedYear:
          int.tryParse(_yearCtrl.text.trim()) ?? current.establishedYear,
      customersCount:
          int.tryParse(_customersCtrl.text.trim()) ?? current.customersCount,
      productsCount:
          int.tryParse(_productsCtrl.text.trim()) ?? widget.liveProductCount,
      useLiveProductsCount: _useLiveProductsCount,
      rating: (double.tryParse(_ratingCtrl.text.trim()) ?? current.rating)
          .clamp(0.0, 5.0),
      aboutText: _aboutCtrl.text.trim(),
      categorySummary: _categoryCtrl.text.trim().isEmpty
          ? current.categorySummary
          : _categoryCtrl.text.trim(),
      weekdaysOpen: _weekdaysOpen,
      weekdaysClose: _weekdaysClose,
      weekdaysClosed: _weekdaysClosed,
      weekendsOpen: _weekendsOpen,
      weekendsClose: _weekendsClose,
      weekendsClosed: _weekendsClosed,
      gstNumber: _gstCtrl.text.trim().isEmpty
          ? current.gstNumber
          : _gstCtrl.text.trim(),
      locationTitle: _locTitleCtrl.text.trim().isEmpty
          ? current.locationTitle
          : _locTitleCtrl.text.trim(),
      address: _addressCtrl.text.trim().isEmpty
          ? current.address
          : _addressCtrl.text.trim(),
      mapLocation: _mapLocationCtrl.text.trim().isEmpty
          ? '${_pinnedLat.toStringAsFixed(6)}, ${_pinnedLng.toStringAsFixed(6)}'
          : _mapLocationCtrl.text.trim(),
      latitude: _pinnedLat,
      longitude: _pinnedLng,
      parkingNote: _parkingCtrl.text.trim().isEmpty
          ? current.parkingNote
          : _parkingCtrl.text.trim(),
      primaryPhone: _phone1Ctrl.text.trim(),
      alternatePhone: _phone2Ctrl.text.trim(),
      teamMembers: _workingTeam,
    );

    final err = await widget.appState.updateShopAboutInfo(updated);
    if (!mounted) return;
    if (err == null) {
      Navigator.pop(context, true);
    } else {
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(err),
          backgroundColor: AppTheme.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Widget _groupTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        title.toUpperCase(),
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: AppTheme.primary,
          letterSpacing: 1.1,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.initialInfo;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded, color: AppTheme.primaryDark),
          onPressed: _saving ? null : () => Navigator.pop(context, false),
        ),
        title: const Row(
          children: [
            Icon(Icons.edit_note_rounded, color: AppTheme.primary, size: 22),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Edit Store About Page',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.primaryDark,
                ),
              ),
            ),
          ],
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: AppTheme.divider),
        ),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
              _groupTitle('Hero Header & Stats'),
              TextFormField(
                controller: _shopNameCtrl,
                decoration: const InputDecoration(labelText: 'Shop Name *'),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Enter shop name'
                    : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _subtitleCtrl,
                decoration:
                    const InputDecoration(labelText: 'Tagline / Subtitle *'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Enter tagline' : null,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _yearCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Est. Year'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      controller: _customersCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Customers'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _productsCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) {
                        if (_useLiveProductsCount) {
                          setState(() => _useLiveProductsCount = false);
                        }
                      },
                      decoration: const InputDecoration(labelText: 'Products'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      controller: _ratingCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true),
                      decoration:
                          const InputDecoration(labelText: 'Rating (★)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SwitchListTile.adaptive(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Auto-sync products count (${widget.liveProductCount} items)',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                value: _useLiveProductsCount,
                onChanged: (val) {
                  setState(() {
                    _useLiveProductsCount = val;
                    if (val) {
                      _productsCtrl.text = widget.liveProductCount.toString();
                    }
                  });
                },
              ),
              const SizedBox(height: 18),
              _groupTitle('About Us Story'),
              TextFormField(
                controller: _aboutCtrl,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'About Description *',
                  alignLabelWithHint: true,
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Enter about text' : null,
              ),
              const SizedBox(height: 18),
              _groupTitle('Shop Details'),
              TextFormField(
                controller: _categoryCtrl,
                decoration:
                    const InputDecoration(labelText: 'Categories Summary'),
              ),
              const SizedBox(height: 14),
              _WorkingHoursGroupCard(
                title: 'Weekdays (Mon–Fri)',
                openTime24: _weekdaysOpen,
                closeTime24: _weekdaysClose,
                isClosed: _weekdaysClosed,
                onClosedChanged: (val) => setState(() {
                  _weekdaysClosed = val;
                  _hoursValidationError = null;
                }),
                onPickOpen: () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime:
                        _parseTod(_weekdaysOpen, const TimeOfDay(hour: 9, minute: 0)),
                  );
                  if (picked != null && mounted) {
                    setState(() {
                      _weekdaysOpen = _formatTod24(picked);
                      _hoursValidationError = null;
                    });
                  }
                },
                onPickClose: () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime:
                        _parseTod(_weekdaysClose, const TimeOfDay(hour: 20, minute: 0)),
                  );
                  if (picked != null && mounted) {
                    setState(() {
                      _weekdaysClose = _formatTod24(picked);
                      _hoursValidationError = null;
                    });
                  }
                },
              ),
              const SizedBox(height: 10),
              _WorkingHoursGroupCard(
                title: 'Weekends (Sat–Sun)',
                openTime24: _weekendsOpen,
                closeTime24: _weekendsClose,
                isClosed: _weekendsClosed,
                onClosedChanged: (val) => setState(() {
                  _weekendsClosed = val;
                  _hoursValidationError = null;
                }),
                onPickOpen: () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime:
                        _parseTod(_weekendsOpen, const TimeOfDay(hour: 10, minute: 0)),
                  );
                  if (picked != null && mounted) {
                    setState(() {
                      _weekendsOpen = _formatTod24(picked);
                      _hoursValidationError = null;
                    });
                  }
                },
                onPickClose: () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime:
                        _parseTod(_weekendsClose, const TimeOfDay(hour: 18, minute: 0)),
                  );
                  if (picked != null && mounted) {
                    setState(() {
                      _weekendsClose = _formatTod24(picked);
                      _hoursValidationError = null;
                    });
                  }
                },
              ),
              if (_hoursValidationError != null) ...[
                const SizedBox(height: 8),
                Text(
                  _hoursValidationError!,
                  style: const TextStyle(
                    color: AppTheme.error,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              TextFormField(
                controller: _gstCtrl,
                decoration: const InputDecoration(labelText: 'GST Details'),
              ),
              const SizedBox(height: 18),
              _groupTitle('Location & Contact'),
              TextFormField(
                controller: _locTitleCtrl,
                decoration: const InputDecoration(labelText: 'Location Title'),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _addressCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Full Address'),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceVariant,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.divider),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.location_pin,
                          color: Colors.red,
                          size: 20,
                        ),
                        const SizedBox(width: 6),
                        const Expanded(
                          child: Text(
                            'Store Map Pin (Admin)',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 38),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () async {
                            final picked = await Navigator.push<LatLng>(
                              context,
                              MaterialPageRoute(
                                builder: (_) => AdminPinLocationScreen(
                                  initialLat: _pinnedLat,
                                  initialLng: _pinnedLng,
                                  locationTitle: _locTitleCtrl.text.trim().isEmpty
                                      ? current.locationTitle
                                      : _locTitleCtrl.text.trim(),
                                  persistImmediately: false,
                                ),
                              ),
                            );
                            if (picked != null && mounted) {
                              setState(() {
                                _pinnedLat = picked.latitude;
                                _pinnedLng = picked.longitude;
                                _mapLocationCtrl.text =
                                    '${_pinnedLat.toStringAsFixed(6)}, ${_pinnedLng.toStringAsFixed(6)}';
                              });
                            }
                          },
                          icon: const Icon(
                            Icons.edit_location_alt_rounded,
                            size: 16,
                          ),
                          label: const Text(
                            'Pin on Map',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Pinned Coordinates: ${_pinnedLat.toStringAsFixed(6)}, ${_pinnedLng.toStringAsFixed(6)}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _parkingCtrl,
                decoration: const InputDecoration(labelText: 'Parking Note'),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _phone1Ctrl,
                keyboardType: TextInputType.number,
                maxLength: 10,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
                validator: (v) => PhoneUtils.validateTenDigit(v),
                decoration: const InputDecoration(
                  labelText: 'Primary Phone *',
                  counterText: '',
                  prefixIcon: Padding(
                    padding: EdgeInsets.only(left: 10, right: 6),
                    child: Text(
                      '🇮🇳 +91',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                  prefixIconConstraints:
                      BoxConstraints(minWidth: 0, minHeight: 0),
                  hintText: '9876543210',
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _phone2Ctrl,
                keyboardType: TextInputType.number,
                maxLength: 10,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
                validator: (v) => PhoneUtils.validateTenDigit(v),
                decoration: const InputDecoration(
                  labelText: 'Alternate Phone *',
                  counterText: '',
                  prefixIcon: Padding(
                    padding: EdgeInsets.only(left: 10, right: 6),
                    child: Text(
                      '🇮🇳 +91',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                  prefixIconConstraints:
                      BoxConstraints(minWidth: 0, minHeight: 0),
                  hintText: '9876543211',
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(child: _groupTitle('Our Team')),
                  TextButton.icon(
                    onPressed: () => _editMemberDialog(),
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
                    label: const Text('Add Member'),
                  ),
                ],
              ),
              ...List.generate(_workingTeam.length, (i) {
                final m = _workingTeam[i];
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    dense: true,
                    leading: CircleAvatar(
                      radius: 17,
                      backgroundColor:
                          Color(m.colorValue).withValues(alpha: 0.14),
                      child: Text(
                        m.initials,
                        style: TextStyle(
                          color: Color(m.colorValue),
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    title: Text(
                      '${m.name}${m.isOwner ? ' (Owner)' : ''}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Text(
                      '${m.role} • ${m.dept} • ${m.since}',
                      style: const TextStyle(fontSize: 11),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.edit_outlined,
                              size: 18, color: AppTheme.primary),
                          onPressed: () =>
                              _editMemberDialog(existing: m, index: i),
                        ),
                        if (_workingTeam.length > 1)
                          IconButton(
                            icon: const Icon(Icons.delete_outline,
                                size: 18, color: AppTheme.error),
                            onPressed: () =>
                                setState(() => _workingTeam.removeAt(i)),
                          ),
                      ],
                    ),
                  ),
                );
              }),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _saving ? null : _saveChanges,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(Icons.save_rounded),
                  label: Text(
                    _saving ? 'Saving Changes...' : 'Save About Page',
                  ),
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
