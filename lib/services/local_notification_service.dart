import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Bridges live Firestore/store events to real Android OS notifications.
class LocalNotificationService {
  static const MethodChannel _channel =
      MethodChannel('com.example.fashion_app/notifications');

  static bool _permissionRequested = false;

  static Future<void> ensurePermissionRequested() async {
    if (kIsWeb || _permissionRequested) return;
    _permissionRequested = true;
    try {
      await _channel.invokeMethod<bool>('requestPermission');
    } catch (e) {
      debugPrint('Notification permission request skipped: $e');
    }
  }

  static Future<void> show({
    required String key,
    required String title,
    required String body,
  }) async {
    if (kIsWeb) return;
    try {
      await _channel.invokeMethod<bool>('showNotification', {
        'id': key.hashCode & 0x7fffffff,
        'title': title,
        'body': body,
      });
    } catch (e) {
      debugPrint('Native notification dispatch skipped: $e');
    }
  }
}
