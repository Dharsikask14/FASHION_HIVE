import 'package:flutter/foundation.dart' show debugPrint;

class PhoneUtils {
  static final RegExp tenDigitRegex = RegExp(r'^[0-9]{10}$');

  static bool isValidTenDigit(String raw) =>
      tenDigitRegex.hasMatch(raw.trim());

  static String? validateTenDigit(String? raw, {bool required = true}) {
    final trimmed = (raw ?? '').trim();
    if (trimmed.isEmpty) {
      return required ? 'Enter a valid 10-digit phone number' : null;
    }
    if (!isValidTenDigit(trimmed)) {
      return 'Enter a valid 10-digit phone number';
    }
    return null;
  }

  /// Safely strips country code (+91 / 91 / leading 0) and non-digit formatting.
  /// Reports any stored value that still does not match ^[0-9]{10}$ via debugPrint.
  static String normalizeStoredPhone(String raw, {String source = 'unknown'}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (tenDigitRegex.hasMatch(trimmed)) return trimmed;

    var stripped = trimmed.replaceAll('🇮🇳', '').trim();
    if (stripped.startsWith('+91')) {
      stripped = stripped.substring(3);
    }
    var digits = stripped.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 12 && digits.startsWith('91')) {
      digits = digits.substring(2);
    } else if (digits.length == 11 && digits.startsWith('0')) {
      digits = digits.substring(1);
    }

    if (!tenDigitRegex.hasMatch(digits)) {
      debugPrint(
        '[PhoneAudit] Non-10-digit stored phone in $source: "$raw" -> "$digits"',
      );
    }
    return digits;
  }

  static String formatIndiaDisplay(String raw) {
    final norm = normalizeStoredPhone(raw, source: 'display');
    if (norm.isEmpty) return '';
    if (tenDigitRegex.hasMatch(norm)) return '+91 $norm';
    return norm;
  }
}

class Product {
  final String id;
  final String name;
  final String brand;
  final String category;
  final double price;
  final double? originalPrice;
  final String imageUrl;
  final List<String> additionalImages;
  final String description;
  final List<String> sizes;
  final List<String> colors;
  final double rating;
  final int reviewCount;
  final bool isNew;
  final bool isFeatured;
  final bool isTrusted;
  final int stock;
  final List<String> tags;
  final String shareUrl;

  static const String shareWebHost = 'sivailks.web.app';

  static String buildProductShareUrl(String productId) =>
      'https://$shareWebHost/product?id=${Uri.encodeComponent(productId)}';

  static String? parseProductIdFromUri(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    final host = uri.host.toLowerCase();
    if (scheme == 'sivasilks') {
      final qId = uri.queryParameters['id'] ?? uri.queryParameters['productId'];
      if (qId != null && qId.trim().isNotEmpty) return qId.trim();
      if (host == 'product' && uri.pathSegments.isNotEmpty) {
        final seg = uri.pathSegments.first.trim();
        if (seg.isNotEmpty) return seg;
      }
      if (uri.pathSegments.length >= 2 &&
          uri.pathSegments[0].toLowerCase() == 'product') {
        final seg = uri.pathSegments[1].trim();
        if (seg.isNotEmpty) return seg;
      }
      return null;
    }

    if (scheme == 'https' || scheme == 'http') {
      final validHost = host == shareWebHost || host == 'sivailks.firebaseapp.com';
      if (!validHost) return null;
      final qId = uri.queryParameters['id'] ?? uri.queryParameters['productId'];
      if (qId != null && qId.trim().isNotEmpty) return qId.trim();
      if (uri.pathSegments.length >= 2 &&
          uri.pathSegments[0].toLowerCase() == 'product') {
        final seg = uri.pathSegments[1].trim();
        if (seg.isNotEmpty) return seg;
      }
    }
    return null;
  }

