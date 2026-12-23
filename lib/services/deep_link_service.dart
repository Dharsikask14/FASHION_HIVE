import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/models.dart';

/// Handles incoming product deep links from Android intents & cache directory lookup.
class DeepLinkService extends ChangeNotifier {
  DeepLinkService._();
  static final DeepLinkService instance = DeepLinkService._();

  static const MethodChannel _channel =
      MethodChannel('com.example.fashion_app/deep_links');

  bool _initialized = false;
  String? _pendingProductId;

  String? get pendingProductId => _pendingProductId;

  String? consumePendingProductId() {
    final id = _pendingProductId;
    _pendingProductId = null;
    return id;
  }

  Future<void> init() async {
    if (_initialized || kIsWeb) return;
    _initialized = true;

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onLink') {
        final raw = call.arguments as String?;
        if (raw != null) _handleIncomingUrl(raw);
      }
    });

    try {
      final initialUrl = await _channel.invokeMethod<String>('getInitialLink');
      if (initialUrl != null && initialUrl.isNotEmpty) {
        _handleIncomingUrl(initialUrl);
      }
    } catch (e) {
      debugPrint('DeepLink initial check skipped: $e');
    }
  }

  void _handleIncomingUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null) return;
    final productId = Product.parseProductIdFromUri(uri);
    if (productId == null || productId.isEmpty) return;
    _pendingProductId = productId;
    notifyListeners();
  }

  static Future<String?> getAndroidCacheDir() async {
    if (kIsWeb) return null;
    try {
      return await _channel.invokeMethod<String>('getCacheDir');
    } catch (e) {
      debugPrint('getCacheDir skipped: $e');
      return null;
    }
  }
}
