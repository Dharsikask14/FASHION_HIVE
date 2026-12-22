import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/app_state.dart';
import '../../models/models.dart';
import '../../services/cloudinary_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/product_card.dart';
import '../../widgets/trusted_product_badge.dart';

class ManageCatalogScreen extends StatefulWidget {
  final AppState appState;
  final bool initialOutOfStockFilter;

  const ManageCatalogScreen({
    super.key,
    required this.appState,
    this.initialOutOfStockFilter = false,
  });

  @override
  State<ManageCatalogScreen> createState() => _ManageCatalogScreenState();
}

class _ManageCatalogScreenState extends State<ManageCatalogScreen> {
  String _searchQuery = '';
  late String _selectedFilter;

  static const String _outOfStockFilter = 'Out of Stock';
  static const String _lowStockFilter = 'Low Stock (<10)';

  static const List<String> _genders = ['Women', 'Men', 'Kids', 'Unisex'];
  static const List<String> _presetColors = [
    'Red',
    'Maroon',
    'Gold',
    'Royal Blue',
    'Emerald Green',
    'Pink',
    'Black',
    'White',
    'Ivory',
    'Yellow',
    'Tan',
    'Brown',
  ];

  @override
  void initState() {
    super.initState();
    _selectedFilter =
        widget.initialOutOfStockFilter ? _outOfStockFilter : 'All';
  }