  const Product({
    required this.id,
    required this.name,
    required this.brand,
    required this.category,
    required this.price,
    this.originalPrice,
    required this.imageUrl,
    this.additionalImages = const [],
    required this.description,
    this.sizes = const [],
    this.colors = const [],
    this.rating = 4.5,
    this.reviewCount = 0,
    this.isNew = false,
    this.isFeatured = false,
    this.isTrusted = false,
    this.stock = 10,
    this.tags = const [],
    this.shareUrl = '',
  });

  String get effectiveShareUrl =>
      shareUrl.trim().isNotEmpty ? shareUrl.trim() : buildProductShareUrl(id);

  bool get isOnSale => originalPrice != null && originalPrice! > price;
  double get discountPercentage =>
      isOnSale ? ((originalPrice! - price) / originalPrice! * 100) : 0;

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'brand': brand,
      'category': category,
      'price': price,
      if (originalPrice != null) 'originalPrice': originalPrice,
      'imageUrl': imageUrl,
      'additionalImages': additionalImages,
      'description': description,
      'sizes': sizes,
      'colors': colors,
      'rating': rating,
      'reviewCount': reviewCount,
      'isNew': isNew,
      'isFeatured': isFeatured,
      'isTrusted': isTrusted,
      'stock': stock,
      'tags': tags,
      'shareUrl': effectiveShareUrl,
    };
  }

  static const Set<String> _nonFootwearSizes = {
    'XS',
    'S',
    'M',
    'L',
    'XL',
    'XXL',
    'XXXL',
    'FREE SIZE',
    'CUSTOM',
  };

  static List<String> normalizeFootwearSizes(
    List<String> rawSizes, {
    String name = '',
    List<String> tags = const [],
  }) {
    final lowerName = name.toLowerCase();
    final lowerTags = tags.map((t) => t.toLowerCase()).toSet();
    final hasKidsSize = rawSizes.any(
      (s) => s.toUpperCase().endsWith('K') || s.toUpperCase().endsWith('C'),
    );
    final isKids = hasKidsSize ||
        lowerTags.contains('kids') ||
        lowerTags.contains('kid') ||
        lowerTags.contains('junior') ||
        lowerTags.contains('boys') ||
        lowerTags.contains('girls') ||
        lowerName.contains('kids') ||
        lowerName.contains('junior') ||
        lowerName.contains('boys') ||
        lowerName.contains('girls');
    final isWomen = !isKids &&
        (lowerTags.contains('ladies') ||
            lowerTags.contains('women') ||
            lowerTags.contains('womens') ||
            lowerName.contains('ladies') ||
            lowerName.contains('womens') ||
            lowerName.contains('bridal') ||
            lowerName.contains('wedding') ||
            lowerName.contains('heels') ||
            lowerName.contains('wedges') ||
            lowerName.contains('flats') ||
            lowerName.contains('pumps') ||
            lowerName.contains('jutti'));

    final cleaned = <String>[];
    for (final s in rawSizes) {
      final trimmed = s.trim();
      if (trimmed.isEmpty) continue;
      if (_nonFootwearSizes.contains(trimmed.toUpperCase())) continue;
      var mapped = trimmed
          .replaceFirst(
            RegExp(r'^(UK|US|EU)\s*', caseSensitive: false),
            'IND ',
          )
          .replaceAllMapped(
            RegExp(r'^IND\s+(\d+)K$', caseSensitive: false),
            (m) => 'IND ${m[1]}C',
          );
      if (!mapped.toUpperCase().startsWith('IND')) {
        if (RegExp(r'^\d+[CKck]?$').hasMatch(mapped)) {
          mapped = 'IND ${mapped.toUpperCase().replaceAll('K', 'C')}';
        } else {
          continue;
        }
      }
      if (!cleaned.contains(mapped)) cleaned.add(mapped);
    }

    if (cleaned.isNotEmpty) return cleaned;
    if (isKids) {
      return const [
        'IND 8C',
        'IND 9C',
        'IND 10C',
        'IND 11C',
        'IND 12C',
        'IND 13C',
        'IND 1',
        'IND 2',
      ];
    }
    if (isWomen) {
      return const ['IND 4', 'IND 5', 'IND 6', 'IND 7', 'IND 8'];
    }
    return const ['IND 6', 'IND 7', 'IND 8', 'IND 9', 'IND 10'];
  }

  static bool isFreeSizeToken(String size) {
    final normalized =
        size.trim().toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');
    return normalized == 'freesize' || normalized == 'onesize';
  }

  static List<String> sanitizeSizes(
    List<String> rawSizes, {
    required String category,
    String name = '',
    List<String> tags = const [],
  }) {
    if (category == 'Footwear') {
      return normalizeFootwearSizes(rawSizes, name: name, tags: tags);
    }
    final cleaned = <String>[];
    for (final s in rawSizes) {
      final trimmed = s.trim();
      if (trimmed.isEmpty || isFreeSizeToken(trimmed)) continue;
      if (!cleaned.contains(trimmed)) cleaned.add(trimmed);
    }
    if (cleaned.isNotEmpty) return cleaned;
    if (category == "Kids' Wear") {
      return const ['2-3Y', '4-5Y', '6-7Y', '8-9Y', '10-12Y'];
    }
    return const ['S', 'M', 'L', 'XL'];
  }

  factory Product.fromMap(Map<String, dynamic> map, String documentId) {
    final name = map['name'] ?? '';
    final category = map['category'] ?? '';
    final tags = List<String>.from(map['tags'] ?? []);
    final rawSizes = List<String>.from(map['sizes'] ?? []);
    final normalizedSizes = sanitizeSizes(
      rawSizes,
      category: category,
      name: name,
      tags: tags,
    );

    return Product(
      id: documentId,
      name: name,
      brand: map['brand'] ?? '',
      category: category,
      price: (map['price'] ?? 0.0).toDouble(),
      originalPrice: map['originalPrice'] != null ? (map['originalPrice'] as num).toDouble() : null,
      imageUrl: map['imageUrl'] ?? '',
      additionalImages: List<String>.from(map['additionalImages'] ?? []),
      description: map['description'] ?? '',
      sizes: normalizedSizes,
      colors: List<String>.from(map['colors'] ?? []),
      rating: (map['rating'] ?? 0.0).toDouble(),
      reviewCount: map['reviewCount'] ?? 0,
      isNew: map['isNew'] ?? false,
      isFeatured: map['isFeatured'] ?? false,
      isTrusted: map['isTrusted'] == true,
      stock: map['stock'] ?? 0,
      tags: tags,
      shareUrl: (map['shareUrl'] as String?)?.trim() ??
          buildProductShareUrl(documentId),
    );
  }
}

