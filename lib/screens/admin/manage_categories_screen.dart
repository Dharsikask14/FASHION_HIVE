import 'package:flutter/material.dart';

import '../../data/app_state.dart';
import '../../models/models.dart';
import '../../theme/app_theme.dart';
import '../../widgets/low_stock_blink_indicator.dart';
import '../../widgets/product_card.dart';
import '../product_detail_screen.dart';
import 'manage_categories_dialog.dart';

class ManageCategoriesScreen extends StatefulWidget {
  final AppState appState;

  const ManageCategoriesScreen({super.key, required this.appState});

  @override
  State<ManageCategoriesScreen> createState() => _ManageCategoriesScreenState();
}

class _ManageCategoriesScreenState extends State<ManageCategoriesScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedGender = 'All';

  static const List<String> _genderFilters = [
    'All',
    'Women',
    'Men',
    'Kids',
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  static const Map<String, ({String iconKey, int color})> _builtInMeta = {
    'Sarees': (iconKey: 'auto_awesome', color: 0xFF2A8F8F),
    'Lehengas': (iconKey: 'star', color: 0xFF6A1B9A),
    'Suits': (iconKey: 'checkroom', color: 0xFF00838F),
    'Kurtis': (iconKey: 'woman', color: 0xFF558B2F),
    "Men's Ethnic": (iconKey: 'man', color: 0xFF1565C0),
    "Men's Casual": (iconKey: 'style', color: 0xFF37474F),
    'Footwear': (iconKey: 'hiking', color: 0xFF1C3F66),
    "Kids' Wear": (iconKey: 'child_care', color: 0xFF00897B),
  };

  ({IconData icon, Color color, List<String> genders, bool isCustom})
      _metaForCategory(String categoryName) {
    final custom = widget.appState.customCategories.where(
      (c) => c.name.toLowerCase() == categoryName.toLowerCase(),
    );
    if (custom.isNotEmpty) {
      final c = custom.first;
      return (
        icon: categoryIconForKey(c.iconKey),
        color: Color(c.colorValue),
        genders: c.genders,
        isCustom: true,
      );
    }
    final builtIn = _builtInMeta[categoryName];
    final allowedGenders = <String>[
      for (final g in const ['Women', 'Men', 'Kids'])
        if (widget.appState.categoriesForGenderTab(g).contains(categoryName)) g,
    ];
    return (
      icon: categoryIconForKey(builtIn?.iconKey ?? 'checkroom'),
      color: Color(builtIn?.color ?? 0xFF2E5B8A),
      genders: allowedGenders.isEmpty ? const ['All'] : allowedGenders,
      isCustom: false,
    );
  }

  bool _productMatchesQuery(Product p, String q) {
    final tokens = q
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
    if (tokens.isEmpty) return true;
    final genderHits = <String>[
      for (final g in const ['Women', 'Men', 'Kids'])
        if (widget.appState.productMatchesGenderFilter(p, g)) g.toLowerCase(),
    ];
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
      ...genderHits,
    ].join(' ').toLowerCase();
    return tokens.every(haystack.contains);
  }

  bool _categoryMatchesGenderFilter(String categoryName, List<String> metaGenders) {
    if (_selectedGender == 'All') return true;
    if (widget.appState.categoriesForGenderTab(_selectedGender).contains(categoryName)) {
      return true;
    }
    if (metaGenders.contains(_selectedGender) || metaGenders.contains('Unisex')) {
      return true;
    }
    return widget.appState.products.any(
      (p) =>
          p.category == categoryName &&
          widget.appState.productMatchesGenderFilter(p, _selectedGender),
    );
  }

  Map<String, List<Product>> _groupProductsByGender(
    String categoryName, {
    String genderFilter = 'All',
    String query = '',
  }) {
    var catProducts = widget.appState.products
        .where((p) => p.category == categoryName)
        .toList();

    if (genderFilter != 'All') {
      catProducts = catProducts
          .where((p) => widget.appState.productMatchesGenderFilter(p, genderFilter))
          .toList();
    }

    final q = query.trim().toLowerCase();
    if (q.isNotEmpty) {
      final matching =
          catProducts.where((p) => _productMatchesQuery(p, q)).toList();
      if (matching.isNotEmpty) {
        catProducts = matching;
      } else {
        // Keep category's gender-filtered items only if category name itself matches query
        final meta = _metaForCategory(categoryName);
        final catHaystack =
            '${categoryName.toLowerCase()} ${meta.genders.join(' ').toLowerCase()}';
        final tokens = q.split(RegExp(r'\s+')).where((t) => t.isNotEmpty);
        final catSelfMatches = tokens.every(catHaystack.contains);
        if (!catSelfMatches) {
          catProducts = [];
        }
      }
    }

    final grouped = <String, List<Product>>{
      'Women': [],
      'Men': [],
      'Kids': [],
      'Other': [],
    };

    for (final p in catProducts) {
      final isWomen = widget.appState.productMatchesGenderFilter(p, 'Women');
      final isMen = widget.appState.productMatchesGenderFilter(p, 'Men');
      final isKids = widget.appState.productMatchesGenderFilter(p, 'Kids');

      if (genderFilter == 'Women' && isWomen) {
        grouped['Women']!.add(p);
      } else if (genderFilter == 'Men' && isMen) {
        grouped['Men']!.add(p);
      } else if (genderFilter == 'Kids' && isKids) {
        grouped['Kids']!.add(p);
      } else if (isKids) {
        grouped['Kids']!.add(p);
      } else if (isWomen) {
        grouped['Women']!.add(p);
      } else if (isMen) {
        grouped['Men']!.add(p);
      } else {
        grouped['Other']!.add(p);
      }
    }

    grouped.removeWhere((_, list) => list.isEmpty);
    return grouped;
  }

  Future<void> _confirmDeleteCategory(
    String categoryName,
    int productCount,
  ) async {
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
                    'Delete Category?',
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
              productCount > 0
                  ? 'Remove category "$categoryName"? It currently has $productCount product(s). Those products will stay in the catalog until moved or edited.'
                  : 'Remove category "$categoryName" from the store?',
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
                            .deleteCategoryByName(categoryName);
                        if (dCtx.mounted) Navigator.pop(dCtx);
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              err ?? 'Deleted category "$categoryName".',
                            ),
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
          'Manage Categories',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
      ),
      body: AnimatedBuilder(
        animation: widget.appState,
        builder: (context, _) {
          final allCats =
              widget.appState.allCategories.where((c) => c != 'All').toList();
          final q = _searchQuery.trim().toLowerCase();
          final qTokens =
              q.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
          final filteredCats = allCats.where((c) {
            final meta = _metaForCategory(c);
            if (!_categoryMatchesGenderFilter(c, meta.genders)) {
              return false;
            }
            if (qTokens.isEmpty) return true;
            final catHaystack =
                '${c.toLowerCase()} ${meta.genders.join(' ').toLowerCase()}';
            if (qTokens.every(catHaystack.contains)) return true;
            return widget.appState.products.any((p) {
              if (p.category != c) return false;
              if (_selectedGender != 'All' &&
                  !widget.appState
                      .productMatchesGenderFilter(p, _selectedGender)) {
                return false;
              }
              return _productMatchesQuery(p, q);
            });
          }).toList();

          return Column(
            children: [
              // Summary Banner + Add CTA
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
                        color: AppTheme.secondary.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.category_rounded,
                          color: Color(0xFFFFE082), size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${allCats.length} Active Categories',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Tap any category to inspect items by gender',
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
                          showManageCategoriesDialog(context, widget.appState),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.secondary,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      icon: const Icon(Icons.add_rounded, size: 17),
                      label: const Text(
                        'Add',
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
                    hintText: 'Search categories, items, brand, colour, tag...',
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
                  itemCount: _genderFilters.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, idx) {
                    final gender = _genderFilters[idx];
                    final selected = _selectedGender == gender;
                    return ChoiceChip(
                      label: Text(gender),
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
                      onSelected: (_) =>
                          setState(() => _selectedGender = gender),
                    );
                  },
                ),
              ),

              Expanded(
                child: filteredCats.isEmpty
                    ? const Center(
                        child: Text(
                          'No categories found for this filter.',
                          style: TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 14,
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                        itemCount: filteredCats.length,
                        itemBuilder: (_, idx) {
                          final catName = filteredCats[idx];
                          final meta = _metaForCategory(catName);
                          final grouped = _groupProductsByGender(
                            catName,
                            genderFilter: _selectedGender,
                            query: _searchQuery,
                          );
                          final totalItems = grouped.values.fold<int>(
                              0, (sum, list) => sum + list.length);
                          final lowStockCount = widget.appState.products
                              .where((p) =>
                                  p.category == catName &&
                                  (_selectedGender == 'All' ||
                                      widget.appState
                                          .productMatchesGenderFilter(
                                              p, _selectedGender)) &&
                                  p.stock < 10)
                              .length;

                          return Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                decoration: BoxDecoration(
                                  color: AppTheme.surface,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: lowStockCount > 0
                                        ? AppTheme.error.withValues(alpha: 0.45)
                                        : AppTheme.divider,
                                  ),
                                ),
                                child: Theme(
                                  data: Theme.of(context).copyWith(
                                    dividerColor: Colors.transparent,
                                  ),
                                  child: ExpansionTile(
                                    tilePadding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 4),
                                    childrenPadding: const EdgeInsets.fromLTRB(
                                        14, 0, 14, 14),
                                    leading: Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: meta.color.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Icon(meta.icon,
                                          color: meta.color, size: 20),
                                    ),
                                    title: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            catName,
                                            maxLines: 1,
                                            softWrap: false,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w800,
                                              color: AppTheme.textPrimary,
                                            ),
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: meta.color
                                                .withValues(alpha: 0.12),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            '$totalItems items',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: meta.color,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    subtitle: Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        children: [
                                          ...meta.genders
                                              .where((g) =>
                                                  g != 'Teenager' &&
                                                  g != 'Unisex')
                                              .map(
                                                (g) => Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                          horizontal: 7,
                                                          vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color:
                                                        AppTheme.surfaceVariant,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            6),
                                                  ),
                                                  child: Text(
                                                    g,
                                                    style: const TextStyle(
                                                      fontSize: 10,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: AppTheme
                                                          .textSecondary,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                          if (meta.isCustom)
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 7,
                                                      vertical: 2),
                                              decoration: BoxDecoration(
                                                color: AppTheme.accent
                                                    .withValues(alpha: 0.12),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: const Text(
                                                'Custom',
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w700,
                                                  color: AppTheme.accent,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          tooltip: 'Delete category',
                                          onPressed: () =>
                                              _confirmDeleteCategory(
                                                  catName, totalItems),
                                          icon: const Icon(
                                            Icons.delete_outline_rounded,
                                            color: AppTheme.error,
                                            size: 20,
                                          ),
                                        ),
                                        const Icon(
                                          Icons.expand_more_rounded,
                                          color: AppTheme.textSecondary,
                                        ),
                                      ],
                                    ),
                                    children: [
                                      const Divider(
                                          height: 1, color: AppTheme.divider),
                                      const SizedBox(height: 10),
                                      if (grouped.isEmpty)
                                        const Padding(
                                          padding:
                                              EdgeInsets.symmetric(vertical: 8),
                                          child: Text(
                                            'No products added in this category yet.',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              color: AppTheme.textSecondary,
                                            ),
                                          ),
                                        )
                                      else
                                        ...grouped.entries.map((entry) {
                                          return _GenderGroupBlock(
                                            gender: entry.key,
                                            products: entry.value,
                                            accentColor: meta.color,
                                            onQuickRestock: widget.appState.isAdmin
                                                ? (p) => widget.appState
                                                    .updateProductStock(
                                                        p.id, 10)
                                                : null,
                                            onTapProduct: (p) => Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    ProductDetailScreen(
                                                  product: p,
                                                  appState: widget.appState,
                                                ),
                                              ),
                                            ),
                                          );
                                        }),
                                    ],
                                  ),
                                ),
                              ),
                              if (lowStockCount > 0)
                                const Positioned(
                                  top: -5,
                                  right: 4,
                                  child: BlinkingLowStockIndicator(),
                                ),
                            ],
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

