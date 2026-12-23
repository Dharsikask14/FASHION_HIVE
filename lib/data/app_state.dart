import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/models.dart';
import '../services/local_notification_service.dart';

enum StoreNotificationKind {
  offer,
  wishlistDrop,
  wishlistLowStock,
  newArrival,
}

class StoreNotification {
  final String id;
  final String title;
  final String body;
  final String badge;
  final StoreNotificationKind kind;
  final String? productId;
  final DateTime createdAt;
  final Product? product;
  final bool isRead;
  final DateTime? readAt;

  const StoreNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.badge,
    required this.kind,
    required this.createdAt,
    this.productId,
    this.product,
    this.isRead = false,
    this.readAt,
  });

  StoreNotification copyWith({
    bool? isRead,
    DateTime? readAt,
    Product? product,
  }) {
    return StoreNotification(
      id: id,
      title: title,
      body: body,
      badge: badge,
      kind: kind,
      productId: productId,
      createdAt: createdAt,
      product: product ?? this.product,
      isRead: isRead ?? this.isRead,
      readAt: readAt ?? this.readAt,
    );
  }

  static StoreNotificationKind kindFromName(String? raw) {
    switch (raw) {
      case 'wishlistDrop':
        return StoreNotificationKind.wishlistDrop;
      case 'wishlistLowStock':
        return StoreNotificationKind.wishlistLowStock;
      case 'newArrival':
        return StoreNotificationKind.newArrival;
      case 'offer':
      default:
        return StoreNotificationKind.offer;
    }
  }

  factory StoreNotification.fromMap(
    Map<String, dynamic> map,
    String id,
    List<Product> catalog,
  ) {
    final prodId = map['productId'] as String?;
    Product? linkedProduct;
    if (prodId != null && prodId.isNotEmpty) {
      for (final p in catalog) {
        if (p.id == prodId) {
          linkedProduct = p;
          break;
        }
      }
    }
    final rawCreated = map['createdAt'];
    final created = rawCreated is Timestamp
        ? rawCreated.toDate()
        : (DateTime.tryParse(rawCreated?.toString() ?? '') ?? DateTime.now());
    final rawReadAt = map['readAt'];
    final parsedReadAt = rawReadAt is Timestamp
        ? rawReadAt.toDate()
        : DateTime.tryParse(rawReadAt?.toString() ?? '');
    final isRead = (map['isRead'] as bool?) ?? false;
    return StoreNotification(
      id: id,
      title: (map['title'] as String?) ?? 'Siva Silks',
      body: (map['body'] as String?) ?? '',
      badge: (map['badge'] as String?) ?? 'ALERT',
      kind: kindFromName(map['kind'] as String?),
      productId: prodId,
      createdAt: created,
      product: linkedProduct,
      isRead: isRead,
      readAt: parsedReadAt,
    );
  }
}

class AppState extends ChangeNotifier {
  // â”€â”€ Firebase instances â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // â”€â”€ Auth state â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  static const String adminEmail = 'skdharshu79@gmail.com';

  User? _firebaseUser;
  bool _isAdmin = false;
  String _userName = '';
  String _userEmail = '';
  String _userPhone = '';
  String _userDob = '';
  String _userGender = '';
  String _profileImage = '';
  String _adminRoleLabel = 'Store Administrator';

  bool get isLoggedIn => _firebaseUser != null;
  bool get isAdmin => _isAdmin;
  bool get hasSession => isLoggedIn;
  int get outOfStockCount => products.where((p) => p.stock <= 0).length;
  String get userName => _userName;
  String get userEmail => _userEmail;
  String get userPhone => _userPhone;
  String get userDob => _userDob;
  String get userGender => _userGender;
  String get profileImage => _profileImage;
  String get adminRoleLabel => _adminRoleLabel;
  String get userId => _firebaseUser?.uid ?? '';

  static bool _isAdminEmail(String? email) =>
      email != null && email.trim().toLowerCase() == adminEmail;

  /// Pure role resolver for database user/admin records.
  /// Returns `'admin'` or `'user'`.
  static String resolveAccountRole({
    Map<String, dynamic>? userDocData,
    Map<String, dynamic>? adminDocData,
    String? email,
  }) {
    final userRole =
        (userDocData?['role'] as String?)?.trim().toLowerCase() ?? '';
    if (userRole == 'admin') return 'admin';
    if (adminDocData != null && adminDocData['isActive'] != false) {
      final adminRole =
          (adminDocData['role'] as String?)?.trim().toLowerCase() ?? 'admin';
      if (adminRole == 'admin') return 'admin';
    }
    if (userRole == 'user') return 'user';
    if (_isAdminEmail(email)) return 'admin';
    return 'user';
  }

  // â”€â”€ Database Sync State â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  List<Product> _products = [];
  bool _isLoadingProducts = false;
  bool _isSigningUp = false;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _productsSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _notificationsSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _bannersSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _categoriesSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _aboutSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _deletedUsersSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _usersSub;
  final Set<String> _deletedUserUids = {};
  final Set<String> _deletedUserEmails = {};
  final List<Map<String, dynamic>> _firestoreBanners = [];
  final List<StoreCategory> _customCategories = [];
  final Set<String> _hiddenCategories = {};
  final Set<String> _hiddenBannerTitles = {};
  ShopAboutInfo _shopAboutInfo = ShopAboutInfo.defaults();

  // Combines admin-uploaded Firestore banners with built-in banners
  List<Map<String, dynamic>> get firestoreBanners =>
      List.unmodifiable(_firestoreBanners);

  List<Map<String, dynamic>> get activeBanners {
    final visibleBuiltIns = banners.where((b) {
      final t = (b['title'] as String? ?? '').trim().toLowerCase();
      return !_hiddenBannerTitles.contains(t);
    }).toList();
    final winterFront =
        visibleBuiltIns.where((b) => (b['tag'] as String? ?? '') == 'WINTER');
    final otherBuiltIns =
        visibleBuiltIns.where((b) => (b['tag'] as String? ?? '') != 'WINTER');
    return [
      ...winterFront,
      ..._firestoreBanners,
      ...otherBuiltIns,
    ];
  }

  ShopAboutInfo get shopAboutInfo => _shopAboutInfo;
  List<StoreCategory> get customCategories => List.unmodifiable(_customCategories);

  List<String> get allCategories {
    final seen = <String>{};
    final result = <String>['All'];
    for (final c in categories.skip(1)) {
      final lower = c.toLowerCase();
      if (!_hiddenCategories.contains(lower) && seen.add(lower)) {
        result.add(c);
      }
    }
    for (final c in _customCategories) {
      final lower = c.name.toLowerCase();
      if (lower.isNotEmpty &&
          !_hiddenCategories.contains(lower) &&
          seen.add(lower)) {
        result.add(c.name);
      }
    }
    return result;
  }

  List<String> categoriesForGenderTab(String gender) {
    if (gender == 'All') {
      return allCategories.where((c) => c != 'All').toList();
    }
    final seen = <String>{};
    final result = <String>[];
    final baseList = gender == 'Teenager'
        ? const ["Men's Casual", 'Kurtis', 'Footwear']
        : (genderSections[gender] ?? const <String>[]);
    for (final c in baseList) {
      final lower = c.toLowerCase();
      if (!_hiddenCategories.contains(lower) && seen.add(lower)) {
        result.add(c);
      }
    }
    for (final c in _customCategories) {
      final lower = c.name.toLowerCase();
      final matchesGender = gender == 'Unisex' ||
          c.genders.contains(gender) ||
          c.genders.contains('Unisex');
      if (matchesGender &&
          !_hiddenCategories.contains(lower) &&
          seen.add(lower)) {
        result.add(c.name);
      }
    }
    if (gender == 'Unisex' && result.isEmpty) {
      return allCategories.where((c) => c != 'All').toList();
    }
    return result;
  }

  bool productMatchesGenderFilter(Product p, String gender) {
    if (gender == 'All') return true;
    final allowedCats = categoriesForGenderTab(gender);
    if (!allowedCats.contains(p.category)) return false;

    final tags = p.tags.map((t) => t.toLowerCase()).toSet();
    if (p.category == 'Footwear') {
      return productMatchesGender(p, gender);
    }

    // For custom/shared categories across multiple genders, respect explicit gender tags if present
    final isBaseMapped = (genderSections[gender] ?? const []).contains(p.category);
    if (isBaseMapped) return true;

    if (tags.contains('unisex')) return true;
    final hasExplicitGenderTag = tags.contains('women') ||
        tags.contains('ladies') ||
        tags.contains('men') ||
        tags.contains('mens') ||
        tags.contains('kids') ||
        tags.contains('teenager');
    if (!hasExplicitGenderTag) return true;

    switch (gender) {
      case 'Women':
        return tags.contains('women') || tags.contains('ladies');
      case 'Men':
        return tags.contains('men') || tags.contains('mens');
      case 'Kids':
        return tags.contains('kids');
      case 'Teenager':
        return tags.contains('teenager') ||
            tags.contains('men') ||
            tags.contains('women');
      default:
        return true;
    }
  }
  bool _hasInitialProductsSync = false;
  bool _hasInitialNotificationsSync = false;
  final Map<String, Product> _lastSyncedProducts = {};
  final Set<String> _locallyMutatedProductIds = {};

  // â”€â”€ Registered Users (Admin Directory) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  final Map<String, AppUserRecord> _firestoreUserRegistry = {};
  bool _isLoadingUsers = false;
  String? _usersError;