class Review {
  final String id;
  final String userName;
  final String userAvatar;
  final double rating;
  final String comment;
  final DateTime? date;
  final String? size;
  final bool verified;

  const Review({
    required this.id,
    required this.userName,
    required this.userAvatar,
    required this.rating,
    required this.comment,
    this.date,
    this.size,
    this.verified = false,
  });
}

class Address {
  String id;
  String name;
  String phone;
  String addressLine1;
  String addressLine2;
  String city;
  String district;
  String state;
  String pincode;
  bool isDefault;

  Address({
    required this.id,
    required this.name,
    required this.phone,
    required this.addressLine1,
    this.addressLine2 = '',
    required this.city,
    required this.district,
    required this.state,
    required this.pincode,
    this.isDefault = false,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'phone': phone,
        'addressLine1': addressLine1,
        'addressLine2': addressLine2,
        'city': city,
        'district': district,
        'state': state,
        'pincode': pincode,
        'isDefault': isDefault,
      };

  factory Address.fromMap(Map<String, dynamic> map, [String? docId]) {
    final rawPhone = (map['phone'] ?? '').toString();
    return Address(
      id: docId ?? map['id'] ?? '',
      name: map['name'] ?? '',
      phone: PhoneUtils.normalizeStoredPhone(rawPhone, source: 'address:$docId'),
      addressLine1: map['addressLine1'] ?? '',
      addressLine2: map['addressLine2'] ?? '',
      city: map['city'] ?? '',
      district: map['district'] ?? '',
      state: map['state'] ?? '',
      pincode: map['pincode'] ?? '',
      isDefault: map['isDefault'] ?? false,
    );
  }

  String get fullAddress =>
      '$addressLine1${addressLine2.isNotEmpty ? ', $addressLine2' : ''}, $city, $district, $state - $pincode';
}

class AppUserRecord {
  final String id;
  final String name;
  final String email;
  final String phone;
  final String dob;
  final String gender;
  final String profileImage;
  final String addressSummary;
  final DateTime? createdAt;

