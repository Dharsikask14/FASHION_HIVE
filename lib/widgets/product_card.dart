import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../models/models.dart';
import '../data/app_state.dart';
import '../theme/app_theme.dart';
import 'trusted_product_badge.dart';

class ProductCard extends StatelessWidget {
  final Product product;
  final AppState appState;
  final VoidCallback onTap;
  final bool showWishlistSize;

  const ProductCard({
    super.key,
    required this.product,
    required this.appState,
    required this.onTap,
    this.showWishlistSize = false,
  });

  @override
  Widget build(BuildContext context) {
    final isWishlisted = appState.isWishlisted(product.id);
    final savedWishSize = appState.wishlistSizeFor(product.id);
    final fallbackSizes = Product.sanitizeSizes(
      product.sizes,
      category: product.category,
      name: product.name,
      tags: product.tags,
    );

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(16),
                    ),
                    child: Container(
                      color: AppTheme.surfaceVariant,
                      width: double.infinity,
                      height: double.infinity,
                      child: ProductImage(imageUrl: product.imageUrl),
                    ),
                  ),
                  // Badge
                  if (product.stock <= 0)
                    Positioned(
                      top: 10,
                      left: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.error,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'OUT OF STOCK',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                    )
                  else if (product.isOnSale || product.isNew)
                    Positioned(
                      top: 10,
                      left: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: product.isOnSale
                              ? AppTheme.secondary
                              : AppTheme.accent,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          product.isOnSale
                              ? '-${product.discountPercentage.round()}% OFF'
                              : 'NEW',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ),
                  // Wishlist
                  Positioned(
                    top: 8,
                    right: 8,
                    child: GestureDetector(
                      onTap: () => appState.toggleWishlist(
                        product.id,
                        selectedSize: savedWishSize ??
                            (fallbackSizes.isNotEmpty
                                ? fallbackSizes.first
                                : null),
                      ),
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.9),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.1),
                              blurRadius: 8,
                            ),
                          ],
                        ),
                        child: Icon(
                          isWishlisted
                              ? Icons.favorite_rounded
                              : Icons.favorite_outline_rounded,
                          size: 16,
                          color: isWishlisted
                              ? AppTheme.secondary
                              : AppTheme.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Details
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.brand.toUpperCase(),
                    style: const TextStyle(
                      fontSize: 9,
                      color: AppTheme.textSecondary,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    product.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(
                        Icons.star_rounded,
                        size: 12,
                        color: AppTheme.accent,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        '${product.rating}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '(${product.reviewCount})',
                        style: const TextStyle(
                          fontSize: 10,
                          color: AppTheme.textLight,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Text(
                            '₹${product.price.toInt()}',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          if (product.isOnSale) ...[
                            const SizedBox(width: 5),
                            Text(
                              '₹${product.originalPrice!.toInt()}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppTheme.textLight,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                          ],
                          if (product.isTrusted) ...[
                            const SizedBox(width: 6),
                            const TrustedProductBadge(compact: true),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (showWishlistSize &&
                      savedWishSize != null &&
                      savedWishSize.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryLight,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Size: $savedWishSize',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primaryDark,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Smart image loader: asset, file, base64, or resilient network ────────────
class ProductImage extends StatelessWidget {
  final String imageUrl;
  final BoxFit fit;
  final AlignmentGeometry alignment;

  const ProductImage({
    super.key,
    required this.imageUrl,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.topCenter,
  });

  @override
  Widget build(BuildContext context) {
    final cleanUrl = imageUrl.trim();
    if (cleanUrl.isEmpty) {
      return const _ImagePlaceholder();
    }
    if (cleanUrl.startsWith('assets/')) {
      return Image.asset(
        cleanUrl,
        fit: fit,
        alignment: alignment,
        width: double.infinity,
        height: double.infinity,
        filterQuality: FilterQuality.high,
        isAntiAlias: true,
        errorBuilder: (_, __, ___) => const _ImagePlaceholder(),
      );
    }
    if (cleanUrl.startsWith('data:image')) {
      final commaIdx = cleanUrl.indexOf(',');
      if (commaIdx != -1) {
        try {
          final bytes = base64Decode(cleanUrl.substring(commaIdx + 1));
          return Image.memory(
            bytes,
            fit: fit,
            alignment: alignment,
            width: double.infinity,
            height: double.infinity,
            filterQuality: FilterQuality.high,
            isAntiAlias: true,
            errorBuilder: (_, __, ___) => const _ImagePlaceholder(),
          );
        } catch (_) {
          return const _ImagePlaceholder();
        }
      }
      return const _ImagePlaceholder();
    }
    if (!cleanUrl.startsWith('http://') && !cleanUrl.startsWith('https://')) {
      if (kIsWeb) return const _ImagePlaceholder();
      final cleanPath =
          cleanUrl.startsWith('file://') ? cleanUrl.substring(7) : cleanUrl;
      final file = File(cleanPath);
      if (file.existsSync()) {
        return Image.file(
          file,
          fit: fit,
          alignment: alignment,
          width: double.infinity,
          height: double.infinity,
          filterQuality: FilterQuality.high,
          isAntiAlias: true,
          errorBuilder: (_, __, ___) => const _ImagePlaceholder(),
        );
      }
      return const _ImagePlaceholder();
    }
    return _NetworkProductImage(
      url: cleanUrl,
      fit: fit,
      alignment: alignment,
    );
  }
}

class _NetworkProductImage extends StatefulWidget {
  final String url;
  final BoxFit fit;
  final AlignmentGeometry alignment;

  const _NetworkProductImage({
    required this.url,
    required this.fit,
    required this.alignment,
  });

  @override
  State<_NetworkProductImage> createState() => _NetworkProductImageState();
}

class _NetworkProductImageState extends State<_NetworkProductImage> {
  static final Map<String, Uint8List> _byteCache = <String, Uint8List>{};

  Uint8List? _bytes;
  bool _useHttpFallback = false;
  bool _loadingFallback = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _bytes = _byteCache[widget.url];
    if (_bytes != null) {
      _useHttpFallback = true;
    }
  }

  @override
  void didUpdateWidget(covariant _NetworkProductImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _bytes = _byteCache[widget.url];
      _useHttpFallback = _bytes != null;
      _loadingFallback = false;
      _failed = false;
    }
  }

  Future<void> _fetchWithHttp({bool manual = false}) async {
    if (_loadingFallback) return;
    setState(() {
      _useHttpFallback = true;
      _loadingFallback = true;
      _failed = false;
    });

    if (manual) {
      PaintingBinding.instance.imageCache.evict(NetworkImage(widget.url));
    }

    const delays = [Duration.zero, Duration(milliseconds: 500), Duration(seconds: 1)];
    for (var attempt = 0; attempt < delays.length; attempt++) {
      if (delays[attempt] > Duration.zero) {
        await Future<void>.delayed(delays[attempt]);
      }
      if (!mounted) return;
      try {
        final resp = await http
            .get(Uri.parse(widget.url))
            .timeout(const Duration(seconds: 10));
        if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
          if (_byteCache.length > 80) {
            _byteCache.remove(_byteCache.keys.first);
          }
          _byteCache[widget.url] = resp.bodyBytes;
          if (!mounted) return;
          setState(() {
            _bytes = resp.bodyBytes;
            _loadingFallback = false;
            _failed = false;
          });
          return;
        }
        debugPrint(
            'ProductImage HTTP ${resp.statusCode} for ${widget.url} (attempt ${attempt + 1})');
      } catch (e) {
        debugPrint(
            'ProductImage HTTP fallback error (${widget.url}, attempt ${attempt + 1}): $e');
      }
    }

    if (!mounted) return;
    setState(() {
      _loadingFallback = false;
      _failed = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_bytes != null) {
      return Image.memory(
        _bytes!,
        fit: widget.fit,
        alignment: widget.alignment,
        width: double.infinity,
        height: double.infinity,
        filterQuality: FilterQuality.high,
        isAntiAlias: true,
        errorBuilder: (_, __, ___) => const _ImagePlaceholder(),
      );
    }

    if (_useHttpFallback) {
      if (_loadingFallback) {
        return const Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 1.8),
          ),
        );
      }
      if (_failed) {
        return _ImagePlaceholder(onRetry: () => _fetchWithHttp(manual: true));
      }
    }

    return Image.network(
      widget.url,
      fit: widget.fit,
      alignment: widget.alignment,
      width: double.infinity,
      height: double.infinity,
      filterQuality: FilterQuality.high,
      isAntiAlias: true,
      loadingBuilder: (_, child, progress) => progress == null
          ? child
          : const Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 1.8),
              ),
            ),
      errorBuilder: (_, error, __) {
        debugPrint('ProductImage network error (${widget.url}): $error');
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_loadingFallback && _bytes == null && !_failed) {
            _fetchWithHttp();
          }
        });
        return const Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 1.8),
          ),
        );
      },
    );
  }
}

class _ImagePlaceholder extends StatelessWidget {
  final VoidCallback? onRetry;
  const _ImagePlaceholder({this.onRetry});
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onRetry,
      child: Container(
        color: AppTheme.surfaceVariant,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                onRetry != null
                    ? Icons.refresh_rounded
                    : Icons.image_outlined,
                size: 32,
                color: AppTheme.textLight,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