  List<AppUserRecord> get registeredUsers {
    final list = _firestoreUserRegistry.values
        .where((u) =>
            !_isAdminEmail(u.email) &&
            !_isMarkedDeletedUser(u.id, u.email))
        .toList()
      ..sort((a, b) {
        final at = a.createdAt?.millisecondsSinceEpoch ?? 0;
        final bt = b.createdAt?.millisecondsSinceEpoch ?? 0;
        if (at != bt) return bt.compareTo(at);
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    return list;
  }

  int get registeredUsersCount => registeredUsers.length;
  bool get isLoadingUsers => _isLoadingUsers;
  String? get usersError => _usersError;

  // â”€â”€ Real-Time Notifications & Preferences â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  bool _notifyOffers = true;
  bool _notifyWishlist = true;
  bool _notifyNewCollections = true;
  final Set<String> _readNotificationIds = {};
  final Set<String> _dispatchedOsNotificationIds = {};
  final List<StoreNotification> _firestoreNotifications = [];
  final List<StoreNotification> _localEventNotifications = [];

  bool get notifyOffers => _notifyOffers;
  bool get notifyWishlist => _notifyWishlist;
  bool get notifyNewCollections => _notifyNewCollections;

  bool get isLoadingProducts => _isLoadingProducts;
  bool get isProductsLoaded => _hasInitialProductsSync && !_isLoadingProducts;
  List<Product> get products => _hasInitialProductsSync ? _products : const [];

  AppState() {
    _purgeLegacyLocalUsersFile();
    _firebaseUser = _auth.currentUser;
    if (_firebaseUser != null) {
      _loadLocalReadNotificationIds();
      _resolveAdminRoleFromDatabase(_firebaseUser!).then((isAdminRole) async {
        if (isAdminRole) {
          await _activateAdminSession(_firebaseUser!);
        } else {
          _isAdmin = false;
          LocalNotificationService.ensurePermissionRequested();
          await _loadUserProfile(_firebaseUser!.uid);
          notifyListeners();
        }
      });
    }

    _fetchProducts();
    _listenNotifications();
    _listenBanners();
    _listenCategories();
    _listenAboutInfo();
    _listenDeletedUsers();

    // Rebuild UI whenever Firebase auth state changes
    _auth.authStateChanges().listen((user) async {
      if (_isSigningUp) return;
      _firebaseUser = user;
      if (user != null) {
        _loadLocalReadNotificationIds();
        final isAdminRole = await _resolveAdminRoleFromDatabase(user);
        if (isAdminRole) {
          await _activateAdminSession(user);
        } else {
          _isAdmin = false;
          if (await _cleanupIfAdminDeletedUser(user)) {
            notifyListeners();
            return;
          }
          LocalNotificationService.ensurePermissionRequested();
          await _loadUserProfile(user.uid);
        }
        _listenNotifications();
        _listenBanners();
        _listenCategories();
        _listenAboutInfo();
        _listenDeletedUsers();
      } else {
        _isAdmin = false;
        _clearProfile();
      }
      notifyListeners();
    });
  }

  Future<void> _loadUserProfile(String uid) async {
    try {
      final doc = await _db.collection('users').doc(uid).get();
      if (doc.exists) {
        final data = doc.data()!;
        _userName = (data['name'] as String?) ?? '';
        _userEmail = (data['email'] as String?) ?? '';
        _userPhone = PhoneUtils.normalizeStoredPhone(
          (data['phone'] as String?) ?? '',
          source: 'user:$uid',
        );
        _userDob = (data['dob'] as String?) ?? '';
        _userGender = (data['gender'] as String?) ?? '';
        _profileImage = (data['profileImage'] as String?) ?? '';
        _notifyOffers = (data['notifyOffers'] as bool?) ?? true;
        _notifyWishlist = (data['notifyWishlist'] as bool?) ?? true;
        _notifyNewCollections = (data['notifyNewCollections'] as bool?) ?? true;
        final savedWishlist = data['wishlistIds'];
        if (savedWishlist is List) {
          _wishlistIds = savedWishlist.cast<String>().toSet();
        }
        final savedWishlistSizes = data['wishlistSizes'];
        _wishlistSizes.clear();
        if (savedWishlistSizes is Map) {
          savedWishlistSizes.forEach((k, v) {
            final key = k.toString().trim();
            final val = v?.toString().trim() ?? '';
            if (key.isNotEmpty &&
                val.isNotEmpty &&
                !Product.isFreeSizeToken(val)) {
              _wishlistSizes[key] = val;
            }
          });
        }
        final savedRead = data['readNotificationIds'];
        if (savedRead is List) {
          _readNotificationIds.addAll(savedRead.cast<String>());
        }
        debugPrint(
            '_loadUserProfile($uid): exists=true dob="$_userDob" gender="$_userGender"');
      } else {
        _userName = _firebaseUser?.displayName ?? '';
        _userEmail = _firebaseUser?.email ?? '';
        debugPrint('_loadUserProfile($uid): exists=false');
      }
    } catch (e) {
      debugPrint('_loadUserProfile($uid) user doc error: $e');
    }

    try {
      final addrSnapshot =
          await _db.collection('users').doc(uid).collection('addresses').get();
      _addresses.clear();
      for (var doc in addrSnapshot.docs) {
        _addresses.add(Address.fromMap(doc.data(), doc.id));
      }
    } catch (e) {
      debugPrint('_loadUserProfile($uid) addresses error: $e');
    }
  }

  void _clearProfile() {
    _userName = '';
    _userEmail = '';
    _userPhone = '';
    _userDob = '';
    _userGender = '';
    _profileImage = '';
    _adminRoleLabel = 'Store Administrator';
    _addresses.clear();
    _wishlistIds.clear();
    _wishlistSizes.clear();
    _readNotificationIds.clear();
    _localEventNotifications.clear();
    _notifyOffers = true;
    _notifyWishlist = true;
    _notifyNewCollections = true;
  }

  // â”€â”€ Real-Time Sync of Products from Firestore â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Future<void> _fetchProducts() async {
    _isLoadingProducts = true;
    notifyListeners();
    await _productsSub?.cancel();
    _productsSub = _db.collection('products').snapshots().listen(
      (snapshot) {
        final incoming = snapshot.docs
            .map((doc) => Product.fromMap(doc.data(), doc.id))
            .toList();

        if (_hasInitialProductsSync) {
          _handleLiveProductChanges(snapshot.docChanges, incoming);
        } else {
          _lastSyncedProducts
            ..clear()
            ..addEntries(incoming.map((p) => MapEntry(p.id, p)));
          _hasInitialProductsSync = true;
        }
        _products = incoming;
        _isLoadingProducts = false;
        notifyListeners();
      },
      onError: (Object e) {
        debugPrint('Error listening to products stream: $e');
        _hasInitialProductsSync = true;
        _isLoadingProducts = false;
        notifyListeners();
      },
    );
  }

  void _handleLiveProductChanges(
    List<DocumentChange<Map<String, dynamic>>> changes,
    List<Product> latestCatalog,
  ) {
    final byId = {for (final p in latestCatalog) p.id: p};
    for (final change in changes) {
      final id = change.doc.id;
      final updated = byId[id];
      final prev = _lastSyncedProducts[id];
      if (updated == null) {
        _lastSyncedProducts.remove(id);
        continue;
      }
      _lastSyncedProducts[id] = updated;

      if (_locallyMutatedProductIds.remove(id)) continue;

      if (change.type == DocumentChangeType.added && prev == null) {
        _recordDetectedProductNotification(
          id: 'live_new_${updated.id}',
          title: 'New Arrival: ${updated.name}',
          body: 'Fresh in ${updated.category} at â‚¹${updated.price.toInt()}.',
          badge: 'NEW ARRIVAL',
          kind: StoreNotificationKind.newArrival,
          product: updated,
        );
      } else if (change.type == DocumentChangeType.modified && prev != null) {
        if (updated.price < prev.price) {
          final pct = (((prev.price - updated.price) / prev.price) * 100).round();
          _recordDetectedProductNotification(
            id: 'live_drop_${updated.id}_${updated.price.toInt()}',
            title: 'Price Drop: ${updated.name}',
            body:
                'Dropped from â‚¹${prev.price.toInt()} to â‚¹${updated.price.toInt()}${pct > 0 ? ' ($pct% off)' : ''}.',
            badge: 'PRICE DROP',
            kind: _wishlistIds.contains(updated.id)
                ? StoreNotificationKind.wishlistDrop
                : StoreNotificationKind.offer,
            product: updated,
          );
        }
        if (prev.stock > 0 && updated.stock <= 0) {
          _recordDetectedProductNotification(
            id: 'live_oos_${updated.id}',
            title: 'Out of Stock: ${updated.name}',
            body: '${updated.name} just sold out.',
            badge: 'OUT OF STOCK',
            kind: StoreNotificationKind.wishlistLowStock,
            product: updated,
          );
        } else if (updated.stock > 0 &&
            updated.stock < 10 &&
            (prev.stock >= 10 || updated.stock < prev.stock)) {
          _recordDetectedProductNotification(
            id: 'live_low_${updated.id}_${updated.stock}',
            title: 'Low Stock: ${updated.name}',
            body: 'Only ${updated.stock} left in stock!',
            badge: 'ONLY ${updated.stock} LEFT',
            kind: StoreNotificationKind.wishlistLowStock,
            product: updated,
          );
        }
      }
    }
  }

  void _listenNotifications() {
    _notificationsSub?.cancel();
    _notificationsSub = _db
        .collection('notifications')
        .orderBy('createdAt', descending: true)
        .limit(40)
        .snapshots()
        .listen(
      (snapshot) {
        final deduped = <String, StoreNotification>{};
        for (final doc in snapshot.docs) {
          final parsed = StoreNotification.fromMap(
            doc.data(),
            doc.id,
            products,
          );
          deduped[parsed.id] = parsed;
          if (parsed.isRead) {
            _readNotificationIds.add(parsed.id);
          }
        }
        final list = deduped.values.toList();
        final firestoreIds = deduped.keys.toSet();
        _localEventNotifications
            .removeWhere((local) => firestoreIds.contains(local.id));

        _firestoreNotifications
          ..clear()
          ..addAll(list);

        if (!_hasInitialNotificationsSync) {
          for (final n in list) {
            _dispatchedOsNotificationIds.add(n.id);
          }
          _hasInitialNotificationsSync = true;
        } else {
          for (final n in list) {
            if (!isNotificationRead(n.id) &&
                _dispatchedOsNotificationIds.add(n.id) &&
                _shouldShowNotification(n)) {
              LocalNotificationService.show(
                key: n.id,
                title: n.title,
                body: n.body,
              );
            }
          }
        }
        notifyListeners();
      },
      onError: (Object e) {
        debugPrint('Notifications stream error: $e');
      },
    );
  }

  // â”€â”€ Admin Users Directory Sync â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  void _purgeLegacyLocalUsersFile() {
    try {
      final file = File('${Directory.systemTemp.parent.path}/files/registered_users.json');
      if (file.existsSync()) {
        file.deleteSync();
      }
    } catch (_) {}
  }

  bool _isMarkedDeletedUser(String uid, String email) {
    final cleanUid = uid.trim();
    final cleanEmail = email.trim().toLowerCase();
    if (cleanUid.isNotEmpty && _deletedUserUids.contains(cleanUid)) {
      return true;
    }
    if (cleanEmail.isNotEmpty && _deletedUserEmails.contains(cleanEmail)) {
      return true;
    }
    return false;
  }

  void _listenDeletedUsers() {
    _deletedUsersSub?.cancel();
    _deletedUsersSub = _db
        .collection('banners')
        .doc('store_deleted_users')
        .snapshots()
        .listen(
      (doc) {
        _deletedUserUids.clear();
        _deletedUserEmails.clear();
        if (doc.exists && doc.data() != null) {
          final rawUids = doc.data()!['deletedUids'];
          if (rawUids is List) {
            _deletedUserUids.addAll(
              rawUids.map((e) => e.toString().trim()).where((s) => s.isNotEmpty),
            );
          }
          final rawEmails = doc.data()!['deletedEmails'];
          if (rawEmails is List) {
            _deletedUserEmails.addAll(
              rawEmails
                  .map((e) => e.toString().trim().toLowerCase())
                  .where((s) => s.isNotEmpty),
            );
          }
        }
        _firestoreUserRegistry.removeWhere(
          (_, rec) => _isMarkedDeletedUser(rec.id, rec.email),
        );
        notifyListeners();
      },
      onError: (e) => debugPrint('Deleted users listener error: $e'),
    );
  }

  void _startAdminUsersListener() {
    if (!_isAdmin) return;
    _usersSub?.cancel();
    _usersSub = _db.collection('users').snapshots().listen(
      (snapshot) {
        _firestoreUserRegistry.clear();
        for (final doc in snapshot.docs) {
          final rec = AppUserRecord.fromMap(doc.data(), doc.id);
          if (_isMarkedDeletedUser(rec.id, rec.email)) continue;
          final key = rec.email.isNotEmpty ? rec.email.toLowerCase() : rec.id;
          if (key.isNotEmpty) {
            _firestoreUserRegistry[key] = rec;
          }
        }
        _usersError = null;
        _isLoadingUsers = false;
        notifyListeners();
      },
      onError: (Object e) {
        debugPrint('Admin users listener error: $e');
        _usersError = e.toString();
        _isLoadingUsers = false;
        notifyListeners();
      },
    );
  }