  const AppUserRecord({
    required this.id,
    required this.name,
    required this.email,
    this.phone = '',
    this.dob = '',
    this.gender = '',
    this.profileImage = '',
    this.addressSummary = '',
    this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'phone': phone,
        'dob': dob,
        'gender': gender,
        'profileImage': profileImage,
        'addressSummary': addressSummary,
        if (createdAt != null) 'createdAtMs': createdAt!.millisecondsSinceEpoch,
      };

  static DateTime? _parseCreatedAt(dynamic raw) {
    if (raw == null) return null;
    if (raw is DateTime) return raw;
    if (raw is int) return DateTime.fromMillisecondsSinceEpoch(raw);
    if (raw is String) return DateTime.tryParse(raw);
    try {
      // Supports Firestore Timestamp without coupling models.dart to cloud_firestore.
      final dt = (raw as dynamic).toDate();
      if (dt is DateTime) return dt;
    } catch (_) {}
    return null;
  }

  factory AppUserRecord.fromMap(Map<String, dynamic> map, String documentId) {
    final rawPhone = (map['phone'] as String?) ?? '';
    return AppUserRecord(
      id: documentId.isNotEmpty ? documentId : ((map['id'] as String?) ?? ''),
      name: (map['name'] as String?)?.trim() ?? '',
      email: (map['email'] as String?)?.trim() ?? '',
      phone: PhoneUtils.normalizeStoredPhone(
        rawPhone,
        source: 'user:$documentId',
      ),
      dob: (map['dob'] as String?)?.trim() ?? '',
      gender: (map['gender'] as String?)?.trim() ?? '',
      profileImage: (map['profileImage'] as String?) ?? '',
      addressSummary: (map['addressSummary'] as String?)?.trim() ?? '',
      createdAt: _parseCreatedAt(map['createdAtMs'] ?? map['createdAt']),
    );
  }
}

class StoreCategory {
  final String id;
  final String name;
  final List<String> genders;
  final int colorValue;
  final String iconKey;
  final DateTime? createdAt;

  const StoreCategory({
    required this.id,
    required this.name,
    required this.genders,
    this.colorValue = 0xFF2E5B8A,
    this.iconKey = 'checkroom',
    this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'name': name,
        'genders': genders,
        'colorValue': colorValue,
        'iconKey': iconKey,
      };

  factory StoreCategory.fromMap(Map<String, dynamic> map, String docId) {
    final rawGenders = List<String>.from(map['genders'] ?? const ['Women']);
    return StoreCategory(
      id: docId,
      name: (map['name'] as String?)?.trim() ?? '',
      genders: rawGenders.isEmpty ? const ['Women'] : rawGenders,
      colorValue: (map['colorValue'] as num?)?.toInt() ?? 0xFF2E5B8A,
      iconKey: (map['iconKey'] as String?) ?? 'checkroom',
      createdAt: AppUserRecord._parseCreatedAt(map['createdAt']),
    );
  }
}

class ShopTeamMember {
  final String name;
  final String role;
  final String dept;
  final String since;
  final int colorValue;
  final bool isOwner;

  const ShopTeamMember({
    required this.name,
    required this.role,
    required this.dept,
    required this.since,
    this.colorValue = 0xFF2E5B8A,
    this.isOwner = false,
  });

