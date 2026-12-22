// ignore_for_file: no_leading_underscores_for_local_identifiers, prefer_const_constructors

import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'auth_screen.dart';
import 'admin/admin_shell_screen.dart';
import '../data/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/product_card.dart';
import '../widgets/shop_logo_button.dart';
import '../models/models.dart';
import 'product_detail_screen.dart';

// ── Wishlist ──────────────────────────────────────────────────────────────────

class WishlistScreen extends StatelessWidget {
  final AppState appState;
  const WishlistScreen({super.key, required this.appState});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: appState,
      builder: (context, _) {
        final products = appState.wishlistProducts;
        return Scaffold(
          backgroundColor: AppTheme.background,
          appBar: AppBar(
            titleSpacing: 0,
            leading: ShopLogoButton(appState: appState),
            centerTitle: true,
            title: const Text(
              'WISHLIST',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                letterSpacing: 4,
                fontSize: 16,
              ),
            ),
          ),
          body: products.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.favorite_outline_rounded,
                          size: 64, color: AppTheme.textLight),
                      SizedBox(height: 20),
                      Text('Your wishlist is empty',
                          style: TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w700)),
                      SizedBox(height: 8),
                      Text('Save items you love',
                          style: TextStyle(
                              color: AppTheme.textSecondary, fontSize: 14)),
                    ],
                  ),
                )
              : GridView.builder(
                  padding: const EdgeInsets.all(16),
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.48,
                  ),
                  itemCount: products.length,
                  itemBuilder: (_, i) => ProductCard(
                    product: products[i],
                    appState: appState,
                    showWishlistSize: true,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ProductDetailScreen(
                            product: products[i], appState: appState),
                      ),
                    ),
                  ),
                ),
        );
      },
    );
  }
}

// ── Search ────────────────────────────────────────────────────────────────────

class SearchScreen extends StatefulWidget {
  final AppState appState;
  const SearchScreen({super.key, required this.appState});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<Product> get results {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return [];
    final tokens = q.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    return widget.appState.products.where((p) {
      final haystack = [
        p.name,
        p.brand,
        p.category,
        p.description,
        ...p.tags,
        ...p.colors,
        ...p.sizes,
        p.price.toInt().toString(),
        if (p.originalPrice != null) p.originalPrice!.toInt().toString(),
      ].join(' ').toLowerCase();
      return tokens.every(haystack.contains);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        titleSpacing: 0,
        leading: ShopLogoButton(appState: widget.appState),
        title: TextField(
          controller: _controller,
          autofocus: true,
          onChanged: (v) => setState(() => _query = v),
          decoration: InputDecoration(
            hintText: 'Search fashion, footwear...',
            filled: false,
            border: InputBorder.none,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 0, vertical: 4),
            suffixIcon: _query.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear_rounded, size: 18),
                    onPressed: () {
                      _controller.clear();
                      setState(() => _query = '');
                    },
                  )
                : null,
          ),
        ),
      ),
      body: results.isEmpty ? _buildEmptyState() : _buildGrid(),
    );
  }

  Widget _buildGrid() => GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.51,
        ),
        itemCount: results.length,
        itemBuilder: (_, i) => ProductCard(
          product: results[i],
          appState: widget.appState,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ProductDetailScreen(
                  product: results[i], appState: widget.appState),
            ),
          ),
        ),
      );

  Widget _buildEmptyState() {
    if (_query.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Popular Searches',
                style:
                    TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                'Sarees', 'Lehengas', 'Suits', 'Footwear', 'Casual', 'Formal'
              ]
                  .map((tag) => GestureDetector(
                        onTap: () {
                          _controller.text = tag;
                          setState(() => _query = tag);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: AppTheme.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: AppTheme.divider),
                          ),
                          child: Text(tag,
                              style: const TextStyle(
                                  fontSize: 13,
                                  color: AppTheme.textSecondary)),
                        ),
                      ))
                  .toList(),
            ),
          ],
        ),
      );
    }
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.search_off_rounded,
              size: 60, color: AppTheme.textLight),
          SizedBox(height: 16),
          Text('No results found',
              style: TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 16,
                  fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}

// ── Profile ───────────────────────────────────────────────────────────────────

class ProfileScreen extends StatefulWidget {
  final AppState appState;
  final VoidCallback? onOpenAdminStudio;

