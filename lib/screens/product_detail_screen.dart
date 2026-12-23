import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';
import '../models/models.dart';
import '../data/app_state.dart';
import '../services/deep_link_service.dart';
import '../widgets/product_card.dart';
import '../widgets/shop_logo.dart';
import '../widgets/trusted_product_badge.dart';
import '../theme/app_theme.dart';

class ProductDetailScreen extends StatefulWidget {
  final Product product;
  final AppState appState;

  const ProductDetailScreen({
    super.key,
    required this.product,
    required this.appState,
  });

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen>
    with SingleTickerProviderStateMixin {
  String? _selectedSize;
  String? _selectedColor;
  late TabController _tabController;
  int _selectedImageIndex = 1; // Center thumbnail active by default
  double _turnProgress = 0.0; // -1.0 (left) .. 0.0 (center) .. +1.0 (right)

  // ── User Reviews ─────────────────────────────────────────────────────────
  final List<Review> _userReviews = [];
  int _userRating = 0;
  final TextEditingController _reviewController = TextEditingController();
  bool _submittingReview = false;
  bool _isSharing = false;

  Product get _liveProduct => widget.appState.products.firstWhere(
        (p) => p.id == widget.product.id,
        orElse: () => widget.product,
      );

  List<String> _displaySizes(Product product) => Product.sanitizeSizes(
        product.sizes,
        category: product.category,
        name: product.name,
        tags: product.tags,
      );

  List<({String url, double zoom, Alignment alignment})> get _galleryViews {
    final product = _liveProduct;
    final primary = product.imageUrl;
    final extra = product.additionalImages;
    final views = <({String url, double zoom, Alignment alignment})>[
      (
        url: extra.isNotEmpty ? extra[0] : primary,
        zoom: 1.0,
        alignment: Alignment.topCenter,
      ),
      (
        url: primary,
        zoom: 1.0,
        alignment: Alignment.topCenter,
      ),
      (
        url: extra.length > 1 ? extra[1] : primary,
        zoom: 1.0,
        alignment: Alignment.topCenter,
      ),
    ];
    for (var i = 2; i < extra.length && views.length < 4; i++) {
      views.add((
        url: extra[i],
        zoom: 1.0,
        alignment: Alignment.topCenter,
      ));
    }
    return views;
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    final initialSizes = _displaySizes(_liveProduct);
    final savedWishSize = widget.appState.wishlistSizeFor(_liveProduct.id);
    if (savedWishSize != null && initialSizes.contains(savedWishSize)) {
      _selectedSize = savedWishSize;
    } else if (initialSizes.isNotEmpty) {
      _selectedSize = initialSizes[0];
    }
    if (_liveProduct.colors.isNotEmpty) {
      _selectedColor = _liveProduct.colors[0];
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _reviewController.dispose();
    super.dispose();
  }

  void _selectGalleryIndex(int index) {
    final maxIdx = _galleryViews.length - 1;
    final clamped = index.clamp(0, maxIdx);
    setState(() {
      _selectedImageIndex = clamped;
      _turnProgress = switch (clamped) {
        0 => -0.78,
        1 => 0.0,
        _ => 0.78,
      };
    });
  }

  void _updateTurnProgress(double deltaProgress) {
    final maxIdx = _galleryViews.length - 1;
    final next = (_turnProgress + deltaProgress).clamp(-1.0, 1.0);
    final nextIdx =
        next < -0.35 ? 0 : (next > 0.35 ? maxIdx.clamp(0, 2) : 1);
    setState(() {
      _turnProgress = next;
      _selectedImageIndex = nextIdx;
    });
  }

  // ── 3D Carousel & Complete Theme Circle Podium ─────────────────────────────
  Widget _buildImageGallery(Product product) {
    final views = _galleryViews;
    const themeColor = AppTheme.primary;

    // Order cards so backside cards (rel != 0) paint BEFORE front card (rel == 0).
    final cardOrder = List<int>.generate(views.length, (i) => i)
      ..sort((a, b) {
        final aFront = a == _selectedImageIndex ? 1 : 0;
        final bFront = b == _selectedImageIndex ? 1 : 0;
        return aFront.compareTo(bFront);
      });

    return Container(
      color: const Color(0xFFFAF8F5),
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const SizedBox(height: 52),
            // Stacked front/back carousel standing atop the complete theme circle
            Expanded(
              child: GestureDetector(
                onHorizontalDragEnd: (details) {
                  final n = views.length;
                  final vx = details.primaryVelocity ?? 0;
                  if (vx < -180) {
                    _selectGalleryIndex((_selectedImageIndex + 1) % n);
                  } else if (vx > 180) {
                    _selectGalleryIndex((_selectedImageIndex + n - 1) % n);
                  }
                },
                onHorizontalDragUpdate: (details) {
                  _updateTurnProgress(details.delta.dx / 150);
                },
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final w = constraints.maxWidth;
                    final h = constraints.maxHeight;
                    final maxCardH = (h - 28).clamp(160.0, 296.0);
                    final cardW = (maxCardH * 0.75).clamp(140.0, w * 0.56);
                    final cardH = cardW / 0.75;
                    final centerLeft = (w - cardW) / 2;

                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // Complete closed 360° perspective circle platform at the base
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          height: 86,
                          child: _CompleteCircleTurntable(
                            progress: _turnProgress,
                            themeColor: themeColor,
                            onProgressChanged: (val) {
                              final nextIdx =
                                  val < -0.35 ? 0 : (val > 0.35 ? 2 : 1);
                              setState(() {
                                _turnProgress = val.clamp(-1.0, 1.0);
                                _selectedImageIndex = nextIdx;
                              });
                            },
                          ),
                        ),
                        // Backside and Front cards inside the carousel
                        ...cardOrder.map((i) {
                          final n = views.length;
                          int rel = i - _selectedImageIndex;
                          final half = n ~/ 2;
                          if (rel > half) rel -= n;
                          if (rel < -half) rel += n;
                          final isFront = rel == 0;
                          final isFarBack = rel.abs() >= 2;
                          final cardView = views[i];
                          final shiftX = isFarBack ? 0.0 : rel * (w * 0.24);
                          final leftPos = centerLeft + shiftX;

                          return AnimatedPositioned(
                            key: ValueKey('carousel_card_$i'),
                            duration: const Duration(milliseconds: 360),
                            curve: Curves.easeOutCubic,
                            left: leftPos,
                            top: isFront ? 4 : 18,
                            width: cardW,
                            height: cardH,
                            child: IgnorePointer(
                              ignoring: isFarBack,
                              child: GestureDetector(
                                onTap: () => _selectGalleryIndex(i),
                                child: AnimatedScale(
                                  duration: const Duration(milliseconds: 360),
                                  curve: Curves.easeOutCubic,
                                  scale: isFront
                                      ? 1.0
                                      : (isFarBack ? 0.68 : 0.78),
                                  child: AnimatedOpacity(
                                    duration:
                                        const Duration(milliseconds: 280),
                                    opacity: isFront
                                        ? 1.0
                                        : (isFarBack ? 0.0 : 0.90),
                                    child: Transform(
                                      alignment: Alignment.center,
                                      transform: Matrix4.identity()
                                        ..setEntry(3, 2, 0.0012)
                                        ..rotateY(isFront
                                            ? _turnProgress * 0.28
                                            : rel.clamp(-1, 1) * 0.16),
                                      child: Container(
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF3EFEA),
                                        borderRadius: BorderRadius.circular(18),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(
                                                alpha: isFront ? 0.14 : 0.07),
                                            blurRadius: isFront ? 18 : 10,
                                            offset: const Offset(0, 6),
                                          ),
                                        ],
                                      ),
                                      foregroundDecoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(18),
                                        border: Border.all(
                                          color: isFront
                                              ? themeColor.withValues(alpha: 0.28)
                                              : Colors.white.withValues(alpha: 0.55),
                                          width: isFront ? 1.2 : 1.0,
                                        ),
                                      ),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(18),
                                        child: isFront
                                            ? InteractiveViewer(
                                                minScale: 1.0,
                                                maxScale: 3.0,
                                                child: SizedBox.expand(
                                                  child: ProductImage(
                                                    imageUrl: cardView.url,
                                                    fit: BoxFit.cover,
                                                    alignment:
                                                        cardView.alignment,
                                                  ),
                                                ),
                                              )
                                            : ImageFiltered(
                                                imageFilter: ui.ImageFilter.blur(
                                                  sigmaX: 2.8,
                                                  sigmaY: 2.8,
                                                ),
                                                child: SizedBox.expand(
                                                  child: ProductImage(
                                                    imageUrl: cardView.url,
                                                    fit: BoxFit.cover,
                                                    alignment:
                                                        cardView.alignment,
                                                  ),
                                                ),
                                              ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            ),
                          );
                        }),
                      ],
                    );
                  },
                ),
              ),
            ),
            // Rounded Thumbnail Strip (supports 2–4 images without overflow)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(views.length, (i) {
                  final v = views[i];
                  final selected = i == _selectedImageIndex;
                  return Padding(
                    padding:
                        EdgeInsets.only(right: i == views.length - 1 ? 0 : 12),
                    child: GestureDetector(
                      onTap: () => _selectGalleryIndex(i),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        width: 54,
                        height: 72,
                        decoration: BoxDecoration(
                          color: selected
                              ? AppTheme.primaryLight
                              : AppTheme.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: selected
                                ? themeColor
                                : AppTheme.divider.withValues(alpha: 0.8),
                            width: selected ? 2.0 : 1,
                          ),
                          boxShadow: selected
                              ? [
                                  BoxShadow(
                                    color: themeColor.withValues(alpha: 0.2),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ]
                              : null,
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: ProductImage(
                            imageUrl: v.url,
                            fit: BoxFit.cover,
                            alignment: v.alignment,
                          ),
                        ),
                      ),
                    ),
                  );
                }),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _buildShareMessage(Product product, String shareUrl) {
    final priceLine = product.isOnSale
        ? 'Price: ₹${product.price.toInt()} (MRP ₹${product.originalPrice!.toInt()} • ${product.discountPercentage.round()}% OFF)'
        : 'Price: ₹${product.price.toInt()}';
    final sizes = _displaySizes(product);
    final parts = <String>[
      '✨ ${product.name}',
      '${product.brand} • ${product.category}',
      priceLine,
      if (product.colors.isNotEmpty) 'Colors: ${product.colors.join(', ')}',
      if (sizes.isNotEmpty) 'Sizes: ${sizes.join(', ')}',
      if (product.description.trim().isNotEmpty) '',
      if (product.description.trim().isNotEmpty) product.description.trim(),
      '',
      'View Product in ${widget.appState.shopAboutInfo.shopName}:',
      shareUrl,
    ];
    return parts.join('\n');
  }

  Future<XFile?> _prepareShareImage(Product product) async {
    final candidates = <String>[
      if (product.imageUrl.trim().isNotEmpty) product.imageUrl.trim(),
      for (final extra in product.additionalImages)
        if (extra.trim().isNotEmpty) extra.trim(),
    ];
    if (candidates.isEmpty) return null;

    Uint8List? bytes;
    var ext = 'jpg';
    for (final raw in candidates) {
      try {
        if (raw.startsWith('http://') || raw.startsWith('https://')) {
          final resp = await http
              .get(Uri.parse(raw))
              .timeout(const Duration(seconds: 12));
          if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
            bytes = resp.bodyBytes;
            if (raw.toLowerCase().contains('.png')) ext = 'png';
            break;
          }
        } else if (raw.startsWith('assets/')) {
          final data = await rootBundle.load(raw);
          bytes = data.buffer.asUint8List();
          if (raw.toLowerCase().endsWith('.png')) ext = 'png';
          if (bytes.isNotEmpty) break;
        } else if (raw.startsWith('data:image/')) {
          final commaIdx = raw.indexOf(',');
          if (commaIdx != -1) {
            if (raw.substring(0, commaIdx).contains('png')) ext = 'png';
            bytes = base64Decode(raw.substring(commaIdx + 1));
            if (bytes.isNotEmpty) break;
          }
        } else if (!kIsWeb && File(raw).existsSync()) {
          return XFile(raw);
        }
      } catch (e) {
        debugPrint('Share image candidate skipped ($raw): $e');
      }
    }

    if (bytes == null || bytes.isEmpty) return null;
    final mime = ext == 'png' ? 'image/png' : 'image/jpeg';
    if (kIsWeb) {
      return XFile.fromData(
        bytes,
        mimeType: mime,
        name: 'siva_silks_product.$ext',
      );
    }

    try {
      final cacheDir = await DeepLinkService.getAndroidCacheDir();
      final baseDir = (cacheDir != null && cacheDir.isNotEmpty)
          ? cacheDir
          : Directory.systemTemp.path;
      final safeId = product.id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final tempFile = File(
        '$baseDir${Platform.pathSeparator}siva_silks_$safeId.$ext',
      );
      await tempFile.writeAsBytes(bytes, flush: true);
      return XFile(tempFile.path, mimeType: mime);
    } catch (e) {
      debugPrint('Share image write failed: $e');
      return null;
    }
  }

  Future<void> _shareProduct(BuildContext originCtx, Product product) async {
    if (_isSharing) return;
    setState(() => _isSharing = true);

    Rect? originRect;
    final renderBox = originCtx.findRenderObject() as RenderBox?;
    if (renderBox != null && renderBox.hasSize) {
      final offset = renderBox.localToGlobal(Offset.zero);
      originRect = offset & renderBox.size;
    }

    final shareUrl = await widget.appState.ensureProductShareUrlStored(product);
    final text = _buildShareMessage(product, shareUrl);
    try {
      final imageFile = await _prepareShareImage(product);
      ShareResult result;
      if (imageFile != null) {
        try {
          result = await SharePlus.instance.share(
            ShareParams(
              files: [imageFile],
              text: text,
              subject: '${product.name} — Siva Silks',
              sharePositionOrigin: originRect,
            ),
          );
        } catch (e) {
          debugPrint('Share with image fallback to text: $e');
          result = await SharePlus.instance.share(
            ShareParams(
              text: text,
              subject: '${product.name} — Siva Silks',
              sharePositionOrigin: originRect,
            ),
          );
        }
      } else {
        result = await SharePlus.instance.share(
          ShareParams(
            text: text,
            subject: '${product.name} — Siva Silks',
            sharePositionOrigin: originRect,
          ),
        );
      }

      if (mounted && result.status == ShareResultStatus.unavailable) {
        await Clipboard.setData(ClipboardData(text: text));
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Product details copied to clipboard to share!'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      debugPrint('Share failed: $e');
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Product details copied to clipboard!'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  void _showSizeGuide(Product product) {
    final isFootwear = product.category == 'Footwear';
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          isFootwear ? 'Indian Footwear Size Guide' : 'Size Guide',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        content: SingleChildScrollView(
          child: Text(
            isFootwear
                ? 'All footwear sizes in Siva Silks use standard Indian (IND) sizing:\n\n'
                    '• Kids: IND 8C (15 cm) to IND 5 (23.5 cm)\n'
                    '• Women: IND 3 (22 cm) to IND 9 (27 cm)\n'
                    '• Men: IND 5 (24 cm) to IND 11 (29 cm)'
                : 'Select your regular Indian boutique fit.\n\n'
                    '• Sarees & Blouses: XS to XXL boutique blouse sizing (with 5.5m saree drape)\n'
                    '• Apparel: XS to XXL standard boutique measurements',
            style: const TextStyle(
              fontSize: 13,
              height: 1.5,
              color: AppTheme.textSecondary,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.appState,
      builder: (context, _) {
        final product = _liveProduct;
        final isWishlisted = widget.appState.isWishlisted(product.id);
        final displaySizes = _displaySizes(product);
        if (displaySizes.isNotEmpty &&
            (_selectedSize == null || !displaySizes.contains(_selectedSize))) {
          _selectedSize = displaySizes.first;
        }
        if (product.colors.isNotEmpty &&
            (_selectedColor == null ||
                !product.colors.contains(_selectedColor))) {
          _selectedColor = product.colors.first;
        }

        return Scaffold(
          backgroundColor: AppTheme.background,
          body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 490,
            pinned: true,
            centerTitle: true,
            backgroundColor: const Color(0xFFFAF8F5),
            elevation: 0,
            title: const Text(
              'Details',
              style: TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            leading: Padding(
              padding: const EdgeInsets.all(8),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: IconButton(
                  icon: const Icon(Icons.arrow_back_ios_new_rounded,
                      size: 16, color: AppTheme.textPrimary),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 8, top: 8, bottom: 8),
                child: Builder(
                  builder: (shareBtnCtx) => Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.08),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      tooltip: 'Share product',
                      icon: _isSharing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppTheme.primaryDark,
                              ),
                            )
                          : const Icon(
                              Icons.share_outlined,
                              size: 19,
                              color: AppTheme.textPrimary,
                            ),
                      onPressed: _isSharing
                          ? null
                          : () => _shareProduct(shareBtnCtx, product),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12, top: 8, bottom: 8),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      isWishlisted
                          ? Icons.favorite_rounded
                          : Icons.favorite_outline_rounded,
                      size: 19,
                      color: isWishlisted
                          ? const Color(0xFFE53935)
                          : AppTheme.textPrimary,
                    ),
                    onPressed: () {
                      final wasWishlisted = isWishlisted;
                      widget.appState.toggleWishlist(
                        product.id,
                        selectedSize: _selectedSize,
                      );
                      setState(() {});
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          SnackBar(
                            content: Text(
                              wasWishlisted
                                  ? 'Removed from Wishlist'
                                  : 'Added to Wishlist',
                            ),
                            behavior: SnackBarBehavior.floating,
                            duration: const Duration(seconds: 2),
                          ),
                        );
                    },
                  ),
                ),
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: _buildImageGallery(product),
            ),
          ),

          SliverToBoxAdapter(
            child: Container(
              decoration: const BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    product.brand.toUpperCase(),
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: AppTheme.secondary,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 2,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    width: 26,
                                    height: 26,
                                    padding: const EdgeInsets.all(3),
                                    decoration: BoxDecoration(
                                      color: AppTheme.primaryDark,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: AppTheme.secondary
                                            .withValues(alpha: 0.7),
                                        width: 1,
                                      ),
                                    ),
                                    child: const ShopLogoImage(size: 18),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                product.name,
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.textPrimary,
                                  height: 1.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              alignment: WrapAlignment.end,
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                if (product.isTrusted)
                                  const TrustedProductBadge(),
                                Text(
                                  '₹${product.price.toInt()}',
                                  style: const TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                            if (product.isOnSale) ...[
                              Text(
                                '₹${product.originalPrice!.toInt()}',
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: AppTheme.textLight,
                                  decoration: TextDecoration.lineThrough,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppTheme.success,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '${product.discountPercentage.round()}% OFF',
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
                      ],
                    ),

                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Row(
                          children: List.generate(
                            5,
                            (i) => Icon(
                              Icons.star_rounded,
                              size: 16,
                              color: i < product.rating.floor()
                                  ? AppTheme.accent
                                  : AppTheme.divider,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${product.rating} (${product.reviewCount} reviews)',
                          style: const TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),

                    if (product.stock <= 0) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: AppTheme.error.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: AppTheme.error.withValues(alpha: 0.35),
                          ),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.block_rounded,
                              size: 16,
                              color: AppTheme.error,
                            ),
                            SizedBox(width: 6),
                            Text(
                              'Currently Out of Stock',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.error,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 24),
                    const Divider(color: AppTheme.divider),
                    const SizedBox(height: 16),

                    // Color selection
                    if (product.colors.isNotEmpty) ...[
                      Row(
                        children: [
                          const Text(
                            'Color: ',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          Text(
                            _selectedColor ?? '',
                            style: const TextStyle(
                              fontSize: 14,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 16,
                        runSpacing: 12,
                        children: product.colors.map((color) {
                          final selected = _selectedColor == color;
                          return GestureDetector(
                            onTap: () =>
                                setState(() => _selectedColor = color),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 18, vertical: 10),
                              decoration: BoxDecoration(
                                color: selected
                                    ? AppTheme.primary
                                    : AppTheme.surface,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: selected
                                      ? AppTheme.primary
                                      : AppTheme.divider,
                                  width: selected ? 1.5 : 1,
                                ),
                              ),
                              child: Text(
                                color,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: selected
                                      ? Colors.white
                                      : AppTheme.textSecondary,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 20),
                    ],

                    // Size selection
                    if (displaySizes.isNotEmpty) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Text(
                                product.category == 'Footwear'
                                    ? 'Indian Size: '
                                    : 'Size: ',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              Text(
                                _selectedSize ?? '',
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                          TextButton.icon(
                            onPressed: () => _showSizeGuide(product),
                            icon: const Icon(Icons.straighten_rounded,
                                size: 14),
                            label: Text(
                              product.category == 'Footwear'
                                  ? 'Indian Size Guide'
                                  : 'Size Guide',
                            ),
                            style: TextButton.styleFrom(
                              foregroundColor: AppTheme.secondary,
                              textStyle: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                              padding: EdgeInsets.zero,
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: displaySizes.map((size) {
                          final selected = _selectedSize == size;
                          return GestureDetector(
                            onTap: () {
                              setState(() => _selectedSize = size);
                              if (isWishlisted) {
                                widget.appState
                                    .updateWishlistSize(product.id, size);
                              }
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 150),
                              width: size.length > 4 ? null : 56,
                              height: 40,
                              padding: size.length > 4 ? const EdgeInsets.symmetric(horizontal: 16) : null,
                              decoration: BoxDecoration(
                                color: selected
                                    ? AppTheme.primary
                                    : AppTheme.surface,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: selected
                                      ? AppTheme.primary
                                      : AppTheme.divider,
                                ),
                              ),
                              child: Center(
                                child: Text(
                                  size,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: selected
                                        ? Colors.white
                                        : AppTheme.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 24),
                    ],

                    // Tabs
                    TabBar(
                      controller: _tabController,
                      labelColor: AppTheme.primary,
                      unselectedLabelColor: AppTheme.textSecondary,
                      indicatorColor: AppTheme.secondary,
                      indicatorSize: TabBarIndicatorSize.label,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                      labelStyle: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                      tabs: const [
                        Tab(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('Description', maxLines: 1, softWrap: false),
                          ),
                        ),
                        Tab(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('Details', maxLines: 1, softWrap: false),
                          ),
                        ),
                        Tab(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('Reviews', maxLines: 1, softWrap: false),
                          ),
                        ),
                      ],
                    ),

                    SizedBox(
                      height: 220,
                      child: TabBarView(
                        controller: _tabController,
                        children: [
                          SingleChildScrollView(
                            padding: const EdgeInsets.only(top: 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Description',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  product.description,
                                  style: const TextStyle(
                                    color: AppTheme.textSecondary,
                                    fontSize: 14,
                                    height: 1.6,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SingleChildScrollView(
                            padding: const EdgeInsets.only(top: 16),
                            child: Column(
                              children: [
                                _detailRow('Category', product.category),
                                _detailRow('Brand', product.brand),
                                _detailRow(
                                  'Availability',
                                  product.stock > 0
                                      ? 'In Stock'
                                      : 'Out of Stock',
                                ),
                                _detailRow('SKU', product.id.toUpperCase()),
                              ],
                            ),
                          ),
                          SingleChildScrollView(
                            padding: const EdgeInsets.only(top: 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // ── Rating summary ─────────────────────────
                                Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: AppTheme.primaryLight,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    children: [
                                      Column(
                                        children: [
                                          Text(
                                            widget.product.rating.toStringAsFixed(1),
                                            style: const TextStyle(
                                              fontSize: 32,
                                              fontWeight: FontWeight.w900,
                                              color: AppTheme.primary,
                                            ),
                                          ),
                                          Row(
                                            children: List.generate(5, (i) => Icon(
                                              Icons.star_rounded,
                                              size: 14,
                                              color: i < widget.product.rating.floor()
                                                  ? AppTheme.accent
                                                  : AppTheme.divider,
                                            )),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${widget.product.reviewCount + _userReviews.length} reviews',
                                            style: const TextStyle(
                                              fontSize: 10,
                                              color: AppTheme.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(width: 16),
                                      const Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            _RatingBar(label: '5★', fill: 0.68),
                                            _RatingBar(label: '4★', fill: 0.20),
                                            _RatingBar(label: '3★', fill: 0.07),
                                            _RatingBar(label: '2★', fill: 0.03),
                                            _RatingBar(label: '1★', fill: 0.02),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 12),
                                // ── Existing reviews ───────────────────────
                                ...sampleReviews.map(_buildReviewTile),
                                ..._userReviews.map(_buildReviewTile),
                                const SizedBox(height: 8),
                                // ── Add your review ────────────────────────
                                _buildAddReviewSection(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ),
          // ── You May Also Like ──────────────────────────────────
          SliverToBoxAdapter(
            child: _buildRecommended(),
          ),
        ],
      ),
    );
      },
    );
  }

  Widget _buildRecommended() {
    final others = widget.appState.products
        .where((p) => p.id != widget.product.id)
        .toList();
    final sameCatFeatured = others
        .where((p) => p.isFeatured && p.category == widget.product.category);
    final otherFeatured = others
        .where((p) => p.isFeatured && p.category != widget.product.category);
    final fallbackOthers = others.where((p) => !p.isFeatured);

    final seenIds = <String>{};
    final featuredList = <Product>[];
    for (final p in [...sameCatFeatured, ...otherFeatured, ...fallbackOthers]) {
      if (seenIds.add(p.id)) {
        featuredList.add(p);
        if (featuredList.length >= 10) break;
      }
    }

    if (featuredList.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 20, 16, 12),
          child: Row(
            children: [
              Text(
                'Featured Products',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                ),
              ),
              SizedBox(width: 8),
              Expanded(child: Divider(color: AppTheme.divider)),
            ],
          ),
        ),
        SizedBox(
          height: 274,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: featuredList.length,
            itemBuilder: (_, i) => SizedBox(
              width: 155,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ProductCard(
                  product: featuredList[i],
                  appState: widget.appState,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ProductDetailScreen(
                        product: featuredList[i],
                        appState: widget.appState,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: const TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 13,
              ),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              color: AppTheme.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAddReviewSection() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Add Your Thoughts',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          // Star rating selector
          Row(
            children: [
              const Text('Rating: ',
                  style: TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
              ...List.generate(5, (i) => GestureDetector(
                onTap: () => setState(() => _userRating = i + 1),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Icon(
                    i < _userRating ? Icons.star_rounded : Icons.star_border_rounded,
                    size: 28,
                    color: i < _userRating ? AppTheme.accent : AppTheme.textLight,
                  ),
                ),
              )),
              if (_userRating > 0)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Text(
                    ['', 'Poor', 'Fair', 'Good', 'Very Good', 'Excellent'][_userRating],
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTheme.accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          // Review text field
          TextField(
            controller: _reviewController,
            maxLines: 3,
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              hintText: 'Share your experience with this product...',
              hintStyle: const TextStyle(fontSize: 12, color: AppTheme.textLight),
              filled: true,
              fillColor: AppTheme.surfaceVariant,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.all(12),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _userRating == 0 || _submittingReview
                  ? null
                  : _submitReview,
              icon: _submittingReview
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.rate_review_rounded, size: 16),
              label: Text(_submittingReview ? 'Submitting...' : 'Submit Review'),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size.fromHeight(40),
                textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _submitReview() async {
    final text = _reviewController.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please write something before submitting')),
      );
      return;
    }
    setState(() => _submittingReview = true);
    await Future.delayed(const Duration(milliseconds: 800));
    if (!mounted) return;
    final newReview = Review(
      id: 'u${DateTime.now().millisecondsSinceEpoch}',
      userName: 'You',
      userAvatar: 'Y',
      rating: _userRating.toDouble(),
      comment: text,
      date: null,
      verified: false,
    );
    setState(() {
      _userReviews.add(newReview);
      _userRating = 0;
      _reviewController.clear();
      _submittingReview = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            Icon(Icons.check_circle_rounded, color: Colors.white, size: 16),
            SizedBox(width: 8),
            Text('Review submitted! Thank you.'),
          ],
        ),
        backgroundColor: AppTheme.success,
      ),
    );
  }

  Widget _buildReviewTile(Review review) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: AppTheme.primary,
                child: Text(
                  review.userAvatar,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  review.userName,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
              Row(
                children: List.generate(
                  5,
                  (i) => Icon(
                    Icons.star_rounded,
                    size: 13,
                    color: i < review.rating.floor()
                        ? AppTheme.accent
                        : AppTheme.divider,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            review.comment,
            style: const TextStyle(
              color: AppTheme.textSecondary,
              fontSize: 13,
              height: 1.5,
            ),
          ),
          if (review.verified)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Icon(Icons.verified_rounded,
                      size: 13, color: AppTheme.success),
                  SizedBox(width: 4),
                  Text(
                    'Verified Purchase',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppTheme.success,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ── Rating Bar Widget ─────────────────────────────────────────────────────────

class _RatingBar extends StatelessWidget {
  final String label;
  final double fill;
  const _RatingBar({required this.label, required this.fill});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 20,
            child: Text(label,
                style: const TextStyle(
                    fontSize: 9,
                    color: AppTheme.textSecondary,
                    fontWeight: FontWeight.w600)),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: fill,
                minHeight: 6,
                backgroundColor: AppTheme.divider,
                valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.accent),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Complete Closed Circle Turntable Platform (App Theme Color) ──────────────

class _CompleteCircleTurntable extends StatelessWidget {
  final double progress; // -1.0 .. 1.0
  final Color themeColor;
  final ValueChanged<double> onProgressChanged;

  const _CompleteCircleTurntable({
    required this.progress,
    required this.themeColor,
    required this.onProgressChanged,
  });

  double _progressFromLocalX(double localX, double width) {
    const horizontalMargin = 24.0;
    final usable = (width - horizontalMargin * 2).clamp(1.0, width);
    final t = ((localX - horizontalMargin) / usable).clamp(0.0, 1.0);
    return t * 2.0 - 1.0;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        const h = 86.0;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) =>
              onProgressChanged(_progressFromLocalX(d.localPosition.dx, w)),
          onHorizontalDragUpdate: (d) =>
              onProgressChanged(_progressFromLocalX(d.localPosition.dx, w)),
          child: SizedBox(
            height: h,
            width: w,
            child: CustomPaint(
              painter: _FullCirclePodiumPainter(themeColor: themeColor),
            ),
          ),
        );
      },
    );
  }
}

class _FullCirclePodiumPainter extends CustomPainter {
  final Color themeColor;
  const _FullCirclePodiumPainter({required this.themeColor});

  @override
  void paint(Canvas canvas, Size size) {
    const margin = 24.0;
    final rect = Rect.fromCenter(
      center: Offset(size.width / 2, 42),
      width: size.width - margin * 2,
      height: 64,
    );

    // Subtle translucent podium tint
    final fillPaint = Paint()
      ..style = PaintingStyle.fill
      ..shader = RadialGradient(
        colors: [
          themeColor.withValues(alpha: 0.045),
          themeColor.withValues(alpha: 0.008),
        ],
      ).createShader(rect);
    canvas.drawOval(rect, fillPaint);

    // Minimal, light 360-degree closed theme-colored circle stroke
    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9
      ..color = themeColor.withValues(alpha: 0.25);
    canvas.drawOval(rect, strokePaint);
  }

  @override
  bool shouldRepaint(covariant _FullCirclePodiumPainter oldDelegate) =>
      oldDelegate.themeColor != themeColor;
}