  String get initials {
    final cleaned = name
        .replaceAll(
          RegExp(r'\b(Tmt|Mr|Ms|Mrs|Dr|Sri|Selvi)\.?\s*', caseSensitive: false),
          '',
        )
        .trim();
    if (cleaned.isEmpty) return 'S';
    return cleaned[0].toUpperCase();
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'role': role,
        'dept': dept,
        'since': since,
        'colorValue': colorValue,
        'isOwner': isOwner,
      };

  factory ShopTeamMember.fromMap(Map<String, dynamic> map) {
    return ShopTeamMember(
      name: (map['name'] as String?)?.trim() ?? '',
      role: (map['role'] as String?)?.trim() ?? '',
      dept: (map['dept'] as String?)?.trim() ?? '',
      since: (map['since'] as String?)?.trim() ?? '',
      colorValue: (map['colorValue'] as num?)?.toInt() ?? 0xFF2E5B8A,
      isOwner: (map['isOwner'] as bool?) ?? false,
    );
  }
}

class ShopAboutInfo {
  final String shopName;
  final String heroSubtitle;
  final int establishedYear;
  final int customersCount;
  final int productsCount;
  final bool useLiveProductsCount;
  final double rating;
  final String aboutText;
  final String categorySummary;
  final String weekdaysOpen;
  final String weekdaysClose;
  final bool weekdaysClosed;
  final String weekendsOpen;
  final String weekendsClose;
  final bool weekendsClosed;
  final String gstNumber;
  final String locationTitle;
  final String address;
  final String mapLocation;
  final double latitude;
  final double longitude;
  final String parkingNote;
  final String primaryPhone;
  final String alternatePhone;
  final List<ShopTeamMember> teamMembers;

  const ShopAboutInfo({
    required this.shopName,
    required this.heroSubtitle,
    required this.establishedYear,
    required this.customersCount,
    required this.productsCount,
    this.useLiveProductsCount = true,
    required this.rating,
    required this.aboutText,
    required this.categorySummary,
    required this.weekdaysOpen,
    required this.weekdaysClose,
    this.weekdaysClosed = false,
    required this.weekendsOpen,
    required this.weekendsClose,
    this.weekendsClosed = false,
    required this.gstNumber,
    required this.locationTitle,
    required this.address,
    required this.mapLocation,
    this.latitude = 11.3410,
    this.longitude = 77.7172,
    required this.parkingNote,
    required this.primaryPhone,
    required this.alternatePhone,
    required this.teamMembers,
  });

  static int? timeToMinutes(String hhmm) {
    final parts = hhmm.trim().split(':');
    if (parts.length != 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
      return null;
    }
    return h * 60 + m;
  }

  static bool isCloseAfterOpen(String open, String close) {
    final o = timeToMinutes(open);
    final c = timeToMinutes(close);
    if (o == null || c == null) return false;
    return c > o;
  }

  static String formatTime24To12(String hhmm) {
    final mins = timeToMinutes(hhmm);
    if (mins == null) return hhmm;
    final h24 = mins ~/ 60;
    final m = mins % 60;
    final period = h24 >= 12 ? 'PM' : 'AM';
    final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
    return '$h12:${m.toString().padLeft(2, '0')} $period';
  }

  String get formattedWeekdaysHours => weekdaysClosed
      ? 'Closed'
      : '${formatTime24To12(weekdaysOpen)} – ${formatTime24To12(weekdaysClose)}';

  String get formattedWeekendsHours => weekendsClosed
      ? 'Closed'
      : '${formatTime24To12(weekendsOpen)} – ${formatTime24To12(weekendsClose)}';

  String get workingHoursDisplay =>
      'Weekdays: $formattedWeekdaysHours\nWeekends: $formattedWeekendsHours';