  const ProfileScreen({
    super.key,
    required this.appState,
    this.onOpenAdminStudio,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _dobCtrl = TextEditingController();
  String? _gender;
  bool _isEditing = false;
  File? _profilePhoto; // user-selected photo from gallery
  String? _cachedProfileB64;
  Uint8List? _cachedProfileBytes;

  Uint8List? _decodedProfileBytes() {
    final b64 = widget.appState.profileImage;
    if (b64.isEmpty) {
      _cachedProfileB64 = null;
      _cachedProfileBytes = null;
      return null;
    }
    if (_cachedProfileB64 != b64) {
      _cachedProfileB64 = b64;
      _cachedProfileBytes = base64Decode(b64);
    }
    return _cachedProfileBytes;
  }

  final List<String> _genderOptions = ['Male', 'Female', 'Other', 'Prefer not to say'];

  @override
  void initState() {
    super.initState();
    _syncFromAppState();
    // Rebuild whenever auth state changes (login / logout)
    widget.appState.addListener(_onAuthChanged);
  }

  void _syncFromAppState() {
    if (!widget.appState.hasSession) {
      _nameCtrl.clear();
      _emailCtrl.clear();
      _phoneCtrl.clear();
      _dobCtrl.clear();
      _gender = null;
      _isEditing = false;
      _profilePhoto = null;
      _cachedProfileB64 = null;
      _cachedProfileBytes = null;
      return;
    }
    if (_isEditing) return;
    _nameCtrl.text = widget.appState.userName;
    _emailCtrl.text = widget.appState.userEmail;
    _phoneCtrl.text = widget.appState.userPhone;
    _dobCtrl.text = widget.appState.userDob;
    final appGender = widget.appState.userGender;
    _gender = _genderOptions.contains(appGender) ? appGender : null;
  }

  void _onAuthChanged() {
    if (!mounted) return;
    setState(() {
      _syncFromAppState();
    });
  }

  @override
  void dispose() {
    widget.appState.removeListener(_onAuthChanged);
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _dobCtrl.dispose();
    super.dispose();
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  Widget _sectionLabel(String title) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            title.toUpperCase(),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppTheme.textSecondary,
              letterSpacing: 1.2,
            ),
          ),
        ),
      );

  Widget _menuSection(List<Widget> items) => Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.divider),
        ),
        child: Column(children: items),
      );

  Widget _menuTile(
      IconData icon, String label, String subtitle, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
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
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textPrimary)),
                  Text(subtitle,
                      style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.textSecondary)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded,
                size: 18, color: AppTheme.textLight),
          ],
        ),
      ),
    );
  }

  Widget _statsRow() => Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.divider),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 8),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _stat(
                '${widget.appState.wishlistProducts.length}', 'Wishlist'),
            Container(
                width: 1, height: 36, color: AppTheme.divider),
            _stat(
                '${widget.appState.addresses.length}', 'Addresses'),
          ],
        ),
      );

  Widget _stat(String value, String label) => Column(
        children: [
          Text(value,
              style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.primary)),
          const SizedBox(height: 3),
          Text(label,
              style: const TextStyle(
                  fontSize: 12, color: AppTheme.textSecondary)),
        ],
      );

  // ── Dialog / Sheet Methods ────────────────────────────────────────────────

  void _showAddresses(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx2, setModal) => DraggableScrollableSheet(
          initialChildSize: 0.6,
          maxChildSize: 0.92,
          minChildSize: 0.4,
          expand: false,
          builder: (_, sc) => Column(
            children: [
              const SizedBox(height: 12),
              Container(
                width: 36, height: 4,
                decoration: const BoxDecoration(
                    color: AppTheme.divider,
                    borderRadius: BorderRadius.all(Radius.circular(2))),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Row(
                  children: [
                    const Text('Saved Addresses',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () async {
                        await _showAddAddressForm(ctx2);
                        setModal(() {});
                      },
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Add New'),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: AppTheme.divider),
              Expanded(
                child: widget.appState.addresses.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.location_off_rounded,
                                size: 48, color: AppTheme.textLight),
                            const SizedBox(height: 12),
                            const Text('No saved addresses',
                                style: TextStyle(
                                    color: AppTheme.textSecondary,
                                    fontSize: 15)),
                            const SizedBox(height: 8),
                            ElevatedButton.icon(
                              onPressed: () async {
                                await _showAddAddressForm(ctx2);
                                setModal(() {});
                              },
                              icon: const Icon(Icons.add_location_alt_outlined),
                              label: const Text('Add Address'),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        controller: sc,
                        padding: const EdgeInsets.all(16),
                        itemCount: widget.appState.addresses.length,
                        itemBuilder: (_, i) {
                          final addr = widget.appState.addresses[i];
                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            decoration: BoxDecoration(
                              color: AppTheme.surface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: addr.isDefault
                                    ? AppTheme.primary
                                    : AppTheme.divider,
                                width: addr.isDefault ? 1.5 : 1,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.04),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        width: 34, height: 34,
                                        decoration: const BoxDecoration(
                                          color: AppTheme.primaryLight,
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(Icons.home_rounded,
                                            color: AppTheme.primary, size: 18),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(addr.name,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 14)),
                                      ),
                                      if (addr.isDefault)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: AppTheme.success.withValues(alpha: 0.1),
                                            borderRadius: BorderRadius.circular(6),
                                            border: Border.all(
                                                color: AppTheme.success.withValues(alpha: 0.3)),
                                          ),
                                          child: const Text('Default',
                                              style: TextStyle(
                                                  fontSize: 10,
                                                  color: AppTheme.success,
                                                  fontWeight: FontWeight.w700)),
                                        ),
                                      const SizedBox(width: 6),
                                      PopupMenuButton<String>(
                                        icon: const Icon(Icons.more_vert_rounded,
                                            size: 18, color: AppTheme.textSecondary),
                                        itemBuilder: (_) => [
                                          const PopupMenuItem(
                                              value: 'edit',
                                              child: Row(children: [
                                                Icon(Icons.edit_outlined, size: 16),
                                                SizedBox(width: 8),
                                                Text('Edit'),
                                              ])),
                                          const PopupMenuItem(
                                              value: 'default',
                                              child: Row(children: [
                                                Icon(Icons.check_circle_outline_rounded, size: 16),
                                                SizedBox(width: 8),
                                                Text('Set as Default'),
                                              ])),
                                          const PopupMenuItem(
                                              value: 'delete',
                                              child: Row(children: [
                                                Icon(Icons.delete_outline_rounded,
                                                    size: 16, color: Colors.red),
                                                SizedBox(width: 8),
                                                Text('Delete',
                                                    style: TextStyle(color: Colors.red)),
                                              ])),
                                        ],
                                        onSelected: (val) async {
                                          if (val == 'edit') {
                                            await _showAddAddressForm(context, existingAddr: addr);
                                            setModal(() {});
                                          } else if (val == 'delete') {
                                            widget.appState.removeAddressAt(i);
                                          } else if (val == 'default') {
                                            widget.appState.setDefaultAddress(i);
                                          }
                                          setModal(() {});
                                        },
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Text(addr.fullAddress,
                                      style: const TextStyle(
                                          fontSize: 13,
                                          color: AppTheme.textSecondary,
                                          height: 1.5)),
                                  if (addr.phone.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Row(children: [
                                      const Icon(Icons.phone_rounded,
                                          size: 12, color: AppTheme.textLight),
                                      const SizedBox(width: 4),
                                      Text(addr.phone,
                                          style: const TextStyle(
                                              fontSize: 12,
                                              color: AppTheme.textSecondary)),
                                    ]),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showAddAddressForm(BuildContext context, {Address? existingAddr}) async {
    final phoneCtrl = TextEditingController(text: existingAddr?.phone ?? widget.appState.userPhone);
    final line1Ctrl = TextEditingController(text: existingAddr?.addressLine1 ?? '');
    final line2Ctrl = TextEditingController(text: existingAddr?.addressLine2 ?? '');
    final cityCtrl = TextEditingController(text: existingAddr?.city ?? '');
    final districtCtrl = TextEditingController(text: existingAddr?.district ?? '');
    final stateCtrl = TextEditingController(text: existingAddr?.state ?? '');
    final pinCtrl = TextEditingController(text: existingAddr?.pincode ?? '');
    final formKey = GlobalKey<FormState>();

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).viewInsets.bottom,
        ),
        child: DraggableScrollableSheet(
          initialChildSize: 0.85,
          maxChildSize: 0.95,
          expand: false,
          builder: (_, sc) => Form(
            key: formKey,
            child: Column(
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 36, height: 4,
                  decoration: BoxDecoration(
                      color: AppTheme.divider,
                      borderRadius: BorderRadius.circular(2)),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(existingAddr == null ? 'Add New Address' : 'Edit Address',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                ),
                const Divider(height: 1, color: AppTheme.divider),
                Expanded(
                  child: ListView(
                    controller: sc,
                    padding: const EdgeInsets.all(16),
                    children: [
                      _addrField(
                        phoneCtrl,
                        '10-digit Phone Number',
                        Icons.phone_outlined,
                        keyboardType: TextInputType.number,
                        maxLength: 10,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(10),
                        ],
                        validator: (v) => PhoneUtils.validateTenDigit(v),
                      ),
                      const SizedBox(height: 12),
                      _addrField(line1Ctrl, 'Address Line 1', Icons.home_outlined,
                          validator: (v) => v!.isEmpty ? 'Required' : null),
                      const SizedBox(height: 12),
                      _addrField(line2Ctrl, 'Address Line 2 (Optional)',
                          Icons.apartment_outlined),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(
                            child: _addrField(cityCtrl, 'City', Icons.location_city_outlined,
                                validator: (v) => v!.isEmpty ? 'Required' : null)),
                        const SizedBox(width: 12),
                        Expanded(
                            child: _addrField(districtCtrl, 'District', Icons.map_outlined,
                                validator: (v) => v!.isEmpty ? 'Required' : null)),
                      ]),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(
                            child: _addrField(stateCtrl, 'State', Icons.map_outlined,
                                validator: (v) => v!.isEmpty ? 'Required' : null)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _addrField(pinCtrl, 'PIN Code', Icons.pin_drop_outlined,
                              keyboardType: TextInputType.number,
                              validator: (v) => v!.length != 6 ? 'Enter 6-digit PIN' : null)),
                      ]),
                      const SizedBox(height: 20),
                      ElevatedButton.icon(
                        onPressed: () async {
                          if (formKey.currentState!.validate()) {
                            final newAddr = Address(
                              id: existingAddr?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
                              name: existingAddr?.name ?? widget.appState.userName,
                              phone: phoneCtrl.text.trim(),
                              addressLine1: line1Ctrl.text.trim(),
                              addressLine2: line2Ctrl.text.trim(),
                              city: cityCtrl.text.trim(),
                              district: districtCtrl.text.trim(),
                              state: stateCtrl.text.trim(),
                              pincode: pinCtrl.text.trim(),
                              isDefault: existingAddr?.isDefault ?? widget.appState.addresses.isEmpty,
                            );
                            final err = existingAddr != null
                                ? await widget.appState.updateAddress(newAddr)
                                : await widget.appState.addAddress(newAddr);
                            if (!ctx.mounted) return;
                            if (err != null) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(err),
                                  backgroundColor: AppTheme.error,
                                ),
                              );
                              return;
                            }
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(existingAddr != null ? 'Address updated successfully!' : 'Address saved successfully!'),
                                backgroundColor: AppTheme.success,
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.save_rounded, size: 16),
                        label: const Text('Save Address'),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _addrField(TextEditingController ctrl, String hint, IconData icon,
      {TextInputType? keyboardType,
      int? maxLength,
      List<TextInputFormatter>? inputFormatters,
      String? Function(String?)? validator}) {
    return TextFormField(
      controller: ctrl,
      keyboardType: keyboardType,
      maxLength: maxLength,
      inputFormatters: inputFormatters,
      validator: validator,
      style: const TextStyle(fontSize: 14),
      decoration: InputDecoration(
        hintText: hint,
        counterText: '',
        prefixIcon: Icon(icon, size: 18, color: AppTheme.textSecondary),
        filled: true,
        fillColor: AppTheme.surfaceVariant,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppTheme.divider),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppTheme.divider),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppTheme.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppTheme.error),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
    );
  }

  void _showNotifications(BuildContext context) {
    bool offers = widget.appState.notifyOffers;
    bool reminders = widget.appState.notifyWishlist;
    bool newCols = widget.appState.notifyNewCollections;
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => StatefulBuilder(
        builder: (ctx, setB) => Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('Notifications',
                    style: TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                value: offers,
                onChanged: (v) {
                  setB(() => offers = v);
                  widget.appState.updateNotificationPreferences(offers: v);
                },
                title: const Text('Offers & Deals',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                subtitle: const Text('Active discounts, flash sales & deals'),
                activeColor: AppTheme.primary,
                contentPadding: EdgeInsets.zero,
              ),
              SwitchListTile(
                value: reminders,
                onChanged: (v) {
                  setB(() => reminders = v);
                  widget.appState.updateNotificationPreferences(wishlist: v);
                },
                title: const Text('Wishlist Alerts',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                subtitle:
                    const Text('Price drops, sales & low stock on saved items'),
                activeColor: AppTheme.primary,
                contentPadding: EdgeInsets.zero,
              ),
              SwitchListTile(
                value: newCols,
                onChanged: (v) {
                  setB(() => newCols = v);
                  widget.appState
                      .updateNotificationPreferences(newCollections: v);
                },
                title: const Text('New Collections',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                subtitle: const Text('New arrivals & latest collection drops'),
                activeColor: AppTheme.primary,
                contentPadding: EdgeInsets.zero,
              ),
              const SizedBox(height: 8),
              ElevatedButton(
                onPressed: () {
                  widget.appState.updateNotificationPreferences(
                    offers: offers,
                    wishlist: reminders,
                    newCollections: newCols,
                  );
                  Navigator.pop(ctx);
                },
                child: const Text('Save Preferences'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showChangePassword(BuildContext context) {
    final curr = TextEditingController();
    final newP = TextEditingController();
    final conf = TextEditingController();
    final fKey = GlobalKey<FormState>();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Change Password',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        content: SingleChildScrollView(
          child: Form(
            key: fKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: curr,
                  obscureText: true,
                  validator: (v) =>
                      v == null || v.isEmpty ? 'Required' : null,
                  decoration:
                      const InputDecoration(labelText: 'Current Password'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: newP,
                  obscureText: true,
                  validator: (v) {
                    if (v == null || v.isEmpty) return 'Required';
                    if (v.length < 6) return 'Minimum 6 characters';
                    return null;
                  },
                  decoration:
                      const InputDecoration(labelText: 'New Password'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: conf,
                  obscureText: true,
                  validator: (v) {
                    if (v == null || v.isEmpty) return 'Required';
                    if (v != newP.text) return 'Passwords do not match';
                    return null;
                  },
                  decoration: const InputDecoration(
                      labelText: 'Confirm New Password'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () {
              if (fKey.currentState!.validate()) {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Password updated successfully!'),
                    backgroundColor: AppTheme.success,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );
  }

  void _showHelpSupport(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.45,
        maxChildSize: 0.75,
        builder: (_, ctrl) => ListView(
          controller: ctrl,
          padding: const EdgeInsets.all(24),
          children: [
            const Text('Help & Support',
                style:
                    TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 20),
            const Text('Contact Us',
                style:
                    TextStyle(fontSize: 14, fontWeight: FontWeight.w700,
                        color: AppTheme.primary)),
            const SizedBox(height: 10),
            _contactRow(
              Icons.phone_rounded,
              'Phone',
              PhoneUtils.formatIndiaDisplay(
                  widget.appState.shopAboutInfo.primaryPhone),
            ),
            _contactRow(Icons.email_outlined, 'Email', 'support@sivasilks.com'),
            _contactRow(
              Icons.location_on_rounded,
              'Store',
              widget.appState.shopAboutInfo.locationTitle,
            ),
            _contactRow(
              Icons.access_time_rounded,
              'Hours',
              widget.appState.shopAboutInfo.workingHoursDisplay,
            ),
          ],
        ),
      ),
    );
  }

  Widget _contactRow(IconData icon, String label, String value) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          children: [
            Icon(icon, size: 18, color: AppTheme.primary),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(
                        fontSize: 11, color: AppTheme.textSecondary)),
                Text(value,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600)),
              ],
            ),
          ],
        ),
      );

  // ── User Details Card ──────────────────────────────────────────────────────
  Widget _buildUserDetailsCard() {
    final isLoggedIn = widget.appState.hasSession;
    final appDob = widget.appState.userDob;
    final appGender = widget.appState.userGender;

    final name = _nameCtrl.text.isNotEmpty
        ? _nameCtrl.text
        : (isLoggedIn && widget.appState.userName.isNotEmpty
            ? widget.appState.userName
            : 'Guest User');
    final email = _emailCtrl.text.isNotEmpty
        ? _emailCtrl.text
        : (isLoggedIn && widget.appState.userEmail.isNotEmpty
            ? widget.appState.userEmail
            : 'Not signed in');
    final phone = _phoneCtrl.text.isNotEmpty
        ? _phoneCtrl.text
        : (isLoggedIn && widget.appState.userPhone.isNotEmpty
            ? widget.appState.userPhone
            : '—');
    final dob = _dobCtrl.text.isNotEmpty
        ? _dobCtrl.text
        : (isLoggedIn && appDob.isNotEmpty ? appDob : '—');
    final gender = (_gender != null && _gender!.isNotEmpty)
        ? _gender!
        : (isLoggedIn && appGender.isNotEmpty ? appGender : '—');

    return Form(
      key: _formKey,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(16),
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
                Container(
                  width: 32, height: 32,
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.person_rounded,
                      size: 18, color: AppTheme.primary),
                ),
                const SizedBox(width: 10),
                const Text('Personal Details',
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primaryDark)),
                const Spacer(),
                GestureDetector(
                  onTap: () {
                    if (_isEditing) {
                        _saveInlineProfile();
                    } else {
                        setState(() => _isEditing = true);
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: _isEditing ? AppTheme.primary : AppTheme.primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: AppTheme.primary.withValues(alpha: 0.2)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                            _isEditing ? Icons.check_rounded : Icons.edit_outlined,
                            size: 12, 
                            color: _isEditing ? Colors.white : AppTheme.primary),
                        const SizedBox(width: 4),
                        Text(_isEditing ? 'Save' : 'Edit',
                            style: TextStyle(
                                fontSize: 11,
                                color: _isEditing ? Colors.white : AppTheme.primary,
                                fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Divider(height: 1, color: AppTheme.divider),
            const SizedBox(height: 12),
            _inlineRow(Icons.badge_outlined, 'Name', name, _nameCtrl, TextInputType.name),
            _inlineRow(Icons.email_outlined, 'Email', email, _emailCtrl, TextInputType.emailAddress, readOnly: true),
            _inlineRow(
              Icons.phone_rounded,
              'Phone',
              phone,
              _phoneCtrl,
              TextInputType.number,
              isPhone: true,
            ),
            _inlineDobRow(Icons.cake_outlined, 'DOB', dob, _dobCtrl),
            _inlineGenderRow(Icons.wc_rounded, 'Gender', gender),
          ],
        ),
      ),
    );
  }

  Future<void> _saveInlineProfile() async {
    if (!_formKey.currentState!.validate()) return;
    final err = await widget.appState.updateProfile(
      name:   _nameCtrl.text.trim(),
      phone:  _phoneCtrl.text.trim(),
      dob:    _dobCtrl.text.trim(),
      gender: _gender ?? '',
    );
    if (!mounted) return;
    setState(() {
      _isEditing = false;
      if (err == null) _syncFromAppState();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(err ?? 'Profile updated!'),
        backgroundColor: err != null ? AppTheme.error : AppTheme.success,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _inlineRow(IconData icon, String label, String displayValue,
      TextEditingController ctrl, TextInputType type,
      {bool readOnly = false, bool isPhone = false}) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Icon(icon, size: 16, color: AppTheme.primary),
            const SizedBox(width: 10),
            SizedBox(
              width: 60,
              child: Text(label,
                  style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                      fontWeight: FontWeight.w500)),
            ),
            Expanded(
              child: _isEditing && !readOnly
                  ? TextFormField(
                      controller: ctrl,
                      keyboardType: isPhone ? TextInputType.number : type,
                      maxLength: isPhone ? 10 : null,
                      inputFormatters: isPhone
                          ? [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(10),
                            ]
                          : null,
                      validator: isPhone
                          ? (v) => PhoneUtils.validateTenDigit(v)
                          : null,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
                      decoration: InputDecoration(
                          hintText: isPhone ? '10-digit phone' : 'Enter $label',
                          counterText: '',
                          hintStyle: const TextStyle(fontSize: 13, color: AppTheme.textLight, fontWeight: FontWeight.w400),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                          border: const UnderlineInputBorder(borderSide: BorderSide(color: AppTheme.divider)),
                          focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: AppTheme.primary)),
                      ),
                    )
                  : Text(displayValue,
                      style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textPrimary),
                      overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      );
  }

  Widget _inlineDobRow(IconData icon, String label, String displayValue, TextEditingController ctrl) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Icon(icon, size: 16, color: AppTheme.primary),
            const SizedBox(width: 10),
            SizedBox(
              width: 60,
              child: Text(label,
                  style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                      fontWeight: FontWeight.w500)),
            ),
            Expanded(
              child: _isEditing
                  ? TextFormField(
                      controller: ctrl,
                      readOnly: true,
                      onTap: () async {
                        final date = await showDatePicker(
                          context: context,
                          initialDate: DateTime.now().subtract(const Duration(days: 365 * 18)),
                          firstDate: DateTime(1900),
                          lastDate: DateTime.now(),
                          builder: (context, child) {
                            return Theme(
                              data: Theme.of(context).copyWith(
                                colorScheme: const ColorScheme.light(
                                  primary: AppTheme.primary,
                                  onPrimary: Colors.white,
                                  onSurface: AppTheme.textPrimary,
                                ),
                              ),
                              child: child!,
                            );
                          },
                        );
                        if (date != null) {
                          setState(() {
                            ctrl.text = "${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}";
                          });
                        }
                      },
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
                      decoration: const InputDecoration(
                          hintText: 'Select DOB',
                          hintStyle: TextStyle(fontSize: 13, color: AppTheme.textLight, fontWeight: FontWeight.w400),
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                          border: UnderlineInputBorder(borderSide: BorderSide(color: AppTheme.divider)),
                          focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: AppTheme.primary)),
                      ),
                    )
                  : Text(displayValue,
                      style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textPrimary),
                      overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      );
  }

  Widget _inlineGenderRow(IconData icon, String label, String displayValue) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Icon(icon, size: 16, color: AppTheme.primary),
            const SizedBox(width: 10),
            SizedBox(
              width: 60,
              child: Text(label,
                  style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                      fontWeight: FontWeight.w500)),
            ),
            Expanded(
              child: _isEditing
                  ? DropdownButtonFormField<String>(
                      value: _gender,
                      hint: const Text(
                        'Select gender',
                        style: TextStyle(fontSize: 13, color: AppTheme.textLight, fontWeight: FontWeight.w400),
                      ),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
                      decoration: const InputDecoration(
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                          border: UnderlineInputBorder(borderSide: BorderSide(color: AppTheme.divider)),
                      ),
                      items: _genderOptions.map((g) => DropdownMenuItem(value: g, child: Text(g))).toList(),
                      onChanged: (v) => setState(() => _gender = v),
                    )
                  : Text(displayValue,
                      style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textPrimary),
                      overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      );
  }

  void _showAbout(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('About Siva Silks',
            style: TextStyle(fontWeight: FontWeight.w700)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Version: 1.0.0',
                style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            const Text('© 2025 Siva Silks. All rights reserved.'),
            const SizedBox(height: 8),
            Text('Crafting fashion excellence for ${DateTime.now().year - 2005} years.',
                style: const TextStyle(fontStyle: FontStyle.italic)),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  // ── Gallery photo picker (high clarity) ───────────────────────────────────
  Future<void> _pickPhoto() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 95,
      maxWidth: 1400,
      maxHeight: 1400,
    );
    if (picked != null && mounted) {
      final file = File(picked.path);
      setState(() => _profilePhoto = file);

      if (widget.appState.hasSession) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Uploading crisp profile picture...')),
        );
        final err = await widget.appState.uploadProfileImage(file);
        if (mounted) {
          if (err != null) {
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(err)));
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Profile updated successfully!')),
            );
          }
        }
      }
    }
  }

  void _openPhotoPreview(BuildContext context, String displayName) {
    final memBytes = _decodedProfileBytes();
    if (_profilePhoto == null && memBytes == null) {
      _pickPhoto();
      return;
    }

    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.88),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  displayName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              width: 300,
              height: 300,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: AppTheme.secondary, width: 3),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.45),
                    blurRadius: 24,
                  ),
                ],
              ),
              child: InteractiveViewer(
                minScale: 1.0,
                maxScale: 4.0,
                child: _profilePhoto != null
                    ? Image.file(
                        _profilePhoto!,
                        fit: BoxFit.cover,
                        filterQuality: FilterQuality.high,
                      )
                    : Image.memory(
                        memBytes!,
                        fit: BoxFit.cover,
                        filterQuality: FilterQuality.high,
                        gaplessPlayback: true,
                      ),
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                _pickPhoto();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.secondary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
              icon: const Icon(Icons.camera_alt_rounded, size: 18),
              label: const Text('Change Photo'),
            ),
          ],
        ),
      ),
    );
  }

  // ── Auth dropdown menu ────────────────────────────────────────────────────
  void _showAuthMenu(BuildContext context) {
    final isLoggedIn = widget.appState.isLoggedIn;
    final isAdmin = widget.appState.isAdmin;
    final hasSession = widget.appState.hasSession;
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36, height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                    color: AppTheme.divider,
                    borderRadius: BorderRadius.circular(2)),
              ),
              if (!hasSession) ...[
                _authMenuTile(
                  ctx,
                  icon: Icons.login_rounded,
                  label: 'Log In',
                  subtitle: 'Sign in to your account',
                  color: AppTheme.accent,
                  onTap: () {
                    Navigator.pop(ctx);
                    _goToLogin(context);
                  },
                ),
                _authMenuTile(
                  ctx,
                  icon: Icons.person_add_rounded,
                  label: 'Sign Up',
                  subtitle: 'Create a new account',
                  color: AppTheme.accent,
                  onTap: () {
                    Navigator.pop(ctx);
                    _goToSignUp(context);
                  },
                ),
              ],
              if (isAdmin)
                _authMenuTile(
                  ctx,
                  icon: Icons.admin_panel_settings_rounded,
                  label: 'Admin Catalog Studio',
                  subtitle: 'Dashboard, Add Products & Catalog',
                  color: AppTheme.primaryDark,
                  onTap: () {
                    Navigator.pop(ctx);
                    _openAdminStudio(context);
                  },
                ),
              if (hasSession) ...[
                _authMenuTile(
                  ctx,
                  icon: Icons.logout_rounded,
                  label: 'Log Out',
                  subtitle: isAdmin
                      ? 'Sign out of Admin Studio'
                      : 'Sign out of your account',
                  color: AppTheme.primaryDark,
                  onTap: () async {
                    Navigator.pop(ctx);
                    await widget.appState.logout();
                  },
                ),
              ],
              if (isLoggedIn) ...[
                _authMenuTile(
                  ctx,
                  icon: Icons.person_remove_rounded,
                  label: 'Delete Account',
                  subtitle: 'Permanently remove your account',
                  color: AppTheme.error,
                  onTap: () {
                    Navigator.pop(ctx);
                    _showDeleteAccountDialog(context);
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _authMenuTile(BuildContext ctx,
      {required IconData icon,
      required String label,
      required String subtitle,
      required Color color,
      required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 44, height: 44,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: color)),
                  Text(subtitle,
                      style: const TextStyle(
                          fontSize: 12, color: AppTheme.textSecondary)),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded,
                color: AppTheme.textLight, size: 18),
          ],
        ),
      ),
    );
  }

  void _showDeleteAccountDialog(BuildContext context) {
    final passwordController = TextEditingController();
    bool obscurePassword = true;

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          scrollable: true,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text(
            'Delete Account',
            style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.error),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'This action is permanent and cannot be undone. All your data will be removed.',
                style: TextStyle(height: 1.4, fontSize: 13),
              ),
              const SizedBox(height: 16),
              const Text(
                'Enter your password to confirm:',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: passwordController,
                obscureText: obscurePassword,
                decoration: InputDecoration(
                  hintText: 'Password',
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 12),
                  suffixIcon: IconButton(
                    icon: Icon(obscurePassword
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined),
                    onPressed: () =>
                        setDialogState(() => obscurePassword = !obscurePassword),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Cancel',
                  style: TextStyle(color: AppTheme.textSecondary)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.error,
                minimumSize: const Size(0, 42),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              ),
              onPressed: () async {
                final pwd = passwordController.text.trim();
                if (pwd.isEmpty) return;
                final messenger = ScaffoldMessenger.of(context);
                final navigator = Navigator.of(context);
                Navigator.pop(dialogCtx);
                final err = await widget.appState.deleteAccount(pwd);
                if (err != null) {
                  messenger.showSnackBar(SnackBar(
                    content: Text(err),
                    backgroundColor: AppTheme.error,
                  ));
                } else {
                  messenger.showSnackBar(const SnackBar(
                    content: Text('Account and all data deleted permanently.'),
                    backgroundColor: AppTheme.success,
                  ));
                  navigator.popUntil((route) => route.isFirst);
                }
              },
              child: const Text('Delete Forever',
                  style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  void _goToLogin(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LoginScreen(
          appState: widget.appState,
          onSuccess: () {
            // Pop the login screen — _onAuthChanged listener rebuilds profile
            Navigator.pop(context);
          },
          onGoSignUp: () {
            Navigator.pop(context);
            _goToSignUp(context);
          },
        ),
      ),
    );
  }

  void _goToSignUp(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SignUpScreen(
          appState: widget.appState,
          onSuccess: () {
            Navigator.pop(context);
            _goToLogin(context);
          },
          onGoLogin: () {
            Navigator.pop(context);
            _goToLogin(context);
          },
        ),
      ),
    );
  }

  void _openAdminStudio(BuildContext context) {
    if (!widget.appState.isAdmin) return;
    if (widget.onOpenAdminStudio != null) {
      widget.onOpenAdminStudio!();
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AdminShellScreen(appState: widget.appState),
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  BUILD
  // ══════════════════════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    final hasSession = widget.appState.hasSession;
    final isAdmin = widget.appState.isAdmin;
    final displayName = hasSession && widget.appState.userName.isNotEmpty
        ? widget.appState.userName
        : 'Guest User';
    final displayEmail = hasSession && widget.appState.userEmail.isNotEmpty
        ? widget.appState.userEmail
        : 'Not signed in';

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: CustomScrollView(
        slivers: [
          // ── Header with photo, name, dropdown button ──────────────────────
          SliverToBoxAdapter(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppTheme.primaryDark, AppTheme.primary],
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                  child: Column(
                    children: [
                      // Top bar: title + dropdown menu button
                      Row(
                        children: [
                          const Text(
                            'PROFILE',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 2,
                            ),
                          ),
                          const Spacer(),
                          // Dropdown menu icon — neutral icon, always same
                          GestureDetector(
                            onTap: () => _showAuthMenu(context),
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.3)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.tune_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    hasSession ? 'Account' : 'Sign In',
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(width: 2),
                                  const Icon(Icons.expand_more_rounded,
                                      color: Colors.white70, size: 14),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      // Avatar + name row
                      Row(
                        children: [
                          // Profile photo — tap avatar to preview full-res, tap camera badge to change
                          Stack(
                            children: [
                              GestureDetector(
                                onTap: () =>
                                    _openPhotoPreview(context, displayName),
                                child: Container(
                                  width: 84,
                                  height: 84,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                        color: AppTheme.secondary, width: 3),
                                    boxShadow: [
                                      BoxShadow(
                                        color:
                                            Colors.black.withValues(alpha: 0.2),
                                        blurRadius: 12,
                                        offset: const Offset(0, 4),
                                      )
                                    ],
                                  ),
                                  child: ClipOval(
                                    child: _profilePhoto != null
                                        ? Image.file(
                                            _profilePhoto!,
                                            fit: BoxFit.cover,
                                            filterQuality: FilterQuality.high,
                                            width: 84,
                                            height: 84,
                                          )
                                        : (_decodedProfileBytes() != null
                                            ? Image.memory(
                                                _decodedProfileBytes()!,
                                                fit: BoxFit.cover,
                                                filterQuality:
                                                    FilterQuality.high,
                                                gaplessPlayback: true,
                                                width: 84,
                                                height: 84,
                                              )
                                            : Container(
                                                color: AppTheme.primaryLight,
                                                child: Center(
                                                  child: Text(
                                                    displayName.isNotEmpty
                                                        ? displayName[0]
                                                            .toUpperCase()
                                                        : 'G',
                                                    style: const TextStyle(
                                                      fontSize: 32,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      color: AppTheme.primary,
                                                    ),
                                                  ),
                                                ),
                                              )),
                                  ),
                                ),
                              ),
                              // Camera edit badge
                              Positioned(
                                right: 0,
                                bottom: 0,
                                child: GestureDetector(
                                  onTap: _pickPhoto,
                                  child: Container(
                                    width: 28,
                                    height: 28,
                                    decoration: BoxDecoration(
                                      color: AppTheme.secondary,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                          color: AppTheme.primaryDark,
                                          width: 2),
                                    ),
                                    child: const Icon(
                                      Icons.camera_alt_rounded,
                                      size: 14,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 18),
                          // Name & email
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        displayName,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 22,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 0.3,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (isAdmin) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 7, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFFE082),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: const Text(
                                          'ADMIN',
                                          style: TextStyle(
                                            color: AppTheme.primaryDark,
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: 0.7,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  displayEmail,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.75),
                                    fontSize: 12,
                                  ),
                                ),

                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // ── Stats row (with top spacing from header) ──────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, 20, 0, 8),
              child: _statsRow(),
            ),
          ),



          // ── User Details Card ──────────────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: _buildUserDetailsCard(),
            ),
          ),

          // ── Menu sections ─────────────────────────────────────────────────
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 8),
                _sectionLabel('Account'),
                _menuSection([
                  _menuTile(Icons.location_on_outlined, 'Saved Addresses',
                      'Manage addresses',
                      () => _showAddresses(context)),
                  const Divider(height: 1, indent: 16, endIndent: 16,
                      color: AppTheme.divider),
                  _menuTile(Icons.lock_outline_rounded, 'Change Password',
                      'Update your password',
                      () => _showChangePassword(context)),
                ]),
                const SizedBox(height: 16),
                _sectionLabel('Preferences'),
                _menuSection([
                  _menuTile(Icons.notifications_outlined, 'Notifications',
                      'Manage notification settings',
                      () => _showNotifications(context)),
                ]),
                const SizedBox(height: 16),
                if (isAdmin) ...[
                  _sectionLabel('Store Administration'),
                  _menuSection([
                    _menuTile(
                      Icons.admin_panel_settings_outlined,
                      'Admin Catalog Studio',
                      'Dashboard, Add Products & Catalog',
                      () => _openAdminStudio(context),
                    ),
                  ]),
                  const SizedBox(height: 16),
                ],
                _sectionLabel('Support'),
                _menuSection([
                  _menuTile(Icons.help_outline_rounded, 'Help & Support',
                      'Contact & store info',
                      () => _showHelpSupport(context)),
                  const Divider(height: 1, indent: 16, endIndent: 16,
                      color: AppTheme.divider),
                  _menuTile(Icons.info_outline_rounded, 'About',
                      'App version & legal info',
                      () => _showAbout(context)),
                ]),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Notification Panel (used from Home) ──────────────────────────────────────

class NotificationPanel extends StatelessWidget {
  final AppState appState;
  final VoidCallback? onViewOffers;

  const NotificationPanel({
    super.key,
    required this.appState,
    this.onViewOffers,
  });

  (IconData, Color) _styleForKind(StoreNotificationKind kind) {
    switch (kind) {
      case StoreNotificationKind.offer:
        return (Icons.local_offer_rounded, const Color(0xFFD93848));
      case StoreNotificationKind.wishlistDrop:
        return (Icons.favorite_rounded, const Color(0xFFC2185B));
      case StoreNotificationKind.wishlistLowStock:
        return (Icons.warning_amber_rounded, const Color(0xFFE65100));
      case StoreNotificationKind.newArrival:
        return (Icons.new_releases_rounded, AppTheme.primary);
    }
  }

  String _formatRelativeTime(DateTime createdAt) {
    final diff = DateTime.now().difference(createdAt);
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${createdAt.day}/${createdAt.month}/${createdAt.year}';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final notifications = appState.liveNotifications;
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          maxChildSize: 0.92,
          builder: (_, ctrl) => Column(
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                child: Row(
                  children: [
                    const Text('Notifications',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w700)),
                    const SizedBox(width: 8),
                    if (appState.unreadNotificationCount > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFD93848),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${appState.unreadNotificationCount} new',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    const Spacer(),
                    if (notifications.isNotEmpty)
                      TextButton(
                        onPressed: () async {
                          final err = await appState.markAllNotificationsRead();
                          if (err != null && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(err),
                                backgroundColor: AppTheme.error,
                              ),
                            );
                          }
                        },
                        child: const Text('Mark all read',
                            style: TextStyle(
                                color: AppTheme.primary, fontSize: 12)),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1, color: AppTheme.divider),
              Expanded(
                child: notifications.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: const [
                              Icon(Icons.notifications_off_outlined,
                                  size: 44, color: AppTheme.textLight),
                              SizedBox(height: 12),
                              Text(
                                'No real-time notifications yet',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'Live alerts appear automatically when new dresses arrive, wishlist items drop in price or run low on stock, or store offers go live.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.textSecondary,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.separated(
                        controller: ctrl,
                        padding: const EdgeInsets.all(12),
                        itemCount: notifications.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 6),
                        itemBuilder: (_, i) {
                          final n = notifications[i];
                          final unread = !appState.isNotificationRead(n.id);
                          final (icon, accent) = _styleForKind(n.kind);
                          return InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () async {
                              final err =
                                  await appState.markNotificationRead(n.id);
                              if (!context.mounted) return;
                              if (err != null) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(err),
                                    backgroundColor: AppTheme.error,
                                  ),
                                );
                              }
                              if (n.product != null) {
                                Navigator.pop(context);
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ProductDetailScreen(
                                      product: n.product!,
                                      appState: appState,
                                    ),
                                  ),
                                );
                              } else if (onViewOffers != null) {
                                Navigator.pop(context);
                                onViewOffers!();
                              }
                            },
                            child: Container(
                              decoration: BoxDecoration(
                                color: unread
                                    ? accent.withValues(alpha: 0.06)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: unread
                                      ? accent.withValues(alpha: 0.18)
                                      : Colors.transparent,
                                ),
                              ),
                              child: ListTile(
                                leading: Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: accent.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(icon, color: accent, size: 21),
                                ),
                                title: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          margin: const EdgeInsets.only(bottom: 4),
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 7, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: accent,
                                            borderRadius: BorderRadius.circular(5),
                                          ),
                                          child: Text(
                                            n.badge,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 8.5,
                                              fontWeight: FontWeight.w900,
                                              letterSpacing: 0.6,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Padding(
                                          padding: const EdgeInsets.only(bottom: 4),
                                          child: Text(
                                            _formatRelativeTime(n.createdAt),
                                            style: const TextStyle(
                                              fontSize: 10,
                                              color: AppTheme.textLight,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    Text(
                                      n.title,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: unread
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        color: AppTheme.textPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                                subtitle: Padding(
                                  padding: const EdgeInsets.only(top: 3),
                                  child: Text(
                                    n.body,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppTheme.textSecondary,
                                      height: 1.38,
                                    ),
                                  ),
                                ),
                                trailing: unread
                                    ? Container(
                                        width: 8,
                                        height: 8,
                                        decoration: BoxDecoration(
                                          color: accent,
                                          shape: BoxShape.circle,
                                        ),
                                      )
                                    : const Icon(Icons.chevron_right_rounded,
                                        size: 18, color: AppTheme.textLight),
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 6),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