  Future<void> fetchAdminUsers() async {
    if (!_isAdmin) return;
    _isLoadingUsers = true;
    _usersError = null;
    notifyListeners();
    try {
      final snap = await _db.collection('users').get();
      final next = <String, AppUserRecord>{};
      for (final doc in snap.docs) {
        var rec = AppUserRecord.fromMap(doc.data(), doc.id);
        if (_isMarkedDeletedUser(rec.id, rec.email)) continue;
        if (rec.addressSummary.isEmpty) {
          try {
            final addrSnap = await _db
                .collection('users')
                .doc(doc.id)
                .collection('addresses')
                .limit(1)
                .get();
            if (addrSnap.docs.isNotEmpty) {
              final addr = Address.fromMap(
                  addrSnap.docs.first.data(), addrSnap.docs.first.id);
              rec = AppUserRecord(
                id: rec.id,
                name: rec.name,
                email: rec.email,
                phone: rec.phone.isNotEmpty ? rec.phone : addr.phone,
                dob: rec.dob,
                gender: rec.gender,
                profileImage: rec.profileImage,
                addressSummary: addr.fullAddress,
                createdAt: rec.createdAt,
              );
            }
          } catch (_) {}
        }
        final key = rec.email.isNotEmpty ? rec.email.toLowerCase() : rec.id;
        if (key.isNotEmpty) next[key] = rec;
      }
      _firestoreUserRegistry
        ..clear()
        ..addAll(next);
      _usersError = null;
    } catch (e) {
      debugPrint('fetchAdminUsers error: $e');
      _usersError = e.toString();
    } finally {
      _isLoadingUsers = false;
      notifyListeners();
    }
  }

  Future<bool> _deleteFirestoreUserDocs(String uid) async {
    if (uid.isEmpty) return false;
    var hadPermissionError = false;
    try {
      final addrSnap = await _db
          .collection('users')
          .doc(uid)
          .collection('addresses')
          .get();
      for (final doc in addrSnap.docs) {
        await doc.reference.delete();
      }
    } catch (e) {
      debugPrint('deleteUser addresses cleanup error: $e');
      if (e.toString().contains('permission-denied')) {
        hadPermissionError = true;
      }
    }
    try {
      await _db.collection('users').doc(uid).delete();
      return true;
    } catch (e) {
      debugPrint('deleteUser doc cleanup error: $e');
      if (!hadPermissionError && !e.toString().contains('permission-denied')) {
        rethrow;
      }
      return false;
    }
  }

  Future<bool> _cleanupIfAdminDeletedUser(User user) async {
    if (_isAdminEmail(user.email)) return false;
    final uid = user.uid.trim();
    final emailLower = (user.email ?? '').trim().toLowerCase();
    var isDeleted = _isMarkedDeletedUser(uid, emailLower);

    if (!isDeleted) {
      try {
        final doc =
            await _db.collection('banners').doc('store_deleted_users').get();
        if (doc.exists && doc.data() != null) {
          final uids = (doc.data()!['deletedUids'] as List?)
                  ?.map((e) => e.toString().trim())
                  .toSet() ??
              const <String>{};
          final emails = (doc.data()!['deletedEmails'] as List?)
                  ?.map((e) => e.toString().trim().toLowerCase())
                  .toSet() ??
              const <String>{};
          if (uids.contains(uid) ||
              (emailLower.isNotEmpty && emails.contains(emailLower))) {
            _deletedUserUids.addAll(uids);
            _deletedUserEmails.addAll(emails);
            isDeleted = true;
          }
        }
      } catch (e) {
        debugPrint('_cleanupIfAdminDeletedUser check error: $e');
      }
    }

    if (!isDeleted) return false;

    await _deleteFirestoreUserDocs(uid);
    try {
      await user.delete();
    } catch (e) {
      debugPrint('Deleted user FirebaseAuth.delete note: $e');
    }
    _firebaseUser = null;
    _clearProfile();
    await _auth.signOut();
    return true;
  }