  factory ShopAboutInfo.defaults() {
    final years = DateTime.now().year - 2005;
    return ShopAboutInfo(
      shopName: 'Siva Silks',
      heroSubtitle: 'Fashion & Footwear — Muniyappan kovil',
      establishedYear: 2005,
      customersCount: 5000,
      productsCount: 1200,
      useLiveProductsCount: true,
      rating: 4.5,
      aboutText:
          'Siva Silks is a trusted name in traditional fashion and ethnic wear, '
          'founded and managed by Tmt. Velusamy Sivakami in Pallakkapalayam, '
          'Namakkal in 2005. For $years years, we have been dedicated to bringing our '
          'customers the finest collection of sarees, ethnic wear, and accessories.\n\n'
          'Our commitment to quality, authenticity, and customer satisfaction '
          'has made us a trusted name across Namakkal and the surrounding regions. '
          'We take pride in blending tradition with contemporary style.',
      categorySummary: 'Sarees, Ethnic Wear, Fashion & Footwear',
      weekdaysOpen: '09:00',
      weekdaysClose: '20:00',
      weekdaysClosed: false,
      weekendsOpen: '10:00',
      weekendsClose: '18:00',
      weekendsClosed: false,
      gstNumber: 'Yes — GSTIN 33XXXXX1234X',
      locationTitle: 'Siva Silks — Pallakkapalayam',
      address: '8/75 MuniyappanKovil, Pallakkapalayam,\nNamakkal, Tamil Nadu – 637 303',
      mapLocation:
          'Siva Silks, 8/75 MuniyappanKovil, Pallakkapalayam, Namakkal, Tamil Nadu 637303',
      latitude: 11.3410,
      longitude: 77.7172,
      parkingNote: 'Parking available nearby',
      primaryPhone: '9876543210',
      alternatePhone: '9876543211',
      teamMembers: const [
        ShopTeamMember(
          name: 'Tmt. Velusamy Sivakami',
          role: 'Owner & Founder',
          dept: 'Management',
          since: 'Since 2005',
          colorValue: 0xFF2E5B8A,
          isOwner: true,
        ),
        ShopTeamMember(
          name: 'Mr. Rajesh Kumar',
          role: 'General Manager',
          dept: 'Operations',
          since: 'Since 2005',
          colorValue: 0xFF1C3F66,
        ),
        ShopTeamMember(
          name: 'Ms. Priya Devi',
          role: 'Fashion Advisor',
          dept: 'Sales',
          since: 'Since 2010',
          colorValue: 0xFF2A7A5A,
        ),
        ShopTeamMember(
          name: 'Mr. Anand Raj',
          role: 'Senior Sales Executive',
          dept: 'Sales',
          since: 'Since 2015',
          colorValue: 0xFFBF7E20,
        ),
        ShopTeamMember(
          name: 'Ms. Meena S.',
          role: 'Customer Care Lead',
          dept: 'Support',
          since: 'Since 2018',
          colorValue: 0xFF7B1FA2,
        ),
        ShopTeamMember(
          name: 'Mr. Karthik V.',
          role: 'Accounts Manager',
          dept: 'Finance',
          since: 'Since 2012',
          colorValue: 0xFF00796B,
        ),
        ShopTeamMember(
          name: 'Ms. Lakshmi R.',
          role: 'Inventory Manager',
          dept: 'Logistics',
          since: 'Since 2016',
          colorValue: 0xFF2A8F8F,
        ),
        ShopTeamMember(
          name: 'Mr. Suresh P.',
          role: 'Store Executive',
          dept: 'Sales',
          since: 'Since 2020',
          colorValue: 0xFF37474F,
        ),
      ],
    );
  }

