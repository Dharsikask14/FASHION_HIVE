import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/app_state.dart';
import '../../models/models.dart';
import '../../services/cloudinary_service.dart';
import '../../theme/app_theme.dart';
import 'manage_categories_dialog.dart';

class AddProductAiScreen extends StatefulWidget {
  final AppState appState;
  final VoidCallback? onProductSaved;

  const AddProductAiScreen({
    super.key,
    required this.appState,
    this.onProductSaved,
  });

  @override
  State<AddProductAiScreen> createState() => _AddProductAiScreenState();
}

class _AddProductAiScreenState extends State<AddProductAiScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _discountCtrl = TextEditingController();
  final _stockCtrl = TextEditingController(text: '10');
  final _customColorCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  final ImagePicker _picker = ImagePicker();
  final CloudinaryService _cloudinary = CloudinaryService();

  static const List<String> _genders = ['Women', 'Men', 'Kids', 'Unisex'];

  List<String> get _availableCategories =>
      widget.appState.categoriesForGenderTab(_selectedGender);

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

  String _selectedGender = 'Women';
  String _selectedCategory = 'Sarees';
  final Set<String> _selectedColors = {'Maroon'};
  final Set<String> _selectedSizes = {'S', 'M', 'L', 'XL'};

  static const int _minPhotos = 2;
  static const int _maxPhotos = 3;
  bool _isTrusted = false;

  // Store XFile + preview bytes so it works on both Mobile & Web PWA
  final List<XFile> _productPhotos = [];
  final List<Uint8List> _photoBytes = [];
  bool _isSaving = false;

  List<String> get _availableSizes {
    if (_selectedCategory == 'Sarees') return const ['XS', 'S', 'M', 'L', 'XL', 'XXL'];
    if (_selectedCategory == 'Footwear') {
      if (_selectedGender == 'Kids') {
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
      if (_selectedGender == 'Women') {
        return const [
          'IND 3',
          'IND 4',
          'IND 5',
          'IND 6',
          'IND 7',
          'IND 8',
          'IND 9',
        ];
      }
      return const [
        'IND 5',
        'IND 6',
        'IND 7',
        'IND 8',
        'IND 9',
        'IND 10',
        'IND 11',
      ];
    }
    if (_selectedCategory == "Kids' Wear") {
      return const ['2-3Y', '4-5Y', '6-7Y', '8-9Y', '10-12Y'];
    }
    return const ['XS', 'S', 'M', 'L', 'XL', 'XXL'];
  }

  double? get _enteredOriginalPrice {
    final val = double.tryParse(_priceCtrl.text.trim());
    if (val == null || val <= 0) return null;
    return val;
  }

  int get _enteredDiscountPercent {
    final pct = int.tryParse(_discountCtrl.text.trim()) ?? 0;
    return pct.clamp(0, 99);
  }

  double? get _computedFinalPrice {
    final orig = _enteredOriginalPrice;
    if (orig == null) return null;
    final pct = _enteredDiscountPercent;
    if (pct <= 0) return orig;
    final discounted = (orig * (100 - pct) / 100).roundToDouble();
    return discounted < 1 ? 1.0 : discounted;
  }

  List<String> _resolvedColors() {
    final list = <String>[..._selectedColors];
    final rawCustom = _customColorCtrl.text.trim();
    if (rawCustom.isNotEmpty) {
      for (final part in rawCustom.split(',')) {
        final trimmed = part.trim();
        if (trimmed.isNotEmpty &&
            !list.any((c) => c.toLowerCase() == trimmed.toLowerCase())) {
          list.add(trimmed);
        }
      }
    }
    return list;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _priceCtrl.dispose();
    _discountCtrl.dispose();
    _stockCtrl.dispose();
    _customColorCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickMultiplePhotos() async {
    if (!widget.appState.isAdmin) return;
    final picked = await _picker.pickMultiImage(
      maxWidth: 1080,
      imageQuality: 75,
    );
    if (picked.isEmpty || !mounted) return;

    final nextFiles = List<XFile>.from(_productPhotos);
    final nextBytes = List<Uint8List>.from(_photoBytes);
    for (final x in picked) {
      if (nextFiles.length >= _maxPhotos) break;
      nextFiles.add(x);
      nextBytes.add(await x.readAsBytes());
    }

    if (picked.length + _productPhotos.length > _maxPhotos && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Maximum 3 photos allowed per product.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }

    setState(() {
      _productPhotos
        ..clear()
        ..addAll(nextFiles);
      _photoBytes
        ..clear()
        ..addAll(nextBytes);
    });
  }

  Future<void> _pickPhotoForSlot(int slotIndex) async {
    if (!widget.appState.isAdmin) return;
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1080,
      imageQuality: 75,
    );
    if (picked == null || !mounted) return;
    final bytes = await picked.readAsBytes();
    setState(() {
      if (slotIndex < _productPhotos.length) {
        _productPhotos[slotIndex] = picked;
        _photoBytes[slotIndex] = bytes;
      } else if (_productPhotos.length < _maxPhotos) {
        _productPhotos.add(picked);
        _photoBytes.add(bytes);
      }
    });
  }

  void _removePhotoAt(int index) {
    if (index < 0 || index >= _productPhotos.length) return;
    setState(() {
      _productPhotos.removeAt(index);
      _photoBytes.removeAt(index);
    });
  }

  void _setAsMainPhoto(int index) {
    if (index <= 0 || index >= _productPhotos.length) return;
    setState(() {
      final selectedFile = _productPhotos.removeAt(index);
      final selectedBytes = _photoBytes.removeAt(index);
      _productPhotos.insert(0, selectedFile);
      _photoBytes.insert(0, selectedBytes);
    });
  }

  void _onGenderChanged(String gender) {
    setState(() {
      _selectedGender = gender;
      final cats = _availableCategories;
      if (!cats.contains(_selectedCategory)) {
        _selectedCategory = cats.first;
      }
      _selectedSizes
        ..clear()
        ..add(_availableSizes.first);
    });
  }

  Future<void> _saveDress() async {
    if (!widget.appState.isAdmin) return;
    if (!_formKey.currentState!.validate()) return;

    final colors = _resolvedColors();
    if (colors.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select or enter at least one colour.'),
          backgroundColor: AppTheme.warning,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (_productPhotos.length < _minPhotos ||
        _productPhotos.length > _maxPhotos) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Upload $_minPhotos to $_maxPhotos product photos before saving (${_productPhotos.length}/$_maxPhotos selected).',
          ),
          backgroundColor: AppTheme.warning,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    // Upload all 2–3 selected photos to Cloudinary
    final uploadedUrls = <String>[];
    for (int i = 0; i < _photoBytes.length; i++) {
      final url = await _cloudinary.uploadBytes(
        _photoBytes[i],
        _productPhotos[i].name,
      );
      if (url != null) {
        uploadedUrls.add(url);
      }
    }

    if (uploadedUrls.length < _minPhotos) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Image upload failed. Check internet and try again.'),
            backgroundColor: AppTheme.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    final rawOrigPrice = _enteredOriginalPrice ?? 0;
    final discountPct = _enteredDiscountPercent;
    final finalPrice = _computedFinalPrice ?? rawOrigPrice;
    final origPriceToSave = discountPct > 0 && rawOrigPrice > finalPrice
        ? rawOrigPrice
        : null;
    final stock = int.tryParse(_stockCtrl.text.trim()) ?? 10;
    final sizes = _selectedSizes.isEmpty
        ? [_availableSizes.first]
        : _selectedSizes.toList();

    final tags = <String>{
      _selectedCategory.toLowerCase(),
      _selectedGender.toLowerCase(),
      if (_selectedGender == 'Women') 'ladies',
      if (_selectedGender == 'Men') 'mens',
      ...colors.map((c) => c.toLowerCase()),
      'new arrival',
    }.toList();

    final newProduct = Product(
      id: 'admin_${DateTime.now().millisecondsSinceEpoch}',
      name: _nameCtrl.text.trim(),
      brand: 'Siva Silks',
      category: _selectedCategory,
      price: finalPrice,
      originalPrice: origPriceToSave,
      imageUrl: uploadedUrls.first, // Cloudinary MAIN URL
      additionalImages: uploadedUrls.skip(1).toList(), // Cloudinary 2nd & 3rd URLs
      description: _descCtrl.text.trim().isNotEmpty
          ? _descCtrl.text.trim()
          : 'Curated $_selectedGender ${_selectedCategory.toLowerCase()} in ${colors.join(', ')} from Siva Silks.',
      sizes: sizes,
      colors: colors,
      rating: 4.8,
      reviewCount: 1,
      isNew: true,
      isFeatured: true,
      isTrusted: _isTrusted,
      stock: stock,
      tags: tags,
    );

    // Saves to Firestore + sends live New Arrival notification automatically!
    await widget.appState.addProduct(newProduct);
    if (!mounted) return;

    setState(() {
      _isSaving = false;
      _nameCtrl.clear();
      _priceCtrl.clear();
      _discountCtrl.clear();
      _stockCtrl.text = '10';
      _customColorCtrl.clear();
      _descCtrl.clear();
      _productPhotos.clear();
      _photoBytes.clear();
      _selectedGender = 'Women';
      _selectedCategory = 'Sarees';
      _isTrusted = false;
      _selectedColors
        ..clear()
        ..add('Maroon');
      _selectedSizes
        ..clear()
        ..add(_availableSizes.first);
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('"${newProduct.name}" uploaded & users notified!'),
        backgroundColor: AppTheme.success,
        behavior: SnackBarBehavior.floating,
      ),
    );
    widget.onProductSaved?.call();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.appState.isAdmin) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Admin login is required to upload product images.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppTheme.textSecondary),
          ),
        ),
      );
    }

    return AnimatedBuilder(
      animation: widget.appState,
      builder: (context, _) {
        final availableCats = _availableCategories;
        if (!availableCats.contains(_selectedCategory) &&
            availableCats.isNotEmpty) {
          _selectedCategory = availableCats.first;
        }
        final hasEnoughPhotos = _productPhotos.length >= _minPhotos;
        final origPrice = _enteredOriginalPrice;
        final discountPct = _enteredDiscountPercent;
        final finalPrice = _computedFinalPrice;
        final parsedStock = int.tryParse(_stockCtrl.text.trim()) ?? 10;

        return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          Row(
            children: [
              const Expanded(
                child: _StepLabel(
                  step: '1',
                  title: 'Upload Product Photos (2–3 Images)',
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: hasEnoughPhotos
                      ? AppTheme.success.withValues(alpha: 0.14)
                      : AppTheme.warning.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${_productPhotos.length} / $_maxPhotos',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: hasEnoughPhotos ? AppTheme.success : AppTheme.warning,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: hasEnoughPhotos ? AppTheme.accent : AppTheme.divider,
                width: hasEnoughPhotos ? 1.4 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _productPhotos.length >= _maxPhotos
                            ? null
                            : _pickMultiplePhotos,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 40),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon:
                            const Icon(Icons.photo_library_outlined, size: 18),
                        label: const Text(
                          'Pick 2–3 Photos from Gallery',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    if (_productPhotos.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () => setState(() {
                          _productPhotos.clear();
                          _photoBytes.clear();
                        }),
                        child: const Text(
                          'Clear',
                          style: TextStyle(
                            color: AppTheme.error,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: List.generate(_maxPhotos, (slot) {
                    final hasFile = slot < _photoBytes.length;
                    final bytes = hasFile ? _photoBytes[slot] : null;
                    final isMain = slot == 0;
                    final isRequired = slot < _minPhotos;

                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                            right: slot == _maxPhotos - 1 ? 0 : 8),
                        child: AspectRatio(
                          aspectRatio: 0.75,
                          child: InkWell(
                            onTap: () => _pickPhotoForSlot(slot),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              decoration: BoxDecoration(
                                color: AppTheme.surfaceVariant,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: hasFile
                                      ? (isMain
                                          ? AppTheme.primary
                                          : AppTheme.accent)
                                      : AppTheme.divider,
                                  width: hasFile ? 1.5 : 1,
                                ),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(11),
                                child: bytes != null
                                    ? Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          Image.memory(
                                            bytes,
                                            fit: BoxFit.cover,
                                            alignment: Alignment.topCenter,
                                            filterQuality: FilterQuality.high,
                                            isAntiAlias: true,
                                          ),
                                          Positioned(
                                            top: 5,
                                            left: 5,
                                            child: GestureDetector(
                                              onTap: () =>
                                                  _setAsMainPhoto(slot),
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 6,
                                                        vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: isMain
                                                      ? AppTheme.primaryDark
                                                      : Colors.black54,
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  isMain
                                                      ? 'MAIN'
                                                      : '#${slot + 1}',
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 9,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                          Positioned(
                                            top: 4,
                                            right: 4,
                                            child: GestureDetector(
                                              onTap: () => _removePhotoAt(slot),
                                              child: Container(
                                                width: 22,
                                                height: 22,
                                                decoration: const BoxDecoration(
                                                  color: Colors.black87,
                                                  shape: BoxShape.circle,
                                                ),
                                                child: const Icon(
                                                  Icons.close_rounded,
                                                  size: 13,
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
                                            Icons.add_photo_alternate_outlined,
                                            size: 24,
                                            color: AppTheme.primary,
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            'Photo ${slot + 1}',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: AppTheme.textPrimary,
                                            ),
                                          ),
                                          Text(
                                            isRequired
                                                ? 'Required'
                                                : 'Optional',
                                            style: TextStyle(
                                              fontSize: 9.5,
                                              color: isRequired
                                                  ? AppTheme.primary
                                                  : AppTheme.textLight,
                                              fontWeight: FontWeight.w600,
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
                Text(
                  'Upload 2 to 3 crisp product photos. Photo 1 (MAIN) is displayed as the cover image.',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppTheme.textSecondary.withValues(alpha: 0.9),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const _StepLabel(step: '2', title: 'Dress Details'),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.divider),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Gender selection first
                const Text(
                  'Gender *',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: _genders.map((g) {
                    final selected = _selectedGender == g;
                    return ChoiceChip(
                      label: Text(g),
                      selected: selected,
                      selectedColor: AppTheme.primaryDark,
                      labelStyle: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: selected ? Colors.white : AppTheme.textPrimary,
                      ),
                      onSelected: (_) => _onGenderChanged(g),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),

                // 2. Category (filtered by Gender + option to add new category)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: availableCats.contains(_selectedCategory)
                            ? _selectedCategory
                            : availableCats.first,
                        decoration:
                            const InputDecoration(labelText: 'Category *'),
                        items: availableCats
                            .map((c) =>
                                DropdownMenuItem(value: c, child: Text(c)))
                            .toList(),
                        onChanged: (v) {
                          if (v == null) return;
                          setState(() {
                            _selectedCategory = v;
                            _selectedSizes
                              ..clear()
                              ..add(_availableSizes.first);
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final added = await showManageCategoriesDialog(
                            context,
                            widget.appState,
                            initialGender: _selectedGender,
                          );
                          if (added != null &&
                              mounted &&
                              widget.appState
                                  .categoriesForGenderTab(_selectedGender)
                                  .contains(added)) {
                            setState(() {
                              _selectedCategory = added;
                              _selectedSizes
                                ..clear()
                                ..add(_availableSizes.first);
                            });
                          }
                        },
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: const Icon(Icons.add_rounded, size: 17),
                        label: const Text(
                          'New',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // 3. Product Name
                TextFormField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Product Name *',
                    hintText: 'e.g. Emerald Kanjivaram Silk Saree',
                  ),
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'Enter product name'
                      : null,
                ),
                const SizedBox(height: 14),

                // 4. Product Colour
                const Text(
                  'Colour *',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 7,
                  runSpacing: 6,
                  children: _presetColors.map((color) {
                    final selected = _selectedColors.contains(color);
                    return FilterChip(
                      label: Text(color),
                      selected: selected,
                      selectedColor: AppTheme.primaryLight,
                      checkmarkColor: AppTheme.primaryDark,
                      labelStyle: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: selected
                            ? AppTheme.primaryDark
                            : AppTheme.textSecondary,
                      ),
                      onSelected: (on) {
                        setState(() {
                          if (on) {
                            _selectedColors.add(color);
                          } else {
                            _selectedColors.remove(color);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _customColorCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Custom / Additional Colour (Optional)',
                    hintText: 'e.g. Magenta, Copper Gold (comma separated)',
                  ),
                ),
                const SizedBox(height: 14),

                // 5. Original Price + Discount % (number only) + Stock
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextFormField(
                        controller: _priceCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Original Price (₹) *',
                          hintText: '4999',
                        ),
                        validator: (v) {
                          final val = double.tryParse(v?.trim() ?? '');
                          if (val == null || val <= 0) return 'Valid price';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _discountCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(2),
                        ],
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Discount %',
                          hintText: '0–99',
                          suffixText: '%',
                        ),
                        validator: (v) {
                          final raw = v?.trim() ?? '';
                          if (raw.isEmpty) return null;
                          final pct = int.tryParse(raw);
                          if (pct == null || pct < 0 || pct > 99) {
                            return '0–99 only';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _stockCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Stock',
                          hintText: '10',
                        ),
                        validator: (v) {
                          final val = int.tryParse(v?.trim() ?? '');
                          if (val == null || val < 0) return 'Valid >= 0';
                          return null;
                        },
                      ),
                    ),
                  ],
                ),

                // Live Discount Price Preview
                if (origPrice != null && finalPrice != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: discountPct > 0
                          ? AppTheme.success.withValues(alpha: 0.08)
                          : AppTheme.surfaceVariant,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: discountPct > 0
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
                          'Store Price:',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                        Text(
                          '₹${finalPrice.toInt()}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: AppTheme.primaryDark,
                          ),
                        ),
                        if (discountPct > 0) ...[
                          Text(
                            '₹${origPrice.toInt()}',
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
                              '$discountPct% OFF',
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

                if (parsedStock < 10) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(
                        parsedStock <= 0
                            ? Icons.block_rounded
                            : Icons.warning_amber_rounded,
                        size: 15,
                        color:
                            parsedStock <= 0 ? AppTheme.error : AppTheme.warning,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          parsedStock <= 0
                              ? 'Stock is 0 — product will appear as Out of Stock.'
                              : 'Stock is below 10 — Low Stock alert will appear immediately.',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: parsedStock <= 0
                                ? AppTheme.error
                                : AppTheme.warning,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],

                const SizedBox(height: 14),
                Row(
                  children: [
                    Text(
                      _selectedCategory == 'Footwear'
                          ? 'Available Sizes (Indian Only)'
                          : 'Available Sizes',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: _availableSizes.map((size) {
                    final selected = _selectedSizes.contains(size);
                    return FilterChip(
                      label: Text(size),
                      selected: selected,
                      selectedColor: AppTheme.primaryLight,
                      checkmarkColor: AppTheme.primaryDark,
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: selected
                            ? AppTheme.primaryDark
                            : AppTheme.textSecondary,
                      ),
                      onSelected: (on) {
                        setState(() {
                          if (on) {
                            _selectedSizes.add(size);
                          } else if (_selectedSizes.length > 1) {
                            _selectedSizes.remove(size);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                InkWell(
                  onTap: () => setState(() => _isTrusted = !_isTrusted),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _isTrusted
                          ? AppTheme.success.withValues(alpha: 0.1)
                          : AppTheme.surfaceVariant,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _isTrusted
                            ? AppTheme.success.withValues(alpha: 0.5)
                            : AppTheme.divider,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.verified_rounded,
                          size: 20,
                          color: _isTrusted
                              ? AppTheme.success
                              : AppTheme.textSecondary,
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Trusted Product',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              Text(
                                'Display Trusted badge beside product price',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Switch.adaptive(
                          value: _isTrusted,
                          activeTrackColor: AppTheme.success,
                          onChanged: (v) => setState(() => _isTrusted = v),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _descCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Description (Optional)',
                    hintText: 'Fabric weave, occasion, or styling notes...',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _isSaving ? null : _saveDress,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryDark,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.cloud_upload_rounded, size: 20),
              label: Text(
                _isSaving
                    ? 'Uploading to Cloud...'
                    : 'Save Dress & Notify Users',
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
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

class _StepLabel extends StatelessWidget {
  final String step;
  final String title;

  const _StepLabel({required this.step, required this.title});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 22,
          height: 22,
          decoration: const BoxDecoration(
            color: AppTheme.primaryDark,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Text(
            step,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: AppTheme.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