class _GenderGroupBlock extends StatelessWidget {
  final String gender;
  final List<Product> products;
  final Color accentColor;
  final ValueChanged<Product> onTapProduct;
  final ValueChanged<Product>? onQuickRestock;

  const _GenderGroupBlock({
    required this.gender,
    required this.products,
    required this.accentColor,
    required this.onTapProduct,
    this.onQuickRestock,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: accentColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '$gender (${products.length})',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: accentColor,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ...products.map(
            (p) => InkWell(
              onTap: () => onTapProduct(p),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceVariant,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(7),
                      child: SizedBox(
                        width: 40,
                        height: 48,
                        child: ProductImage(imageUrl: p.imageUrl),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Text(
                                '₹${p.price.toInt()}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.primaryDark,
                                ),
                              ),
                              if (p.isOnSale) ...[
                                const SizedBox(width: 5),
                                Text(
                                  '₹${p.originalPrice!.toInt()}',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    color: AppTheme.textLight,
                                    decoration: TextDecoration.lineThrough,
                                  ),
                                ),
                              ],
                              const SizedBox(width: 8),
                              Text(
                                p.stock <= 0
                                    ? 'Out of Stock'
                                    : 'Stock: ${p.stock}',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: p.stock <= 0
                                      ? AppTheme.error
                                      : (p.stock < 10
                                          ? AppTheme.warning
                                          : AppTheme.textSecondary),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (onQuickRestock != null && p.stock < 10) ...[
                      TextButton(
                        onPressed: () => onQuickRestock!(p),
                        style: TextButton.styleFrom(
                          foregroundColor: AppTheme.primaryDark,
                          backgroundColor: AppTheme.primaryLight,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text(
                          '+10 Stock',
                          style: TextStyle(
                              fontSize: 10.5, fontWeight: FontWeight.w800),
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                    const Icon(Icons.chevron_right_rounded,
                        size: 16, color: AppTheme.textLight),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