  Map<String, dynamic> toMap() => {
        'shopName': shopName,
        'heroSubtitle': heroSubtitle,
        'establishedYear': establishedYear,
        'customersCount': customersCount,
        'productsCount': productsCount,
        'useLiveProductsCount': useLiveProductsCount,
        'rating': rating,
        'aboutText': aboutText,
        'categorySummary': categorySummary,
        'weekdaysOpen': weekdaysOpen,
        'weekdaysClose': weekdaysClose,
        'weekdaysClosed': weekdaysClosed,
        'weekendsOpen': weekendsOpen,
        'weekendsClose': weekendsClose,
        'weekendsClosed': weekendsClosed,
        'workingHours': workingHoursDisplay,
        'gstNumber': gstNumber,
        'locationTitle': locationTitle,
        'address': address,
        'mapLocation': mapLocation,
        'latitude': latitude,
        'longitude': longitude,
        'parkingNote': parkingNote,
        'primaryPhone': primaryPhone,
        'alternatePhone': alternatePhone,
        'teamMembers': teamMembers.map((m) => m.toMap()).toList(),
      };

  static String? _parseTimeTokenTo24(String raw) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM)?$', caseSensitive: false)
        .firstMatch(raw.trim());
    if (m == null) return null;
    var h = int.tryParse(m.group(1)!) ?? 0;
    final min = int.tryParse(m.group(2)!) ?? 0;
    final ap = m.group(3)?.toUpperCase();
    if (ap == 'PM' && h < 12) h += 12;
    if (ap == 'AM' && h == 12) h = 0;
    if (h < 0 || h > 23 || min < 0 || min > 59) return null;
    return '${h.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}';
  }

  static ({String open, String close, bool closed})? _parseLegacyRange(
      String line) {
    if (RegExp(r'\bclosed\b', caseSensitive: false).hasMatch(line)) {
      return (open: '10:00', close: '18:00', closed: true);
    }
    final colonIdx = line.indexOf(':');
    final body = colonIdx != -1 ? line.substring(colonIdx + 1) : line;
    final times = RegExp(r'\d{1,2}:\d{2}\s*(?:AM|PM)?', caseSensitive: false)
        .allMatches(body)
        .map((m) => _parseTimeTokenTo24(m.group(0)!))
        .whereType<String>()
        .toList();
    if (times.length >= 2 && isCloseAfterOpen(times[0], times[1])) {
      return (open: times[0], close: times[1], closed: false);
    }
    return null;
  }

