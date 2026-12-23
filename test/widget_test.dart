// ignore_for_file: avoid_print
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fashion_app/data/app_state.dart';
import 'package:fashion_app/models/models.dart';
import 'package:fashion_app/widgets/low_stock_blink_indicator.dart';
import 'package:fashion_app/widgets/trusted_product_badge.dart';

// NOTE: FashionApp uses Firebase.initializeApp() inside InitScreen.
// Pumping FashionApp directly in tests requires a Firebase mock.

void main() {
  group('PhoneUtils 10-digit validation & normalization', () {
    test('accepts exactly 10 digits and rejects invalid lengths/characters', () {
      expect(PhoneUtils.isValidTenDigit('9876543210'), isTrue);
      expect(PhoneUtils.isValidTenDigit('987654321'), isFalse);
      expect(PhoneUtils.isValidTenDigit('98765432101'), isFalse);
      expect(PhoneUtils.isValidTenDigit('98765abc10'), isFalse);

      expect(PhoneUtils.validateTenDigit('9876543210'), isNull);
      expect(
        PhoneUtils.validateTenDigit('12345'),
        'Enter a valid 10-digit phone number',
      );
      expect(
        PhoneUtils.validateTenDigit('98765 43210'),
        'Enter a valid 10-digit phone number',
      );
    });

    test('normalizes legacy +91 and spaced stored numbers safely', () {
      expect(PhoneUtils.normalizeStoredPhone('+91 8643565656'), '8643565656');
      expect(PhoneUtils.normalizeStoredPhone('91-98765 43211'), '9876543211');
      expect(PhoneUtils.normalizeStoredPhone('09876543210'), '9876543210');
    });
  });

  group('ShopAboutInfo working hours, Google Map & phone fields', () {
    test('migrates legacy workingHours and omits landmark', () {
      final info = ShopAboutInfo.fromMap({
        'workingHours': 'Mon – Sat: 9:00 AM – 8:00 PM\nSunday: Closed',
        'landmark': 'Near Old Temple',
        'address': '8/75 MuniyappanKovil, Namakkal',
        'primaryPhone': '+91 98765 43210',
        'alternatePhone': '9876543211',
      });

      expect(info.weekdaysOpen, '09:00');
      expect(info.weekdaysClose, '20:00');
      expect(info.weekdaysClosed, isFalse);
      expect(info.weekendsClosed, isTrue);
      expect(
        info.workingHoursDisplay,
        'Weekdays: 9:00 AM – 8:00 PM\nWeekends: Closed',
      );
      expect(info.mapLocation, '8/75 MuniyappanKovil, Namakkal');
      expect(info.latitude, 11.3410);
      expect(info.longitude, 77.7172);
      expect(info.primaryPhone, '9876543210');
      expect(info.alternatePhone, '9876543211');

      final serialized = info.toMap();
      expect(serialized.containsKey('landmark'), isFalse);
      expect(serialized['mapLocation'], '8/75 MuniyappanKovil, Namakkal');
      expect(serialized['latitude'], 11.3410);
      expect(serialized['longitude'], 77.7172);
    });

    test('parses explicit and coordinate-string latitude/longitude', () {
      final explicit = ShopAboutInfo.fromMap({
        'latitude': 11.3625,
        'longitude': 77.7412,
      });
      expect(explicit.latitude, 11.3625);
      expect(explicit.longitude, 77.7412);

      final fromCoordText = ShopAboutInfo.fromMap({
        'mapLocation': '11.401200, 77.812300',
      });
      expect(fromCoordText.latitude, 11.401200);
      expect(fromCoordText.longitude, 77.812300);
    });

    test('validates closing time strictly after opening time', () {
      expect(ShopAboutInfo.isCloseAfterOpen('09:00', '20:00'), isTrue);
      expect(ShopAboutInfo.isCloseAfterOpen('18:00', '18:00'), isFalse);
      expect(ShopAboutInfo.isCloseAfterOpen('20:00', '09:00'), isFalse);
    });
  });

  group('StoreNotification read-state persistence', () {
    test('parses persisted isRead and readAt fields', () {
      final notif = StoreNotification.fromMap(
        {
          'title': 'Festive Drop',
          'body': 'Flat 20% off',
          'badge': 'OFFER',
          'kind': 'offer',
          'isRead': true,
          'readAt': '2026-12-20T10:30:00.000Z',
          'createdAt': '2026-12-20T09:00:00.000Z',
        },
        'notif_1',
        const [],
      );

      expect(notif.isRead, isTrue);
      expect(notif.readAt, isNotNull);

      final unread = StoreNotification.fromMap(
        {
          'title': 'New Silk',
          'body': 'Just arrived',
        },
        'notif_2',
        const [],
      );
      expect(unread.isRead, isFalse);
      expect(unread.readAt, isNull);
    });
  });

  group('Product size sanitization (no Free Size)', () {
    test('strips Free Size from sarees and apparel', () {
      final p = Product.fromMap({
        'name': 'Kanjivaram Silk Saree',
        'category': 'Sarees',
        'sizes': ['Free Size'],
      }, 'p_test');
      expect(p.sizes, ['S', 'M', 'L', 'XL']);
      expect(
        Product.sanitizeSizes(['Free Size', 'M', 'L'], category: 'Kurtis'),
        ['M', 'L'],
      );
      expect(
        Product.sanitizeSizes(['Free Size'], category: "Kids' Wear"),
        ['2-3Y', '4-5Y', '6-7Y', '8-9Y', '10-12Y'],
      );
    });
    test('parses and serializes isTrusted flag safely', () {
      final trusted = Product.fromMap({
        'name': 'Bridal Kanjivaram Silk Saree',
        'category': 'Sarees',
        'isTrusted': true,
      }, 'p_trusted');
      expect(trusted.isTrusted, isTrue);
      expect(trusted.toMap()['isTrusted'], isTrue);

      final untrusted = Product.fromMap({
        'name': 'Casual Kurta',
        'category': 'Kurtis',
      }, 'p_default');
      expect(untrusted.isTrusted, isFalse);
      expect(untrusted.toMap()['isTrusted'], isFalse);
    });

    test('builds, serializes, and parses product deep-link shareUrl', () {
      final p = Product.fromMap({
        'name': 'Bridal Silk Saree',
        'category': 'Sarees',
      }, 'admin_1730001');
      expect(
        p.effectiveShareUrl,
        'https://sivailks.web.app/product?id=admin_1730001',
      );
      expect(
        p.toMap()['shareUrl'],
        'https://sivailks.web.app/product?id=admin_1730001',
      );

      expect(
        Product.parseProductIdFromUri(
          Uri.parse('https://sivailks.web.app/product?id=admin_1730001'),
        ),
        'admin_1730001',
      );
      expect(
        Product.parseProductIdFromUri(
          Uri.parse('https://sivailks.firebaseapp.com/product/p_42'),
        ),
        'p_42',
      );
      expect(
        Product.parseProductIdFromUri(
          Uri.parse('sivasilks://product/admin_1730001'),
        ),
        'admin_1730001',
      );
      expect(
        Product.parseProductIdFromUri(
          Uri.parse('https://example.com/product?id=admin_1730001'),
        ),
        isNull,
      );
    });
  });

  group('Database role check (admin vs user)', () {
    test('resolves admin vs user role from Firestore records', () {
      expect(
        AppState.resolveAccountRole(
          userDocData: {'role': 'admin'},
          email: 'other@example.com',
        ),
        'admin',
      );
      expect(
        AppState.resolveAccountRole(
          adminDocData: {'role': 'admin', 'isActive': true},
          email: 'staff@example.com',
        ),
        'admin',
      );
      expect(
        AppState.resolveAccountRole(
          userDocData: {'role': 'user'},
          email: 'customer@example.com',
        ),
        'user',
      );
      expect(
        AppState.resolveAccountRole(
          email: 'customer@example.com',
        ),
        'user',
      );
    });
  });

  testWidgets('TrustedProductBadge displays Trusted text and verified icon',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              Text('₹4999'),
              SizedBox(width: 6),
              TrustedProductBadge(),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Trusted'), findsOneWidget);
    expect(find.byIcon(Icons.verified_rounded), findsOneWidget);
  });

  testWidgets('BlinkingLowStockIndicator renders dot only when count is null',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Positioned(
                top: 0,
                right: 0,
                child: BlinkingLowStockIndicator(),
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.byType(BlinkingLowStockIndicator), findsOneWidget);
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('MaterialApp smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(child: Text('Siva Silks')),
        ),
      ),
    );
    expect(find.text('Siva Silks'), findsOneWidget);
  });
}
