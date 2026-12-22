import 'package:flutter/material.dart';

import '../../data/app_state.dart';
import '../../models/models.dart';
import '../../theme/app_theme.dart';

class ManageNotificationsScreen extends StatefulWidget {
  final AppState appState;

  const ManageNotificationsScreen({super.key, required this.appState});

  @override
  State<ManageNotificationsScreen> createState() =>
      _ManageNotificationsScreenState();
}

class _ManageNotificationsScreenState extends State<ManageNotificationsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedKind = 'All';

  static const List<String> _kindFilters = [
    'All',
    'Offers',
    'New Collections',
    'Price Drop',
    'Low Stock',
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  (IconData, Color) _styleForKind(StoreNotificationKind kind) {
    switch (kind) {
      case StoreNotificationKind.offer:
        return (Icons.local_offer_rounded, AppTheme.secondary);
      case StoreNotificationKind.newArrival:
        return (Icons.auto_awesome_rounded, AppTheme.primary);
      case StoreNotificationKind.wishlistDrop:
        return (Icons.trending_down_rounded, const Color(0xFF2E7D32));
      case StoreNotificationKind.wishlistLowStock:
        return (Icons.inventory_2_rounded, const Color(0xFFE65100));
    }
  }

  String _filterLabelForKind(StoreNotificationKind kind) {
    switch (kind) {
      case StoreNotificationKind.offer:
        return 'Offers';
      case StoreNotificationKind.newArrival:
        return 'New Collections';
      case StoreNotificationKind.wishlistDrop:
        return 'Price Drop';
      case StoreNotificationKind.wishlistLowStock:
        return 'Low Stock';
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

  Future<void> _confirmDeleteNotification(StoreNotification n) async {
    await showDialog<void>(
      context: context,
      builder: (dCtx) {
        bool deleting = false;
        return StatefulBuilder(
          builder: (dCtx, setDialogState) => AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: const Row(
              children: [
                Icon(Icons.delete_sweep_rounded,
                    color: AppTheme.error, size: 22),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Delete Notification?',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.error,
                    ),
                  ),
                ),
              ],
            ),
            content: Text(
              'Remove "${n.title}" from displayed live notifications?',
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.45,
                color: AppTheme.textSecondary,
              ),
            ),
            actions: [
              TextButton(
                onPressed: deleting ? null : () => Navigator.pop(dCtx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.error,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(94, 40),
                ),
                onPressed: deleting
                    ? null
                    : () async {
                        setDialogState(() => deleting = true);
                        final messenger = ScaffoldMessenger.of(context);
                        final err = await widget.appState
                            .deleteStoreNotification(n.id);
                        if (dCtx.mounted) Navigator.pop(dCtx);
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(err ?? 'Notification deleted.'),
                            backgroundColor:
                                err != null ? AppTheme.error : AppTheme.success,
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                child: Text(deleting ? 'Deleting...' : 'Delete'),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.primaryDark,
        foregroundColor: Colors.white,
        title: const Text(
          'Live Notifications',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
      ),
      body: AnimatedBuilder(
        animation: widget.appState,
        builder: (context, _) {
          final allNotifs = widget.appState.allStoreNotifications;
          final q = _searchQuery.trim().toLowerCase();
          final qTokens =
              q.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();

          final filtered = allNotifs.where((n) {
            if (_selectedKind != 'All' &&
                _filterLabelForKind(n.kind) != _selectedKind) {
              return false;
            }
            if (qTokens.isEmpty) return true;
            final haystack = [
              n.title,
              n.body,
              n.badge,
              n.product?.name ?? '',
              _filterLabelForKind(n.kind),
            ].join(' ').toLowerCase();
            return qTokens.every(haystack.contains);
          }).toList();

          return Column(
            children: [
              // Summary Header + Send CTA
              Container(
                margin: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppTheme.primaryDark, AppTheme.primary],
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD93848).withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.notifications_active_rounded,
                          color: Color(0xFFFFD54F), size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${allNotifs.length} Displayed Notifications',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Manage active alerts or send a live broadcast',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: () =>
                          showSendNotificationDialog(context, widget.appState),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.secondary,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      icon: const Icon(Icons.send_rounded, size: 15),
                      label: const Text(
                        'Send',
                        style: TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),

              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  decoration: InputDecoration(
                    hintText: 'Search notifications by title, badge, message...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    isDense: true,
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                  ),
                ),
              ),

              SizedBox(
                height: 40,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                  itemCount: _kindFilters.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, idx) {
                    final filter = _kindFilters[idx];
                    final selected = _selectedKind == filter;
                    return ChoiceChip(
                      label: Text(filter),
                      selected: selected,
                      selectedColor: AppTheme.primaryDark,
                      backgroundColor: AppTheme.surface,
                      side: BorderSide(
                        color:
                            selected ? AppTheme.primaryDark : AppTheme.divider,
                      ),
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: selected ? Colors.white : AppTheme.textSecondary,
                      ),
                      onSelected: (_) => setState(() => _selectedKind = filter),
                    );
                  },
                ),
              ),

              Expanded(
                child: filtered.isEmpty
                    ? const Center(
                        child: Text(
                          'No live notifications found.',
                          style: TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 14,
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                        itemCount: filtered.length,
                        itemBuilder: (_, idx) {
                          final n = filtered[idx];
                          final (icon, accent) = _styleForKind(n.kind);
                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppTheme.surface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppTheme.divider),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    color: accent.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                  child: Icon(icon, color: accent, size: 20),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 7, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: accent,
                                              borderRadius:
                                                  BorderRadius.circular(5),
                                            ),
                                            child: Text(
                                              n.badge,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 8.5,
                                                fontWeight: FontWeight.w900,
                                                letterSpacing: 0.5,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            _formatRelativeTime(n.createdAt),
                                            style: const TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w600,
                                              color: AppTheme.textLight,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 5),
                                      Text(
                                        n.title,
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w800,
                                          color: AppTheme.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        n.body,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppTheme.textSecondary,
                                          height: 1.35,
                                        ),
                                      ),
                                      if (n.product != null) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          'Linked: ${n.product!.name}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: accent,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Delete notification',
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    size: 19,
                                    color: AppTheme.error,
                                  ),
                                  onPressed: () =>
                                      _confirmDeleteNotification(n),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

Future<void> showSendNotificationDialog(
  BuildContext context,
  AppState appState,
) async {
  final titleCtrl = TextEditingController();
  final bodyCtrl = TextEditingController();
  final formKey = GlobalKey<FormState>();
  var selectedKind = StoreNotificationKind.offer;
  Product? selectedProduct;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        scrollable: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Send Live Notification',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        content: SizedBox(
          width: 340,
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<StoreNotificationKind>(
                  value: selectedKind,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: const [
                    DropdownMenuItem(
                      value: StoreNotificationKind.offer,
                      child: Text('Offers & Deals'),
                    ),
                    DropdownMenuItem(
                      value: StoreNotificationKind.newArrival,
                      child: Text('New Collections'),
                    ),
                    DropdownMenuItem(
                      value: StoreNotificationKind.wishlistDrop,
                      child: Text('Wishlist Price Drop'),
                    ),
                    DropdownMenuItem(
                      value: StoreNotificationKind.wishlistLowStock,
                      child: Text('Low Stock Alert'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => selectedKind = v);
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<Product?>(
                  value: selectedProduct,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Link Product (Optional)',
                  ),
                  items: [
                    const DropdownMenuItem<Product?>(
                      value: null,
                      child: Text('Storewide Announcement'),
                    ),
                    ...appState.products.take(25).map(
                          (p) => DropdownMenuItem<Product?>(
                            value: p,
                            child: Text(
                              '${p.name} (₹${p.price.toInt()})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                  ],
                  onChanged: (p) => setDialogState(() => selectedProduct = p),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Notification Title *',
                    hintText: 'e.g. Festive Silk Flat 25% Off',
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Enter a title' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: bodyCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Message *',
                    hintText: 'Enter live announcement details...',
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Enter a message'
                      : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: const Size(110, 42)),
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              await appState.sendStoreNotification(
                title: titleCtrl.text.trim(),
                body: bodyCtrl.text.trim(),
                kind: selectedKind,
                product: selectedProduct,
              );
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Live notification published to users!'),
                    backgroundColor: AppTheme.success,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            child: const Text('Send Live'),
          ),
        ],
      ),
    ),
  );
}