  Future<String?> deleteUserAsAdmin(AppUserRecord user) async {
    if (!_isAdmin) return 'Admin access required';
    if (_isAdminEmail(user.email)) {
      return 'Admin account cannot be deleted.';
    }
    final uid = user.id.trim();
    final emailLower = user.email.trim().toLowerCase();
    final targetIds = <String>{if (uid.isNotEmpty) uid};

    try {
      if (emailLower.isNotEmpty) {
        try {
          final byEmail = await _db
              .collection('users')
              .where('email', isEqualTo: emailLower)
              .get();
          for (final d in byEmail.docs) {
            targetIds.add(d.id);
          }
        } catch (e) {
          debugPrint('Query user docs by email note: $e');
        }
      }

      for (final targetId in targetIds) {
        await _deleteFirestoreUserDocs(targetId);
        _deletedUserUids.add(targetId);
      }
      if (emailLower.isNotEmpty) {
        _deletedUserEmails.add(emailLower);
      }

      // Persist tombstone in Firestore so deleted account is excluded even if
      // security rules defer users/{uid} & FirebaseAuth deletion until user login.
      await _db.collection('banners').doc('store_deleted_users').set({
        'isSystemConfig': true,
        if (targetIds.isNotEmpty)
          'deletedUids': FieldValue.arrayUnion(targetIds.toList()),
        if (emailLower.isNotEmpty)
          'deletedEmails': FieldValue.arrayUnion([emailLower]),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      _firestoreUserRegistry.removeWhere(
        (_, rec) =>
            targetIds.contains(rec.id) ||
            (emailLower.isNotEmpty && rec.email.toLowerCase() == emailLower),
      );
      notifyListeners();
      return null;
    } catch (e) {
      debugPrint('deleteUserAsAdmin error: $e');
      return 'Failed to delete user: $e';
    }
  }

  @override
  void dispose() {
    _productsSub?.cancel();
    _notificationsSub?.cancel();
    _bannersSub?.cancel();
    _categoriesSub?.cancel();
    _aboutSub?.cancel();
    _deletedUsersSub?.cancel();
    _usersSub?.cancel();
    super.dispose();
  }

  // â”€â”€ Sign Up â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Future<String?> signUp({
    required String name,
    required String email,
    required String password,
    String phone = '',
    String dob = '',
    String gender = '',
    String addressLine1 = '',
    String addressLine2 = '',
    String city = '',
    String district = '',
    String state = '',
    String pincode = '',
  }) async {
    if (name.trim().isEmpty) return 'Name is required';
    if (!email.contains('@')) return 'Enter a valid email';
    if (password.length < 6) return 'Password must be at least 6 characters';
    final cleanPhone = phone.trim();
    if (cleanPhone.isNotEmpty) {
      final phoneErr = PhoneUtils.validateTenDigit(cleanPhone);
      if (phoneErr != null) return '400: $phoneErr';
    }

    _isSigningUp = true;
    try {
      final cred = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      await cred.user?.updateDisplayName(name.trim());

      final lowerEmail = email.trim().toLowerCase();
      await _db.collection('users').doc(cred.user!.uid).set({
        'name': name.trim(),
        'email': lowerEmail,
        'role': 'user',
        'phone': phone.trim(),
        'dob': dob.trim(),
        'gender': gender.trim(),
        'profileImage': '',
        'createdAt': FieldValue.serverTimestamp(),
      });

      _deletedUserUids.remove(cred.user!.uid);
      _deletedUserEmails.remove(lowerEmail);
      try {
        await _db.collection('banners').doc('store_deleted_users').update({
          'deletedEmails': FieldValue.arrayRemove([lowerEmail]),
        });
      } catch (_) {}

      _addresses.clear();
      if (addressLine1.trim().isNotEmpty) {
        final newAddr = Address(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          name: name.trim(),
          phone: phone.trim(),
          addressLine1: addressLine1.trim(),
          addressLine2: addressLine2.trim(),
          city: city.trim(),
          district: district.trim(),
          state: state.trim(),
          pincode: pincode.trim(),
          isDefault: true,
        );

        await _db
            .collection('users')
            .doc(cred.user!.uid)
            .collection('addresses')
            .doc(newAddr.id)
            .set(newAddr.toMap());
        _addresses.add(newAddr);
      }

      // Populate in-memory state immediately so profile screens reflect user data
      // right away without racing the Firestore write.
      _firebaseUser = cred.user;
      _userName = name.trim();
      _userEmail = email.trim().toLowerCase();
      _userPhone = phone.trim();
      _userDob = dob.trim();
      _userGender = gender.trim();
      _profileImage = '';
      notifyListeners();

      // We do not sign out here, so the user is automatically logged in.
      return null;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        return 'This email is already registered.';
      }
      if (e.code == 'weak-password') return 'Password is too weak.';
      if (e.code == 'invalid-email') return 'Enter a valid email address.';
      return e.message ?? 'Sign up failed. Please try again.';
    } catch (e) {
      debugPrint('signUp error: $e');
      return 'Something went wrong. Please try again.';
    } finally {
      _isSigningUp = false;
    }
  }

  Future<bool> _resolveAdminRoleFromDatabase(User user) async {
    final normalizedEmail = (user.email ?? '').trim().toLowerCase();
    Map<String, dynamic>? userDocData;
    Map<String, dynamic>? adminDocData;

    try {
      final userSnap = await _db.collection('users').doc(user.uid).get();
      if (userSnap.exists) {
        userDocData = userSnap.data();
      }
    } catch (e) {
      debugPrint('Role check users/${user.uid} note: $e');
    }

    try {
      final adminByUid = await _db.collection('admin').doc(user.uid).get();
      if (adminByUid.exists) {
        adminDocData = adminByUid.data();
      } else if (normalizedEmail.isNotEmpty) {
        final adminByEmail = await _db
            .collection('admin')
            .where('email', isEqualTo: normalizedEmail)
            .limit(1)
            .get();
        if (adminByEmail.docs.isNotEmpty) {
          adminDocData = adminByEmail.docs.first.data();
        }
      }
    } catch (e) {
      debugPrint('Role check admin collection note: $e');
    }

    return resolveAccountRole(
          userDocData: userDocData,
          adminDocData: adminDocData,
          email: normalizedEmail,
        ) ==
        'admin';
  }

  Future<void> _activateAdminSession(User user) async {
    _firebaseUser = user;
    _isAdmin = true;
    await _loadAdminProfile(user);
    _startAdminUsersListener();
    fetchAdminUsers();
    _loadLocalReadNotificationIds();
    await _loadAdminReadNotificationIds();
    notifyListeners();
  }

  Future<void> _loadAdminProfile(User user) async {
    final fallbackName = (user.displayName ?? '').trim();
    _userName = fallbackName.isNotEmpty ? fallbackName : 'Store Admin';
    _userEmail = (user.email ?? '').trim().toLowerCase();
    _userPhone = '';
    _profileImage = '';
    _adminRoleLabel = 'Store Administrator';

    try {
      final prefsDoc =
          await _db.collection('banners').doc('store_admin_prefs').get();
      if (prefsDoc.exists && prefsDoc.data() != null) {
        final d = prefsDoc.data()!;
        final storedName = (d['adminName'] as String?)?.trim() ?? '';
        final storedPhone = PhoneUtils.normalizeStoredPhone(
          (d['adminPhone'] as String?) ?? '',
          source: 'admin_prefs',
        );
        final storedPhoto = (d['adminProfileImage'] as String?) ?? '';
        final storedRole = (d['adminRoleLabel'] as String?)?.trim() ?? '';
        if (storedName.isNotEmpty) _userName = storedName;
        if (storedPhone.isNotEmpty) _userPhone = storedPhone;
        if (storedPhoto.isNotEmpty) _profileImage = storedPhoto;
        if (storedRole.isNotEmpty) _adminRoleLabel = storedRole;
      }
    } catch (e) {
      debugPrint('Load admin profile prefs error: $e');
    }

    if (_userName == 'Store Admin' || _userPhone.isEmpty) {
      try {
        final adminSnap = await _db.collection('admin').doc(user.uid).get();
        if (adminSnap.exists && adminSnap.data() != null) {
          final d = adminSnap.data()!;
          final adminName = (d['name'] as String?)?.trim() ?? '';
          final adminPhone = PhoneUtils.normalizeStoredPhone(
            (d['phone'] as String?) ?? '',
            source: 'admin:${user.uid}',
          );
          if (_userName == 'Store Admin' && adminName.isNotEmpty) {
            _userName = adminName;
          }
          if (_userPhone.isEmpty && adminPhone.isNotEmpty) {
            _userPhone = adminPhone;
          }
        }
      } catch (e) {
        debugPrint('Load admin doc fallback error: $e');
      }
    }
  }

  // â”€â”€ Login â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Future<String?> login(String email, String password) async {
    if (email.trim().isEmpty) return 'Email is required';
    if (password.isEmpty) return 'Password is required';

    try {
      final cred = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      if (cred.user != null) {
        final isAdminRole = await _resolveAdminRoleFromDatabase(cred.user!);
        if (isAdminRole) {
          await _activateAdminSession(cred.user!);
          return null;
        }
        _isAdmin = false;
        if (await _cleanupIfAdminDeletedUser(cred.user!)) {
          notifyListeners();
          return 'This account was deleted by the store administrator.';
        }
        _firebaseUser = cred.user;
        await _loadUserProfile(cred.user!.uid);
        notifyListeners();
      }
      return null;
    } on FirebaseAuthException catch (e) {
      _isAdmin = false;
      if (e.code == 'invalid-credential') {
        return 'Invalid credentials. Please create an account if you don\'t have one.';
      }
      if (e.code == 'user-not-found') {
        return 'Invalid credentials. Please create an account if you don\'t have one.';
      }
      if (e.code == 'wrong-password') return 'Incorrect password.';
      if (e.code == 'invalid-email') return 'Enter a valid email address.';
      if (e.code == 'user-disabled') return 'This account has been disabled.';
      return e.message ?? 'Login failed. Please try again.';
    } catch (_) {
      _isAdmin = false;
      return 'Something went wrong. Please try again.';
    }
  }

  Future<String?> loginAdmin(String email, String password) async {
    final err = await login(email, password);
    if (err != null) return err;
    if (!_isAdmin) {
      await logout();
      return 'Invalid admin credentials';
    }
    return null;
  }

  void exitAdminSession() {
    _isAdmin = false;
    notifyListeners();
  }

  // â”€â”€ Logout â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Future<void> logout() async {
    _isAdmin = false;
    await _usersSub?.cancel();
    _usersSub = null;
    await _auth.signOut();
    notifyListeners();
  }

  // â”€â”€ Delete Account â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Future<String?> deleteAccount(String password) async {
    if (_firebaseUser == null) return 'Not logged in';
    final email = _firebaseUser!.email;
    if (email == null || email.isEmpty) return 'Could not find account email.';
    try {
      // Step 1: Re-authenticate silently so Firebase accepts the delete
      final credential = EmailAuthProvider.credential(
        email: email,
        password: password,
      );
      final result = await _firebaseUser!.reauthenticateWithCredential(credential);
      // Refresh user reference after re-auth to ensure token is fresh
      final freshUser = result.user ?? _auth.currentUser;
      if (freshUser == null) return 'Could not verify account. Please try again.';

      // Step 2: Delete all Firestore user data (subcollections first, then user & wishlist docs)
      final uid = freshUser.uid;
      try {
        final addrSnap = await _db
            .collection('users')
            .doc(uid)
            .collection('addresses')
            .get();
        for (final doc in addrSnap.docs) {
          await doc.reference.delete();
        }
      } catch (e) {
        debugPrint('deleteAccount addresses cleanup error: $e');
      }
      try { await _db.collection('users').doc(uid).delete(); } catch (_) {}

      // Step 3: Delete the Firebase Auth account itself
      await freshUser.delete();

      // Step 4: Purge in-memory and local cache immediately
      _firestoreUserRegistry.removeWhere(
        (_, u) => u.id == uid || u.email.toLowerCase() == email.toLowerCase(),
      );
      _purgeLegacyLocalUsersFile();
      _firebaseUser = null;
      _clearProfile();
      await _auth.signOut();
      notifyListeners();
      return null;
    } on FirebaseAuthException catch (e) {
      debugPrint('deleteAccount FirebaseAuthException: code=${e.code} msg=${e.message}');
      if (e.code == 'wrong-password' ||
          e.code == 'invalid-credential' ||
          e.code == 'INVALID_LOGIN_CREDENTIALS') {
        return 'Incorrect password. Please try again.';
      }
      if (e.code == 'too-many-requests') {
        return 'Too many attempts. Please wait a moment and try again.';
      }
      if (e.code == 'requires-recent-login') {
        return 'Session expired. Please log out, log back in, and try again.';
      }
      return e.message ?? 'Failed to delete account.';
    } catch (e) {
      debugPrint('deleteAccount unexpected error: $e');
      return e.toString();
    }
  }

  // â”€â”€ Update profile extras (DOB, gender, phone) to Firestore â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Future<String?> updateProfile({
    String? name,
    String? phone,
    String? dob,
    String? gender,
    String? adminRoleLabel,
  }) async {
    if (_firebaseUser == null) return 'Not logged in';
    if (phone != null && phone.trim().isNotEmpty) {
      final err = PhoneUtils.validateTenDigit(phone);
      if (err != null) return err;
    }
    try {
      if (_isAdmin) {
        final cleanName = name?.trim();
        final cleanPhone = phone?.trim();
        final cleanRole = adminRoleLabel?.trim();
        final adminUpdates = <String, dynamic>{
          'isSystemConfig': true,
          'updatedAt': FieldValue.serverTimestamp(),
        };
        if (cleanName != null && cleanName.isNotEmpty) {
          adminUpdates['adminName'] = cleanName;
          _userName = cleanName;
          await _firebaseUser!.updateDisplayName(cleanName);
        }
        if (cleanPhone != null) {
          adminUpdates['adminPhone'] = cleanPhone;
          _userPhone = cleanPhone;
        }
        if (cleanRole != null && cleanRole.isNotEmpty) {
          adminUpdates['adminRoleLabel'] = cleanRole;
          _adminRoleLabel = cleanRole;
        }
        await _db
            .collection('banners')
            .doc('store_admin_prefs')
            .set(adminUpdates, SetOptions(merge: true));
        notifyListeners();
        return null;
      }

      final updates = <String, dynamic>{};
      if (name != null && name.isNotEmpty) updates['name'] = name;
      if (phone != null && phone.isNotEmpty) updates['phone'] = phone.trim();
      if (dob != null && dob.isNotEmpty) updates['dob'] = dob;
      if (gender != null && gender.isNotEmpty) updates['gender'] = gender;

      if (updates.isNotEmpty) {
        await _db
            .collection('users')
            .doc(_firebaseUser!.uid)
            .set(updates, SetOptions(merge: true));
        if (name != null && name.isNotEmpty) _userName = name;
        if (phone != null && phone.isNotEmpty) _userPhone = phone.trim();
        if (dob != null && dob.isNotEmpty) _userDob = dob;
        if (gender != null && gender.isNotEmpty) _userGender = gender;
        if (name != null) await _firebaseUser!.updateDisplayName(name);
        notifyListeners();
      }
      return null;
    } catch (_) {
      return 'Failed to update profile. Please try again.';
    }
  }

  Future<String?> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = _firebaseUser ?? _auth.currentUser;
    if (user == null) return 'Not logged in';
    final email = user.email;
    if (email == null || email.isEmpty) {
      return 'Could not verify current account email.';
    }
    try {
      final cred = EmailAuthProvider.credential(
        email: email,
        password: currentPassword,
      );
      await user.reauthenticateWithCredential(cred);
      await user.updatePassword(newPassword);
      return null;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'wrong-password' ||
          e.code == 'invalid-credential' ||
          e.code == 'INVALID_LOGIN_CREDENTIALS') {
        return 'Current password is incorrect.';
      }
      if (e.code == 'weak-password') {
        return 'New password is too weak.';
      }
      if (e.code == 'requires-recent-login') {
        return 'Session expired. Please log out and sign in again.';
      }
      return e.message ?? 'Failed to update password.';
    } catch (_) {
      return 'Failed to update password. Please try again.';
    }
  }

  Future<String?> uploadProfileImage(File imageFile) async {
    try {
      final bytes = await imageFile.readAsBytes();
      final base64String = base64Encode(bytes);
      // Guard Firestore 1 MiB document size limit while preserving sharp clarity
      if (base64String.length > 900000) {
        return 'Selected photo is too large; please choose a smaller image.';
      }

      _profileImage = base64String;
      notifyListeners();

      if (_firebaseUser != null) {
        if (_isAdmin) {
          await _db.collection('banners').doc('store_admin_prefs').set({
            'isSystemConfig': true,
            'adminProfileImage': base64String,
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        } else {
          await _db
              .collection('users')
              .doc(_firebaseUser!.uid)
              .set({'profileImage': base64String}, SetOptions(merge: true));
        }
      }
      return null;
    } catch (e) {
      debugPrint('Image logic failed: $e');
      return 'Failed to save profile picture: $e';
    }
  }

  // â”€â”€ Real-Time Notifications & Preferences â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Future<void> updateNotificationPreferences({
    bool? offers,
    bool? wishlist,
    bool? newCollections,
  }) async {
    if (offers != null) _notifyOffers = offers;
    if (wishlist != null) _notifyWishlist = wishlist;
    if (newCollections != null) _notifyNewCollections = newCollections;
    notifyListeners();

    if (_firebaseUser != null) {
      try {
        await _db.collection('users').doc(_firebaseUser!.uid).set({
          'notifyOffers': _notifyOffers,
          'notifyWishlist': _notifyWishlist,
          'notifyNewCollections': _notifyNewCollections,
        }, SetOptions(merge: true));
      } catch (e) {
        debugPrint('Notification preferences sync skipped: $e');
      }
    }
  }

  bool isNotificationRead(String id) {
    for (final n in _firestoreNotifications) {
      if (n.id == id && n.isRead) return true;
    }
    return _readNotificationIds.contains(id);
  }

  String get _readNotificationScopeKey {
    if (_isAdmin) return 'admin';
    final uid = _firebaseUser?.uid.trim();
    if (uid != null && uid.isNotEmpty) return uid;
    return 'guest';
  }

  File? _readNotificationCacheFile() {
    if (kIsWeb) return null;
    try {
      final safeKey =
          _readNotificationScopeKey.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final filesDir = Directory('${Directory.systemTemp.parent.path}/files');
      if (!filesDir.existsSync()) {
        filesDir.createSync(recursive: true);
      }
      return File('${filesDir.path}/read_notifs_$safeKey.json');
    } catch (_) {
      return null;
    }
  }

  void _loadLocalReadNotificationIds() {
    try {
      final file = _readNotificationCacheFile();
      if (file == null || !file.existsSync()) return;
      final raw = jsonDecode(file.readAsStringSync());
      if (raw is List) {
        _readNotificationIds.addAll(raw.map((e) => e.toString()));
      }
    } catch (e) {
      debugPrint('Load local read notifications error: $e');
    }
  }

  void _saveLocalReadNotificationIds() {
    try {
      final file = _readNotificationCacheFile();
      if (file == null) return;
      file.writeAsStringSync(jsonEncode(_readNotificationIds.toList()));
    } catch (e) {
      debugPrint('Save local read notifications error: $e');
    }
  }

  Future<void> _loadAdminReadNotificationIds() async {
    try {
      final doc =
          await _db.collection('banners').doc('store_admin_prefs').get();
      if (doc.exists && doc.data() != null) {
        final raw = doc.data()!['readNotificationIds'];
        if (raw is List) {
          _readNotificationIds.addAll(raw.map((e) => e.toString()));
          _saveLocalReadNotificationIds();
          notifyListeners();
        }
      }
    } catch (e) {
      debugPrint('Load admin read notifications error: $e');
    }
  }

  Future<void> _syncReadNotificationIds() async {
    _saveLocalReadNotificationIds();
    if (_isAdmin) {
      try {
        await _db.collection('banners').doc('store_admin_prefs').set({
          'isSystemConfig': true,
          'readNotificationIds': _readNotificationIds.toList(),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } catch (e) {
        debugPrint('Admin read notification sync skipped: $e');
      }
      return;
    }
    if (_firebaseUser == null) return;
    try {
      await _db.collection('users').doc(_firebaseUser!.uid).set({
        'readNotificationIds': _readNotificationIds.toList(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Read notification sync skipped: $e');
    }
  }

  Future<String?> markNotificationRead(String id) async {
    final now = DateTime.now();
    final isFirestoreDoc = _firestoreNotifications.any((n) => n.id == id);
    if (isFirestoreDoc) {
      try {
        await _db.collection('notifications').doc(id).update({
          'isRead': true,
          'readAt': FieldValue.serverTimestamp(),
        });
      } catch (e) {
        debugPrint('markNotificationRead Firestore error: $e');
        return 'Failed to mark notification as read: $e';
      }
    }

    var changed = _readNotificationIds.add(id);
    for (var i = 0; i < _firestoreNotifications.length; i++) {
      if (_firestoreNotifications[i].id == id && !_firestoreNotifications[i].isRead) {
        _firestoreNotifications[i] =
            _firestoreNotifications[i].copyWith(isRead: true, readAt: now);
        changed = true;
      }
    }
    for (var i = 0; i < _localEventNotifications.length; i++) {
      if (_localEventNotifications[i].id == id && !_localEventNotifications[i].isRead) {
        _localEventNotifications[i] =
            _localEventNotifications[i].copyWith(isRead: true, readAt: now);
        changed = true;
      }
    }
    await _syncReadNotificationIds();
    if (changed) notifyListeners();
    return null;
  }

  Future<String?> markAllNotificationsRead() async {
    final now = DateTime.now();
    final unreadFirestore = _firestoreNotifications
        .where((n) => !n.isRead || !_readNotificationIds.contains(n.id))
        .toList();

    if (unreadFirestore.isNotEmpty) {
      try {
        final batch = _db.batch();
        for (final n in unreadFirestore) {
          batch.update(_db.collection('notifications').doc(n.id), {
            'isRead': true,
            'readAt': FieldValue.serverTimestamp(),
          });
        }
        await batch.commit();
      } catch (e) {
        debugPrint('markAllNotificationsRead Firestore error: $e');
        return 'Failed to mark all notifications as read: $e';
      }
    }

    var changed = false;
    for (var i = 0; i < _firestoreNotifications.length; i++) {
      final n = _firestoreNotifications[i];
      if (_readNotificationIds.add(n.id)) changed = true;
      if (!n.isRead) {
        _firestoreNotifications[i] = n.copyWith(isRead: true, readAt: now);
        changed = true;
      }
    }
    for (var i = 0; i < _localEventNotifications.length; i++) {
      final n = _localEventNotifications[i];
      if (_readNotificationIds.add(n.id)) changed = true;
      if (!n.isRead) {
        _localEventNotifications[i] = n.copyWith(isRead: true, readAt: now);
        changed = true;
      }
    }
    for (final n in liveNotifications) {
      if (_readNotificationIds.add(n.id)) changed = true;
    }

    await _syncReadNotificationIds();
    if (changed) notifyListeners();
    return null;
  }

  Future<String?> deleteStoreNotification(String id) async {
    if (!_isAdmin) return 'Admin access required';
    _firestoreNotifications.removeWhere((n) => n.id == id);
    _localEventNotifications.removeWhere((n) => n.id == id);
    _readNotificationIds.remove(id);
    notifyListeners();
    try {
      await _db.collection('notifications').doc(id).delete();
      return null;
    } catch (e) {
      debugPrint('deleteStoreNotification error: $e');
      return 'Failed to delete notification: $e';
    }
  }

  bool _shouldShowNotification(StoreNotification n) {
    final isWishlistedTarget =
        n.productId != null && _wishlistIds.contains(n.productId);
    switch (n.kind) {
      case StoreNotificationKind.offer:
        return _notifyOffers || (_notifyWishlist && isWishlistedTarget);
      case StoreNotificationKind.newArrival:
        return _notifyNewCollections;
      case StoreNotificationKind.wishlistDrop:
      case StoreNotificationKind.wishlistLowStock:
        return _notifyWishlist &&
            (n.productId == null || _isAdmin || isWishlistedTarget);
    }
  }

  void _recordDetectedProductNotification({
    required String id,
    required String title,
    required String body,
    required String badge,
    required StoreNotificationKind kind,
    Product? product,
  }) {
    final n = StoreNotification(
      id: id,
      title: title,
      body: body,
      badge: badge,
      kind: kind,
      productId: product?.id,
      createdAt: DateTime.now(),
      product: product,
    );
    _localEventNotifications.removeWhere((e) => e.id == id);
    _localEventNotifications.insert(0, n);
    if (_dispatchedOsNotificationIds.add(id) && _shouldShowNotification(n)) {
      LocalNotificationService.show(key: id, title: title, body: body);
    }
  }

  Future<void> sendStoreNotification({
    required String title,
    required String body,
    required StoreNotificationKind kind,
    String? badge,
    Product? product,
    String? productId,
  }) async {
    final pid = productId ?? product?.id;
    final id = 'notif_${DateTime.now().microsecondsSinceEpoch}';
    final resolvedBadge = badge ??
        switch (kind) {
          StoreNotificationKind.offer => 'OFFERS & DEALS',
          StoreNotificationKind.wishlistDrop => 'PRICE DROP',
          StoreNotificationKind.wishlistLowStock => 'STOCK ALERT',
          StoreNotificationKind.newArrival => 'NEW ARRIVAL',
        };
    final n = StoreNotification(
      id: id,
      title: title,
      body: body,
      badge: resolvedBadge,
      kind: kind,
      productId: pid,
      createdAt: DateTime.now(),
      product: product,
    );

    _localEventNotifications.insert(0, n);
    if (_dispatchedOsNotificationIds.add(id) && _shouldShowNotification(n)) {
      LocalNotificationService.show(key: id, title: title, body: body);
    }
    notifyListeners();

    try {
      await _db.collection('notifications').doc(id).set({
        'title': title,
        'body': body,
        'badge': resolvedBadge,
        'kind': kind.name,
        if (pid != null) 'productId': pid,
        'isRead': false,
        'readAt': null,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Notification Firestore publish skipped/failed: $e');
    }
  }

  List<StoreNotification> _mergedSortedNotifications({required bool filterPrefs}) {
    final merged = <String, StoreNotification>{};
    for (final n in _firestoreNotifications) {
      merged[n.id] = n;
    }
    for (final n in _localEventNotifications) {
      merged.putIfAbsent(n.id, () => n);
    }

    final catalogById = {for (final p in products) p.id: p};
    var list = merged.values.map((n) => n.product != null || n.productId == null
        ? n
        : StoreNotification(
            id: n.id,
            title: n.title,
            body: n.body,
            badge: n.badge,
            kind: n.kind,
            productId: n.productId,
            createdAt: n.createdAt,
            product: catalogById[n.productId],
          ));
    if (filterPrefs) {
      list = list.where(_shouldShowNotification);
    }
    return list.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  List<StoreNotification> get allStoreNotifications =>
      _mergedSortedNotifications(filterPrefs: false);

  List<StoreNotification> get liveNotifications =>
      _mergedSortedNotifications(filterPrefs: true);

  int get unreadNotificationCount =>
      liveNotifications.where((n) => !isNotificationRead(n.id)).length;

  // â”€â”€ Wishlist â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Set<String> _wishlistIds = {};
  final Map<String, String> _wishlistSizes = {};

  bool isWishlisted(String productId) => _wishlistIds.contains(productId);

  String? wishlistSizeFor(String productId) => _wishlistSizes[productId];

  Future<void> toggleWishlist(
    String productId, {
    String? selectedSize,
  }) async {
    if (_wishlistIds.contains(productId)) {
      _wishlistIds.remove(productId);
      _wishlistSizes.remove(productId);
    } else {
      _wishlistIds.add(productId);
      final cleanSize = selectedSize?.trim() ?? '';
      if (cleanSize.isNotEmpty && !Product.isFreeSizeToken(cleanSize)) {
        _wishlistSizes[productId] = cleanSize;
      }
    }
    notifyListeners();

    if (isLoggedIn) {
      try {
        await _db.collection('users').doc(userId).set(
          {
            'wishlistIds': _wishlistIds.toList(),
            'wishlistSizes': _wishlistSizes,
          },
          SetOptions(merge: true),
        );
      } catch (e) {
        debugPrint('toggleWishlist Firestore error: $e');
      }
    }
  }

  Future<void> updateWishlistSize(String productId, String selectedSize) async {
    final cleanSize = selectedSize.trim();
    if (!_wishlistIds.contains(productId) ||
        cleanSize.isEmpty ||
        Product.isFreeSizeToken(cleanSize)) {
      return;
    }
    if (_wishlistSizes[productId] == cleanSize) return;
    _wishlistSizes[productId] = cleanSize;
    notifyListeners();
    if (isLoggedIn) {
      try {
        await _db.collection('users').doc(userId).set(
          {'wishlistSizes': _wishlistSizes},
          SetOptions(merge: true),
        );
      } catch (e) {
        debugPrint('updateWishlistSize Firestore error: $e');
      }
    }
  }

  List<Product> get wishlistProducts =>
      products.where((p) => _wishlistIds.contains(p.id)).toList();

  // â”€â”€ Addresses â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  final List<Address> _addresses = [];

  List<Address> get addresses => _addresses;

  Future<String?> addAddress(Address address) async {
    if (_firebaseUser == null) return 'Not logged in';
    final phoneErr = PhoneUtils.validateTenDigit(address.phone);
    if (phoneErr != null) return '400: $phoneErr';

    if (address.isDefault) {
      for (var a in _addresses) {
        a.isDefault = false;
        _db
            .collection('users')
            .doc(userId)
            .collection('addresses')
            .doc(a.id)
            .update({'isDefault': false});
      }
    }
    _addresses.add(address);
    notifyListeners();

    await _db
        .collection('users')
        .doc(userId)
        .collection('addresses')
        .doc(address.id)
        .set(address.toMap());
    return null;
  }

  Future<String?> updateAddress(Address address) async {
    if (_firebaseUser == null) return 'Not logged in';
    final phoneErr = PhoneUtils.validateTenDigit(address.phone);
    if (phoneErr != null) return '400: $phoneErr';

    if (address.isDefault) {
      for (var a in _addresses) {
        if (a.id != address.id) {
          a.isDefault = false;
          _db
              .collection('users')
              .doc(userId)
              .collection('addresses')
              .doc(a.id)
              .update({'isDefault': false});
        }
      }
    }

    final index = _addresses.indexWhere((a) => a.id == address.id);
    if (index != -1) {
      _addresses[index] = address;
      notifyListeners();
    }

    await _db
        .collection('users')
        .doc(userId)
        .collection('addresses')
        .doc(address.id)
        .update(address.toMap());
    return null;
  }

  Future<void> removeAddressAt(int index) async {
    if (_firebaseUser == null) return;
    final addrId = _addresses[index].id;
    _addresses.removeAt(index);
    notifyListeners();

    await _db
        .collection('users')
        .doc(userId)
        .collection('addresses')
        .doc(addrId)
        .delete();
  }

  void removeAddress(int index) => removeAddressAt(index);

  Future<void> setDefaultAddress(int index) async {
    if (_firebaseUser == null) return;
    for (int i = 0; i < _addresses.length; i++) {
      final wasDefault = _addresses[i].isDefault;
      _addresses[i].isDefault = (i == index);
      if (wasDefault != _addresses[i].isDefault) {
        _db
            .collection('users')
            .doc(userId)
            .collection('addresses')
            .doc(_addresses[i].id)
            .update({'isDefault': _addresses[i].isDefault});
      }
    }
    notifyListeners();
  }

  // â”€â”€ Admin Catalog & Banner Management â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  void _listenBanners() {
    _bannersSub?.cancel();
    _bannersSub = _db
        .collection('banners')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .listen((snapshot) {
      _firestoreBanners
        ..clear()
        ..addAll(snapshot.docs.where((doc) {
          final d = doc.data();
          return doc.id != 'store_about' &&
              doc.id != 'store_categories_config' &&
              doc.id != 'store_admin_prefs' &&
              doc.id != 'store_deleted_users' &&
              d['isSystemConfig'] != true;
        }).map((doc) {
          final d = doc.data();
          return {
            'id': doc.id,
            'title': d['title'] ?? 'Special Offer',
            'subtitle': d['subtitle'] ?? '',
            'offerBadge': d['offerBadge'] ?? 'LIMITED OFFER',
            'tag': d['tag'] ?? 'OFFER',
            'category': d['category'] ?? 'All',
            'gradient': const [Color(0xFFB51D37), Color(0xFF6B0F22)],
            'image': d['imageUrl'] ?? '',
            'layout': 'sareeEditorial',
          };
        }));
      notifyListeners();
    }, onError: (Object e) => debugPrint('Banners stream error: $e'));
  }

  Future<void> addBanner({
    required String title,
    required String subtitle,
    required String offerBadge,
    required String category,
    required String imageUrl,
  }) async {
    if (!_isAdmin) return;
    final id = 'banner_${DateTime.now().millisecondsSinceEpoch}';
    final localBanner = <String, dynamic>{
      'id': id,
      'title': title,
      'subtitle': subtitle,
      'offerBadge': offerBadge,
      'tag': category.toUpperCase(),
      'category': category,
      'gradient': const [Color(0xFFB51D37), Color(0xFF6B0F22)],
      'image': imageUrl,
      'layout': 'sareeEditorial',
    };
    _firestoreBanners.insert(0, localBanner);
    notifyListeners();

    try {
      await _db.collection('banners').doc(id).set({
        'title': title,
        'subtitle': subtitle,
        'offerBadge': offerBadge,
        'tag': category.toUpperCase(),
        'category': category,
        'imageUrl': imageUrl,
        'isActive': true,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('addBanner Firestore sync skipped/failed: $e');
    }

    // Automatically broadcast live notification to all users
    await sendStoreNotification(
      title: 'ðŸ”¥ $title ($offerBadge)',
      body: subtitle,
      badge: offerBadge,
      kind: StoreNotificationKind.offer,
    );
  }

  Future<String?> deleteBanner({String? bannerId, String? title}) async {
    if (!_isAdmin) return 'Admin access required';
    if (bannerId != null && bannerId.isNotEmpty) {
      final backup = List<Map<String, dynamic>>.from(_firestoreBanners);
      _firestoreBanners.removeWhere((b) => b['id'] == bannerId);
      notifyListeners();
      try {
        await _db.collection('banners').doc(bannerId).delete();
        return null;
      } catch (e) {
        _firestoreBanners
          ..clear()
          ..addAll(backup);
        notifyListeners();
        debugPrint('deleteBanner error: $e');
        return 'Failed to delete banner: $e';
      }
    }

    final lower = (title ?? '').trim().toLowerCase();
    if (lower.isEmpty) return 'Banner not found';
    _hiddenBannerTitles.add(lower);
    notifyListeners();
    try {
      await _saveCategoriesConfig();
      return null;
    } catch (e) {
      _hiddenBannerTitles.remove(lower);
      notifyListeners();
      debugPrint('hide built-in banner error: $e');
      return 'Failed to remove banner: $e';
    }
  }

  Future<void> addProduct(Product product) async {
    if (!_isAdmin) {
      debugPrint('Blocked addProduct: admin access required');
      return;
    }
    _locallyMutatedProductIds.add(product.id);
    _products.insert(0, product);
    notifyListeners();
    try {
      await _db.collection('products').doc(product.id).set(product.toMap());
    } catch (e) {
      debugPrint('addProduct Firestore sync skipped/failed: $e');
    }
    await sendStoreNotification(
      title: 'New Arrival: ${product.name}',
      body: 'Just added in ${product.category} at â‚¹${product.price.toInt()}.',
      badge: 'NEW ARRIVAL',
      kind: StoreNotificationKind.newArrival,
      product: product,
    );
  }

  Future<void> updateProductPrice(
    String productId, {
    required double price,
    double? originalPrice,
  }) async {
    if (!_isAdmin) return;
    final idx = _products.indexWhere((p) => p.id == productId);
    if (idx == -1) return;
    final current = _products[idx];
    final updated = Product(
      id: current.id,
      name: current.name,
      brand: current.brand,
      category: current.category,
      price: price,
      originalPrice: originalPrice,
      imageUrl: current.imageUrl,
      additionalImages: current.additionalImages,
      description: current.description,
      sizes: current.sizes,
      colors: current.colors,
      rating: current.rating,
      reviewCount: current.reviewCount,
      isNew: current.isNew,
      isFeatured: current.isFeatured,
      isTrusted: current.isTrusted,
      stock: current.stock,
      tags: current.tags,
      shareUrl: current.effectiveShareUrl,
    );
    _locallyMutatedProductIds.add(productId);
    _products[idx] = updated;
    notifyListeners();
    try {
      await _db.collection('products').doc(productId).update({
        'price': price,
        if (originalPrice != null)
          'originalPrice': originalPrice
        else
          'originalPrice': FieldValue.delete(),
      });
    } catch (e) {
      debugPrint('updateProductPrice Firestore sync skipped/failed: $e');
    }
    if (price < current.price) {
      final dropPct = (((current.price - price) / current.price) * 100).round();
      await sendStoreNotification(
        title: 'Price Drop: ${current.name}',
        body:
            'Now â‚¹${price.toInt()} (was â‚¹${current.price.toInt()}${dropPct > 0 ? ', $dropPct% off' : ''}).',
        badge: dropPct > 0 ? '$dropPct% OFF' : 'PRICE DROP',
        kind: StoreNotificationKind.offer,
        product: updated,
      );
    }
  }

  Future<void> updateProductStock(String productId, int stock) async {
    if (!_isAdmin) return;
    final idx = _products.indexWhere((p) => p.id == productId);
    if (idx == -1) return;
    final clamped = stock < 0 ? 0 : stock;
    final current = _products[idx];
    final updated = Product(
      id: current.id,
      name: current.name,
      brand: current.brand,
      category: current.category,
      price: current.price,
      originalPrice: current.originalPrice,
      imageUrl: current.imageUrl,
      additionalImages: current.additionalImages,
      description: current.description,
      sizes: current.sizes,
      colors: current.colors,
      rating: current.rating,
      reviewCount: current.reviewCount,
      isNew: current.isNew,
      isFeatured: current.isFeatured,
      isTrusted: current.isTrusted,
      stock: clamped,
      tags: current.tags,
      shareUrl: current.effectiveShareUrl,
    );
    _locallyMutatedProductIds.add(productId);
    _products[idx] = updated;
    notifyListeners();
    try {
      await _db
          .collection('products')
          .doc(productId)
          .update({'stock': clamped});
    } catch (e) {
      debugPrint('updateProductStock Firestore sync skipped/failed: $e');
    }
    if (clamped <= 0 && current.stock > 0) {
      await sendStoreNotification(
        title: 'Out of Stock: ${current.name}',
        body: 'Saved item is currently out of stock.',
        badge: 'OUT OF STOCK',
        kind: StoreNotificationKind.wishlistLowStock,
        product: updated,
      );
    } else if (clamped > 0 && clamped < 10 && current.stock != clamped) {
      await sendStoreNotification(
        title: 'Low Stock Alert: ${current.name}',
        body: 'Only $clamped left in stock â€” grab yours before it sells out!',
        badge: 'ONLY $clamped LEFT',
        kind: StoreNotificationKind.wishlistLowStock,
        product: updated,
      );
    }
  }

  Future<void> updateProductImages(
    String productId, {
    required String imageUrl,
    required List<String> additionalImages,
  }) async {
    if (!_isAdmin) return;
    final idx = _products.indexWhere((p) => p.id == productId);
    if (idx == -1) return;
    final current = _products[idx];
    final updated = Product(
      id: current.id,
      name: current.name,
      brand: current.brand,
      category: current.category,
      price: current.price,
      originalPrice: current.originalPrice,
      imageUrl: imageUrl,
      additionalImages: additionalImages,
      description: current.description,
      sizes: current.sizes,
      colors: current.colors,
      rating: current.rating,
      reviewCount: current.reviewCount,
      isNew: current.isNew,
      isFeatured: current.isFeatured,
      isTrusted: current.isTrusted,
      stock: current.stock,
      tags: current.tags,
      shareUrl: current.effectiveShareUrl,
    );
    _locallyMutatedProductIds.add(productId);
    _products[idx] = updated;
    notifyListeners();
    try {
      await _db.collection('products').doc(productId).update({
        'imageUrl': imageUrl,
        'additionalImages': additionalImages,
      });
    } catch (e) {
      debugPrint('updateProductImages Firestore sync skipped/failed: $e');
    }
  }

  Future<void> updateProductTrusted(String productId, bool isTrusted) async {
    if (!_isAdmin) return;
    final idx = _products.indexWhere((p) => p.id == productId);
    if (idx == -1) return;
    final current = _products[idx];
    final updated = Product(
      id: current.id,
      name: current.name,
      brand: current.brand,
      category: current.category,
      price: current.price,
      originalPrice: current.originalPrice,
      imageUrl: current.imageUrl,
      additionalImages: current.additionalImages,
      description: current.description,
      sizes: current.sizes,
      colors: current.colors,
      rating: current.rating,
      reviewCount: current.reviewCount,
      isNew: current.isNew,
      isFeatured: current.isFeatured,
      isTrusted: isTrusted,
      stock: current.stock,
      tags: current.tags,
      shareUrl: current.effectiveShareUrl,
    );
    _locallyMutatedProductIds.add(productId);
    _products[idx] = updated;
    notifyListeners();
    try {
      await _db.collection('products').doc(productId).set(
        {'isTrusted': isTrusted},
        SetOptions(merge: true),
      );
    } catch (e) {
      debugPrint('updateProductTrusted Firestore sync skipped/failed: $e');
    }
  }

  Future<void> updateProductDetails(
    String productId, {
    required String name,
    required String category,
    required double price,
    double? originalPrice,
    required List<String> colors,
    required List<String> sizes,
    required List<String> tags,
    String? description,
    bool? isTrusted,
  }) async {
    if (!_isAdmin) return;
    final idx = _products.indexWhere((p) => p.id == productId);
    if (idx == -1) return;
    final current = _products[idx];
    final normalizedSizes = category == 'Footwear'
        ? Product.normalizeFootwearSizes(sizes, name: name, tags: tags)
        : sizes;
    final updated = Product(
      id: current.id,
      name: name,
      brand: current.brand,
      category: category,
      price: price,
      originalPrice: originalPrice,
      imageUrl: current.imageUrl,
      additionalImages: current.additionalImages,
      description: description ?? current.description,
      sizes: normalizedSizes,
      colors: colors,
      rating: current.rating,
      reviewCount: current.reviewCount,
      isNew: current.isNew,
      isFeatured: current.isFeatured,
      isTrusted: isTrusted ?? current.isTrusted,
      stock: current.stock,
      tags: tags,
      shareUrl: current.effectiveShareUrl,
    );
    _locallyMutatedProductIds.add(productId);
    _products[idx] = updated;
    notifyListeners();
    try {
      await _db.collection('products').doc(productId).update({
        'name': name,
        'category': category,
        'price': price,
        if (originalPrice != null)
          'originalPrice': originalPrice
        else
          'originalPrice': FieldValue.delete(),
        'colors': colors,
        'sizes': normalizedSizes,
        'tags': tags,
        if (description != null) 'description': description,
        if (isTrusted != null) 'isTrusted': isTrusted,
      });
    } catch (e) {
      debugPrint('updateProductDetails Firestore sync skipped/failed: $e');
    }
    if (price < current.price) {
      final dropPct = (((current.price - price) / current.price) * 100).round();
      await sendStoreNotification(
        title: 'Price Drop: $name',
        body:
            'Now â‚¹${price.toInt()} (was â‚¹${current.price.toInt()}${dropPct > 0 ? ', $dropPct% off' : ''}).',
        badge: dropPct > 0 ? '$dropPct% OFF' : 'PRICE DROP',
        kind: StoreNotificationKind.offer,
        product: updated,
      );
    }
  }

  Future<String> ensureProductShareUrlStored(Product product) async {
    final link = product.effectiveShareUrl;
    final idx = _products.indexWhere((p) => p.id == product.id);
    if (idx != -1 && _products[idx].shareUrl != link) {
      final current = _products[idx];
      _products[idx] = Product(
        id: current.id,
        name: current.name,
        brand: current.brand,
        category: current.category,
        price: current.price,
        originalPrice: current.originalPrice,
        imageUrl: current.imageUrl,
        additionalImages: current.additionalImages,
        description: current.description,
        sizes: current.sizes,
        colors: current.colors,
        rating: current.rating,
        reviewCount: current.reviewCount,
        isNew: current.isNew,
        isFeatured: current.isFeatured,
        isTrusted: current.isTrusted,
        stock: current.stock,
        tags: current.tags,
        shareUrl: link,
      );
      notifyListeners();
    }
    try {
      await _db.collection('products').doc(product.id).set(
        {'shareUrl': link},
        SetOptions(merge: true),
      );
    } catch (e) {
      debugPrint('ensureProductShareUrlStored Firestore note: $e');
    }
    return link;
  }

  Future<Product?> findOrFetchProductById(String productId) async {
    final trimmed = productId.trim();
    if (trimmed.isEmpty) return null;
    for (final p in _products) {
      if (p.id == trimmed) return p;
    }
    try {
      final doc = await _db.collection('products').doc(trimmed).get();
      if (doc.exists && doc.data() != null) {
        return Product.fromMap(doc.data()!, doc.id);
      }
    } catch (e) {
      debugPrint('findOrFetchProductById error: $e');
    }
    return null;
  }

  Future<void> deleteProduct(String productId) async {
    if (!_isAdmin) return;
    _products.removeWhere((p) => p.id == productId);
    _wishlistIds.remove(productId);
    notifyListeners();
    try {
      await _db.collection('products').doc(productId).delete();
    } catch (e) {
      debugPrint('deleteProduct Firestore sync skipped/failed: $e');
    }
  }

  // â”€â”€ Dynamic Product Categories (Firestore: banners/store_categories_config) â”€
  void _listenCategories() {
    _categoriesSub?.cancel();
    _categoriesSub = _db
        .collection('banners')
        .doc('store_categories_config')
        .snapshots()
        .listen(
      (doc) {
        _customCategories.clear();
        _hiddenCategories.clear();
        _hiddenBannerTitles.clear();
        if (doc.exists && doc.data() != null) {
          final data = doc.data()!;
          final rawCustom = data['customCategories'];
          if (rawCustom is List) {
            for (final item in rawCustom.whereType<Map>()) {
              final map = Map<String, dynamic>.from(item);
              final id = (map['id'] as String?)?.trim() ?? '';
              final parsed = StoreCategory.fromMap(
                map,
                id.isNotEmpty
                    ? id
                    : 'cat_${DateTime.now().millisecondsSinceEpoch}',
              );
              if (parsed.name.isNotEmpty) {
                _customCategories.add(parsed);
              }
            }
          }
          final rawHidden = data['hiddenCategories'];
          if (rawHidden is List) {
            _hiddenCategories.addAll(
              rawHidden.map((e) => e.toString().trim().toLowerCase()),
            );
          }
          final rawHiddenBanners = data['hiddenBannerTitles'];
          if (rawHiddenBanners is List) {
            _hiddenBannerTitles.addAll(
              rawHiddenBanners.map((e) => e.toString().trim().toLowerCase()),
            );
          }
        }
        notifyListeners();
      },
      onError: (e) => debugPrint('Categories config stream error: $e'),
    );
  }

  Future<void> _saveCategoriesConfig() async {
    await _db.collection('banners').doc('store_categories_config').set({
      'isSystemConfig': true,
      'customCategories': _customCategories
          .map((c) => {
                ...c.toMap(),
                'id': c.id,
                if (c.createdAt != null)
                  'createdAt': c.createdAt!.toIso8601String(),
              })
          .toList(),
      'hiddenCategories': _hiddenCategories.toList(),
      'hiddenBannerTitles': _hiddenBannerTitles.toList(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<String?> addCategory({
    required String name,
    required List<String> genders,
    int colorValue = 0xFF2E5B8A,
    String iconKey = 'checkroom',
  }) async {
    if (!_isAdmin) return 'Admin access required';
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'Category name is required';
    final lower = trimmed.toLowerCase();
    final duplicate = allCategories.any(
      (c) => c.toLowerCase() == lower,
    );
    if (duplicate) return 'Category "$trimmed" already exists.';

    // If re-adding a previously hidden built-in category, unhide it directly
    if (_hiddenCategories.remove(lower)) {
      try {
        await _saveCategoriesConfig();
        notifyListeners();
        return null;
      } catch (e) {
        _hiddenCategories.add(lower);
        notifyListeners();
        debugPrint('addCategory unhide error: $e');
        return 'Failed to restore category: $e';
      }
    }

    final validGenders = genders.isEmpty ? const ['Women'] : genders;
    final id =
        'cat_${lower.replaceAll(RegExp(r'[^a-z0-9]+'), '_')}_${DateTime.now().millisecondsSinceEpoch}';
    final created = StoreCategory(
      id: id,
      name: trimmed,
      genders: validGenders,
      colorValue: colorValue,
      iconKey: iconKey,
      createdAt: DateTime.now(),
    );
    _customCategories.add(created);
    try {
      await _saveCategoriesConfig();
      notifyListeners();
      return null;
    } catch (e) {
      _customCategories.removeWhere((c) => c.id == id);
      notifyListeners();
      debugPrint('addCategory Firestore error: $e');
      return 'Failed to save category: $e';
    }
  }

  Future<String?> deleteCategory(String categoryId) async {
    if (!_isAdmin) return 'Admin access required';
    final backup = List<StoreCategory>.from(_customCategories);
    _customCategories.removeWhere((c) => c.id == categoryId);
    try {
      await _saveCategoriesConfig();
      notifyListeners();
      return null;
    } catch (e) {
      _customCategories
        ..clear()
        ..addAll(backup);
      notifyListeners();
      debugPrint('deleteCategory Firestore error: $e');
      return 'Failed to delete category: $e';
    }
  }

  Future<String?> deleteCategoryByName(String categoryName) async {
    if (!_isAdmin) return 'Admin access required';
    final lower = categoryName.trim().toLowerCase();
    if (lower.isEmpty || lower == 'all') return 'Cannot delete this category.';

    final backupCustom = List<StoreCategory>.from(_customCategories);
    final backupHidden = Set<String>.from(_hiddenCategories);

    _customCategories.removeWhere((c) => c.name.toLowerCase() == lower);
    final isBuiltIn = categories
        .skip(1)
        .any((c) => c.toLowerCase() == lower);
    if (isBuiltIn) {
      _hiddenCategories.add(lower);
    }
    try {
      await _saveCategoriesConfig();
      notifyListeners();
      return null;
    } catch (e) {
      _customCategories
        ..clear()
        ..addAll(backupCustom);
      _hiddenCategories
        ..clear()
        ..addAll(backupHidden);
      notifyListeners();
      debugPrint('deleteCategoryByName config error: $e');
      return 'Failed to delete category: $e';
    }
  }

  // â”€â”€ Store About Page Content (Firestore: banners/store_about) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  void _listenAboutInfo() {
    _aboutSub?.cancel();
    _aboutSub = _db
        .collection('banners')
        .doc('store_about')
        .snapshots()
        .listen(
      (doc) {
        if (doc.exists && doc.data() != null) {
          _shopAboutInfo = ShopAboutInfo.fromMap(doc.data()!);
          notifyListeners();
        }
      },
      onError: (e) => debugPrint('About info stream error: $e'),
    );
  }

  Future<String?> updateShopAboutInfo(ShopAboutInfo info) async {
    if (!_isAdmin) return 'Admin access required';
    if (!info.weekdaysClosed &&
        !ShopAboutInfo.isCloseAfterOpen(info.weekdaysOpen, info.weekdaysClose)) {
      return 'Weekdays closing time must be later than opening time.';
    }
    if (!info.weekendsClosed &&
        !ShopAboutInfo.isCloseAfterOpen(info.weekendsOpen, info.weekendsClose)) {
      return 'Weekends closing time must be later than opening time.';
    }
    final p1Err = PhoneUtils.validateTenDigit(info.primaryPhone);
    if (p1Err != null) return 'Primary phone: $p1Err';
    final p2Err = PhoneUtils.validateTenDigit(info.alternatePhone);
    if (p2Err != null) return 'Alternate phone: $p2Err';

    final previous = _shopAboutInfo;
    try {
      await _db.collection('banners').doc('store_about').set({
        ...info.toMap(),
        'isSystemConfig': true,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      _shopAboutInfo = info;
      notifyListeners();
      return null;
    } catch (e) {
      _shopAboutInfo = previous;
      notifyListeners();
      debugPrint('updateShopAboutInfo Firestore error: $e');
      return 'Failed to save About page: $e';
    }
  }

  Future<String?> updateShopLocation({
    required double latitude,
    required double longitude,
  }) async {
    if (!_isAdmin) return 'Admin access required';
    if (latitude.isNaN ||
        longitude.isNaN ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180) {
      return 'Invalid coordinates selected.';
    }

    final current = _shopAboutInfo;
    final formattedCoords =
        '${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}';
    final updated = ShopAboutInfo(
      shopName: current.shopName,
      heroSubtitle: current.heroSubtitle,
      establishedYear: current.establishedYear,
      customersCount: current.customersCount,
      productsCount: current.productsCount,
      useLiveProductsCount: current.useLiveProductsCount,
      rating: current.rating,
      aboutText: current.aboutText,
      categorySummary: current.categorySummary,
      weekdaysOpen: current.weekdaysOpen,
      weekdaysClose: current.weekdaysClose,
      weekdaysClosed: current.weekdaysClosed,
      weekendsOpen: current.weekendsOpen,
      weekendsClose: current.weekendsClose,
      weekendsClosed: current.weekendsClosed,
      gstNumber: current.gstNumber,
      locationTitle: current.locationTitle,
      address: current.address,
      mapLocation: formattedCoords,
      latitude: latitude,
      longitude: longitude,
      parkingNote: current.parkingNote,
      primaryPhone: current.primaryPhone,
      alternatePhone: current.alternatePhone,
      teamMembers: current.teamMembers,
    );

    final previous = _shopAboutInfo;
    try {
      await _db.collection('banners').doc('store_about').set(
        {
          ...updated.toMap(),
          'isSystemConfig': true,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      _shopAboutInfo = updated;
      notifyListeners();
      return null;
    } catch (e) {
      _shopAboutInfo = previous;
      notifyListeners();
      debugPrint('updateShopLocation Firestore error: $e');
      return 'Failed to save pinned location: $e';
    }
  }

  // â”€â”€ Search â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  String _searchQuery = '';
  String get searchQuery => _searchQuery;

  void setSearch(String q) {
    _searchQuery = q;
    notifyListeners();
  }

  List<Product> get searchResults => _searchQuery.isEmpty
      ? []
      : products
          .where((p) =>
              p.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
              p.brand.toLowerCase().contains(_searchQuery.toLowerCase()) ||
              p.category.toLowerCase().contains(_searchQuery.toLowerCase()))
          .toList();
}

// â”€â”€ Sample Data â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

const List<String> categories = [
  'All',
  'Sarees',
  'Lehengas',
  'Suits',
  'Kurtis',
  "Men's Ethnic",
  "Men's Casual",
  'Footwear',
  "Kids' Wear",
];

// Gender-based groupings for section headers
const Map<String, List<String>> genderSections = {
  'Women': [
    'Sarees',
    'Lehengas',
    'Suits',
    'Kurtis',
    'Footwear',
  ],
  "Men": ["Men's Ethnic", "Men's Casual", 'Footwear'],
  'Kids': ["Kids' Wear", 'Footwear'],
};

List<String> categoriesForGender(String gender) => genderSections[gender] ?? [];

bool productMatchesGender(Product p, String gender) {
  if (gender == 'All') return true;
  final cats = genderSections[gender];
  if (cats == null || !cats.contains(p.category)) return false;
  if (p.category != 'Footwear') return true;

  final tags = p.tags.map((t) => t.toLowerCase()).toSet();
  final name = p.name.toLowerCase();
  final isKids = tags.contains('kids') ||
      tags.contains('kid') ||
      tags.contains('junior') ||
      tags.contains('boys') ||
      tags.contains('girls') ||
      name.contains('kids') ||
      name.contains('junior') ||
      name.contains('boys') ||
      name.contains('girls');
  final isWomen = !isKids &&
      (tags.contains('ladies') ||
          tags.contains('women') ||
          tags.contains('womens') ||
          name.contains('ladies') ||
          name.contains('womens') ||
          name.contains('bridal') ||
          name.contains('wedding') ||
          name.contains('heels') ||
          name.contains('wedges') ||
          name.contains('flats') ||
          name.contains('pumps') ||
          name.contains('jutti'));
  final isUnisex = tags.contains('unisex');

  switch (gender) {
    case 'Kids':
      return isKids;
    case 'Women':
      return isWomen || isUnisex;
    case 'Men':
      return !isKids && (!isWomen || isUnisex);
    default:
      return true;
  }
}

const List<Map<String, dynamic>> banners = [
  {
    'title': 'Winter Collections',
    'subtitle': 'Flat 30% Off Shawls, Knits & Coats',
    'offerBadge': 'WINTER 30% OFF',
    'tag': 'WINTER',
    'category': 'All',
    'gradient': [Color(0xFF1A3A63), Color(0xFF0A1628)],
    'image': 'assets/images/banner_orig_winter_collections.jpg',
    'layout': 'winterEditorial',
  },
  {
    'title': 'Saree Collection',
    'subtitle': 'Flat 25% Off Silk Drapes',
    'offerBadge': 'FLAT 25% OFF',
    'tag': 'SAREES',
    'category': 'Sarees',
    'gradient': [Color(0xFFB51D37), Color(0xFF6B0F22)],
    'image': 'assets/images/banner_orig_sarees.jpg',
    'layout': 'sareeEditorial',
  },
  {
    'title': 'Bridal Saree Edit',
    'subtitle': '20% Off Handwoven Silks',
    'offerBadge': 'FESTIVE 20% OFF',
    'tag': 'BRIDAL SILKS',
    'category': 'Sarees',
    'gradient': [Color(0xFF5D2618), Color(0xFF2D120B)],
    'image': 'assets/images/banner_orig_bridal_duo.jpg',
    'layout': 'rightAlignedMahogany',
  },
  {
    'title': 'Festive Lehengas',
    'subtitle': 'Extra 15% Off on Bridal',
    'offerBadge': 'UP TO 30% OFF',
    'tag': 'LEHENGAS',
    'category': 'Lehengas',
    'gradient': [Color(0xFFFF3D54), Color(0xFFFF8F1F)],
    'image': 'assets/images/banner_lehengas.jpg',
    'layout': 'popOut',
  },
  {
    'title': 'Dress With Intention',
    'subtitle': 'Curated Suits & Smart Formals',
    'offerBadge': 'CURATED â€¢ 30% OFF',
    'tag': 'STYLE EDIT',
    'category': 'Suits',
    'gradient': [Color(0xFF3E2216), Color(0xFF1A0D08)],
    'image': 'assets/images/banner_orig_espresso_curator.jpg',
    'layout': 'espressoCurator',
  },
  {
    'title': 'Elegant Tailoring',
    'subtitle': 'Blazers, Silks & Chic Separates',
    'offerBadge': 'NEW EDIT â€¢ 25% OFF',
    'tag': 'ELEGANT',
    'category': 'Suits',
    'gradient': [Color(0xFF6B1426), Color(0xFF3B0914)],
    'image': 'assets/images/banner_orig_elegant_blazer.jpg',
    'layout': 'alabasterEditorial',
  },
  {
    'title': "Men's Ethnic",
    'subtitle': '20% Off Silk Kurtas & Sets',
    'offerBadge': 'FESTIVE 20% OFF',
    'tag': 'ETHNIC',
    'category': "Men's Ethnic",
    'gradient': [Color(0xFF0A6662), Color(0xFF063438)],
    'image': 'assets/images/banner_mens_ethnic.jpg',
    'layout': 'diagonal',
  },
  {
    'title': 'Formal Footwear',
    'subtitle': 'Up to 35% Off Leather Shoes',
    'offerBadge': 'SAVE 35% OFF',
    'tag': 'FOOTWEAR',
    'category': 'Footwear',
    'gradient': [Color(0xFF8E5222), Color(0xFF47250D)],
    'image': 'assets/images/banner_orig_formal_shoes.jpg',
    'layout': 'rightAlignedStudio',
  },
  {
    'title': 'Sneaker Drop',
    'subtitle': 'Flash Sale up to 50% Off',
    'offerBadge': 'FLASH 50% OFF',
    'tag': 'SNEAKERS',
    'category': 'Footwear',
    'gradient': [Color(0xFF1953C7), Color(0xFF09225C)],
    'image': 'assets/images/banner_orig_sneakers.jpg',
    'layout': 'cobaltSunburst',
  },
  {
    'title': 'High-Top Street',
    'subtitle': '25% Off Limited Edition',
    'offerBadge': 'NEW ARRIVAL 25%',
    'tag': 'STREETWEAR',
    'category': 'Footwear',
    'gradient': [Color(0xFFE65100), Color(0xFF1C1C1E)],
    'image': 'assets/images/banner_orig_hightop_orange.jpg',
    'layout': 'charcoalFlame',
  },
  {
    'title': 'Kids Casuals',
    'subtitle': 'Buy 2 Get 30% Off Styles',
    'offerBadge': 'FLAT 30% OFF',
    'tag': "KIDS' WEAR",
    'category': "Kids' Wear",
    'gradient': [Color(0xFF1B86D6), Color(0xFF0B488C)],
    'image': 'assets/images/banner_orig_kids_casual.jpg',
    'layout': 'skyEditorial',
  },
  {
    'title': 'Juniors Fashion',
    'subtitle': 'Stylish Denim & Dresses',
    'offerBadge': 'JUNIORS 30% OFF',
    'tag': 'JUNIOR EDIT',
    'category': "Kids' Wear",
    'gradient': [Color(0xFFD81B60), Color(0xFF880E4F)],
    'image': 'assets/images/banner_orig_juniors_pink.jpg',
    'layout': 'splitPinkLeft',
  },
  {
    'title': 'Kids Festive',
    'subtitle': '25% Off Pattu & Kurta Sets',
    'offerBadge': 'SPECIAL 25% OFF',
    'tag': "KIDS' ETHNIC",
    'category': "Kids' Wear",
    'gradient': [Color(0xFFC92848), Color(0xFF6B0F26)],
    'image': 'assets/images/banner_orig_kids_ethnic.jpg',
    'layout': 'minimalBottom',
  },
  {
    'title': 'Kids Footwear',
    'subtitle': 'Flat 40% Off Sandals & Shoes',
    'offerBadge': 'FLAT 40% OFF',
    'tag': 'JUNIORS',
    'category': 'Footwear',
    'gradient': [Color(0xFFD81B60), Color(0xFFFF7043)],
    'image': 'assets/images/banner_orig_kids_footwear.jpg',
    'layout': 'topLeftPastel',
  },
  {
    'title': 'Kids Moccasins',
    'subtitle': '30% Off Soft Suede Loafers',
    'offerBadge': 'COZY 30% OFF',
    'tag': 'JUNIOR SHOES',
    'category': 'Footwear',
    'gradient': [Color(0xFF1E3A5F), Color(0xFF8C5A3C)],
    'image': 'assets/images/banner_orig_kids_moccasins.jpg',
    'layout': 'topLeftLinen',
  },
];

const List<Review> sampleReviews = [
  Review(
    id: 'r1',
    userName: 'Priya M.',
    userAvatar: 'P',
    rating: 5,
    comment:
        'Absolutely love these! Super comfortable and stylish. Got compliments all day. Sizing is true to size.',
    date: null,
    size: 'IND 7',
    verified: true,
  ),
  Review(
    id: 'r2',
    userName: 'Rahul K.',
    userAvatar: 'R',
    rating: 4,
    comment:
        'Great quality for the price. Delivery was quick and packaging was excellent. Slightly stiff at first but broke in nicely.',
    date: null,
    size: 'IND 9',
    verified: true,
  ),
  Review(
    id: 'r3',
    userName: 'Sneha T.',
    userAvatar: 'S',
    rating: 5,
    comment: 'Perfect fit! Exactly as described. Will definitely buy again.',
    date: null,
    verified: false,
  ),
];
