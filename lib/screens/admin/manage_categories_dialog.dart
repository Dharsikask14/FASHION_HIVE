import 'package:flutter/material.dart';

import '../../data/app_state.dart';
import '../../theme/app_theme.dart';

const Map<String, ({IconData icon, String label})> kCategoryIconOptions = {
  // Existing keys preserved unchanged
  'checkroom': (icon: Icons.checkroom_rounded, label: 'Apparel'),
  'auto_awesome': (icon: Icons.auto_awesome_rounded, label: 'Silk & Festive'),
  'star': (icon: Icons.star_rounded, label: 'Bridal & Party'),
  'style': (icon: Icons.style_rounded, label: 'Designer'),
  'woman': (icon: Icons.woman_rounded, label: 'Women'),
  'man': (icon: Icons.man_rounded, label: 'Men'),
  'child_care': (icon: Icons.child_care_rounded, label: 'Kids'),
  'hiking': (icon: Icons.hiking_rounded, label: 'Footwear'),
  'diamond': (icon: Icons.diamond_rounded, label: 'Luxury'),
  // Additional e-commerce icons (office wear, accessories, bags, watches, jewellery, beauty, gifts)
  'work': (icon: Icons.work_outline_rounded, label: 'Office Wear'),
  'business_center': (icon: Icons.business_center_rounded, label: 'Formal'),
  'dry_cleaning': (icon: Icons.dry_cleaning_rounded, label: 'Blazers'),
  'shopping_bag': (icon: Icons.shopping_bag_rounded, label: 'Handbags'),
  'local_mall': (icon: Icons.local_mall_rounded, label: 'Totes & Bags'),
  'backpack': (icon: Icons.backpack_rounded, label: 'Backpacks'),
  'watch': (icon: Icons.watch_rounded, label: 'Watches'),
  'wallet': (icon: Icons.account_balance_wallet_rounded, label: 'Wallets'),
  'workspace_premium': (icon: Icons.workspace_premium_rounded, label: 'Jewellery'),
  'spa': (icon: Icons.spa_rounded, label: 'Beauty & Care'),
  'card_giftcard': (icon: Icons.card_giftcard_rounded, label: 'Gift Sets'),
  'loyalty': (icon: Icons.loyalty_rounded, label: 'Accessories'),
};

IconData categoryIconForKey(String key) =>
    kCategoryIconOptions[key]?.icon ?? Icons.checkroom_rounded;

Future<String?> showManageCategoriesDialog(
  BuildContext context,
  AppState appState, {
  String initialGender = 'Women',
}) async {
  final formKey = GlobalKey<FormState>();
  final nameCtrl = TextEditingController();
  final selectedGenders = <String>{
    if (['Women', 'Men', 'Kids'].contains(initialGender))
      initialGender
    else
      'Women',
  };
  String selectedIconKey = 'checkroom';
  int selectedColorValue = 0xFF2E5B8A;
  String? errorMsg;
  bool saving = false;
  String? addedCategoryName;

  const palette = <int>[
    // Original 8 preserved
    0xFF2E5B8A,
    0xFF6A1B9A,
    0xFF2A8F8F,
    0xFF00838F,
    0xFF558B2F,
    0xFF1565C0,
    0xFFB51D37,
    0xFFBF7E20,
    // Expanded e-commerce accent palette
    0xFFD81B60, // Rose Pink
    0xFFAD1457, // Berry
    0xFF3949AB, // Indigo
    0xFF1C3F66, // Royal Navy
    0xFF00695C, // Emerald Teal
    0xFF2E7D32, // Forest Green
    0xFFEF6C00, // Sunset Orange
    0xFFD84315, // Terracotta
    0xFF6D4C41, // Leather Brown
    0xFF37474F, // Slate Charcoal
  ];

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) {
        final customCats = appState.customCategories;
        return AlertDialog(
          scrollable: true,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Row(
            children: [
              Icon(Icons.category_rounded, color: AppTheme.primary, size: 22),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Product Categories',
                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                ),
              ),
            ],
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
                    'ADD NEW CATEGORY',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textSecondary,
                      letterSpacing: 1,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: nameCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Category Name *',
                      hintText: 'e.g. Office Wear, Handbags, Jewellery, Watches',
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Enter category name'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Show Under Collections *',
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
                    children: ['Women', 'Men', 'Kids'].map((g) {
                      final sel = selectedGenders.contains(g);
                      return FilterChip(
                        label: Text(g),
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
                              selectedGenders.add(g);
                            } else if (selectedGenders.length > 1) {
                              selectedGenders.remove(g);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Text(
                        'Icon & Accent Colour',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        kCategoryIconOptions[selectedIconKey]?.label ?? '',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(selectedColorValue),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: kCategoryIconOptions.entries.map((e) {
                      final sel = selectedIconKey == e.key;
                      return Tooltip(
                        message: e.value.label,
                        child: GestureDetector(
                          onTap: () =>
                              setDialogState(() => selectedIconKey = e.key),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 6),
                            decoration: BoxDecoration(
                              color: sel
                                  ? Color(selectedColorValue)
                                      .withValues(alpha: 0.14)
                                  : AppTheme.surfaceVariant,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: sel
                                    ? Color(selectedColorValue)
                                    : AppTheme.divider,
                              ),
                            ),
                            child: Icon(
                              e.value.icon,
                              size: 16,
                              color: sel
                                  ? Color(selectedColorValue)
                                  : AppTheme.textSecondary,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: palette.map((c) {
                      final sel = selectedColorValue == c;
                      return GestureDetector(
                        onTap: () =>
                            setDialogState(() => selectedColorValue = c),
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: Color(c),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: sel ? Colors.black87 : Colors.white,
                              width: sel ? 2.5 : 1,
                            ),
                          ),
                          child: sel
                              ? const Icon(Icons.check,
                                  size: 13, color: Colors.white)
                              : null,
                        ),
                      );
                    }).toList(),
                  ),
                  if (errorMsg != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      errorMsg!,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.error,
                      ),
                    ),
                  ],
                  if (customCats.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    const Divider(height: 1, color: AppTheme.divider),
                    const SizedBox(height: 10),
                    Text(
                      'ADDED CATEGORIES (${customCats.length})',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textSecondary,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ...customCats.map(
                      (cat) => Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Row(
                          children: [
                            Icon(
                              categoryIconForKey(cat.iconKey),
                              size: 16,
                              color: Color(cat.colorValue),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    cat.name,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    cat.genders.join(', '),
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Remove category',
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 18,
                                color: AppTheme.error,
                              ),
                              onPressed: () async {
                                await appState.deleteCategory(cat.id);
                                if (ctx.mounted) setDialogState(() {});
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(104, 42),
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              onPressed: saving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() {
                        saving = true;
                        errorMsg = null;
                      });
                      final trimmedName = nameCtrl.text.trim();
                      final err = await appState.addCategory(
                        name: trimmedName,
                        genders: selectedGenders.toList(),
                        colorValue: selectedColorValue,
                        iconKey: selectedIconKey,
                      );
                      if (!ctx.mounted) return;
                      if (err != null) {
                        setDialogState(() {
                          saving = false;
                          errorMsg = err;
                        });
                      } else {
                        addedCategoryName = trimmedName;
                        nameCtrl.clear();
                        setDialogState(() => saving = false);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Category "$trimmedName" added!',
                            ),
                            backgroundColor: AppTheme.success,
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                        Navigator.pop(ctx);
                      }
                    },
              icon: saving
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.add_rounded, size: 18),
              label: Text(saving ? 'Saving...' : 'Add'),
            ),
          ],
        );
      },
    ),
  );
  return addedCategoryName;
}