  @override
  void didUpdateWidget(covariant ManageCatalogScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialOutOfStockFilter && !oldWidget.initialOutOfStockFilter) {
      setState(() => _selectedFilter = _outOfStockFilter);
    }
  }

  List<String> get _filterOptions => [
        'All',
        _lowStockFilter,
        _outOfStockFilter,
        ...widget.appState.allCategories.where((c) => c != 'All'),
      ];

  List<Product> _filteredProducts(List<Product> all) {
    final q = _searchQuery.trim().toLowerCase();
    return all.where((p) {
      final matchesQuery = q.isEmpty ||
          p.name.toLowerCase().contains(q) ||
          p.category.toLowerCase().contains(q);
      final matchesFilter = switch (_selectedFilter) {
        'All' => true,
        _lowStockFilter => p.stock > 0 && p.stock < 10,
        _outOfStockFilter => p.stock <= 0,
        _ => p.category == _selectedFilter,
      };
      return matchesQuery && matchesFilter;
    }).toList();
  }

  String _inferGender(Product p) {
    final tags = p.tags.map((t) => t.toLowerCase()).toSet();
    if (tags.contains('unisex')) return 'Unisex';
    if (p.category == "Kids' Wear" ||
        tags.contains('kids') ||
        productMatchesGender(p, 'Kids')) {
      return 'Kids';
    }
    if (productMatchesGender(p, 'Women')) return 'Women';
    if (productMatchesGender(p, 'Men')) return 'Men';
    return 'Women';
  }

  List<String> _sizesFor(String gender, String category) {
    if (category == 'Sarees') return const ['XS', 'S', 'M', 'L', 'XL', 'XXL'];
    if (category == 'Footwear') {
      if (gender == 'Kids') {
        return const [
          'IND 8C',
          'IND 9C',
          'IND 10C',
          'IND 11C',
          'IND 12C',
          'IND 13C',
          'IND 1',
          'IND 2',
          'IND 3',
          'IND 4',
          'IND 5',
        ];
      }
      if (gender == 'Women') {
        return const ['IND 3', 'IND 4', 'IND 5', 'IND 6', 'IND 7', 'IND 8', 'IND 9'];
      }
      return const ['IND 5', 'IND 6', 'IND 7', 'IND 8', 'IND 9', 'IND 10', 'IND 11'];
    }
    if (category == "Kids' Wear") {
      return const ['2-3Y', '4-5Y', '6-7Y', '8-9Y', '10-12Y'];
    }
    return const ['XS', 'S', 'M', 'L', 'XL', 'XXL'];
  }

  Future<void> _showEditPriceDialog(Product product) async {
    final initialOrig =
        (product.originalPrice != null && product.originalPrice! > product.price)
            ? product.originalPrice!.toInt().toString()
            : product.price.toInt().toString();
    final initialPct = product.isOnSale
        ? product.discountPercentage.round().clamp(0, 99).toString()
        : '';
    final origCtrl = TextEditingController(text: initialOrig);
    final discountCtrl = TextEditingController(text: initialPct);
    final formKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final orig = double.tryParse(origCtrl.text.trim());
          final pct = (int.tryParse(discountCtrl.text.trim()) ?? 0).clamp(0, 99);
          final discounted = (orig != null && orig > 0)
              ? (pct > 0
                  ? (orig * (100 - pct) / 100).roundToDouble().clamp(1.0, orig)
                  : orig)
              : null;

          return AlertDialog(
            scrollable: true,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: Text(
              'Edit Price & Discount — ${product.name}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            content: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: origCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => setDialogState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Original Price (₹) *',
                    ),
                    validator: (v) {
                      final parsed = double.tryParse(v?.trim() ?? '');
                      if (parsed == null || parsed <= 0) {
                        return 'Enter a valid price';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: discountCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(2),
                    ],
                    onChanged: (_) => setDialogState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Discount % (Numbers only)',
                      hintText: '0–99 (leave empty for no discount)',
                      suffixText: '%',
                    ),
                    validator: (v) {
                      final raw = v?.trim() ?? '';
                      if (raw.isEmpty) return null;
                      final p = int.tryParse(raw);
                      if (p == null || p < 0 || p > 99) {
                        return 'Enter 0 to 99 only';
                      }
                      return null;
                    },
                  ),
                  if (orig != null && orig > 0 && discounted != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: pct > 0
                            ? AppTheme.success.withValues(alpha: 0.08)
                            : AppTheme.surfaceVariant,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: pct > 0
                              ? AppTheme.success.withValues(alpha: 0.35)
                              : AppTheme.divider,
                        ),
                      ),
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          const Text(
                            'Final Price:',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          Text(
                            '₹${discounted.toInt()}',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: AppTheme.primaryDark,
                            ),
                          ),
                          if (pct > 0) ...[
                            Text(
                              '₹${orig.toInt()}',
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppTheme.textLight,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppTheme.success,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '$pct% OFF',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(minimumSize: const Size(90, 40)),
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;
                  final origVal = double.parse(origCtrl.text.trim());
                  final discPct =
                      (int.tryParse(discountCtrl.text.trim()) ?? 0).clamp(0, 99);
                  final finalPrice = discPct > 0
                      ? (origVal * (100 - discPct) / 100)
                          .roundToDouble()
                          .clamp(1.0, origVal)
                      : origVal;
                  final origToSave =
                      (discPct > 0 && origVal > finalPrice) ? origVal : null;
                  await widget.appState.updateProductPrice(
                    product.id,
                    price: finalPrice,
                    originalPrice: origToSave,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          discPct > 0
                              ? 'Updated: ₹${finalPrice.toInt()} ($discPct% OFF on ₹${origVal.toInt()})'
                              : 'Updated price to ₹${finalPrice.toInt()}',
                        ),
                        backgroundColor: AppTheme.success,
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                },
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showEditDetailsDialog(Product product) async {
    if (!widget.appState.isAdmin) return;
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController(text: product.name);
    final descCtrl = TextEditingController(text: product.description);
    var isTrusted = product.isTrusted;

    var selectedGender = _inferGender(product);
    var availableCats =
        widget.appState.categoriesForGenderTab(selectedGender);
    var selectedCategory = availableCats.contains(product.category)
        ? product.category
        : (widget.appState.allCategories.contains(product.category) &&
                product.category != 'All'
            ? product.category
            : availableCats.first);

    final selectedColors = <String>{
      for (final c in product.colors)
        if (_presetColors.contains(c)) c,
    };
    final extraColors = product.colors
        .where((c) => !_presetColors.contains(c) && c != 'Standard')
        .toList();
    final customColorCtrl = TextEditingController(text: extraColors.join(', '));

    final initialOrig =
        (product.originalPrice != null && product.originalPrice! > product.price)
            ? product.originalPrice!.toInt().toString()
            : product.price.toInt().toString();
    final initialPct = product.isOnSale
        ? product.discountPercentage.round().clamp(0, 99).toString()
        : '';
    final origCtrl = TextEditingController(text: initialOrig);
    final discountCtrl = TextEditingController(text: initialPct);

    final normalizedInitialSizes = selectedCategory == 'Footwear'
        ? Product.normalizeFootwearSizes(
            product.sizes,
            name: product.name,
            tags: product.tags,
          )
        : product.sizes;
    final selectedSizes = <String>{...normalizedInitialSizes};

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final catsForGender =
              widget.appState.categoriesForGenderTab(selectedGender);
          final dropdownCats = catsForGender.contains(selectedCategory)
              ? catsForGender
              : [selectedCategory, ...catsForGender];
          final sizeOptions = _sizesFor(selectedGender, selectedCategory);
          for (final existing in selectedSizes.toList()) {
            if (!sizeOptions.contains(existing)) {
              selectedSizes.remove(existing);
            }
          }
          if (selectedSizes.isEmpty) {
            selectedSizes.add(sizeOptions.first);
          }

          final orig = double.tryParse(origCtrl.text.trim());
          final pct = (int.tryParse(discountCtrl.text.trim()) ?? 0).clamp(0, 99);
          final discounted = (orig != null && orig > 0)
              ? (pct > 0
                  ? (orig * (100 - pct) / 100).roundToDouble().clamp(1.0, orig)
                  : orig)
              : null;

          return AlertDialog(
            scrollable: true,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: Text(
              'Edit Product — ${product.name}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            content: SizedBox(
              width: 340,
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Gender *',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: _genders.map((g) {
                        final sel = selectedGender == g;
                        return ChoiceChip(
                          label: Text(g),
                          selected: sel,
                          selectedColor: AppTheme.primaryDark,
                          labelStyle: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: sel ? Colors.white : AppTheme.textPrimary,
                          ),
                          onSelected: (_) {
                            setDialogState(() {
                              selectedGender = g;
                              final allowed =
                                  widget.appState.categoriesForGenderTab(g);
                              if (!allowed.contains(selectedCategory)) {
                                selectedCategory = allowed.first;
                              }
                              final nextSizes =
                                  _sizesFor(selectedGender, selectedCategory);
                              selectedSizes
                                ..clear()
                                ..add(nextSizes.first);
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: selectedCategory,
                      decoration: const InputDecoration(labelText: 'Category *'),
                      items: dropdownCats
                          .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                          .toList(),
                      onChanged: (v) {
                        if (v == null) return;
                        setDialogState(() {
                          selectedCategory = v;
                          final nextSizes =
                              _sizesFor(selectedGender, selectedCategory);
                          selectedSizes
                            ..clear()
                            ..add(nextSizes.first);
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: nameCtrl,
                      decoration:
                          const InputDecoration(labelText: 'Product Name *'),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Enter product name'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Colour *',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: _presetColors.map((color) {
                        final sel = selectedColors.contains(color);
                        return FilterChip(
                          label: Text(color),
                          selected: sel,
                          selectedColor: AppTheme.primaryLight,
                          checkmarkColor: AppTheme.primaryDark,
                          labelStyle: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: sel
                                ? AppTheme.primaryDark
                                : AppTheme.textSecondary,
                          ),
                          onSelected: (on) {
                            setDialogState(() {
                              if (on) {
                                selectedColors.add(color);
                              } else {
                                selectedColors.remove(color);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: customColorCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Custom Colour (Optional)',
                        hintText: 'e.g. Copper Gold, Navy',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextFormField(
                            controller: origCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            onChanged: (_) => setDialogState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Original ₹ *',
                            ),
                            validator: (v) {
                              final p = double.tryParse(v?.trim() ?? '');
                              if (p == null || p <= 0) return 'Valid ₹';
                              return null;
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: TextFormField(
                            controller: discountCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(2),
                            ],
                            onChanged: (_) => setDialogState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Disc %',
                              suffixText: '%',
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (orig != null && orig > 0 && discounted != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: pct > 0
                              ? AppTheme.success.withValues(alpha: 0.08)
                              : AppTheme.surfaceVariant,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 6,
                          children: [
                            Text(
                              '₹${discounted.toInt()}',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                                color: AppTheme.primaryDark,
                              ),
                            ),
                            if (pct > 0) ...[
                              Text(
                                '₹${orig.toInt()}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.textLight,
                                  decoration: TextDecoration.lineThrough,
                                ),
                              ),
                              Text(
                                '$pct% OFF',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.success,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Text(
                      selectedCategory == 'Footwear'
                          ? 'Sizes (Indian Only)'
                          : 'Sizes',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: sizeOptions.map((s) {
                        final sel = selectedSizes.contains(s);
                        return FilterChip(
                          label: Text(s),
                          selected: sel,
                          selectedColor: AppTheme.primaryLight,
                          checkmarkColor: AppTheme.primaryDark,
                          labelStyle: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: sel
                                ? AppTheme.primaryDark
                                : AppTheme.textSecondary,
                          ),
                          onSelected: (on) {
                            setDialogState(() {
                              if (on) {
                                selectedSizes.add(s);
                              } else if (selectedSizes.length > 1) {
                                selectedSizes.remove(s);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 10),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      secondary: Icon(
                        Icons.verified_rounded,
                        color: isTrusted
                            ? AppTheme.success
                            : AppTheme.textSecondary,
                      ),
                      title: const Text(
                        'Trusted Product',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: const Text(
                        'Show Trusted badge beside product price',
                        style: TextStyle(fontSize: 11),
                      ),
                      value: isTrusted,
                      activeTrackColor: AppTheme.success,
                      onChanged: (val) => setDialogState(() => isTrusted = val),
                    ),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: descCtrl,
                      maxLines: 2,
                      decoration:
                          const InputDecoration(labelText: 'Description'),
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
                style: ElevatedButton.styleFrom(minimumSize: const Size(90, 40)),
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;
                  final finalColors = <String>[...selectedColors];
                  for (final part in customColorCtrl.text.split(',')) {
                    final t = part.trim();
                    if (t.isNotEmpty &&
                        !finalColors
                            .any((c) => c.toLowerCase() == t.toLowerCase())) {
                      finalColors.add(t);
                    }
                  }
                  if (finalColors.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Select or enter at least one colour.'),
                        backgroundColor: AppTheme.warning,
                      ),
                    );
                    return;
                  }

                  final origVal = double.parse(origCtrl.text.trim());
                  final discPct =
                      (int.tryParse(discountCtrl.text.trim()) ?? 0).clamp(0, 99);
                  final finalPrice = discPct > 0
                      ? (origVal * (100 - discPct) / 100)
                          .roundToDouble()
                          .clamp(1.0, origVal)
                      : origVal;
                  final origToSave =
                      (discPct > 0 && origVal > finalPrice) ? origVal : null;

                  final nextTags = <String>{
                    selectedCategory.toLowerCase(),
                    selectedGender.toLowerCase(),
                    if (selectedGender == 'Women') 'ladies',
                    if (selectedGender == 'Men') 'mens',
                    ...finalColors.map((c) => c.toLowerCase()),
                  }.toList();

                  await widget.appState.updateProductDetails(
                    product.id,
                    name: nameCtrl.text.trim(),
                    category: selectedCategory,
                    price: finalPrice,
                    originalPrice: origToSave,
                    colors: finalColors,
                    sizes: selectedSizes.toList(),
                    tags: nextTags,
                    description: descCtrl.text.trim(),
                    isTrusted: isTrusted,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Updated "${nameCtrl.text.trim()}"'),
                        backgroundColor: AppTheme.success,
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                },
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showUpdateStockDialog(Product product) async {
    int stockValue = product.stock;
    final stockCtrl = TextEditingController(text: '$stockValue');

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text(
            'Update Stock — ${product.name}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton.filledTonal(
                    onPressed: () {
                      setDialogState(() {
                        stockValue = (stockValue - 1).clamp(0, 9999);
                        stockCtrl.text = '$stockValue';
                      });
                    },
                    icon: const Icon(Icons.remove_rounded),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 90,
                    child: TextField(
                      controller: stockCtrl,
                      textAlign: TextAlign.center,
                      keyboardType: TextInputType.number,
                      onChanged: (v) {
                        final parsed = int.tryParse(v.trim());
                        if (parsed != null && parsed >= 0) {
                          stockValue = parsed;
                        }
                      },
                      decoration: const InputDecoration(labelText: 'Units'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  IconButton.filledTonal(
                    onPressed: () {
                      setDialogState(() {
                        stockValue = (stockValue + 1).clamp(0, 9999);
                        stockCtrl.text = '$stockValue';
                      });
                    },
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextButton.icon(
                onPressed: () {
                  setDialogState(() {
                    stockValue = 0;
                    stockCtrl.text = '0';
                  });
                },
                icon: const Icon(Icons.block_rounded,
                    size: 16, color: AppTheme.error),
                label: const Text(
                  'Mark Out of Stock (0)',
                  style: TextStyle(color: AppTheme.error, fontSize: 12),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(minimumSize: const Size(90, 40)),
              onPressed: () async {
                final parsed =
                    int.tryParse(stockCtrl.text.trim()) ?? stockValue;
                await widget.appState.updateProductStock(product.id, parsed);
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        parsed <= 0
                            ? '"${product.name}" marked Out of Stock'
                            : 'Stock updated to $parsed units',
                      ),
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
      ),
    );
  }

  Future<void> _showManageImagesDialog(Product product) async {
    if (!widget.appState.isAdmin) return;
    final picker = ImagePicker();
    final cloudinary = CloudinaryService();

    // Existing image URLs (assets or https)
    final List<String> working = <String>[
      if (product.imageUrl.isNotEmpty) product.imageUrl,
      ...product.additionalImages.where((u) => u.isNotEmpty),
    ].take(3).toList();

    // Holds newly picked XFiles & bytes by index before uploading to Cloudinary
    final Map<int, XFile> pendingFiles = {};
    final Map<int, Uint8List> pendingBytes = {};
    String? validationError;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text(
            'Product Images (2–3) — ${product.name}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
          ),
          content: SizedBox(
            width: 340,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: saving || working.length >= 3
                            ? null
                            : () async {
                                final picked = await picker.pickMultiImage(
                                  maxWidth: 1080,
                                  imageQuality: 75,
                                );
                                if (picked.isEmpty) return;
                                for (final x in picked) {
                                  if (working.length >= 3) break;
                                  final slot = working.length;
                                  working.add('pending_$slot');
                                  pendingFiles[slot] = x;
                                  pendingBytes[slot] = await x.readAsBytes();
                                }
                                setDialogState(() => validationError = null);
                              },
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 38),
                        ),
                        icon:
                            const Icon(Icons.photo_library_outlined, size: 17),
                        label: Text(
                          'Add from Gallery (${working.length}/3)',
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: List.generate(3, (slot) {
                    final hasImg = slot < working.length;
                    final imgRef = hasImg ? working[slot] : null;
                    final newBytes = pendingBytes[slot];
                    final isMain = slot == 0;
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: slot == 2 ? 0 : 8),
                        child: AspectRatio(
                          aspectRatio: 0.75,
                          child: InkWell(
                            onTap: saving
                                ? null
                                : () async {
                                    final picked = await picker.pickImage(
                                      source: ImageSource.gallery,
                                      maxWidth: 1080,
                                      imageQuality: 75,
                                    );
                                    if (picked == null) return;
                                    final bytes = await picked.readAsBytes();
                                    setDialogState(() {
                                      validationError = null;
                                      final targetSlot = slot < working.length
                                          ? slot
                                          : working.length;
                                      if (slot < working.length) {
                                        working[slot] = 'pending_$targetSlot';
                                      } else if (working.length < 3) {
                                        working.add('pending_$targetSlot');
                                      }
                                      pendingFiles[targetSlot] = picked;
                                      pendingBytes[targetSlot] = bytes;
                                    });
                                  },
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              decoration: BoxDecoration(
                                color: AppTheme.surfaceVariant,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: hasImg
                                      ? (isMain
                                          ? AppTheme.primary
                                          : AppTheme.accent)
                                      : AppTheme.divider,
                                  width: hasImg ? 1.4 : 1,
                                ),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(9),
                                child: imgRef != null
                                    ? Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          if (newBytes != null)
                                            Image.memory(
                                              newBytes,
                                              fit: BoxFit.cover,
                                              alignment: Alignment.topCenter,
                                              filterQuality: FilterQuality.high,
                                            )
                                          else
                                            ProductImage(imageUrl: imgRef),
                                          Positioned(
                                            top: 4,
                                            left: 4,
                                            child: GestureDetector(
                                              onTap: () {
                                                if (slot == 0) return;
                                                setDialogState(() {
                                                  final selRef =
                                                      working.removeAt(slot);
                                                  working.insert(0, selRef);
                                                  // Shift pending files/bytes consistently with insert(0)
                                                  final newFiles =
                                                      <int, XFile>{};
                                                  final newBytesMap =
                                                      <int, Uint8List>{};
                                                  if (pendingFiles
                                                      .containsKey(slot)) {
                                                    newFiles[0] =
                                                        pendingFiles[slot]!;
                                                    newBytesMap[0] =
                                                        pendingBytes[slot]!;
                                                  }
                                                  for (int i = 0;
                                                      i < working.length - 1;
                                                      i++) {
                                                    final oldIdx =
                                                        i < slot ? i : i + 1;
                                                    if (pendingFiles
                                                        .containsKey(oldIdx)) {
                                                      newFiles[i + 1] =
                                                          pendingFiles[oldIdx]!;
                                                      newBytesMap[i + 1] =
                                                          pendingBytes[oldIdx]!;
                                                    }
                                                  }
                                                  pendingFiles
                                                    ..clear()
                                                    ..addAll(newFiles);
                                                  pendingBytes
                                                    ..clear()
                                                    ..addAll(newBytesMap);
                                                });
                                              },
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 5,
                                                        vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: isMain
                                                      ? AppTheme.primaryDark
                                                      : Colors.black54,
                                                  borderRadius:
                                                      BorderRadius.circular(5),
                                                ),
                                                child: Text(
                                                  isMain
                                                      ? 'MAIN'
                                                      : '#${slot + 1}',
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 8.5,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                          Positioned(
                                            top: 3,
                                            right: 3,
                                            child: GestureDetector(
                                              onTap: () {
                                                setDialogState(() {
                                                  working.removeAt(slot);
                                                  final newFiles =
                                                      <int, XFile>{};
                                                  final newBytesMap =
                                                      <int, Uint8List>{};
                                                  for (int i = 0;
                                                      i < working.length;
                                                      i++) {
                                                    final oldIdx =
                                                        i >= slot ? i + 1 : i;
                                                    if (pendingFiles
                                                        .containsKey(oldIdx)) {
                                                      newFiles[i] =
                                                          pendingFiles[oldIdx]!;
                                                      newBytesMap[i] =
                                                          pendingBytes[oldIdx]!;
                                                    }
                                                  }
                                                  pendingFiles
                                                    ..clear()
                                                    ..addAll(newFiles);
                                                  pendingBytes
                                                    ..clear()
                                                    ..addAll(newBytesMap);
                                                  validationError = null;
                                                });
                                              },
                                              child: Container(
                                                width: 20,
                                                height: 20,
                                                decoration: const BoxDecoration(
                                                  color: Colors.black87,
                                                  shape: BoxShape.circle,
                                                ),
                                                child: const Icon(
                                                  Icons.close_rounded,
                                                  size: 12,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      )
                                    : Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          const Icon(
                                            Icons.add_a_photo_outlined,
                                            size: 20,
                                            color: AppTheme.primary,
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            'Photo ${slot + 1}',
                                            style: const TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Upload 2 to 3 images. Tap any badge (#2/#3) to make it MAIN cover.',
                  style: TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                ),
                if (validationError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    validationError!,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(minimumSize: const Size(90, 40)),
              onPressed: saving
                  ? null
                  : () async {
                      if (working.length < 2 || working.length > 3) {
                        setDialogState(() {
                          validationError =
                              'Please upload 2 to 3 images (${working.length}/3 selected).';
                        });
                        return;
                      }
                      setDialogState(() => saving = true);

                      final List<String> finalUrls = [];
                      for (var i = 0; i < working.length; i++) {
                        if (pendingBytes.containsKey(i)) {
                          final url = await cloudinary.uploadBytes(
                            pendingBytes[i]!,
                            pendingFiles[i]!.name,
                          );
                          if (url != null) finalUrls.add(url);
                        } else {
                          finalUrls.add(working[i]);
                        }
                      }

                      if (finalUrls.length < 2) {
                        if (!ctx.mounted) return;
                        setDialogState(() {
                          saving = false;
                          validationError = 'Cloud upload failed. Try again.';
                        });
                        return;
                      }

                      await widget.appState.updateProductImages(
                        product.id,
                        imageUrl: finalUrls.first,
                        additionalImages: finalUrls.skip(1).toList(),
                      );
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Saved ${finalUrls.length} cloud images for "${product.name}"',
                            ),
                            backgroundColor: AppTheme.success,
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    },
              child: Text(saving ? 'Uploading...' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(Product product) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Delete Dress?',
            style: TextStyle(fontWeight: FontWeight.w800)),
        content: Text(
          'Remove "${product.name}" from the Siva Silks catalog?',
          style: const TextStyle(color: AppTheme.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.error,
              minimumSize: const Size(90, 40),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await widget.appState.deleteProduct(product.id);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Deleted "${product.name}"'),
          backgroundColor: AppTheme.primaryDark,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.appState.isAdmin) {
      return const Center(
        child: Text(
          'Admin access required to manage catalog.',
          style: TextStyle(color: AppTheme.textSecondary),
        ),
      );
    }

    return AnimatedBuilder(
      animation: widget.appState,
      builder: (context, _) {
        final items = _filteredProducts(widget.appState.products);
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                onChanged: (v) => setState(() => _searchQuery = v),
                decoration: InputDecoration(
                  hintText: 'Search catalog dresses...',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  isDense: true,
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => setState(() => _searchQuery = ''),
                        )
                      : null,
                ),
              ),
            ),
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _filterOptions.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final opt = _filterOptions[i];
                  final selected = opt == _selectedFilter;
                  return ChoiceChip(
                    label: Text(opt),
                    selected: selected,
                    selectedColor: AppTheme.primary,
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: selected ? Colors.white : AppTheme.textPrimary,
                    ),
                    onSelected: (_) => setState(() => _selectedFilter = opt),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Row(
                children: [
                  Text(
                    '${items.length} Dresses',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${widget.appState.outOfStockCount} Out of Stock',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: widget.appState.outOfStockCount > 0
                          ? AppTheme.error
                          : AppTheme.success,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: items.isEmpty
                  ? const Center(
                      child: Text(
                        'No matching dresses in catalog.',
                        style: TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 13.5,
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                      itemCount: items.length,
                      itemBuilder: (_, i) => _CatalogItemCard(
                        product: items[i],
                        onEditDetails: () => _showEditDetailsDialog(items[i]),
                        onEditPrice: () => _showEditPriceDialog(items[i]),
                        onUpdateStock: () => _showUpdateStockDialog(items[i]),
                        onEditImages: () => _showManageImagesDialog(items[i]),
                        onToggleTrusted: () async {
                          final next = !items[i].isTrusted;
                          final messenger = ScaffoldMessenger.of(context);
                          await widget.appState
                              .updateProductTrusted(items[i].id, next);
                          if (!mounted) return;
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(
                                next
                                    ? '"${items[i].name}" marked as Trusted'
                                    : '"${items[i].name}" Trusted badge removed',
                              ),
                              backgroundColor: next
                                  ? AppTheme.success
                                  : AppTheme.primaryDark,
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        },
                        onDelete: () => _confirmDelete(items[i]),
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _CatalogItemCard extends StatelessWidget {
  final Product product;
  final VoidCallback onEditDetails;
  final VoidCallback onEditPrice;
  final VoidCallback onUpdateStock;
  final VoidCallback onEditImages;
  final VoidCallback onToggleTrusted;
  final VoidCallback onDelete;

  const _CatalogItemCard({
    required this.product,
    required this.onEditDetails,
    required this.onEditPrice,
    required this.onUpdateStock,
    required this.onEditImages,
    required this.onToggleTrusted,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final isOut = product.stock <= 0;
    final isLow = product.stock > 0 && product.stock < 10;
    final stockColor =
        isOut ? AppTheme.error : (isLow ? AppTheme.warning : AppTheme.success);
    final stockLabel = isOut
        ? 'Out of Stock'
        : (isLow ? 'Low Stock: ${product.stock}' : 'Stock: ${product.stock}');

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isOut
              ? AppTheme.error.withValues(alpha: 0.45)
              : (isLow
                  ? AppTheme.warning.withValues(alpha: 0.45)
                  : AppTheme.divider),
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 60,
                  height: 80,
                  child: ProductImage(imageUrl: product.imageUrl),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            product.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: onEditDetails,
                          tooltip: 'Edit Gender / Category / Colour / Price',
                          padding: EdgeInsets.zero,
                          constraints:
                              const BoxConstraints(minWidth: 28, minHeight: 28),
                          icon: const Icon(
                            Icons.tune_rounded,
                            size: 18,
                            color: AppTheme.primary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _TinyBadge(
                          text: product.category,
                          color: AppTheme.primary,
                        ),
                        _TinyBadge(
                          text: stockLabel,
                          color: stockColor,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      children: [
                        Text(
                          '₹${product.price.toInt()}',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: AppTheme.primaryDark,
                          ),
                        ),
                        if (product.isTrusted)
                          const TrustedProductBadge(compact: true),
                        if (product.isOnSale) ...[
                          Text(
                            '₹${product.originalPrice!.toInt()}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppTheme.textLight,
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                          _TinyBadge(
                            text: '${product.discountPercentage.round()}% OFF',
                            color: AppTheme.success,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: AppTheme.divider),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onEditPrice,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    textStyle: const TextStyle(
                        fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                  icon: const Icon(Icons.edit_outlined, size: 14),
                  label: const Text('Price'),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onUpdateStock,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.accent,
                    side: const BorderSide(color: AppTheme.accent),
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    textStyle: const TextStyle(
                        fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                  icon: const Icon(Icons.inventory_2_outlined, size: 14),
                  label: const Text('Stock'),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onEditImages,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.primaryDark,
                    side: const BorderSide(color: AppTheme.primaryDark),
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    textStyle: const TextStyle(
                        fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                  icon: const Icon(Icons.collections_outlined, size: 14),
                  label: const Text('Images'),
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                onPressed: onDelete,
                tooltip: 'Delete item',
                style: IconButton.styleFrom(
                  backgroundColor: AppTheme.error.withValues(alpha: 0.1),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                icon: const Icon(Icons.delete_outline_rounded,
                    color: AppTheme.error, size: 19),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: onToggleTrusted,
              style: OutlinedButton.styleFrom(
                backgroundColor: product.isTrusted
                    ? AppTheme.success.withValues(alpha: 0.12)
                    : Colors.transparent,
                foregroundColor: product.isTrusted
                    ? AppTheme.success
                    : AppTheme.textSecondary,
                side: BorderSide(
                  color: product.isTrusted
                      ? AppTheme.success
                      : AppTheme.divider,
                ),
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              icon: Icon(
                product.isTrusted
                    ? Icons.verified_rounded
                    : Icons.verified_outlined,
                size: 16,
              ),
              label: Text(
                product.isTrusted ? 'Trusted: ON' : 'Trusted',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TinyBadge extends StatelessWidget {
  final String text;
  final Color color;

  const _TinyBadge({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