  factory ShopAboutInfo.fromMap(Map<String, dynamic> map) {
    final def = ShopAboutInfo.defaults();
    final rawTeam = map['teamMembers'];
    final parsedTeam = rawTeam is List
        ? rawTeam
            .whereType<Map>()
            .map((m) => ShopTeamMember.fromMap(Map<String, dynamic>.from(m)))
            .where((m) => m.name.isNotEmpty)
            .toList()
        : def.teamMembers;

    String pickStr(String key, String fallback) {
      final v = (map[key] as String?)?.trim();
      return (v != null && v.isNotEmpty) ? v : fallback;
    }

    var wdOpen = pickStr('weekdaysOpen', '');
    var wdClose = pickStr('weekdaysClose', '');
    var wdClosed = map['weekdaysClosed'] as bool?;
    var weOpen = pickStr('weekendsOpen', '');
    var weClose = pickStr('weekendsClose', '');
    var weClosed = map['weekendsClosed'] as bool?;

    // Migrate legacy single-string workingHours if structured fields are absent
    if (wdOpen.isEmpty || wdClose.isEmpty || weOpen.isEmpty || weClose.isEmpty) {
      final legacy = (map['workingHours'] as String?) ?? '';
      final lines = legacy.split(RegExp(r'[\r\n]+')).where((l) => l.trim().isNotEmpty);
      for (final line in lines) {
        final lower = line.toLowerCase();
        final parsed = _parseLegacyRange(line);
        if (parsed == null) continue;
        if (lower.contains('mon') || lower.contains('weekday')) {
          if (wdOpen.isEmpty) wdOpen = parsed.open;
          if (wdClose.isEmpty) wdClose = parsed.close;
          wdClosed ??= parsed.closed;
        } else if (lower.contains('sun') ||
            lower.contains('weekend') ||
            lower.contains('sat')) {
          if (weOpen.isEmpty) weOpen = parsed.open;
          if (weClose.isEmpty) weClose = parsed.close;
          weClosed ??= parsed.closed;
        }
      }
    }

    final resolvedWdOpen = timeToMinutes(wdOpen) != null ? wdOpen : def.weekdaysOpen;
    final resolvedWdClose =
        timeToMinutes(wdClose) != null && isCloseAfterOpen(resolvedWdOpen, wdClose)
            ? wdClose
            : def.weekdaysClose;
    final resolvedWeOpen = timeToMinutes(weOpen) != null ? weOpen : def.weekendsOpen;
    final resolvedWeClose =
        timeToMinutes(weClose) != null && isCloseAfterOpen(resolvedWeOpen, weClose)
            ? weClose
            : def.weekendsClose;

    final rawAddr = pickStr('address', def.address);
    final resolvedMap = pickStr('mapLocation', rawAddr.replaceAll('\n', ', '));

    var resolvedLat = (map['latitude'] as num?)?.toDouble();
    var resolvedLng = (map['longitude'] as num?)?.toDouble();
    if (resolvedLat == null || resolvedLng == null) {
      final coordMatch =
          RegExp(r'(-?\d{1,3}\.\d+)\s*,\s*(-?\d{1,3}\.\d+)').firstMatch(resolvedMap);
      if (coordMatch != null) {
        final parsedLat = double.tryParse(coordMatch.group(1)!);
        final parsedLng = double.tryParse(coordMatch.group(2)!);
        if (parsedLat != null &&
            parsedLng != null &&
            parsedLat.abs() <= 90 &&
            parsedLng.abs() <= 180) {
          resolvedLat ??= parsedLat;
          resolvedLng ??= parsedLng;
        }
      }
    }

    final normPrimary = PhoneUtils.normalizeStoredPhone(
      (map['primaryPhone'] as String?) ?? '',
      source: 'store_about.primaryPhone',
    );
    final normAlt = PhoneUtils.normalizeStoredPhone(
      (map['alternatePhone'] as String?) ?? '',
      source: 'store_about.alternatePhone',
    );

    return ShopAboutInfo(
      shopName: pickStr('shopName', def.shopName),
      heroSubtitle: pickStr('heroSubtitle', def.heroSubtitle),
      establishedYear:
          (map['establishedYear'] as num?)?.toInt() ?? def.establishedYear,
      customersCount:
          (map['customersCount'] as num?)?.toInt() ?? def.customersCount,
      productsCount:
          (map['productsCount'] as num?)?.toInt() ?? def.productsCount,
      useLiveProductsCount:
          (map['useLiveProductsCount'] as bool?) ?? true,
      rating: (map['rating'] as num?)?.toDouble() ?? def.rating,
      aboutText: pickStr('aboutText', def.aboutText),
      categorySummary: pickStr('categorySummary', def.categorySummary),
      weekdaysOpen: resolvedWdOpen,
      weekdaysClose: resolvedWdClose,
      weekdaysClosed: wdClosed ?? def.weekdaysClosed,
      weekendsOpen: resolvedWeOpen,
      weekendsClose: resolvedWeClose,
      weekendsClosed: weClosed ?? def.weekendsClosed,
      gstNumber: pickStr('gstNumber', def.gstNumber),
      locationTitle: pickStr('locationTitle', def.locationTitle),
      address: rawAddr,
      mapLocation: resolvedMap,
      latitude: resolvedLat ?? def.latitude,
      longitude: resolvedLng ?? def.longitude,
      parkingNote: pickStr('parkingNote', def.parkingNote),
      primaryPhone: PhoneUtils.isValidTenDigit(normPrimary)
          ? normPrimary
          : def.primaryPhone,
      alternatePhone:
          PhoneUtils.isValidTenDigit(normAlt) ? normAlt : def.alternatePhone,
      teamMembers: parsedTeam.isEmpty ? def.teamMembers : parsedTeam,
    );
  }
}
