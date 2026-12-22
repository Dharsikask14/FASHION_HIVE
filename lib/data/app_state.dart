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
  // ── Firebase instances ────────────────────────────────────────────────────
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // ── Auth state ────────────────────────────────────────────────────────────
  static const String adminEmail = 'skdharshu79@gmail.com';

  User? _firebaseUser;
  bool _isAdmin = false;
  String _userName = '';
  String _userEmail = '';
  String _userPhone = '';
  String _userDob = '';
  String _userGender = '';
  String _profileImage = '';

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

  // ── Database Sync State ───────────────────────────────────────────────────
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
  bool _didSeedProducts = false;
  bool _hasInitialProductsSync = false;
  bool _hasInitialNotificationsSync = false;
  final Map<String, Product> _lastSyncedProducts = {};
  final Set<String> _locallyMutatedProductIds = {};

  // ── Registered Users (Admin Directory) ────────────────────────────────────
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

  // ── Real-Time Notifications & Preferences ─────────────────────────────────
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
  List<Product> get products {
    if (_hasInitialProductsSync) return _products;
    if (_productsLoadError) return sampleProducts;
    return const [];
  }

  bool _productsLoadError = false;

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
    _addresses.clear();
    _wishlistIds.clear();
    _wishlistSizes.clear();
    _readNotificationIds.clear();
    _localEventNotifications.clear();
    _notifyOffers = true;
    _notifyWishlist = true;
    _notifyNewCollections = true;
  }

  // ── Real-Time Sync of Products from Firestore ───────────────────────────
  Future<void> _fetchProducts() async {
    _isLoadingProducts = true;
    _productsLoadError = false;
    notifyListeners();
    await _productsSub?.cancel();
    _productsSub = _db.collection('products').snapshots().listen(
      (snapshot) async {
        final incoming = snapshot.docs
            .map((doc) => Product.fromMap(doc.data(), doc.id))
            .toList();

        if (incoming.isEmpty && !_didSeedProducts && !_hasInitialProductsSync) {
          _didSeedProducts = true;
          try {
            for (var product in sampleProducts) {
              await _db
                  .collection('products')
                  .doc(product.id)
                  .set(product.toMap());
            }
          } catch (e) {
            debugPrint('Error seeding products: $e');
            _hasInitialProductsSync = true;
            _products = [];
            _isLoadingProducts = false;
            notifyListeners();
          }
          return;
        }

        if (_hasInitialProductsSync) {
          _handleLiveProductChanges(snapshot.docChanges, incoming);
        } else {
          _lastSyncedProducts
            ..clear()
            ..addEntries(incoming.map((p) => MapEntry(p.id, p)));
          _hasInitialProductsSync = true;
        }
        _products = incoming;
        _productsLoadError = false;
        _isLoadingProducts = false;
        notifyListeners();
      },
      onError: (Object e) {
        debugPrint('Error listening to products stream: $e');
        _productsLoadError = true;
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
          body: 'Fresh in ${updated.category} at ₹${updated.price.toInt()}.',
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
                'Dropped from ₹${prev.price.toInt()} to ₹${updated.price.toInt()}${pct > 0 ? ' ($pct% off)' : ''}.',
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

  // ── Admin Users Directory Sync ────────────────────────────────────────────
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

  // ── Seed Dummy Data into Firestore (Run Once) ─────────────────────────────
  Future<void> seedSampleProducts() async {
    if (_products.isNotEmpty) return; // Prevent duplicate uploads if already fetched
    for (var product in sampleProducts) {
      await _db.collection('products').doc(product.id).set(product.toMap());
    }
    await _fetchProducts(); // refresh
  }

  // ── Sign Up ───────────────────────────────────────────────────────────────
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
    _userName = 'Store Admin';
    _userEmail = (user.email ?? '').trim().toLowerCase();
    _startAdminUsersListener();
    fetchAdminUsers();
    _loadLocalReadNotificationIds();
    await _loadAdminReadNotificationIds();
    notifyListeners();
  }

  // ── Login ─────────────────────────────────────────────────────────────────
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

  // ── Logout ────────────────────────────────────────────────────────────────
  Future<void> logout() async {
    _isAdmin = false;
    await _usersSub?.cancel();
    _usersSub = null;
    await _auth.signOut();
    notifyListeners();
  }

  // ── Delete Account ────────────────────────────────────────────────────────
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

  // ── Update profile extras (DOB, gender, phone) to Firestore ──────────────
  Future<String?> updateProfile({
    String? name,
    String? phone,
    String? dob,
    String? gender,
  }) async {
    if (_firebaseUser == null) return 'Not logged in';
    if (phone != null && phone.trim().isNotEmpty) {
      final err = PhoneUtils.validateTenDigit(phone);
      if (err != null) return err;
    }
    try {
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

  // ── Upload Profile Image ──────────────────────────────────────────────────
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
        await _db
            .collection('users')
            .doc(_firebaseUser!.uid)
            .set({'profileImage': base64String}, SetOptions(merge: true));
      }
      return null;
    } catch (e) {
      debugPrint('Image logic failed: $e');
      return 'Failed to save profile picture: $e';
    }
  }

  // ── Real-Time Notifications & Preferences ────────────────────────────────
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

  // ── Wishlist ──────────────────────────────────────────────────────────────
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

  // ── Addresses ─────────────────────────────────────────────────────────────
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

  // ── Admin Catalog & Banner Management ─────────────────────────────────────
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
      title: '🔥 $title ($offerBadge)',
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

  void _ensureMutableCatalog() {
    if (_products.isEmpty) {
      _products = List<Product>.from(sampleProducts);
    }
  }

  Future<void> addProduct(Product product) async {
    if (!_isAdmin) {
      debugPrint('Blocked addProduct: admin access required');
      return;
    }
    _ensureMutableCatalog();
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
      body: 'Just added in ${product.category} at ₹${product.price.toInt()}.',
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
    _ensureMutableCatalog();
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
            'Now ₹${price.toInt()} (was ₹${current.price.toInt()}${dropPct > 0 ? ', $dropPct% off' : ''}).',
        badge: dropPct > 0 ? '$dropPct% OFF' : 'PRICE DROP',
        kind: StoreNotificationKind.offer,
        product: updated,
      );
    }
  }

  Future<void> updateProductStock(String productId, int stock) async {
    if (!_isAdmin) return;
    _ensureMutableCatalog();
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
        body: 'Only $clamped left in stock — grab yours before it sells out!',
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
    _ensureMutableCatalog();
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
    _ensureMutableCatalog();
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
    _ensureMutableCatalog();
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
            'Now ₹${price.toInt()} (was ₹${current.price.toInt()}${dropPct > 0 ? ', $dropPct% off' : ''}).',
        badge: dropPct > 0 ? '$dropPct% OFF' : 'PRICE DROP',
        kind: StoreNotificationKind.offer,
        product: updated,
      );
    }
  }

  Future<void> deleteProduct(String productId) async {
    if (!_isAdmin) return;
    _ensureMutableCatalog();
    _products.removeWhere((p) => p.id == productId);
    _wishlistIds.remove(productId);
    notifyListeners();
    try {
      await _db.collection('products').doc(productId).delete();
    } catch (e) {
      debugPrint('deleteProduct Firestore sync skipped/failed: $e');
    }
  }

  // ── Dynamic Product Categories (Firestore: banners/store_categories_config) ─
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

  // ── Store About Page Content (Firestore: banners/store_about) ─────────────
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

  // ── Search ────────────────────────────────────────────────────────────────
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

// ── Sample Data ──────────────────────────────────────────────────────────────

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
    'offerBadge': 'CURATED • 30% OFF',
    'tag': 'STYLE EDIT',
    'category': 'Suits',
    'gradient': [Color(0xFF3E2216), Color(0xFF1A0D08)],
    'image': 'assets/images/banner_orig_espresso_curator.jpg',
    'layout': 'espressoCurator',
  },
  {
    'title': 'Elegant Tailoring',
    'subtitle': 'Blazers, Silks & Chic Separates',
    'offerBadge': 'NEW EDIT • 25% OFF',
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

const List<Product> sampleProducts = [
  // ── Sarees ────────────────────────────────────────────────────────────────
  Product(
    id: 'p001',
    name: 'Kanjivaram Silk Saree',
    brand: 'Siva Silks',
    category: 'Sarees',
    price: 12999,
    originalPrice: 18000,
    imageUrl:
        'assets/images/saree_01.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1583391733956-3750e0ff4e8b?w=600',
      'https://images.unsplash.com/photo-1617627143750-d86bc21e42bb?w=600'
    ],
    description:
        'Exquisite handwoven Kanjivaram pure silk saree with zari border. A bridal masterpiece celebrating centuries of Tamil weaving tradition.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Red/Gold', 'Blue/Silver', 'Green/Gold', 'Pink/Gold'],
    rating: 4.9,
    reviewCount: 312,
    isFeatured: true,
    tags: ['bridal', 'silk', 'kanjivaram', 'traditional'],
  ),
  Product(
    id: 'p002',
    name: 'Banarasi Georgette Saree',
    brand: 'Siva Silks',
    category: 'Sarees',
    price: 7499,
    imageUrl:
        'assets/images/saree_02.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1617627143750-d86bc21e42bb?w=600',
      'https://images.unsplash.com/photo-1600091166971-7f9faad6c2d2?w=600'
    ],
    description:
        'Lightweight Banarasi georgette saree with intricate floral motifs and gold zari work. Perfect for festive occasions.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Pink', 'Purple', 'Teal', 'Maroon'],
    rating: 4.7,
    reviewCount: 189,
    isNew: true,
    tags: ['banarasi', 'georgette', 'festive'],
  ),
  Product(
    id: 'p003',
    name: 'Chettinad Cotton Saree',
    brand: 'Siva Silks',
    category: 'Sarees',
    price: 2999,
    originalPrice: 3999,
    imageUrl:
        'assets/images/saree_03.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1600091166971-7f9faad6c2d2?w=600',
      'https://images.unsplash.com/photo-1631947430066-48c30d57b943?w=600'
    ],
    description:
        'Handwoven Chettinad cotton saree with traditional checks and temple border. Comfortable daily wear with a heritage touch.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['White/Black', 'Cream/Red', 'Blue/White'],
    rating: 4.5,
    reviewCount: 234,
    tags: ['cotton', 'chettinad', 'daily wear'],
  ),
  Product(
    id: 'p004',
    name: 'Chiffon Printed Saree',
    brand: 'Siva Silks',
    category: 'Sarees',
    price: 1999,
    imageUrl:
        'assets/images/saree_04.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1631947430066-48c30d57b943?w=600',
      'https://images.unsplash.com/photo-1610030469983-98e550d6193c?w=600&q=80'
    ],
    description:
        'Lightweight chiffon saree with digital floral print and contrast border. Easy to drape, perfect for parties and office wear.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Blue Floral', 'Pink Floral', 'Orange Floral', 'Purple'],
    rating: 4.5,
    reviewCount: 167,
    isNew: true,
    tags: ['chiffon', 'printed', 'party', 'office'],
  ),
  // ── Lehengas ──────────────────────────────────────────────────────────────
  Product(
    id: 'p005',
    name: 'Bridal Lehenga Choli',
    brand: 'Siva Silks',
    category: 'Lehengas',
    price: 24999,
    originalPrice: 35000,
    imageUrl:
        'assets/images/lehenga_01.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1614676471928-2ed0ad1061a4?w=600',
      'https://images.unsplash.com/photo-1588359348347-9bc6cbbb689e?w=600'
    ],
    description:
        'Stunning bridal lehenga in heavy embroidered silk with mirror work. Comes with matching blouse and dupatta. Every bride\'s dream.',
    sizes: ['S', 'M', 'L', 'XL', 'Custom'],
    colors: ['Red/Gold', 'Peach/Gold', 'Pink/Silver'],
    rating: 4.9,
    reviewCount: 87,
    isFeatured: true,
    tags: ['bridal', 'lehenga', 'wedding', 'embroidered'],
  ),
  Product(
    id: 'p006',
    name: 'Floral Printed Lehenga',
    brand: 'Siva Silks',
    category: 'Lehengas',
    price: 8999,
    imageUrl:
        'assets/images/lehenga_02.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1588359348347-9bc6cbbb689e?w=600',
      'https://images.unsplash.com/photo-1564501049412-61c2a3083791?w=600'
    ],
    description:
        'Flirty floral-print lehenga in lightweight crepe. Perfect for sangeet, mehndi, or festive celebrations.',
    sizes: ['XS', 'S', 'M', 'L', 'XL'],
    colors: ['Pastel Pink', 'Sky Blue', 'Mint Green'],
    rating: 4.6,
    reviewCount: 143,
    isNew: true,
    tags: ['floral', 'sangeet', 'festive'],
  ),
  // ── Suits ─────────────────────────────────────────────────────────────────
  Product(
    id: 'p007',
    name: 'Anarkali Suit Set',
    brand: 'Siva Silks',
    category: 'Suits',
    price: 5499,
    originalPrice: 7500,
    imageUrl:
        'assets/images/suit_01.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1509631179647-0177331693ae?w=600',
      'https://images.unsplash.com/photo-1610030469983-98e550d6193c?w=600&h=800&fit=crop'
    ],
    description:
        'Floor-length Anarkali in georgette with detailed embroidery at neckline and hem. Includes churidar and printed dupatta.',
    sizes: ['XS', 'S', 'M', 'L', 'XL', 'XXL'],
    colors: ['Navy Blue', 'Wine', 'Bottle Green', 'Black'],
    rating: 4.7,
    reviewCount: 198,
    isFeatured: true,
    tags: ['anarkali', 'suit', 'embroidered'],
  ),
  Product(
    id: 'p008',
    name: 'Patiala Salwar Suit',
    brand: 'Siva Silks',
    category: 'Suits',
    price: 3299,
    imageUrl:
        'assets/images/suit_02.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1610030469983-98e550d6193c?w=600&h=800&fit=crop',
      'https://images.unsplash.com/photo-1583391733956-3750e0ff4e8b?w=600&h=800'
    ],
    description:
        'Comfortable cotton Patiala suit with vibrant phulkari embroidery. Ideal for daily wear and casual gatherings.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Orange', 'Yellow', 'Pink', 'Green'],
    rating: 4.4,
    reviewCount: 156,
    tags: ['patiala', 'cotton', 'casual'],
  ),
  // ── Kurtis ────────────────────────────────────────────────────────────────
  Product(
    id: 'p009',
    name: 'Block Print Kurti',
    brand: 'Siva Silks',
    category: 'Kurtis',
    price: 1499,
    originalPrice: 1999,
    imageUrl: 'assets/images/kurti_01.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1614676471928-2ed0ad1061a4?w=600&h=750',
      'https://images.unsplash.com/photo-1602810316498-ab67cf68c8e1?w=600'
    ],
    description:
        'Handblock-printed A-line kurti in soft cotton. Traditional Rajasthani prints in earthy tones. Pairs well with palazzo or jeans.',
    sizes: ['XS', 'S', 'M', 'L', 'XL', 'XXL'],
    colors: ['Indigo', 'Rust', 'Olive', 'Maroon'],
    rating: 4.5,
    reviewCount: 302,
    isNew: true,
    tags: ['kurti', 'block print', 'casual', 'cotton'],
  ),
  Product(
    id: 'p010',
    name: 'Chikankari Straight Kurti',
    brand: 'Siva Silks',
    category: 'Kurtis',
    price: 2199,
    imageUrl:
        'assets/images/kurti_02.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1602810316498-ab67cf68c8e1?w=600',
      'https://images.unsplash.com/photo-1559163499-413811fb2344?w=600&q=80'
    ],
    description:
        'Elegant straight-cut kurti with intricate chikankari embroidery in fine lucknowi cotton. A wardrobe essential.',
    sizes: ['XS', 'S', 'M', 'L', 'XL'],
    colors: ['White', 'Powder Blue', 'Mint', 'Peach'],
    rating: 4.6,
    reviewCount: 278,
    tags: ['chikankari', 'kurti', 'elegant'],
  ),
  // ── Men's Wear ────────────────────────────────────────────────────────────
  Product(
    id: 'p011',
    name: 'Silk Dhoti Set',
    brand: 'Siva Silks',
    category: "Men's Ethnic",
    price: 3999,
    originalPrice: 5499,
    imageUrl:
        'assets/images/ethnic_01.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1558618666-fcd25c85cd64?w=600',
      'https://images.unsplash.com/photo-1506794778202-cad84cf45f1d?w=600'
    ],
    description:
        'Premium pure silk dhoti with matching angavastram. Perfect for temple visits, weddings, and traditional functions.',
    sizes: ['S', 'M', 'L', 'XL', 'XXL'],
    colors: ['Cream/Gold', 'White/Silver', 'Yellow/Gold'],
    rating: 4.8,
    reviewCount: 134,
    isFeatured: true,
    tags: ['dhoti', 'silk', 'traditional', 'men'],
  ),
  Product(
    id: 'p012',
    name: 'Nehru Jacket Kurta',
    brand: 'Siva Silks',
    category: "Men's Ethnic",
    price: 4599,
    originalPrice: 6000,
    imageUrl: 'assets/images/ethnic_02.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1506794778202-cad84cf45f1d?w=600',
      'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=600&q=80'
    ],
    description:
        'Stylish Nehru jacket paired with straight kurta in rich Dupion silk. A sophisticated look for festivities and weddings.',
    sizes: ['S', 'M', 'L', 'XL', 'XXL'],
    colors: ['Beige/Brown', 'Grey/White', 'Navy/Gold'],
    rating: 4.7,
    reviewCount: 89,
    isNew: true,
    tags: ['kurta', 'nehru jacket', 'men', 'festive'],
  ),
  // ── Footwear ──────────────────────────────────────────────────────────────
  Product(
    id: 'p013',
    name: 'Kolhapuri Leather Sandal',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 1899,
    originalPrice: 2499,
    imageUrl: 'assets/images/footwear_01.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1460353581641-37baddab0fa2?w=600',
      'https://images.unsplash.com/photo-1491553895911-0055eca6402d?w=600'
    ],
    description:
        'Handcrafted genuine leather Kolhapuri sandal with traditional T-strap design. Durable and stylish for daily wear.',
    sizes: ['IND 5', 'IND 6', 'IND 7', 'IND 8', 'IND 9', 'IND 10'],
    colors: ['Tan', 'Brown', 'Black'],
    rating: 4.6,
    reviewCount: 187,
    tags: ['kolhapuri', 'leather', 'handcrafted', 'sandal'],
  ),
  Product(
    id: 'p014',
    name: 'Sports Running Shoe',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 2999,
    imageUrl:
        'assets/images/footwear_02.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1491553895911-0055eca6402d?w=600',
      'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600&q=80'
    ],
    description:
        'Lightweight EVA sole running shoe with breathable mesh upper. Anti-skid grip and cushioned footbed for maximum comfort.',
    sizes: ['IND 6', 'IND 7', 'IND 8', 'IND 9', 'IND 10', 'IND 11'],
    colors: ['Black/White', 'Blue/White', 'Red/Black'],
    rating: 4.4,
    reviewCount: 263,
    isNew: true,
    tags: ['sports', 'running', 'shoe'],
  ),
  Product(
    id: 'p015',
    name: 'Formal Oxford Shoe',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 3499,
    imageUrl:
        'assets/images/footwear_03.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600&q=80',
      'https://images.unsplash.com/photo-1460353581641-37baddab0fa2?w=600&q=80'
    ],
    description:
        'Premium leather oxford with cushioned insole. Classic cap-toe design for office and formal events.',
    sizes: ['IND 6', 'IND 7', 'IND 8', 'IND 9', 'IND 10'],
    colors: ['Black', 'Dark Brown', 'Tan'],
    rating: 4.7,
    reviewCount: 145,
    isFeatured: true,
    tags: ['formal', 'oxford', 'leather', 'office'],
  ),
  // ── Kids ──────────────────────────────────────────────────────────────────
  Product(
    id: 'p020',
    name: "Girl's Pattu Pavadai",
    brand: 'Siva Silks',
    category: "Kids' Wear",
    price: 1999,
    originalPrice: 2799,
    imageUrl: 'https://images.unsplash.com/photo-1543269664-76bc3997d9ea?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1596755094514-f87e34085b2c?w=600'
    ],
    description:
        'Traditional Kanjivaram silk Pattu Pavadai for girls. Comes with matching blouse. Ideal for temple visits and festivals.',
    sizes: ['1-2Y', '2-3Y', '3-4Y', '4-5Y', '5-6Y', '6-8Y'],
    colors: ['Red/Gold', 'Green/Gold', 'Pink/Silver'],
    rating: 4.9,
    reviewCount: 89,
    tags: ['kids', 'pavadai', 'silk', 'traditional'],
  ),
  Product(
    id: 'p021',
    name: "Boy's Dhoti Kurta",
    brand: 'Siva Silks',
    category: "Kids' Wear",
    price: 1499,
    imageUrl: 'https://images.unsplash.com/photo-1519278409-1f56fdda7fe5?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1543269664-76bc3997d9ea?w=600'
    ],
    description:
        'Adorable cotton dhoti kurta set for boys. Complete with accessories. Perfect for Puja, Diwali and festive occasions.',
    sizes: ['1-2Y', '2-3Y', '3-4Y', '4-5Y', '5-6Y', '6-8Y'],
    colors: ['White/Gold', 'Cream/Red', 'Yellow/Green'],
    rating: 4.7,
    reviewCount: 134,
    isNew: true,
    tags: ['kids', 'dhoti', 'kurta', 'boys'],
  ),
  Product(
    id: 'p024',
    name: 'Zari Blouse Piece',
    brand: 'Siva Silks',
    category: 'Sarees',
    price: 1499,
    originalPrice: 2000,
    imageUrl:
        'assets/images/saree_05.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1610030469983-98e550d6193c?w=600&q=80',
      'https://images.unsplash.com/photo-1583391733956-3750e0ff4e8b?w=600&q=80'
    ],
    description:
        'Ready-to-stitch silk blouse piece with heavy zari border. Sold separately to match your favourite saree.',
    sizes: ['0.8 meter', '1 meter'],
    colors: ['Gold', 'Silver', 'Copper'],
    rating: 4.4,
    reviewCount: 203,
    tags: ['blouse', 'zari', 'silk'],
  ),
  Product(
    id: 'p025',
    name: 'Bandhani Tie-Dye Saree',
    brand: 'Siva Silks',
    category: 'Sarees',
    price: 4499,
    imageUrl:
        'assets/images/saree_06.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1583391733956-3750e0ff4e8b?w=600&q=80',
      'https://images.unsplash.com/photo-1617627143750-d86bc21e42bb?w=600&q=80'
    ],
    description:
        'Authentic Gujarati Bandhani tie-dye saree in vibrant colors. Each piece is unique, handcrafted by skilled artisans of Kutch.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Red/Yellow', 'Green/Yellow', 'Blue/White', 'Pink/Orange'],
    rating: 4.8,
    reviewCount: 145,
    isNew: true,
    tags: ['bandhani', 'tie-dye', 'gujarati', 'artisan'],
  ),
  Product(
    id: 'p026',
    name: 'Mysore Silk Saree',
    brand: 'Siva Silks',
    category: 'Sarees',
    price: 8999,
    originalPrice: 12000,
    imageUrl:
        'assets/images/saree_07.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1617627143750-d86bc21e42bb?w=600&q=80',
      'https://images.unsplash.com/photo-1600091166971-7f9faad6c2d2?w=600&q=80'
    ],
    description:
        'Premium quality Mysore Silk Saree from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.8,
    reviewCount: 201,
    isFeatured: true,
    tags: ['silk', 'mysore', 'bridal'],
  ),
  Product(
    id: 'p027',
    name: 'Pochampally Ikat Saree',
    brand: 'Siva Silks',
    category: 'Sarees',
    price: 5499,
    imageUrl:
        'assets/images/saree_08.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1600091166971-7f9faad6c2d2?w=600&q=80',
      'https://images.unsplash.com/photo-1631947430066-48c30d57b943?w=600&q=80'
    ],
    description:
        'Premium quality Pochampally Ikat Saree from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 178,
    isNew: true,
    tags: ['ikat', 'pochampally'],
  ),
  Product(
    id: 'p028',
    name: 'Linen Handloom Saree',
    brand: 'Siva Silks',
    category: 'Sarees',
    price: 3499,
    originalPrice: 4500,
    imageUrl:
        'assets/images/saree_09.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1631947430066-48c30d57b943?w=600&q=80',
      'https://images.unsplash.com/photo-1610030469983-98e550d6193c?w=600'
    ],
    description:
        'Premium quality Linen Handloom Saree from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 143,
    tags: ['linen', 'handloom'],
  ),
  Product(
    id: 'p029',
    name: 'Organza Silk Saree',
    brand: 'Siva Silks',
    category: 'Sarees',
    price: 6999,
    imageUrl:
        'assets/images/saree_10.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1610030469983-98e550d6193c?w=600',
      'https://images.unsplash.com/photo-1583391733956-3750e0ff4e8b?w=600'
    ],
    description:
        'Premium quality Organza Silk Saree from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 234,
    isFeatured: true,
    tags: ['organza', 'festive'],
  ),
  Product(
    id: 'p030',
    name: 'Dhakai Jamdani Saree',
    brand: 'Siva Silks',
    category: 'Sarees',
    price: 9999,
    originalPrice: 14000,
    imageUrl:
        'assets/images/saree_11.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1583391733956-3750e0ff4e8b?w=600',
      'https://images.unsplash.com/photo-1617627143750-d86bc21e42bb?w=600'
    ],
    description:
        'Premium quality Dhakai Jamdani Saree from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.9,
    reviewCount: 89,
    isFeatured: true,
    tags: ['jamdani', 'traditional'],
  ),
  Product(
    id: 'p031',
    name: 'Kalamkari Cotton Saree',
    brand: 'Siva Silks',
    category: 'Sarees',
    price: 2499,
    imageUrl:
        'assets/images/saree_12.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1617627143750-d86bc21e42bb?w=600',
      'https://images.unsplash.com/photo-1600091166971-7f9faad6c2d2?w=600'
    ],
    description:
        'Premium quality Kalamkari Cotton Saree from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 312,
    isNew: true,
    tags: ['kalamkari', 'cotton'],
  ),
  Product(
    id: 'p032',
    name: 'Sambalpuri Ikat Saree',
    brand: 'Siva Silks',
    category: 'Sarees',
    price: 7499,
    originalPrice: 10000,
    imageUrl:
        'assets/images/saree_13.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1600091166971-7f9faad6c2d2?w=600',
      'https://images.unsplash.com/photo-1631947430066-48c30d57b943?w=600'
    ],
    description:
        'Premium quality Sambalpuri Ikat Saree from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 156,
    tags: ['sambalpuri', 'ikat'],
  ),
  Product(
    id: 'p033',
    name: 'Patola Silk Saree',
    brand: 'Siva Silks',
    category: 'Sarees',
    price: 15999,
    imageUrl:
        'assets/images/saree_14.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1631947430066-48c30d57b943?w=600',
      'https://images.unsplash.com/photo-1610030469983-98e550d6193c?w=600&q=80'
    ],
    description:
        'Premium quality Patola Silk Saree from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.9,
    reviewCount: 67,
    isFeatured: true,
    tags: ['patola', 'silk', 'bridal'],
  ),
  Product(
    id: 'p034',
    name: 'Chanderi Silk Saree',
    brand: 'Siva Silks',
    category: 'Sarees',
    price: 4999,
    originalPrice: 6800,
    imageUrl:
        'assets/images/saree_15.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1610030469983-98e550d6193c?w=600&q=80',
      'https://images.unsplash.com/photo-1583391733956-3750e0ff4e8b?w=600&q=80'
    ],
    description:
        'Premium quality Chanderi Silk Saree from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 189,
    isNew: true,
    tags: ['chanderi', 'silk'],
  ),
  Product(
    id: 'p035',
    name: 'Net Embroidered Saree',
    brand: 'Siva Silks',
    category: 'Sarees',
    price: 3999,
    imageUrl:
        'assets/images/saree_16.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1583391733956-3750e0ff4e8b?w=600&q=80',
      'https://images.unsplash.com/photo-1617627143750-d86bc21e42bb?w=600&q=80'
    ],
    description:
        'Premium quality Net Embroidered Saree from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 223,
    tags: ['net', 'embroidered', 'party'],
  ),
  Product(
    id: 'p036',
    name: 'Cotton Tant Saree',
    brand: 'Siva Silks',
    category: 'Sarees',
    price: 1799,
    originalPrice: 2400,
    imageUrl:
        'assets/images/saree_17.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1617627143750-d86bc21e42bb?w=600&q=80',
      'https://images.unsplash.com/photo-1600091166971-7f9faad6c2d2?w=600&q=80'
    ],
    description:
        'Premium quality Cotton Tant Saree from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.3,
    reviewCount: 267,
    isNew: true,
    tags: ['tant', 'cotton', 'bengal'],
  ),
  Product(
    id: 'p037',
    name: 'Kanchi Pattu Saree',
    brand: 'Siva Silks',
    category: 'Sarees',
    price: 11999,
    imageUrl:
        'assets/images/saree_18.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1600091166971-7f9faad6c2d2?w=600&q=80',
      'https://images.unsplash.com/photo-1631947430066-48c30d57b943?w=600&q=80'
    ],
    description:
        'Premium quality Kanchi Pattu Saree from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.8,
    reviewCount: 134,
    isFeatured: true,
    tags: ['kanchi', 'silk', 'bridal'],
  ),
  Product(
    id: 'p038',
    name: 'Uppada Silk Saree',
    brand: 'Siva Silks',
    category: 'Sarees',
    price: 9499,
    originalPrice: 13000,
    imageUrl:
        'assets/images/saree_19.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1631947430066-48c30d57b943?w=600&q=80',
      'https://images.unsplash.com/photo-1610030469983-98e550d6193c?w=600'
    ],
    description:
        'Premium quality Uppada Silk Saree from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 98,
    tags: ['uppada', 'silk'],
  ),
  Product(
    id: 'p039',
    name: 'Phulkari Silk Saree',
    brand: 'Siva Silks',
    category: 'Sarees',
    price: 6499,
    imageUrl:
        'assets/images/saree_20.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1610030469983-98e550d6193c?w=600',
      'https://images.unsplash.com/photo-1583391733956-3750e0ff4e8b?w=600'
    ],
    description:
        'Premium quality Phulkari Silk Saree from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 145,
    isNew: true,
    tags: ['phulkari', 'silk', 'festive'],
  ),
  Product(
    id: 'p040',
    name: 'Tant Cotton Saree',
    brand: 'Siva Silks',
    category: 'Sarees',
    price: 1299,
    originalPrice: 1800,
    imageUrl:
        'assets/images/saree_21.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1583391733956-3750e0ff4e8b?w=600',
      'https://images.unsplash.com/photo-1617627143750-d86bc21e42bb?w=600'
    ],
    description:
        'Premium quality Tant Cotton Saree from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.2,
    reviewCount: 345,
    tags: ['tant', 'cotton'],
  ),
  Product(
    id: 'p041',
    name: 'Designer Party Lehenga',
    brand: 'Siva Silks',
    category: 'Lehengas',
    price: 12999,
    originalPrice: 18000,
    imageUrl:
        'assets/images/lehenga_03.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1564501049412-61c2a3083791?w=600',
      'https://images.unsplash.com/photo-1591369822096-ffd140ec948f?w=600&q=80'
    ],
    description:
        'Premium quality Designer Party Lehenga from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 156,
    isFeatured: true,
    tags: ['designer', 'party'],
  ),
  Product(
    id: 'p042',
    name: 'Cotton Ghagra Choli',
    brand: 'Siva Silks',
    category: 'Lehengas',
    price: 4999,
    imageUrl:
        'assets/images/lehenga_04.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1591369822096-ffd140ec948f?w=600&q=80',
      'https://images.unsplash.com/photo-1614676471928-2ed0ad1061a4?w=600&q=80'
    ],
    description:
        'Premium quality Cotton Ghagra Choli from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 198,
    isNew: true,
    tags: ['cotton', 'casual'],
  ),
  Product(
    id: 'p043',
    name: 'Silk Sharara Set',
    brand: 'Siva Silks',
    category: 'Lehengas',
    price: 8999,
    originalPrice: 12500,
    imageUrl:
        'assets/images/lehenga_05.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1614676471928-2ed0ad1061a4?w=600&q=80',
      'https://images.unsplash.com/photo-1588359348347-9bc6cbbb689e?w=600&q=80'
    ],
    description:
        'Premium quality Silk Sharara Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.8,
    reviewCount: 112,
    isFeatured: true,
    tags: ['sharara', 'silk', 'festive'],
  ),
  Product(
    id: 'p044',
    name: 'Navratri Chaniya Choli',
    brand: 'Siva Silks',
    category: 'Lehengas',
    price: 3999,
    imageUrl:
        'assets/images/lehenga_06.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1588359348347-9bc6cbbb689e?w=600&q=80',
      'https://images.unsplash.com/photo-1564501049412-61c2a3083791?w=600&q=80'
    ],
    description:
        'Premium quality Navratri Chaniya Choli from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 234,
    isNew: true,
    tags: ['navratri', 'chaniya'],
  ),
  Product(
    id: 'p045',
    name: 'Embroidered Net Lehenga',
    brand: 'Siva Silks',
    category: 'Lehengas',
    price: 14999,
    originalPrice: 21000,
    imageUrl:
        'assets/images/lehenga_07.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1564501049412-61c2a3083791?w=600&q=80',
      'https://images.unsplash.com/photo-1591369822096-ffd140ec948f?w=600&fit=crop'
    ],
    description:
        'Premium quality Embroidered Net Lehenga from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.9,
    reviewCount: 78,
    isFeatured: true,
    tags: ['net', 'embroidered', 'bridal'],
  ),
  Product(
    id: 'p046',
    name: 'Indo-Western Lehenga',
    brand: 'Siva Silks',
    category: 'Lehengas',
    price: 9499,
    imageUrl:
        'assets/images/lehenga_08.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1591369822096-ffd140ec948f?w=600&fit=crop',
      'https://images.unsplash.com/photo-1614676471928-2ed0ad1061a4?w=600&fit=crop'
    ],
    description:
        'Premium quality Indo-Western Lehenga from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 143,
    tags: ['indo-western', 'fusion'],
  ),
  Product(
    id: 'p047',
    name: 'Kids Lehenga Choli',
    brand: 'Siva Silks',
    category: 'Lehengas',
    price: 2499,
    originalPrice: 3500,
    imageUrl:
        'assets/images/lehenga_09.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1614676471928-2ed0ad1061a4?w=600&fit=crop',
      'https://images.unsplash.com/photo-1591369822096-ffd140ec948f?w=600'
    ],
    description:
        'Premium quality Kids Lehenga Choli from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 189,
    isNew: true,
    tags: ['kids', 'festive'],
  ),
  Product(
    id: 'p048',
    name: 'Velvet Bridal Lehenga',
    brand: 'Siva Silks',
    category: 'Lehengas',
    price: 29999,
    imageUrl:
        'assets/images/lehenga_10.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1591369822096-ffd140ec948f?w=600',
      'https://images.unsplash.com/photo-1614676471928-2ed0ad1061a4?w=600'
    ],
    description:
        'Premium quality Velvet Bridal Lehenga from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.9,
    reviewCount: 45,
    isFeatured: true,
    tags: ['velvet', 'bridal', 'luxury'],
  ),
  Product(
    id: 'p049',
    name: 'Patiala Lehenga Set',
    brand: 'Siva Silks',
    category: 'Lehengas',
    price: 5999,
    originalPrice: 8200,
    imageUrl:
        'assets/images/lehenga_11.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1614676471928-2ed0ad1061a4?w=600',
      'https://images.unsplash.com/photo-1588359348347-9bc6cbbb689e?w=600'
    ],
    description:
        'Premium quality Patiala Lehenga Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 167,
    tags: ['patiala', 'casual'],
  ),
  Product(
    id: 'p050',
    name: 'Mirror Work Lehenga',
    brand: 'Siva Silks',
    category: 'Lehengas',
    price: 11499,
    imageUrl:
        'assets/images/lehenga_12.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1588359348347-9bc6cbbb689e?w=600',
      'https://images.unsplash.com/photo-1564501049412-61c2a3083791?w=600'
    ],
    description:
        'Premium quality Mirror Work Lehenga from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 123,
    isFeatured: true,
    isNew: true,
    tags: ['mirror', 'festive'],
  ),
  Product(
    id: 'p051',
    name: 'Palazzo Set with Dupatta',
    brand: 'Siva Silks',
    category: 'Lehengas',
    price: 3499,
    originalPrice: 4800,
    imageUrl:
        'assets/images/lehenga_13.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1564501049412-61c2a3083791?w=600',
      'https://images.unsplash.com/photo-1591369822096-ffd140ec948f?w=600&q=80'
    ],
    description:
        'Premium quality Palazzo Set with Dupatta from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 276,
    isNew: true,
    tags: ['palazzo', 'casual'],
  ),
  Product(
    id: 'p052',
    name: 'Sharara Gharara Set',
    brand: 'Siva Silks',
    category: 'Lehengas',
    price: 7999,
    imageUrl:
        'assets/images/lehenga_14.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1591369822096-ffd140ec948f?w=600&q=80',
      'https://images.unsplash.com/photo-1614676471928-2ed0ad1061a4?w=600&q=80'
    ],
    description:
        'Premium quality Sharara Gharara Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 134,
    tags: ['gharara', 'festive'],
  ),
  Product(
    id: 'p053',
    name: 'Lehenga Saree Fusion',
    brand: 'Siva Silks',
    category: 'Lehengas',
    price: 8499,
    originalPrice: 11500,
    imageUrl:
        'assets/images/lehenga_15.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1614676471928-2ed0ad1061a4?w=600&q=80',
      'https://images.unsplash.com/photo-1588359348347-9bc6cbbb689e?w=600&q=80'
    ],
    description:
        'Premium quality Lehenga Saree Fusion from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 98,
    isFeatured: true,
    tags: ['fusion', 'modern'],
  ),
  Product(
    id: 'p054',
    name: 'Rajasthani Bandhej Lehenga',
    brand: 'Siva Silks',
    category: 'Lehengas',
    price: 6999,
    imageUrl:
        'assets/images/lehenga_16.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1588359348347-9bc6cbbb689e?w=600&q=80',
      'https://images.unsplash.com/photo-1564501049412-61c2a3083791?w=600&q=80'
    ],
    description:
        'Premium quality Rajasthani Bandhej Lehenga from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.8,
    reviewCount: 145,
    isNew: true,
    tags: ['bandhej', 'rajasthani'],
  ),
  Product(
    id: 'p055',
    name: 'Silk Kaftan Dress',
    brand: 'Siva Silks',
    category: 'Lehengas',
    price: 5499,
    originalPrice: 7500,
    imageUrl:
        'assets/images/lehenga_17.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1564501049412-61c2a3083791?w=600&q=80',
      'https://images.unsplash.com/photo-1591369822096-ffd140ec948f?w=600&fit=crop'
    ],
    description:
        'Premium quality Silk Kaftan Dress from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 178,
    tags: ['kaftan', 'silk'],
  ),
  Product(
    id: 'p056',
    name: 'Anarkali Floor Gown',
    brand: 'Siva Silks',
    category: 'Lehengas',
    price: 7499,
    imageUrl:
        'assets/images/lehenga_18.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1591369822096-ffd140ec948f?w=600&fit=crop',
      'https://images.unsplash.com/photo-1614676471928-2ed0ad1061a4?w=600&fit=crop'
    ],
    description:
        'Premium quality Anarkali Floor Gown from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 156,
    isFeatured: true,
    tags: ['anarkali', 'gown'],
  ),
  Product(
    id: 'p057',
    name: 'Half Saree Langa',
    brand: 'Siva Silks',
    category: 'Lehengas',
    price: 6499,
    originalPrice: 8800,
    imageUrl:
        'assets/images/lehenga_19.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1614676471928-2ed0ad1061a4?w=600&fit=crop',
      'https://images.unsplash.com/photo-1591369822096-ffd140ec948f?w=600'
    ],
    description:
        'Premium quality Half Saree Langa from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 112,
    isNew: true,
    tags: ['half-saree', 'langa'],
  ),
  Product(
    id: 'p058',
    name: 'Georgette Lehenga Set',
    brand: 'Siva Silks',
    category: 'Lehengas',
    price: 9999,
    imageUrl:
        'assets/images/lehenga_20.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1591369822096-ffd140ec948f?w=600',
      'https://images.unsplash.com/photo-1614676471928-2ed0ad1061a4?w=600'
    ],
    description:
        'Premium quality Georgette Lehenga Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.8,
    reviewCount: 89,
    isFeatured: true,
    tags: ['georgette', 'bridal'],
  ),
  Product(
    id: 'p059',
    name: 'Punjabi Salwar Kameez',
    brand: 'Siva Silks',
    category: 'Suits',
    price: 2999,
    originalPrice: 4200,
    imageUrl:
        'assets/images/suit_03.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1583391733956-3750e0ff4e8b?w=600&h=800',
      'https://images.unsplash.com/photo-1635805737707-575885ab0820?w=600&q=80'
    ],
    description:
        'Premium quality Punjabi Salwar Kameez from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 345,
    isNew: true,
    tags: ['punjabi', 'cotton'],
  ),
  Product(
    id: 'p060',
    name: 'Embroidered Georgette Suit',
    brand: 'Siva Silks',
    category: 'Suits',
    price: 6499,
    imageUrl:
        'assets/images/suit_04.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1635805737707-575885ab0820?w=600&q=80',
      'https://images.unsplash.com/photo-1509631179647-0177331693ae?w=600&q=80'
    ],
    description:
        'Premium quality Embroidered Georgette Suit from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 178,
    isFeatured: true,
    tags: ['georgette', 'embroidered'],
  ),
  Product(
    id: 'p061',
    name: 'Cotton Palazzo Set',
    brand: 'Siva Silks',
    category: 'Suits',
    price: 2499,
    originalPrice: 3400,
    imageUrl:
        'assets/images/suit_05.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1509631179647-0177331693ae?w=600&q=80',
      'https://images.unsplash.com/photo-1635805737707-575885ab0820?w=600&fit=crop'
    ],
    description:
        'Premium quality Cotton Palazzo Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.3,
    reviewCount: 234,
    isNew: true,
    tags: ['palazzo', 'cotton', 'casual'],
  ),
  Product(
    id: 'p062',
    name: 'Straight Cut Suit Set',
    brand: 'Siva Silks',
    category: 'Suits',
    price: 3999,
    imageUrl:
        'assets/images/suit_06.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1635805737707-575885ab0820?w=600&fit=crop',
      'https://images.unsplash.com/photo-1509631179647-0177331693ae?w=600&fit=crop'
    ],
    description:
        'Premium quality Straight Cut Suit Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 198,
    tags: ['straight cut', 'daily wear'],
  ),
  Product(
    id: 'p063',
    name: 'Kashmiri Embroidery Suit',
    brand: 'Siva Silks',
    category: 'Suits',
    price: 8999,
    originalPrice: 12500,
    imageUrl:
        'assets/images/suit_07.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1509631179647-0177331693ae?w=600&fit=crop',
      'https://images.unsplash.com/photo-1635805737707-575885ab0820?w=600&q=70'
    ],
    description:
        'Premium quality Kashmiri Embroidery Suit from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.8,
    reviewCount: 112,
    isFeatured: true,
    tags: ['kashmiri', 'embroidered'],
  ),
  Product(
    id: 'p064',
    name: 'Silk Suit with Dupatta',
    brand: 'Siva Silks',
    category: 'Suits',
    price: 5499,
    imageUrl:
        'assets/images/suit_08.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1635805737707-575885ab0820?w=600&q=70',
      'https://images.unsplash.com/photo-1509631179647-0177331693ae?w=600&q=70'
    ],
    description:
        'Premium quality Silk Suit with Dupatta from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 167,
    isNew: true,
    tags: ['silk', 'festive'],
  ),
  Product(
    id: 'p065',
    name: 'Printed Rayon Suit',
    brand: 'Siva Silks',
    category: 'Suits',
    price: 1999,
    originalPrice: 2800,
    imageUrl:
        'assets/images/suit_09.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1509631179647-0177331693ae?w=600&q=70',
      'https://images.unsplash.com/photo-1635805737707-575885ab0820?w=600'
    ],
    description:
        'Premium quality Printed Rayon Suit from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.3,
    reviewCount: 289,
    tags: ['rayon', 'printed', 'casual'],
  ),
  Product(
    id: 'p066',
    name: 'Designer Party Suit',
    brand: 'Siva Silks',
    category: 'Suits',
    price: 11999,
    imageUrl:
        'assets/images/suit_10.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1635805737707-575885ab0820?w=600',
      'https://images.unsplash.com/photo-1509631179647-0177331693ae?w=600'
    ],
    description:
        'Premium quality Designer Party Suit from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.8,
    reviewCount: 89,
    isFeatured: true,
    tags: ['designer', 'party'],
  ),
  Product(
    id: 'p067',
    name: 'Lucknowi Chikankari Suit',
    brand: 'Siva Silks',
    category: 'Suits',
    price: 7499,
    originalPrice: 10200,
    imageUrl:
        'assets/images/suit_11.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1509631179647-0177331693ae?w=600',
      'https://images.unsplash.com/photo-1610030469983-98e550d6193c?w=600&h=800&fit=crop'
    ],
    description:
        'Premium quality Lucknowi Chikankari Suit from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 145,
    isFeatured: true,
    isNew: true,
    tags: ['chikankari', 'lucknowi'],
  ),
  Product(
    id: 'p068',
    name: 'Linen Kurta Trouser Set',
    brand: 'Siva Silks',
    category: 'Suits',
    price: 3499,
    imageUrl:
        'assets/images/suit_12.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1610030469983-98e550d6193c?w=600&h=800&fit=crop',
      'https://images.unsplash.com/photo-1583391733956-3750e0ff4e8b?w=600&h=800'
    ],
    description:
        'Premium quality Linen Kurta Trouser Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 212,
    tags: ['linen', 'trouser'],
  ),
  Product(
    id: 'p069',
    name: 'Phulkari Suit Set',
    brand: 'Siva Silks',
    category: 'Suits',
    price: 5999,
    originalPrice: 8200,
    imageUrl:
        'assets/images/suit_13.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1583391733956-3750e0ff4e8b?w=600&h=800',
      'https://images.unsplash.com/photo-1635805737707-575885ab0820?w=600&q=80'
    ],
    description:
        'Premium quality Phulkari Suit Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 156,
    isNew: true,
    tags: ['phulkari', 'punjabi'],
  ),
  Product(
    id: 'p070',
    name: 'Bandhani Suit Piece',
    brand: 'Siva Silks',
    category: 'Suits',
    price: 4499,
    imageUrl:
        'assets/images/suit_14.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1635805737707-575885ab0820?w=600&q=80',
      'https://images.unsplash.com/photo-1509631179647-0177331693ae?w=600&q=80'
    ],
    description:
        'Premium quality Bandhani Suit Piece from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 178,
    tags: ['bandhani', 'festive'],
  ),
  Product(
    id: 'p071',
    name: 'Heavy Bridal Suit',
    brand: 'Siva Silks',
    category: 'Suits',
    price: 17999,
    originalPrice: 25000,
    imageUrl:
        'assets/images/suit_15.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1509631179647-0177331693ae?w=600&q=80',
      'https://images.unsplash.com/photo-1635805737707-575885ab0820?w=600&fit=crop'
    ],
    description:
        'Premium quality Heavy Bridal Suit from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.9,
    reviewCount: 67,
    isFeatured: true,
    tags: ['bridal', 'silk', 'luxury'],
  ),
  Product(
    id: 'p072',
    name: 'Casual Kurti Palazzo',
    brand: 'Siva Silks',
    category: 'Suits',
    price: 2199,
    imageUrl:
        'assets/images/suit_16.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1635805737707-575885ab0820?w=600&fit=crop',
      'https://images.unsplash.com/photo-1509631179647-0177331693ae?w=600&fit=crop'
    ],
    description:
        'Premium quality Casual Kurti Palazzo from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.3,
    reviewCount: 312,
    isNew: true,
    tags: ['casual', 'palazzo'],
  ),
  Product(
    id: 'p073',
    name: 'Office Wear Suit Set',
    brand: 'Siva Silks',
    category: 'Suits',
    price: 4999,
    originalPrice: 6800,
    imageUrl:
        'assets/images/suit_17.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1509631179647-0177331693ae?w=600&fit=crop',
      'https://images.unsplash.com/photo-1635805737707-575885ab0820?w=600&q=70'
    ],
    description:
        'Premium quality Office Wear Suit Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 189,
    tags: ['office', 'formal'],
  ),
  Product(
    id: 'p074',
    name: 'Velvet Embroidered Suit',
    brand: 'Siva Silks',
    category: 'Suits',
    price: 9499,
    imageUrl:
        'assets/images/suit_18.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1635805737707-575885ab0820?w=600&q=70',
      'https://images.unsplash.com/photo-1509631179647-0177331693ae?w=600&q=70'
    ],
    description:
        'Premium quality Velvet Embroidered Suit from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 123,
    isFeatured: true,
    tags: ['velvet', 'embroidered'],
  ),
  Product(
    id: 'p075',
    name: 'Chanderi Suit Set',
    brand: 'Siva Silks',
    category: 'Suits',
    price: 6499,
    originalPrice: 8800,
    imageUrl:
        'assets/images/suit_19.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1509631179647-0177331693ae?w=600&q=70',
      'https://images.unsplash.com/photo-1635805737707-575885ab0820?w=600'
    ],
    description:
        'Premium quality Chanderi Suit Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 145,
    isNew: true,
    tags: ['chanderi', 'silk'],
  ),
  Product(
    id: 'p076',
    name: 'Net Embroidered Suit',
    brand: 'Siva Silks',
    category: 'Suits',
    price: 7999,
    imageUrl:
        'assets/images/suit_20.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1635805737707-575885ab0820?w=600',
      'https://images.unsplash.com/photo-1509631179647-0177331693ae?w=600'
    ],
    description:
        'Premium quality Net Embroidered Suit from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 134,
    isFeatured: true,
    tags: ['net', 'party'],
  ),
  Product(
    id: 'p077',
    name: 'Rayon A-Line Kurti',
    brand: 'Siva Silks',
    category: 'Kurtis',
    price: 999,
    originalPrice: 1500,
    imageUrl:
        'assets/images/kurti_03.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1559163499-413811fb2344?w=600&q=80',
      'https://images.unsplash.com/photo-1602810316498-ab67cf68c8e1?w=600&q=80'
    ],
    description:
        'Premium quality Rayon A-Line Kurti from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.3,
    reviewCount: 456,
    isNew: true,
    tags: ['rayon', 'casual', 'office'],
  ),
  Product(
    id: 'p078',
    name: 'Embroidered Silk Kurti',
    brand: 'Siva Silks',
    category: 'Kurtis',
    price: 2999,
    imageUrl:
        'assets/images/kurti_04.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1602810316498-ab67cf68c8e1?w=600&q=80',
      'https://images.unsplash.com/photo-1614676471928-2ed0ad1061a4?w=600&q=80'
    ],
    description:
        'Premium quality Embroidered Silk Kurti from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 234,
    tags: ['silk', 'embroidered', 'festive'],
  ),
  Product(
    id: 'p079',
    name: 'Cotton Printed Kurti',
    brand: 'Siva Silks',
    category: 'Kurtis',
    price: 849,
    originalPrice: 1200,
    imageUrl:
        'assets/images/kurti_05.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1614676471928-2ed0ad1061a4?w=600&q=80',
      'https://images.unsplash.com/photo-1559163499-413811fb2344?w=600&fit=crop'
    ],
    description:
        'Premium quality Cotton Printed Kurti from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.2,
    reviewCount: 567,
    isNew: true,
    tags: ['cotton', 'printed', 'casual'],
  ),
  Product(
    id: 'p080',
    name: 'Anarkali Long Kurti',
    brand: 'Siva Silks',
    category: 'Kurtis',
    price: 2499,
    imageUrl:
        'assets/images/kurti_06.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1559163499-413811fb2344?w=600&fit=crop',
      'https://images.unsplash.com/photo-1602810316498-ab67cf68c8e1?w=600&fit=crop'
    ],
    description:
        'Premium quality Anarkali Long Kurti from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 189,
    tags: ['anarkali', 'festive'],
  ),
  Product(
    id: 'p081',
    name: 'Tie-Dye Kurti',
    brand: 'Siva Silks',
    category: 'Kurtis',
    price: 1299,
    originalPrice: 1800,
    imageUrl:
        'assets/images/kurti_07.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1602810316498-ab67cf68c8e1?w=600&fit=crop',
      'https://images.unsplash.com/photo-1614676471928-2ed0ad1061a4?w=600&fit=crop'
    ],
    description:
        'Premium quality Tie-Dye Kurti from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 312,
    isNew: true,
    tags: ['tie-dye', 'colorful'],
  ),
  Product(
    id: 'p082',
    name: 'Chanderi Kurti Set',
    brand: 'Siva Silks',
    category: 'Kurtis',
    price: 3499,
    imageUrl:
        'assets/images/kurti_08.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1614676471928-2ed0ad1061a4?w=600&fit=crop',
      'https://images.unsplash.com/photo-1559163499-413811fb2344?w=600&q=70'
    ],
    description:
        'Premium quality Chanderi Kurti Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 178,
    tags: ['chanderi', 'silk'],
  ),
  Product(
    id: 'p083',
    name: 'Denim Kurti',
    brand: 'Siva Silks',
    category: 'Kurtis',
    price: 1499,
    originalPrice: 2100,
    imageUrl:
        'assets/images/kurti_09.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1559163499-413811fb2344?w=600&q=70',
      'https://images.unsplash.com/photo-1559163499-413811fb2344?w=600'
    ],
    description:
        'Premium quality Denim Kurti from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.3,
    reviewCount: 234,
    isNew: true,
    tags: ['denim', 'western', 'fusion'],
  ),
  Product(
    id: 'p084',
    name: 'Mirror Work Kurti',
    brand: 'Siva Silks',
    category: 'Kurtis',
    price: 1999,
    imageUrl:
        'assets/images/kurti_10.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1559163499-413811fb2344?w=600',
      'https://images.unsplash.com/photo-1614676471928-2ed0ad1061a4?w=600&h=750'
    ],
    description:
        'Premium quality Mirror Work Kurti from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 289,
    tags: ['mirror', 'festive', 'embroidered'],
  ),
  Product(
    id: 'p085',
    name: 'Khadi Kurta',
    brand: 'Siva Silks',
    category: 'Kurtis',
    price: 1799,
    originalPrice: 2500,
    imageUrl: 'https://images.unsplash.com/photo-1559163499-413811fb2344?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1614676471928-2ed0ad1061a4?w=600&h=750',
      'https://images.unsplash.com/photo-1602810316498-ab67cf68c8e1?w=600'
    ],
    description:
        'Premium quality Khadi Kurta from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 212,
    isNew: true,
    tags: ['khadi', 'organic', 'casual'],
  ),
  Product(
    id: 'p086',
    name: 'Designer Tunic Kurti',
    brand: 'Siva Silks',
    category: 'Kurtis',
    price: 3999,
    imageUrl:
        'https://images.unsplash.com/photo-1614676471928-2ed0ad1061a4?w=600&h=750',
    additionalImages: [
      'https://images.unsplash.com/photo-1602810316498-ab67cf68c8e1?w=600',
      'https://images.unsplash.com/photo-1559163499-413811fb2344?w=600&q=80'
    ],
    description:
        'Premium quality Designer Tunic Kurti from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 145,
    isFeatured: true,
    tags: ['designer', 'tunic', 'party'],
  ),
  Product(
    id: 'p087',
    name: 'Straight Kurta With Pant',
    brand: 'Siva Silks',
    category: 'Kurtis',
    price: 2799,
    originalPrice: 3900,
    imageUrl:
        'https://images.unsplash.com/photo-1602810316498-ab67cf68c8e1?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1559163499-413811fb2344?w=600&q=80',
      'https://images.unsplash.com/photo-1602810316498-ab67cf68c8e1?w=600&q=80'
    ],
    description:
        'Premium quality Straight Kurta With Pant from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 198,
    tags: ['straight', 'pant', 'office'],
  ),
  Product(
    id: 'p088',
    name: 'Batik Print Kurti',
    brand: 'Siva Silks',
    category: 'Kurtis',
    price: 1399,
    imageUrl:
        'https://images.unsplash.com/photo-1559163499-413811fb2344?w=600&q=80',
    additionalImages: [
      'https://images.unsplash.com/photo-1602810316498-ab67cf68c8e1?w=600&q=80',
      'https://images.unsplash.com/photo-1614676471928-2ed0ad1061a4?w=600&q=80'
    ],
    description:
        'Premium quality Batik Print Kurti from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.3,
    reviewCount: 267,
    isNew: true,
    tags: ['batik', 'printed'],
  ),
  Product(
    id: 'p089',
    name: 'Floral Georgette Kurti',
    brand: 'Siva Silks',
    category: 'Kurtis',
    price: 1899,
    originalPrice: 2600,
    imageUrl:
        'https://images.unsplash.com/photo-1602810316498-ab67cf68c8e1?w=600&q=80',
    additionalImages: [
      'https://images.unsplash.com/photo-1614676471928-2ed0ad1061a4?w=600&q=80',
      'https://images.unsplash.com/photo-1559163499-413811fb2344?w=600&fit=crop'
    ],
    description:
        'Premium quality Floral Georgette Kurti from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 234,
    tags: ['georgette', 'floral', 'party'],
  ),
  Product(
    id: 'p090',
    name: 'Ikat Woven Kurti',
    brand: 'Siva Silks',
    category: 'Kurtis',
    price: 2299,
    imageUrl:
        'https://images.unsplash.com/photo-1614676471928-2ed0ad1061a4?w=600&q=80',
    additionalImages: [
      'https://images.unsplash.com/photo-1559163499-413811fb2344?w=600&fit=crop',
      'https://images.unsplash.com/photo-1602810316498-ab67cf68c8e1?w=600&fit=crop'
    ],
    description:
        'Premium quality Ikat Woven Kurti from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 178,
    isNew: true,
    tags: ['ikat', 'handloom'],
  ),
  Product(
    id: 'p091',
    name: 'Embellished Party Kurti',
    brand: 'Siva Silks',
    category: 'Kurtis',
    price: 4499,
    originalPrice: 6200,
    imageUrl:
        'https://images.unsplash.com/photo-1559163499-413811fb2344?w=600&fit=crop',
    additionalImages: [
      'https://images.unsplash.com/photo-1602810316498-ab67cf68c8e1?w=600&fit=crop',
      'https://images.unsplash.com/photo-1614676471928-2ed0ad1061a4?w=600&fit=crop'
    ],
    description:
        'Premium quality Embellished Party Kurti from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 156,
    isFeatured: true,
    tags: ['embellished', 'party'],
  ),
  Product(
    id: 'p092',
    name: 'Peplum Fusion Kurti',
    brand: 'Siva Silks',
    category: 'Kurtis',
    price: 2099,
    imageUrl:
        'https://images.unsplash.com/photo-1602810316498-ab67cf68c8e1?w=600&fit=crop',
    additionalImages: [
      'https://images.unsplash.com/photo-1614676471928-2ed0ad1061a4?w=600&fit=crop',
      'https://images.unsplash.com/photo-1559163499-413811fb2344?w=600&q=70'
    ],
    description:
        'Premium quality Peplum Fusion Kurti from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 212,
    tags: ['peplum', 'fusion', 'western'],
  ),
  Product(
    id: 'p093',
    name: 'Short A-Line Kurti',
    brand: 'Siva Silks',
    category: 'Kurtis',
    price: 1199,
    originalPrice: 1700,
    imageUrl:
        'https://images.unsplash.com/photo-1614676471928-2ed0ad1061a4?w=600&fit=crop',
    additionalImages: [
      'https://images.unsplash.com/photo-1559163499-413811fb2344?w=600&q=70',
      'https://images.unsplash.com/photo-1559163499-413811fb2344?w=600'
    ],
    description:
        'Premium quality Short A-Line Kurti from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.2,
    reviewCount: 345,
    isNew: true,
    tags: ['short', 'casual'],
  ),
  Product(
    id: 'p094',
    name: 'Layered Frill Kurti',
    brand: 'Siva Silks',
    category: 'Kurtis',
    price: 2699,
    imageUrl:
        'https://images.unsplash.com/photo-1559163499-413811fb2344?w=600&q=70',
    additionalImages: [
      'https://images.unsplash.com/photo-1559163499-413811fb2344?w=600',
      'https://images.unsplash.com/photo-1614676471928-2ed0ad1061a4?w=600&h=750'
    ],
    description:
        'Premium quality Layered Frill Kurti from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 189,
    tags: ['frill', 'layered', 'trendy'],
  ),
  Product(
    id: 'p095',
    name: 'Cotton Kurta Pyjama',
    brand: 'Siva Silks',
    category: "Men's Ethnic",
    price: 1999,
    originalPrice: 2800,
    imageUrl:
        'assets/images/ethnic_03.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=600&q=80',
      'https://images.unsplash.com/photo-1558618666-fcd25c85cd64?w=600&q=80'
    ],
    description:
        'Premium quality Cotton Kurta Pyjama from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 234,
    isNew: true,
    tags: ['kurta', 'cotton', 'casual'],
  ),
  Product(
    id: 'p096',
    name: 'Sherwani Set',
    brand: 'Siva Silks',
    category: "Men's Ethnic",
    price: 14999,
    originalPrice: 21000,
    imageUrl:
        'assets/images/ethnic_04.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1558618666-fcd25c85cd64?w=600&q=80',
      'https://images.unsplash.com/photo-1506794778202-cad84cf45f1d?w=600&q=80'
    ],
    description:
        'Premium quality Sherwani Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.8,
    reviewCount: 67,
    isFeatured: true,
    tags: ['sherwani', 'wedding', 'luxury'],
  ),
  Product(
    id: 'p097',
    name: 'Linen Kurta',
    brand: 'Siva Silks',
    category: "Men's Ethnic",
    price: 2499,
    originalPrice: 3400,
    imageUrl:
        'assets/images/ethnic_05.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1506794778202-cad84cf45f1d?w=600&q=80',
      'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=600&fit=crop'
    ],
    description:
        'Premium quality Linen Kurta from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 198,
    tags: ['linen', 'casual', 'office'],
  ),
  Product(
    id: 'p098',
    name: 'Pathani Suit',
    brand: 'Siva Silks',
    category: "Men's Ethnic",
    price: 3499,
    originalPrice: 4800,
    imageUrl:
        'assets/images/ethnic_06.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=600&fit=crop',
      'https://images.unsplash.com/photo-1558618666-fcd25c85cd64?w=600&fit=crop'
    ],
    description:
        'Premium quality Pathani Suit from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 156,
    isNew: true,
    tags: ['pathani', 'traditional'],
  ),
  Product(
    id: 'p099',
    name: 'Embroidered Bandhgala',
    brand: 'Siva Silks',
    category: "Men's Ethnic",
    price: 8999,
    originalPrice: 12500,
    imageUrl:
        'assets/images/ethnic_07.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1558618666-fcd25c85cd64?w=600&fit=crop',
      'https://images.unsplash.com/photo-1506794778202-cad84cf45f1d?w=600&fit=crop'
    ],
    description:
        'Premium quality Embroidered Bandhgala from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 89,
    isFeatured: true,
    tags: ['bandhgala', 'festive'],
  ),
  Product(
    id: 'p100',
    name: 'Dhoti Pant Set',
    brand: 'Siva Silks',
    category: "Men's Ethnic",
    price: 2999,
    originalPrice: 4200,
    imageUrl:
        'assets/images/ethnic_08.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1506794778202-cad84cf45f1d?w=600&fit=crop',
      'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=600&q=70'
    ],
    description:
        'Premium quality Dhoti Pant Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 178,
    tags: ['dhoti', 'pant', 'fusion'],
  ),
  Product(
    id: 'p101',
    name: 'Raw Silk Kurta',
    brand: 'Siva Silks',
    category: "Men's Ethnic",
    price: 3999,
    originalPrice: 5500,
    imageUrl:
        'assets/images/ethnic_09.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=600&q=70',
      'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=600'
    ],
    description:
        'Premium quality Raw Silk Kurta from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 145,
    isNew: true,
    tags: ['raw silk', 'festive'],
  ),
  Product(
    id: 'p102',
    name: 'Jodhpuri Suit',
    brand: 'Siva Silks',
    category: "Men's Ethnic",
    price: 12999,
    originalPrice: 18000,
    imageUrl:
        'assets/images/ethnic_10.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=600',
      'https://images.unsplash.com/photo-1558618666-fcd25c85cd64?w=600'
    ],
    description:
        'Premium quality Jodhpuri Suit from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.8,
    reviewCount: 78,
    isFeatured: true,
    tags: ['jodhpuri', 'wedding'],
  ),
  Product(
    id: 'p103',
    name: 'Indo Western Blazer Set',
    brand: 'Siva Silks',
    category: "Men's Ethnic",
    price: 9499,
    originalPrice: 13200,
    imageUrl:
        'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1558618666-fcd25c85cd64?w=600',
      'https://images.unsplash.com/photo-1506794778202-cad84cf45f1d?w=600'
    ],
    description:
        'Premium quality Indo Western Blazer Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 112,
    isFeatured: true,
    tags: ['blazer', 'indo-western'],
  ),
  Product(
    id: 'p104',
    name: 'Cotton Shorts Kurta',
    brand: 'Siva Silks',
    category: "Men's Ethnic",
    price: 1799,
    originalPrice: 2500,
    imageUrl: 'https://images.unsplash.com/photo-1558618666-fcd25c85cd64?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1506794778202-cad84cf45f1d?w=600',
      'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=600&q=80'
    ],
    description:
        'Premium quality Cotton Shorts Kurta from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.3,
    reviewCount: 234,
    isNew: true,
    tags: ['cotton', 'casual', 'shorts'],
  ),
  Product(
    id: 'p105',
    name: 'Velvet Festive Kurta',
    brand: 'Siva Silks',
    category: "Men's Ethnic",
    price: 5499,
    originalPrice: 7500,
    imageUrl:
        'https://images.unsplash.com/photo-1506794778202-cad84cf45f1d?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=600&q=80',
      'https://images.unsplash.com/photo-1558618666-fcd25c85cd64?w=600&q=80'
    ],
    description:
        'Premium quality Velvet Festive Kurta from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 134,
    tags: ['velvet', 'festive'],
  ),
  Product(
    id: 'p106',
    name: 'Angrakha Style Kurta',
    brand: 'Siva Silks',
    category: "Men's Ethnic",
    price: 4999,
    originalPrice: 6800,
    imageUrl:
        'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=600&q=80',
    additionalImages: [
      'https://images.unsplash.com/photo-1558618666-fcd25c85cd64?w=600&q=80',
      'https://images.unsplash.com/photo-1506794778202-cad84cf45f1d?w=600&q=80'
    ],
    description:
        'Premium quality Angrakha Style Kurta from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 167,
    isNew: true,
    tags: ['angrakha', 'traditional'],
  ),
  Product(
    id: 'p107',
    name: 'Printed Silk Kurta',
    brand: 'Siva Silks',
    category: "Men's Ethnic",
    price: 3299,
    originalPrice: 4500,
    imageUrl:
        'https://images.unsplash.com/photo-1558618666-fcd25c85cd64?w=600&q=80',
    additionalImages: [
      'https://images.unsplash.com/photo-1506794778202-cad84cf45f1d?w=600&q=80',
      'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=600&fit=crop'
    ],
    description:
        'Premium quality Printed Silk Kurta from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 189,
    tags: ['printed', 'silk'],
  ),
  Product(
    id: 'p108',
    name: 'Long Achkan Set',
    brand: 'Siva Silks',
    category: "Men's Ethnic",
    price: 11499,
    originalPrice: 16000,
    imageUrl:
        'https://images.unsplash.com/photo-1506794778202-cad84cf45f1d?w=600&q=80',
    additionalImages: [
      'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=600&fit=crop',
      'https://images.unsplash.com/photo-1558618666-fcd25c85cd64?w=600&fit=crop'
    ],
    description:
        'Premium quality Long Achkan Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 89,
    isFeatured: true,
    tags: ['achkan', 'festive', 'wedding'],
  ),
  Product(
    id: 'p109',
    name: 'Casual Linen Jacket',
    brand: 'Siva Silks',
    category: "Men's Ethnic",
    price: 4499,
    originalPrice: 6200,
    imageUrl:
        'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=600&fit=crop',
    additionalImages: [
      'https://images.unsplash.com/photo-1558618666-fcd25c85cd64?w=600&fit=crop',
      'https://images.unsplash.com/photo-1506794778202-cad84cf45f1d?w=600&fit=crop'
    ],
    description:
        'Premium quality Casual Linen Jacket from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 145,
    isNew: true,
    tags: ['linen', 'jacket', 'casual'],
  ),
  Product(
    id: 'p110',
    name: 'Festive Kurta Churidar',
    brand: 'Siva Silks',
    category: "Men's Ethnic",
    price: 5999,
    originalPrice: 8200,
    imageUrl:
        'https://images.unsplash.com/photo-1558618666-fcd25c85cd64?w=600&fit=crop',
    additionalImages: [
      'https://images.unsplash.com/photo-1506794778202-cad84cf45f1d?w=600&fit=crop',
      'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=600&q=70'
    ],
    description:
        'Premium quality Festive Kurta Churidar from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 123,
    tags: ['churidar', 'festive'],
  ),
  Product(
    id: 'p111',
    name: 'Mandarin Collar Kurta',
    brand: 'Siva Silks',
    category: "Men's Ethnic",
    price: 3799,
    originalPrice: 5200,
    imageUrl:
        'https://images.unsplash.com/photo-1506794778202-cad84cf45f1d?w=600&fit=crop',
    additionalImages: [
      'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=600&q=70',
      'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=600'
    ],
    description:
        'Premium quality Mandarin Collar Kurta from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 156,
    isNew: true,
    tags: ['mandarin', 'modern'],
  ),
  Product(
    id: 'p112',
    name: 'Designer Wedding Sherwani',
    brand: 'Siva Silks',
    category: "Men's Ethnic",
    price: 24999,
    originalPrice: 35000,
    imageUrl:
        'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=600&q=70',
    additionalImages: [
      'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=600',
      'https://images.unsplash.com/photo-1558618666-fcd25c85cd64?w=600'
    ],
    description:
        'Premium quality Designer Wedding Sherwani from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.9,
    reviewCount: 45,
    isFeatured: true,
    tags: ['sherwani', 'wedding', 'luxury'],
  ),
  Product(
    id: 'p113',
    name: 'Cotton T-Shirt',
    brand: 'Siva Silks',
    category: "Men's Casual",
    price: 599,
    originalPrice: 899,
    imageUrl: 'assets/images/casual_01.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1552374196-1ab2a1c593e8?w=600',
      'https://images.unsplash.com/photo-1539109136881-3be0616acf4b?w=600'
    ],
    description:
        'Premium quality Cotton T-Shirt from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.2,
    reviewCount: 567,
    isNew: true,
    tags: ['tshirt', 'casual', 'cotton'],
  ),
  Product(
    id: 'p114',
    name: 'Slim Fit Jeans',
    brand: 'Siva Silks',
    category: "Men's Casual",
    price: 1999,
    originalPrice: 2800,
    imageUrl: 'assets/images/casual_02.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1539109136881-3be0616acf4b?w=600',
      'https://images.unsplash.com/photo-1516257984-b1b4d707412e?w=600&q=80'
    ],
    description:
        'Premium quality Slim Fit Jeans from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 345,
    tags: ['jeans', 'casual', 'denim'],
  ),
  Product(
    id: 'p115',
    name: 'Linen Shirt',
    brand: 'Siva Silks',
    category: "Men's Casual",
    price: 1499,
    originalPrice: 2100,
    imageUrl:
        'assets/images/casual_03.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1516257984-b1b4d707412e?w=600&q=80',
      'https://images.unsplash.com/photo-1552374196-1ab2a1c593e8?w=600&q=80'
    ],
    description:
        'Premium quality Linen Shirt from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.3,
    reviewCount: 289,
    isNew: true,
    tags: ['linen', 'shirt', 'casual'],
  ),
  Product(
    id: 'p116',
    name: 'Polo T-Shirt',
    brand: 'Siva Silks',
    category: "Men's Casual",
    price: 899,
    originalPrice: 1299,
    imageUrl:
        'assets/images/casual_04.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1552374196-1ab2a1c593e8?w=600&q=80',
      'https://images.unsplash.com/photo-1539109136881-3be0616acf4b?w=600&q=80'
    ],
    description:
        'Premium quality Polo T-Shirt from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.3,
    reviewCount: 456,
    tags: ['polo', 'casual'],
  ),
  Product(
    id: 'p117',
    name: 'Cargo Pants',
    brand: 'Siva Silks',
    category: "Men's Casual",
    price: 1799,
    originalPrice: 2500,
    imageUrl:
        'assets/images/casual_05.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1539109136881-3be0616acf4b?w=600&q=80',
      'https://images.unsplash.com/photo-1516257984-b1b4d707412e?w=600&fit=crop'
    ],
    description:
        'Premium quality Cargo Pants from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 234,
    isNew: true,
    tags: ['cargo', 'casual', 'outdoor'],
  ),
  Product(
    id: 'p118',
    name: 'Formal Shirt',
    brand: 'Siva Silks',
    category: "Men's Casual",
    price: 1299,
    originalPrice: 1800,
    imageUrl:
        'assets/images/casual_06.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1516257984-b1b4d707412e?w=600&fit=crop',
      'https://images.unsplash.com/photo-1552374196-1ab2a1c593e8?w=600&fit=crop'
    ],
    description:
        'Premium quality Formal Shirt from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.2,
    reviewCount: 312,
    tags: ['formal', 'shirt', 'office'],
  ),
  Product(
    id: 'p119',
    name: 'Chino Trousers',
    brand: 'Siva Silks',
    category: "Men's Casual",
    price: 1699,
    originalPrice: 2400,
    imageUrl:
        'assets/images/casual_07.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1552374196-1ab2a1c593e8?w=600&fit=crop',
      'https://images.unsplash.com/photo-1539109136881-3be0616acf4b?w=600&fit=crop'
    ],
    description:
        'Premium quality Chino Trousers from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 267,
    isNew: true,
    tags: ['chino', 'formal', 'casual'],
  ),
  Product(
    id: 'p120',
    name: 'Denim Jacket',
    brand: 'Siva Silks',
    category: "Men's Casual",
    price: 2999,
    originalPrice: 4200,
    imageUrl:
        'assets/images/casual_08.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1539109136881-3be0616acf4b?w=600&fit=crop',
      'https://images.unsplash.com/photo-1516257984-b1b4d707412e?w=600&q=70'
    ],
    description:
        'Premium quality Denim Jacket from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 178,
    tags: ['denim', 'jacket', 'casual'],
  ),
  Product(
    id: 'p121',
    name: 'Sweatshirt',
    brand: 'Siva Silks',
    category: "Men's Casual",
    price: 1499,
    originalPrice: 2100,
    imageUrl:
        'assets/images/casual_09.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1516257984-b1b4d707412e?w=600&q=70',
      'https://images.unsplash.com/photo-1516257984-b1b4d707412e?w=600'
    ],
    description:
        'Premium quality Sweatshirt from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.3,
    reviewCount: 345,
    isNew: true,
    tags: ['sweatshirt', 'winter', 'casual'],
  ),
  Product(
    id: 'p122',
    name: 'Track Suit',
    brand: 'Siva Silks',
    category: "Men's Casual",
    price: 2499,
    originalPrice: 3500,
    imageUrl:
        'assets/images/casual_10.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1516257984-b1b4d707412e?w=600',
      'https://images.unsplash.com/photo-1552374196-1ab2a1c593e8?w=600'
    ],
    description:
        'Premium quality Track Suit from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 234,
    tags: ['track', 'sports', 'casual'],
  ),
  Product(
    id: 'p123',
    name: 'Printed Casual Shirt',
    brand: 'Siva Silks',
    category: "Men's Casual",
    price: 1199,
    originalPrice: 1700,
    imageUrl: 'https://images.unsplash.com/photo-1516257984-b1b4d707412e?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1552374196-1ab2a1c593e8?w=600',
      'https://images.unsplash.com/photo-1539109136881-3be0616acf4b?w=600'
    ],
    description:
        'Premium quality Printed Casual Shirt from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.2,
    reviewCount: 389,
    isNew: true,
    tags: ['printed', 'shirt', 'casual'],
  ),
  Product(
    id: 'p124',
    name: 'Shorts Set',
    brand: 'Siva Silks',
    category: "Men's Casual",
    price: 1299,
    originalPrice: 1800,
    imageUrl: 'https://images.unsplash.com/photo-1552374196-1ab2a1c593e8?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1539109136881-3be0616acf4b?w=600',
      'https://images.unsplash.com/photo-1516257984-b1b4d707412e?w=600&q=80'
    ],
    description:
        'Premium quality Shorts Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.3,
    reviewCount: 312,
    tags: ['shorts', 'summer', 'casual'],
  ),
  Product(
    id: 'p125',
    name: 'V-Neck Sweater',
    brand: 'Siva Silks',
    category: "Men's Casual",
    price: 1899,
    originalPrice: 2700,
    imageUrl:
        'https://images.unsplash.com/photo-1539109136881-3be0616acf4b?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1516257984-b1b4d707412e?w=600&q=80',
      'https://images.unsplash.com/photo-1552374196-1ab2a1c593e8?w=600&q=80'
    ],
    description:
        'Premium quality V-Neck Sweater from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 189,
    isNew: true,
    tags: ['sweater', 'winter', 'casual'],
  ),
  Product(
    id: 'p126',
    name: 'Hoodie',
    brand: 'Siva Silks',
    category: "Men's Casual",
    price: 1999,
    originalPrice: 2800,
    imageUrl:
        'https://images.unsplash.com/photo-1516257984-b1b4d707412e?w=600&q=80',
    additionalImages: [
      'https://images.unsplash.com/photo-1552374196-1ab2a1c593e8?w=600&q=80',
      'https://images.unsplash.com/photo-1539109136881-3be0616acf4b?w=600&q=80'
    ],
    description:
        'Premium quality Hoodie from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 234,
    tags: ['hoodie', 'winter', 'casual'],
  ),
  Product(
    id: 'p127',
    name: 'Oxford Formal Shirt',
    brand: 'Siva Silks',
    category: "Men's Casual",
    price: 1699,
    originalPrice: 2400,
    imageUrl:
        'https://images.unsplash.com/photo-1552374196-1ab2a1c593e8?w=600&q=80',
    additionalImages: [
      'https://images.unsplash.com/photo-1539109136881-3be0616acf4b?w=600&q=80',
      'https://images.unsplash.com/photo-1516257984-b1b4d707412e?w=600&fit=crop'
    ],
    description:
        'Premium quality Oxford Formal Shirt from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.3,
    reviewCount: 267,
    isNew: true,
    tags: ['oxford', 'formal'],
  ),
  Product(
    id: 'p128',
    name: 'Bermuda Shorts',
    brand: 'Siva Silks',
    category: "Men's Casual",
    price: 999,
    originalPrice: 1400,
    imageUrl:
        'https://images.unsplash.com/photo-1539109136881-3be0616acf4b?w=600&q=80',
    additionalImages: [
      'https://images.unsplash.com/photo-1516257984-b1b4d707412e?w=600&fit=crop',
      'https://images.unsplash.com/photo-1552374196-1ab2a1c593e8?w=600&fit=crop'
    ],
    description:
        'Premium quality Bermuda Shorts from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.2,
    reviewCount: 345,
    tags: ['bermuda', 'casual', 'summer'],
  ),
  Product(
    id: 'p129',
    name: 'Athletic Joggers',
    brand: 'Siva Silks',
    category: "Men's Casual",
    price: 1599,
    originalPrice: 2200,
    imageUrl:
        'https://images.unsplash.com/photo-1516257984-b1b4d707412e?w=600&fit=crop',
    additionalImages: [
      'https://images.unsplash.com/photo-1552374196-1ab2a1c593e8?w=600&fit=crop',
      'https://images.unsplash.com/photo-1539109136881-3be0616acf4b?w=600&fit=crop'
    ],
    description:
        'Premium quality Athletic Joggers from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 289,
    isNew: true,
    tags: ['joggers', 'sports', 'casual'],
  ),
  Product(
    id: 'p130',
    name: 'Striped Casual Shirt',
    brand: 'Siva Silks',
    category: "Men's Casual",
    price: 1399,
    originalPrice: 1950,
    imageUrl:
        'https://images.unsplash.com/photo-1552374196-1ab2a1c593e8?w=600&fit=crop',
    additionalImages: [
      'https://images.unsplash.com/photo-1539109136881-3be0616acf4b?w=600&fit=crop',
      'https://images.unsplash.com/photo-1516257984-b1b4d707412e?w=600&q=70'
    ],
    description:
        'Premium quality Striped Casual Shirt from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.3,
    reviewCount: 234,
    tags: ['striped', 'shirt', 'casual'],
  ),
  Product(
    id: 'p131',
    name: 'Ethnic Print Shirt',
    brand: 'Siva Silks',
    category: "Men's Casual",
    price: 1799,
    originalPrice: 2500,
    imageUrl:
        'https://images.unsplash.com/photo-1539109136881-3be0616acf4b?w=600&fit=crop',
    additionalImages: [
      'https://images.unsplash.com/photo-1516257984-b1b4d707412e?w=600&q=70',
      'https://images.unsplash.com/photo-1516257984-b1b4d707412e?w=600'
    ],
    description:
        'Premium quality Ethnic Print Shirt from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 198,
    isNew: true,
    tags: ['ethnic', 'printed'],
  ),
  Product(
    id: 'p132',
    name: 'Relaxed Fit Jeans',
    brand: 'Siva Silks',
    category: "Men's Casual",
    price: 2299,
    originalPrice: 3200,
    imageUrl:
        'https://images.unsplash.com/photo-1516257984-b1b4d707412e?w=600&q=70',
    additionalImages: [
      'https://images.unsplash.com/photo-1516257984-b1b4d707412e?w=600',
      'https://images.unsplash.com/photo-1552374196-1ab2a1c593e8?w=600'
    ],
    description:
        'Premium quality Relaxed Fit Jeans from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 178,
    tags: ['jeans', 'relaxed', 'casual'],
  ),
  Product(
    id: 'p133',
    name: 'Ladies Ethnic Jutti',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 1299,
    imageUrl:
        'assets/images/footwear_04.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1460353581641-37baddab0fa2?w=600&q=80',
      'https://images.unsplash.com/photo-1491553895911-0055eca6402d?w=600&q=80'
    ],
    description:
        'Premium quality Ladies Ethnic Jutti from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['IND 4', 'IND 5', 'IND 6', 'IND 7', 'IND 8'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 234,
    isNew: true,
    tags: ['jutti', 'ethnic', 'ladies'],
  ),
  Product(
    id: 'p134',
    name: 'Bridal Heels',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 3499,
    originalPrice: 4800,
    imageUrl:
        'assets/images/footwear_05.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1491553895911-0055eca6402d?w=600&q=80',
      'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600&fit=crop'
    ],
    description:
        'Premium quality Bridal Heels from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['IND 4', 'IND 5', 'IND 6', 'IND 7', 'IND 8'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 156,
    tags: ['heels', 'bridal', 'ladies'],
  ),
  Product(
    id: 'p135',
    name: 'Casual Sneakers',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 2499,
    imageUrl:
        'assets/images/footwear_06.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600&fit=crop',
      'https://images.unsplash.com/photo-1460353581641-37baddab0fa2?w=600&fit=crop'
    ],
    description:
        'Premium quality Casual Sneakers from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['IND 6', 'IND 7', 'IND 8', 'IND 9', 'IND 10'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 345,
    isNew: true,
    tags: ['sneakers', 'casual', 'unisex'],
  ),
  Product(
    id: 'p136',
    name: 'Mojari Ethnic Shoes',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 1899,
    originalPrice: 2600,
    imageUrl:
        'assets/images/footwear_07.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1460353581641-37baddab0fa2?w=600&fit=crop',
      'https://images.unsplash.com/photo-1491553895911-0055eca6402d?w=600&fit=crop'
    ],
    description:
        'Premium quality Mojari Ethnic Shoes from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['IND 6', 'IND 7', 'IND 8', 'IND 9', 'IND 10'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 189,
    tags: ['mojari', 'ethnic', 'mens'],
  ),
  Product(
    id: 'p137',
    name: 'Wedding Wedges',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 2999,
    imageUrl:
        'assets/images/footwear_08.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1491553895911-0055eca6402d?w=600&fit=crop',
      'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600&q=70'
    ],
    description:
        'Premium quality Wedding Wedges from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['IND 4', 'IND 5', 'IND 6', 'IND 7', 'IND 8'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 178,
    isNew: true,
    tags: ['wedges', 'wedding', 'ladies'],
  ),
  Product(
    id: 'p138',
    name: 'Leather Loafers',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 3999,
    originalPrice: 5500,
    imageUrl:
        'assets/images/footwear_09.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600&q=70',
      'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600'
    ],
    description:
        'Premium quality Leather Loafers from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['IND 6', 'IND 7', 'IND 8', 'IND 9', 'IND 10'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 134,
    tags: ['loafers', 'leather', 'formal'],
  ),
  Product(
    id: 'p139',
    name: 'Flat Ethnic Sandals',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 999,
    imageUrl:
        'assets/images/footwear_10.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600',
      'https://images.unsplash.com/photo-1460353581641-37baddab0fa2?w=600'
    ],
    description:
        'Premium quality Flat Ethnic Sandals from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['IND 4', 'IND 5', 'IND 6', 'IND 7', 'IND 8'],
    colors: ['Standard'],
    rating: 4.3,
    reviewCount: 412,
    isNew: true,
    tags: ['sandals', 'ethnic', 'ladies'],
  ),
  Product(
    id: 'p140',
    name: 'Kids Ethnic Footwear',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 799,
    originalPrice: 1100,
    imageUrl: 'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1460353581641-37baddab0fa2?w=600',
      'https://images.unsplash.com/photo-1491553895911-0055eca6402d?w=600'
    ],
    description:
        'Premium quality Kids Ethnic Footwear from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['IND 8C', 'IND 9C', 'IND 10C', 'IND 11C', 'IND 12C', 'IND 13C', 'IND 1', 'IND 2'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 234,
    tags: ['kids', 'ethnic', 'footwear'],
  ),
  Product(
    id: 'p141',
    name: 'Mens Dress Shoes',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 4499,
    imageUrl:
        'https://images.unsplash.com/photo-1460353581641-37baddab0fa2?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1491553895911-0055eca6402d?w=600',
      'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600&q=80'
    ],
    description:
        'Premium quality Mens Dress Shoes from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['IND 6', 'IND 7', 'IND 8', 'IND 9', 'IND 10'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 145,
    isNew: true,
    tags: ['dress', 'formal', 'mens'],
  ),
  Product(
    id: 'p142',
    name: 'Embroidered Flats',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 1499,
    originalPrice: 2100,
    imageUrl:
        'https://images.unsplash.com/photo-1491553895911-0055eca6402d?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600&q=80',
      'https://images.unsplash.com/photo-1460353581641-37baddab0fa2?w=600&q=80'
    ],
    description:
        'Premium quality Embroidered Flats from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['IND 4', 'IND 5', 'IND 6', 'IND 7', 'IND 8'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 267,
    tags: ['flats', 'embroidered', 'ladies'],
  ),
  Product(
    id: 'p143',
    name: 'Traditional Nagra',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 2199,
    imageUrl:
        'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600&q=80',
    additionalImages: [
      'https://images.unsplash.com/photo-1460353581641-37baddab0fa2?w=600&q=80',
      'https://images.unsplash.com/photo-1491553895911-0055eca6402d?w=600&q=80'
    ],
    description:
        'Premium quality Traditional Nagra from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['IND 6', 'IND 7', 'IND 8', 'IND 9', 'IND 10'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 198,
    isNew: true,
    tags: ['nagra', 'traditional', 'mens'],
  ),
  Product(
    id: 'p144',
    name: 'Platform Heels',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 3299,
    originalPrice: 4600,
    imageUrl:
        'https://images.unsplash.com/photo-1460353581641-37baddab0fa2?w=600&q=80',
    additionalImages: [
      'https://images.unsplash.com/photo-1491553895911-0055eca6402d?w=600&q=80',
      'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600&fit=crop'
    ],
    description:
        'Premium quality Platform Heels from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['IND 4', 'IND 5', 'IND 6', 'IND 7', 'IND 8'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 167,
    tags: ['platform', 'heels', 'ladies'],
  ),
  Product(
    id: 'p145',
    name: 'Beach Flip Flops',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 599,
    imageUrl:
        'https://images.unsplash.com/photo-1491553895911-0055eca6402d?w=600&q=80',
    additionalImages: [
      'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600&fit=crop',
      'https://images.unsplash.com/photo-1460353581641-37baddab0fa2?w=600&fit=crop'
    ],
    description:
        'Premium quality Beach Flip Flops from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['IND 6', 'IND 7', 'IND 8', 'IND 9', 'IND 10'],
    colors: ['Standard'],
    rating: 4.2,
    reviewCount: 567,
    isNew: true,
    tags: ['flipflops', 'casual', 'unisex'],
  ),
  Product(
    id: 'p146',
    name: 'Running Shoes Womens',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 3199,
    originalPrice: 4500,
    imageUrl:
        'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600&fit=crop',
    additionalImages: [
      'https://images.unsplash.com/photo-1460353581641-37baddab0fa2?w=600&fit=crop',
      'https://images.unsplash.com/photo-1491553895911-0055eca6402d?w=600&fit=crop'
    ],
    description:
        'Premium quality Running Shoes Womens from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['IND 4', 'IND 5', 'IND 6', 'IND 7', 'IND 8'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 189,
    tags: ['running', 'sports', 'ladies'],
  ),
  Product(
    id: 'p147',
    name: 'Ankle Boots',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 4999,
    imageUrl:
        'https://images.unsplash.com/photo-1460353581641-37baddab0fa2?w=600&fit=crop',
    additionalImages: [
      'https://images.unsplash.com/photo-1491553895911-0055eca6402d?w=600&fit=crop',
      'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600&q=70'
    ],
    description:
        'Premium quality Ankle Boots from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['IND 4', 'IND 5', 'IND 6', 'IND 7', 'IND 8'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 123,
    isNew: true,
    tags: ['boots', 'winter', 'ladies'],
  ),
  Product(
    id: 'p148',
    name: 'Mens Chappals',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 799,
    originalPrice: 1100,
    imageUrl:
        'https://images.unsplash.com/photo-1491553895911-0055eca6402d?w=600&fit=crop',
    additionalImages: [
      'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600&q=70',
      'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600'
    ],
    description:
        'Premium quality Mens Chappals from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['IND 6', 'IND 7', 'IND 8', 'IND 9', 'IND 10'],
    colors: ['Standard'],
    rating: 4.3,
    reviewCount: 345,
    tags: ['chappals', 'casual', 'mens'],
  ),
  Product(
    id: 'p149',
    name: 'Block Heel Pumps',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 3699,
    imageUrl:
        'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600&q=70',
    additionalImages: [
      'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600',
      'https://images.unsplash.com/photo-1460353581641-37baddab0fa2?w=600'
    ],
    description:
        'Premium quality Block Heel Pumps from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['IND 4', 'IND 5', 'IND 6', 'IND 7', 'IND 8'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 156,
    isNew: true,
    tags: ['pumps', 'formal', 'ladies'],
  ),
  Product(
    id: 'p150',
    name: 'Gold Plated Bangle Set',
    brand: 'Siva Silks',
    category: 'Jewellery',
    price: 1299,
    originalPrice: 1800,
    imageUrl:
        'assets/images/jewel_01.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1515562141207-7a88fb7ce338?w=600&q=80',
      'https://images.unsplash.com/photo-1573408301185-9519f94815b7?w=600&q=80'
    ],
    description:
        'Premium quality Gold Plated Bangle Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 312,
    isNew: true,
    tags: ['bangles', 'gold', 'ladies'],
  ),
  Product(
    id: 'p151',
    name: 'Pearl Necklace',
    brand: 'Siva Silks',
    category: 'Jewellery',
    price: 2999,
    imageUrl:
        'assets/images/jewel_02.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1573408301185-9519f94815b7?w=600&q=80',
      'https://images.unsplash.com/photo-1599643478518-a784e5dc4c8f?w=600&q=80'
    ],
    description:
        'Premium quality Pearl Necklace from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 189,
    tags: ['pearl', 'necklace', 'elegant'],
  ),
  Product(
    id: 'p152',
    name: 'Maang Tikka',
    brand: 'Siva Silks',
    category: 'Jewellery',
    price: 899,
    originalPrice: 1299,
    imageUrl:
        'assets/images/jewel_03.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1599643478518-a784e5dc4c8f?w=600&q=80',
      'https://images.unsplash.com/photo-1515562141207-7a88fb7ce338?w=600&fit=crop'
    ],
    description:
        'Premium quality Maang Tikka from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 267,
    isNew: true,
    tags: ['maang tikka', 'bridal'],
  ),
  Product(
    id: 'p153',
    name: 'Chandbali Earrings',
    brand: 'Siva Silks',
    category: 'Jewellery',
    price: 1499,
    imageUrl:
        'assets/images/jewel_04.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1515562141207-7a88fb7ce338?w=600&fit=crop',
      'https://images.unsplash.com/photo-1573408301185-9519f94815b7?w=600&fit=crop'
    ],
    description:
        'Premium quality Chandbali Earrings from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 234,
    tags: ['chandbali', 'earrings', 'festive'],
  ),
  Product(
    id: 'p154',
    name: 'Antique Choker Set',
    brand: 'Siva Silks',
    category: 'Jewellery',
    price: 3499,
    originalPrice: 4900,
    imageUrl:
        'assets/images/jewel_05.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1573408301185-9519f94815b7?w=600&fit=crop',
      'https://images.unsplash.com/photo-1599643478518-a784e5dc4c8f?w=600&fit=crop'
    ],
    description:
        'Premium quality Antique Choker Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.8,
    reviewCount: 145,
    isFeatured: true,
    tags: ['choker', 'antique', 'bridal'],
  ),
  Product(
    id: 'p155',
    name: 'Bangles Set of 12',
    brand: 'Siva Silks',
    category: 'Jewellery',
    price: 699,
    imageUrl:
        'assets/images/jewel_06.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1599643478518-a784e5dc4c8f?w=600&fit=crop',
      'https://images.unsplash.com/photo-1515562141207-7a88fb7ce338?w=600&q=70'
    ],
    description:
        'Premium quality Bangles Set of 12 from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 456,
    isNew: true,
    tags: ['bangles', 'festive'],
  ),
  Product(
    id: 'p156',
    name: 'Temple Jewellery Set',
    brand: 'Siva Silks',
    category: 'Jewellery',
    price: 5999,
    originalPrice: 8500,
    imageUrl:
        'assets/images/jewel_07.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1515562141207-7a88fb7ce338?w=600&q=70',
      'https://images.unsplash.com/photo-1515562141207-7a88fb7ce338?w=600'
    ],
    description:
        'Premium quality Temple Jewellery Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.8,
    reviewCount: 112,
    isFeatured: true,
    tags: ['temple', 'traditional', 'bridal'],
  ),
  Product(
    id: 'p157',
    name: 'Silver Anklet Pair',
    brand: 'Siva Silks',
    category: 'Jewellery',
    price: 799,
    imageUrl:
        'assets/images/jewel_08.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1515562141207-7a88fb7ce338?w=600',
      'https://images.unsplash.com/photo-1573408301185-9519f94815b7?w=600'
    ],
    description:
        'Premium quality Silver Anklet Pair from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 345,
    isNew: true,
    tags: ['anklet', 'silver', 'casual'],
  ),
  Product(
    id: 'p158',
    name: 'Layered Necklace',
    brand: 'Siva Silks',
    category: 'Jewellery',
    price: 1999,
    originalPrice: 2800,
    imageUrl:
        'assets/images/jewel_09.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1573408301185-9519f94815b7?w=600',
      'https://images.unsplash.com/photo-1599643478518-a784e5dc4c8f?w=600'
    ],
    description:
        'Premium quality Layered Necklace from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 198,
    tags: ['layered', 'necklace', 'modern'],
  ),
  Product(
    id: 'p159',
    name: 'Nose Ring Nath',
    brand: 'Siva Silks',
    category: 'Jewellery',
    price: 599,
    imageUrl:
        'assets/images/jewel_10.jpg',
    additionalImages: [
      'https://images.unsplash.com/photo-1599643478518-a784e5dc4c8f?w=600',
      'https://images.unsplash.com/photo-1515562141207-7a88fb7ce338?w=600&q=80'
    ],
    description:
        'Premium quality Nose Ring Nath from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 312,
    isNew: true,
    tags: ['nath', 'traditional'],
  ),
  Product(
    id: 'p160',
    name: 'Polki Earrings',
    brand: 'Siva Silks',
    category: 'Jewellery',
    price: 2499,
    originalPrice: 3500,
    imageUrl:
        'https://images.unsplash.com/photo-1599643478518-a784e5dc4c8f?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1515562141207-7a88fb7ce338?w=600&q=80',
      'https://images.unsplash.com/photo-1573408301185-9519f94815b7?w=600&q=80'
    ],
    description:
        'Premium quality Polki Earrings from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 167,
    tags: ['polki', 'earrings', 'bridal'],
  ),
  Product(
    id: 'p161',
    name: 'Gold Plated Bead Necklace',
    brand: 'Siva Silks',
    category: 'Jewellery',
    price: 1799,
    imageUrl:
        'https://images.unsplash.com/photo-1515562141207-7a88fb7ce338?w=600&q=80',
    additionalImages: [
      'https://images.unsplash.com/photo-1573408301185-9519f94815b7?w=600&q=80',
      'https://images.unsplash.com/photo-1599643478518-a784e5dc4c8f?w=600&q=80'
    ],
    description:
        'Premium quality Gold Plated Bead Necklace from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 234,
    isNew: true,
    tags: ['bead', 'necklace', 'casual'],
  ),
  Product(
    id: 'p162',
    name: 'Oxidised Cuff Bracelet',
    brand: 'Siva Silks',
    category: 'Jewellery',
    price: 999,
    originalPrice: 1400,
    imageUrl:
        'https://images.unsplash.com/photo-1573408301185-9519f94815b7?w=600&q=80',
    additionalImages: [
      'https://images.unsplash.com/photo-1599643478518-a784e5dc4c8f?w=600&q=80',
      'https://images.unsplash.com/photo-1515562141207-7a88fb7ce338?w=600&fit=crop'
    ],
    description:
        'Premium quality Oxidised Cuff Bracelet from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 289,
    tags: ['cuff', 'bracelet', 'casual'],
  ),
  Product(
    id: 'p163',
    name: 'Bridal Jewellery Set',
    brand: 'Siva Silks',
    category: 'Jewellery',
    price: 8999,
    imageUrl:
        'https://images.unsplash.com/photo-1599643478518-a784e5dc4c8f?w=600&q=80',
    additionalImages: [
      'https://images.unsplash.com/photo-1515562141207-7a88fb7ce338?w=600&fit=crop',
      'https://images.unsplash.com/photo-1573408301185-9519f94815b7?w=600&fit=crop'
    ],
    description:
        'Premium quality Bridal Jewellery Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.9,
    reviewCount: 78,
    isFeatured: true,
    tags: ['bridal', 'full set', 'luxury'],
  ),
  Product(
    id: 'p164',
    name: 'Ghungroo Jhumki',
    brand: 'Siva Silks',
    category: 'Jewellery',
    price: 749,
    originalPrice: 1050,
    imageUrl:
        'https://images.unsplash.com/photo-1515562141207-7a88fb7ce338?w=600&fit=crop',
    additionalImages: [
      'https://images.unsplash.com/photo-1573408301185-9519f94815b7?w=600&fit=crop',
      'https://images.unsplash.com/photo-1599643478518-a784e5dc4c8f?w=600&fit=crop'
    ],
    description:
        'Premium quality Ghungroo Jhumki from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 312,
    isNew: true,
    tags: ['ghungroo', 'jhumki', 'festive'],
  ),
  Product(
    id: 'p165',
    name: 'Diamond Cut Ring',
    brand: 'Siva Silks',
    category: 'Jewellery',
    price: 3299,
    imageUrl:
        'https://images.unsplash.com/photo-1573408301185-9519f94815b7?w=600&fit=crop',
    additionalImages: [
      'https://images.unsplash.com/photo-1599643478518-a784e5dc4c8f?w=600&fit=crop',
      'https://images.unsplash.com/photo-1515562141207-7a88fb7ce338?w=600&q=70'
    ],
    description:
        'Premium quality Diamond Cut Ring from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 145,
    tags: ['ring', 'diamond cut'],
  ),
  Product(
    id: 'p166',
    name: 'Arm Cuff Vanki',
    brand: 'Siva Silks',
    category: 'Jewellery',
    price: 1299,
    originalPrice: 1800,
    imageUrl:
        'https://images.unsplash.com/photo-1599643478518-a784e5dc4c8f?w=600&fit=crop',
    additionalImages: [
      'https://images.unsplash.com/photo-1515562141207-7a88fb7ce338?w=600&q=70',
      'https://images.unsplash.com/photo-1515562141207-7a88fb7ce338?w=600'
    ],
    description:
        'Premium quality Arm Cuff Vanki from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 189,
    isNew: true,
    tags: ['vanki', 'armcuff', 'bridal'],
  ),
  Product(
    id: 'p167',
    name: 'Statement Necklace',
    brand: 'Siva Silks',
    category: 'Jewellery',
    price: 2799,
    imageUrl:
        'https://images.unsplash.com/photo-1515562141207-7a88fb7ce338?w=600&q=70',
    additionalImages: [
      'https://images.unsplash.com/photo-1515562141207-7a88fb7ce338?w=600',
      'https://images.unsplash.com/photo-1573408301185-9519f94815b7?w=600'
    ],
    description:
        'Premium quality Statement Necklace from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 167,
    isFeatured: true,
    tags: ['statement', 'necklace', 'party'],
  ),
  Product(
    id: 'p168',
    name: 'Potli Bag',
    brand: 'Siva Silks',
    category: 'Accessories',
    price: 1199,
    originalPrice: 1700,
    imageUrl: 'https://images.unsplash.com/photo-1548036328-c9fa89d128fa?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1584917865442-de89df76afd3?w=600'
    ],
    description:
        'Premium quality Potli Bag from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 234,
    isNew: true,
    tags: ['potli', 'bag', 'ethnic'],
  ),
  Product(
    id: 'p169',
    name: 'Silk Stole',
    brand: 'Siva Silks',
    category: 'Accessories',
    price: 1499,
    imageUrl:
        'https://images.unsplash.com/photo-1584917865442-de89df76afd3?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1548036328-c9fa89d128fa?w=600'
    ],
    description:
        'Premium quality Silk Stole from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 198,
    tags: ['stole', 'silk', 'casual'],
  ),
  Product(
    id: 'p170',
    name: 'Embroidered Wallet',
    brand: 'Siva Silks',
    category: 'Accessories',
    price: 899,
    originalPrice: 1299,
    imageUrl: 'https://images.unsplash.com/photo-1548036328-c9fa89d128fa?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1584917865442-de89df76afd3?w=600'
    ],
    description:
        'Premium quality Embroidered Wallet from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.3,
    reviewCount: 289,
    isNew: true,
    tags: ['wallet', 'embroidered'],
  ),
  Product(
    id: 'p171',
    name: 'Hair Accessories Set',
    brand: 'Siva Silks',
    category: 'Accessories',
    price: 699,
    imageUrl:
        'https://images.unsplash.com/photo-1584917865442-de89df76afd3?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1548036328-c9fa89d128fa?w=600'
    ],
    description:
        'Premium quality Hair Accessories Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 345,
    tags: ['hair', 'accessory'],
  ),
  Product(
    id: 'p172',
    name: 'Zardozi Evening Bag',
    brand: 'Siva Silks',
    category: 'Accessories',
    price: 3499,
    originalPrice: 4900,
    imageUrl: 'https://images.unsplash.com/photo-1548036328-c9fa89d128fa?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1584917865442-de89df76afd3?w=600'
    ],
    description:
        'Premium quality Zardozi Evening Bag from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 145,
    isNew: true,
    tags: ['evening bag', 'zardozi', 'party'],
  ),
  Product(
    id: 'p173',
    name: 'Cotton Tote Bag',
    brand: 'Siva Silks',
    category: 'Accessories',
    price: 799,
    imageUrl:
        'https://images.unsplash.com/photo-1584917865442-de89df76afd3?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1548036328-c9fa89d128fa?w=600'
    ],
    description:
        'Premium quality Cotton Tote Bag from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.2,
    reviewCount: 412,
    tags: ['tote', 'cotton', 'casual'],
  ),
  Product(
    id: 'p174',
    name: 'Silk Belt',
    brand: 'Siva Silks',
    category: 'Accessories',
    price: 999,
    originalPrice: 1400,
    imageUrl: 'https://images.unsplash.com/photo-1548036328-c9fa89d128fa?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1584917865442-de89df76afd3?w=600'
    ],
    description:
        'Premium quality Silk Belt from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 234,
    isNew: true,
    tags: ['belt', 'silk', 'ethnic'],
  ),
  Product(
    id: 'p175',
    name: 'Pashmina Shawl',
    brand: 'Siva Silks',
    category: 'Accessories',
    price: 4999,
    imageUrl:
        'https://images.unsplash.com/photo-1584917865442-de89df76afd3?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1548036328-c9fa89d128fa?w=600'
    ],
    description:
        'Premium quality Pashmina Shawl from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.8,
    reviewCount: 112,
    isFeatured: true,
    tags: ['pashmina', 'shawl', 'winter'],
  ),
  Product(
    id: 'p176',
    name: 'Embroidered Headband',
    brand: 'Siva Silks',
    category: 'Accessories',
    price: 549,
    originalPrice: 790,
    imageUrl: 'https://images.unsplash.com/photo-1548036328-c9fa89d128fa?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1584917865442-de89df76afd3?w=600'
    ],
    description:
        'Premium quality Embroidered Headband from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.3,
    reviewCount: 345,
    isNew: true,
    tags: ['headband', 'embroidered'],
  ),
  Product(
    id: 'p177',
    name: 'Bridal Hand Bag',
    brand: 'Siva Silks',
    category: 'Accessories',
    price: 2999,
    imageUrl:
        'https://images.unsplash.com/photo-1584917865442-de89df76afd3?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1548036328-c9fa89d128fa?w=600'
    ],
    description:
        'Premium quality Bridal Hand Bag from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 167,
    tags: ['handbag', 'bridal'],
  ),
  Product(
    id: 'p178',
    name: 'Rajasthani Sling Bag',
    brand: 'Siva Silks',
    category: 'Accessories',
    price: 1699,
    originalPrice: 2400,
    imageUrl: 'https://images.unsplash.com/photo-1548036328-c9fa89d128fa?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1584917865442-de89df76afd3?w=600'
    ],
    description:
        'Premium quality Rajasthani Sling Bag from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 198,
    isNew: true,
    tags: ['sling', 'rajasthani'],
  ),
  Product(
    id: 'p179',
    name: 'Silk Saree Bag',
    brand: 'Siva Silks',
    category: 'Accessories',
    price: 1299,
    imageUrl:
        'https://images.unsplash.com/photo-1584917865442-de89df76afd3?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1548036328-c9fa89d128fa?w=600'
    ],
    description:
        'Premium quality Silk Saree Bag from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 234,
    tags: ['saree bag', 'silk'],
  ),
  Product(
    id: 'p180',
    name: 'Beaded Clutch',
    brand: 'Siva Silks',
    category: 'Accessories',
    price: 2199,
    originalPrice: 3100,
    imageUrl: 'https://images.unsplash.com/photo-1548036328-c9fa89d128fa?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1584917865442-de89df76afd3?w=600'
    ],
    description:
        'Premium quality Beaded Clutch from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 156,
    isNew: true,
    tags: ['beaded', 'clutch', 'party'],
  ),
  Product(
    id: 'p181',
    name: 'Velvet Jewellery Box',
    brand: 'Siva Silks',
    category: 'Accessories',
    price: 1799,
    imageUrl:
        'https://images.unsplash.com/photo-1584917865442-de89df76afd3?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1548036328-c9fa89d128fa?w=600'
    ],
    description:
        'Premium quality Velvet Jewellery Box from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 189,
    tags: ['jewellery box', 'velvet'],
  ),
  Product(
    id: 'p182',
    name: 'Fancy Tassel Earring Holder',
    brand: 'Siva Silks',
    category: 'Accessories',
    price: 699,
    originalPrice: 999,
    imageUrl: 'https://images.unsplash.com/photo-1548036328-c9fa89d128fa?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1584917865442-de89df76afd3?w=600'
    ],
    description:
        'Premium quality Fancy Tassel Earring Holder from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.3,
    reviewCount: 267,
    isNew: true,
    tags: ['earring holder', 'storage'],
  ),
  Product(
    id: 'p183',
    name: 'Traditional Payal Set',
    brand: 'Siva Silks',
    category: 'Accessories',
    price: 899,
    imageUrl:
        'https://images.unsplash.com/photo-1584917865442-de89df76afd3?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1548036328-c9fa89d128fa?w=600'
    ],
    description:
        'Premium quality Traditional Payal Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 312,
    tags: ['payal', 'anklet', 'traditional'],
  ),
  Product(
    id: 'p184',
    name: 'Mirror Embroidered Pouch',
    brand: 'Siva Silks',
    category: 'Accessories',
    price: 1099,
    originalPrice: 1550,
    imageUrl: 'https://images.unsplash.com/photo-1548036328-c9fa89d128fa?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1584917865442-de89df76afd3?w=600'
    ],
    description:
        'Premium quality Mirror Embroidered Pouch from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 234,
    isNew: true,
    tags: ['pouch', 'mirror work'],
  ),
  Product(
    id: 'p185',
    name: 'Batua Ethnic Purse',
    brand: 'Siva Silks',
    category: 'Accessories',
    price: 1399,
    imageUrl:
        'https://images.unsplash.com/photo-1584917865442-de89df76afd3?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1548036328-c9fa89d128fa?w=600'
    ],
    description:
        'Premium quality Batua Ethnic Purse from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 198,
    tags: ['batua', 'purse', 'ethnic'],
  ),
  Product(
    id: 'p186',
    name: "Girl's Silk Frock",
    brand: 'Siva Silks',
    category: "Kids' Wear",
    price: 1299,
    originalPrice: 1800,
    imageUrl: 'https://images.unsplash.com/photo-1543269664-76bc3997d9ea?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1519278409-1f56fdda7fe5?w=600'
    ],
    description:
        'Premium quality Girl\'s Silk Frock from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 178,
    isNew: true,
    tags: ['frock', 'silk', 'girls'],
  ),
  Product(
    id: 'p187',
    name: "Boy's Cotton Kurta Set",
    brand: 'Siva Silks',
    category: "Kids' Wear",
    price: 999,
    originalPrice: 1400,
    imageUrl: 'https://images.unsplash.com/photo-1519278409-1f56fdda7fe5?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1543269664-76bc3997d9ea?w=600'
    ],
    description:
        'Premium quality Boy\'s Cotton Kurta Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 234,
    tags: ['kurta', 'boys', 'cotton'],
  ),
  Product(
    id: 'p188',
    name: 'Baby Jhabla Set',
    brand: 'Siva Silks',
    category: "Kids' Wear",
    price: 799,
    originalPrice: 1100,
    imageUrl: 'https://images.unsplash.com/photo-1543269664-76bc3997d9ea?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1519278409-1f56fdda7fe5?w=600'
    ],
    description:
        'Premium quality Baby Jhabla Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 312,
    isNew: true,
    tags: ['baby', 'jhabla', 'newborn'],
  ),
  Product(
    id: 'p189',
    name: "Girl's Anarkali Dress",
    brand: 'Siva Silks',
    category: "Kids' Wear",
    price: 1799,
    originalPrice: 2500,
    imageUrl: 'https://images.unsplash.com/photo-1519278409-1f56fdda7fe5?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1543269664-76bc3997d9ea?w=600'
    ],
    description:
        'Premium quality Girl\'s Anarkali Dress from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 145,
    tags: ['anarkali', 'girls', 'festive'],
  ),
  Product(
    id: 'p190',
    name: "Boy's Sherwani Set",
    brand: 'Siva Silks',
    category: "Kids' Wear",
    price: 2499,
    originalPrice: 3500,
    imageUrl: 'https://images.unsplash.com/photo-1543269664-76bc3997d9ea?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1519278409-1f56fdda7fe5?w=600'
    ],
    description:
        'Premium quality Boy\'s Sherwani Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 112,
    isNew: true,
    tags: ['sherwani', 'boys', 'wedding'],
  ),
  Product(
    id: 'p191',
    name: 'Baby Jaipuri Set',
    brand: 'Siva Silks',
    category: "Kids' Wear",
    price: 899,
    originalPrice: 1250,
    imageUrl: 'https://images.unsplash.com/photo-1519278409-1f56fdda7fe5?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1543269664-76bc3997d9ea?w=600'
    ],
    description:
        'Premium quality Baby Jaipuri Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 267,
    tags: ['jaipuri', 'baby', 'printed'],
  ),
  Product(
    id: 'p192',
    name: "Girl's Lehenga Choli",
    brand: 'Siva Silks',
    category: "Kids' Wear",
    price: 2199,
    originalPrice: 3100,
    imageUrl: 'https://images.unsplash.com/photo-1543269664-76bc3997d9ea?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1519278409-1f56fdda7fe5?w=600'
    ],
    description:
        'Premium quality Girl\'s Lehenga Choli from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 134,
    isNew: true,
    tags: ['lehenga', 'girls', 'festive'],
  ),
  Product(
    id: 'p193',
    name: "Boy's Ethnic Kurta Pyjama",
    brand: 'Siva Silks',
    category: "Kids' Wear",
    price: 1299,
    originalPrice: 1800,
    imageUrl: 'https://images.unsplash.com/photo-1519278409-1f56fdda7fe5?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1543269664-76bc3997d9ea?w=600'
    ],
    description:
        'Premium quality Boy\'s Ethnic Kurta Pyjama from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 189,
    tags: ['kurta pyjama', 'boys'],
  ),
  Product(
    id: 'p194',
    name: 'Kids Party Wear Frock',
    brand: 'Siva Silks',
    category: "Kids' Wear",
    price: 1499,
    originalPrice: 2100,
    imageUrl: 'https://images.unsplash.com/photo-1543269664-76bc3997d9ea?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1519278409-1f56fdda7fe5?w=600'
    ],
    description:
        'Premium quality Kids Party Wear Frock from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 156,
    isNew: true,
    tags: ['party', 'frock', 'girls'],
  ),
  Product(
    id: 'p195',
    name: 'Toddler Dhoti Set',
    brand: 'Siva Silks',
    category: "Kids' Wear",
    price: 699,
    originalPrice: 999,
    imageUrl: 'https://images.unsplash.com/photo-1519278409-1f56fdda7fe5?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1543269664-76bc3997d9ea?w=600'
    ],
    description:
        'Premium quality Toddler Dhoti Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 234,
    tags: ['toddler', 'dhoti', 'boys'],
  ),
  Product(
    id: 'p196',
    name: 'Kids Cotton Salwar Set',
    brand: 'Siva Silks',
    category: "Kids' Wear",
    price: 1099,
    originalPrice: 1550,
    imageUrl: 'https://images.unsplash.com/photo-1543269664-76bc3997d9ea?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1519278409-1f56fdda7fe5?w=600'
    ],
    description:
        'Premium quality Kids Cotton Salwar Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 198,
    isNew: true,
    tags: ['salwar', 'kids', 'cotton'],
  ),
  Product(
    id: 'p197',
    name: "Girl's Half Saree Set",
    brand: 'Siva Silks',
    category: "Kids' Wear",
    price: 2999,
    originalPrice: 4200,
    imageUrl: 'https://images.unsplash.com/photo-1519278409-1f56fdda7fe5?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1543269664-76bc3997d9ea?w=600'
    ],
    description:
        'Premium quality Girl\'s Half Saree Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.8,
    reviewCount: 89,
    tags: ['half saree', 'girls', 'teen'],
  ),
  Product(
    id: 'p198',
    name: "Boy's Pathani Suit",
    brand: 'Siva Silks',
    category: "Kids' Wear",
    price: 1799,
    originalPrice: 2500,
    imageUrl: 'https://images.unsplash.com/photo-1543269664-76bc3997d9ea?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1519278409-1f56fdda7fe5?w=600'
    ],
    description:
        'Premium quality Boy\'s Pathani Suit from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 134,
    isNew: true,
    tags: ['pathani', 'boys', 'ethnic'],
  ),
  Product(
    id: 'p199',
    name: 'Kids Navratri Chaniya',
    brand: 'Siva Silks',
    category: "Kids' Wear",
    price: 1599,
    originalPrice: 2200,
    imageUrl: 'https://images.unsplash.com/photo-1519278409-1f56fdda7fe5?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1543269664-76bc3997d9ea?w=600'
    ],
    description:
        'Premium quality Kids Navratri Chaniya from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 167,
    tags: ['navratri', 'chaniya', 'girls'],
  ),
  Product(
    id: 'p200',
    name: 'Baby Kimono Onesie',
    brand: 'Siva Silks',
    category: "Kids' Wear",
    price: 699,
    originalPrice: 990,
    imageUrl: 'https://images.unsplash.com/photo-1543269664-76bc3997d9ea?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1519278409-1f56fdda7fe5?w=600'
    ],
    description:
        'Premium quality Baby Kimono Onesie from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 289,
    isNew: true,
    tags: ['baby', 'kimono', 'comfortable'],
  ),
  Product(
    id: 'p201',
    name: 'School Uniform Set',
    brand: 'Siva Silks',
    category: "Kids' Wear",
    price: 1199,
    originalPrice: 1700,
    imageUrl: 'https://images.unsplash.com/photo-1519278409-1f56fdda7fe5?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1543269664-76bc3997d9ea?w=600'
    ],
    description:
        'Premium quality School Uniform Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.3,
    reviewCount: 345,
    tags: ['school', 'uniform'],
  ),
  Product(
    id: 'p202',
    name: 'Kids Ethnic Jacket Set',
    brand: 'Siva Silks',
    category: "Kids' Wear",
    price: 1899,
    originalPrice: 2650,
    imageUrl: 'https://images.unsplash.com/photo-1543269664-76bc3997d9ea?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1519278409-1f56fdda7fe5?w=600'
    ],
    description:
        'Premium quality Kids Ethnic Jacket Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 145,
    isNew: true,
    tags: ['jacket', 'ethnic', 'festive'],
  ),
  Product(
    id: 'p203',
    name: "Teen Boy's Formal Suit",
    brand: 'Siva Silks',
    category: "Kids' Wear",
    price: 3499,
    originalPrice: 4900,
    imageUrl: 'https://images.unsplash.com/photo-1519278409-1f56fdda7fe5?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1543269664-76bc3997d9ea?w=600'
    ],
    description:
        'Premium quality Teen Boy\'s Formal Suit from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 89,
    tags: ['formal', 'teen', 'boys'],
  ),
  Product(
    id: 'p204',
    name: 'Kalamkari Wall Hanging',
    brand: 'Siva Silks',
    category: 'Home Decor',
    price: 1999,
    originalPrice: 2800,
    imageUrl:
        'https://images.unsplash.com/photo-1586023492125-27b2c045efd7?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1555041469-a786023492125-27b2c045efd7?w=600'
    ],
    description:
        'Premium quality Kalamkari Wall Hanging from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 134,
    isNew: true,
    tags: ['kalamkari', 'wall art', 'decor'],
  ),
  Product(
    id: 'p205',
    name: 'Embroidered Cushion Set',
    brand: 'Siva Silks',
    category: 'Home Decor',
    price: 1499,
    imageUrl:
        'https://images.unsplash.com/photo-1555041469-a786023492125-27b2c045efd7?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1586023492125-27b2c045efd7?w=600'
    ],
    description:
        'Premium quality Embroidered Cushion Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 198,
    tags: ['cushion', 'embroidered', 'home'],
  ),
  Product(
    id: 'p206',
    name: 'Silk Curtain Pair',
    brand: 'Siva Silks',
    category: 'Home Decor',
    price: 3999,
    originalPrice: 5500,
    imageUrl:
        'https://images.unsplash.com/photo-1586023492125-27b2c045efd7?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1555041469-a786023492125-27b2c045efd7?w=600'
    ],
    description:
        'Premium quality Silk Curtain Pair from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 112,
    isNew: true,
    tags: ['curtain', 'silk', 'home'],
  ),
  Product(
    id: 'p207',
    name: 'Madhubani Painting Print',
    brand: 'Siva Silks',
    category: 'Home Decor',
    price: 2499,
    imageUrl:
        'https://images.unsplash.com/photo-1555041469-a786023492125-27b2c045efd7?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1586023492125-27b2c045efd7?w=600'
    ],
    description:
        'Premium quality Madhubani Painting Print from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 89,
    tags: ['madhubani', 'art', 'decor'],
  ),
  Product(
    id: 'p208',
    name: 'Handloom Cotton Towel Set',
    brand: 'Siva Silks',
    category: 'Home Decor',
    price: 799,
    originalPrice: 1100,
    imageUrl:
        'https://images.unsplash.com/photo-1586023492125-27b2c045efd7?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1555041469-a786023492125-27b2c045efd7?w=600'
    ],
    description:
        'Premium quality Handloom Cotton Towel Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 345,
    isNew: true,
    tags: ['towel', 'cotton', 'handloom'],
  ),
  Product(
    id: 'p209',
    name: 'Block Print Pillow Cover Set',
    brand: 'Siva Silks',
    category: 'Home Decor',
    price: 1299,
    imageUrl:
        'https://images.unsplash.com/photo-1555041469-a786023492125-27b2c045efd7?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1586023492125-27b2c045efd7?w=600'
    ],
    description:
        'Premium quality Block Print Pillow Cover Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 234,
    tags: ['pillow', 'block print'],
  ),
  Product(
    id: 'p210',
    name: 'Brass Dhiya Set',
    brand: 'Siva Silks',
    category: 'Home Decor',
    price: 1199,
    originalPrice: 1700,
    imageUrl:
        'https://images.unsplash.com/photo-1586023492125-27b2c045efd7?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1555041469-a786023492125-27b2c045efd7?w=600'
    ],
    description:
        'Premium quality Brass Dhiya Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 178,
    isNew: true,
    tags: ['dhiya', 'brass', 'puja'],
  ),
  Product(
    id: 'p211',
    name: 'Zari Sofa Runner',
    brand: 'Siva Silks',
    category: 'Home Decor',
    price: 2199,
    imageUrl:
        'https://images.unsplash.com/photo-1555041469-a786023492125-27b2c045efd7?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1586023492125-27b2c045efd7?w=600'
    ],
    description:
        'Premium quality Zari Sofa Runner from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 145,
    tags: ['sofa runner', 'zari'],
  ),
  Product(
    id: 'p212',
    name: 'Hand Painted Pot',
    brand: 'Siva Silks',
    category: 'Home Decor',
    price: 899,
    originalPrice: 1250,
    imageUrl:
        'https://images.unsplash.com/photo-1586023492125-27b2c045efd7?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1555041469-a786023492125-27b2c045efd7?w=600'
    ],
    description:
        'Premium quality Hand Painted Pot from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 267,
    isNew: true,
    tags: ['pot', 'hand painted', 'decor'],
  ),
  Product(
    id: 'p213',
    name: 'Wooden Handicraft Box',
    brand: 'Siva Silks',
    category: 'Home Decor',
    price: 1799,
    imageUrl:
        'https://images.unsplash.com/photo-1555041469-a786023492125-27b2c045efd7?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1586023492125-27b2c045efd7?w=600'
    ],
    description:
        'Premium quality Wooden Handicraft Box from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 156,
    tags: ['wooden', 'handicraft', 'box'],
  ),
  Product(
    id: 'p214',
    name: 'Phulkari Cushion Cover',
    brand: 'Siva Silks',
    category: 'Home Decor',
    price: 1099,
    originalPrice: 1550,
    imageUrl:
        'https://images.unsplash.com/photo-1586023492125-27b2c045efd7?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1555041469-a786023492125-27b2c045efd7?w=600'
    ],
    description:
        'Premium quality Phulkari Cushion Cover from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.4,
    reviewCount: 189,
    isNew: true,
    tags: ['phulkari', 'cushion', 'home'],
  ),
  Product(
    id: 'p215',
    name: 'Door Hanging Toran',
    brand: 'Siva Silks',
    category: 'Home Decor',
    price: 799,
    imageUrl:
        'https://images.unsplash.com/photo-1555041469-a786023492125-27b2c045efd7?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1586023492125-27b2c045efd7?w=600'
    ],
    description:
        'Premium quality Door Hanging Toran from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 312,
    tags: ['toran', 'decor', 'traditional'],
  ),
  Product(
    id: 'p216',
    name: 'Embroidered Tablecloth',
    brand: 'Siva Silks',
    category: 'Home Decor',
    price: 2299,
    originalPrice: 3200,
    imageUrl:
        'https://images.unsplash.com/photo-1586023492125-27b2c045efd7?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1555041469-a786023492125-27b2c045efd7?w=600'
    ],
    description:
        'Premium quality Embroidered Tablecloth from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 145,
    isNew: true,
    tags: ['tablecloth', 'embroidered'],
  ),
  Product(
    id: 'p217',
    name: 'Handmade Diwan Set',
    brand: 'Siva Silks',
    category: 'Home Decor',
    price: 5999,
    imageUrl:
        'https://images.unsplash.com/photo-1555041469-a786023492125-27b2c045efd7?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1586023492125-27b2c045efd7?w=600'
    ],
    description:
        'Premium quality Handmade Diwan Set from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.7,
    reviewCount: 78,
    tags: ['diwan', 'handmade', 'furniture'],
  ),
  Product(
    id: 'p218',
    name: 'Terracotta Candle Stand',
    brand: 'Siva Silks',
    category: 'Home Decor',
    price: 1299,
    originalPrice: 1800,
    imageUrl:
        'https://images.unsplash.com/photo-1586023492125-27b2c045efd7?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1555041469-a786023492125-27b2c045efd7?w=600'
    ],
    description:
        'Premium quality Terracotta Candle Stand from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 167,
    isNew: true,
    tags: ['candle', 'terracotta', 'decor'],
  ),
  Product(
    id: 'p219',
    name: 'Jaipuri Print Bedsheet',
    brand: 'Siva Silks',
    category: 'Home Decor',
    price: 1599,
    imageUrl:
        'https://images.unsplash.com/photo-1555041469-a786023492125-27b2c045efd7?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1586023492125-27b2c045efd7?w=600'
    ],
    description:
        'Premium quality Jaipuri Print Bedsheet from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.5,
    reviewCount: 234,
    tags: ['bedsheet', 'jaipuri', 'cotton'],
  ),
  Product(
    id: 'p220',
    name: 'Ethnic Lamp Shade',
    brand: 'Siva Silks',
    category: 'Home Decor',
    price: 2499,
    originalPrice: 3500,
    imageUrl:
        'https://images.unsplash.com/photo-1586023492125-27b2c045efd7?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1555041469-a786023492125-27b2c045efd7?w=600'
    ],
    description:
        'Premium quality Ethnic Lamp Shade from Siva Silks. Expertly crafted with finest materials.',
    sizes: ['S', 'M', 'L', 'XL'],
    colors: ['Standard'],
    rating: 4.6,
    reviewCount: 123,
    isNew: true,
    tags: ['lamp shade', 'ethnic', 'home'],
  ),
  // ── Kids Footwear ─────────────────────────────────────────────────────────
  Product(
    id: 'p221',
    name: 'Kids Velcro Sports Sneakers',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 999,
    originalPrice: 1399,
    imageUrl:
        'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600&q=80',
    additionalImages: [
      'https://images.unsplash.com/photo-1460353581641-37baddab0fa2?w=600&q=80',
      'https://images.unsplash.com/photo-1491553895911-0055eca6402d?w=600&q=80',
    ],
    description:
        'Lightweight kids sneakers with easy dual velcro straps, breathable mesh upper, and non-slip cushioned sole for active playtime.',
    sizes: ['IND 8C', 'IND 9C', 'IND 10C', 'IND 11C', 'IND 12C', 'IND 13C', 'IND 1'],
    colors: ['Crimson Red', 'Navy Blue', 'White'],
    rating: 4.7,
    reviewCount: 218,
    isNew: true,
    isFeatured: true,
    tags: ['kids', 'sneakers', 'sports', 'footwear', 'velcro'],
  ),
  Product(
    id: 'p222',
    name: 'Junior Festive Gold Mojari',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 899,
    originalPrice: 1299,
    imageUrl:
        'https://images.unsplash.com/photo-1603808033192-082d69e9d367?w=600&q=80',
    additionalImages: [
      'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600&q=80',
      'https://images.unsplash.com/photo-1512374382149-233c42b6a83b?w=600&q=80',
    ],
    description:
        'Handcrafted kids ethnic mojari with soft cushioned lining and golden thread detailing, ideal for weddings, festivals, and pattu wear.',
    sizes: ['IND 8C', 'IND 9C', 'IND 10C', 'IND 11C', 'IND 12C', 'IND 13C'],
    colors: ['Gold', 'Maroon', 'Ivory'],
    rating: 4.8,
    reviewCount: 164,
    isFeatured: true,
    tags: ['kids', 'mojari', 'ethnic', 'festive', 'footwear'],
  ),
  Product(
    id: 'p223',
    name: 'Girls Glitter Mary Jane Flats',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 799,
    originalPrice: 1099,
    imageUrl:
        'https://images.unsplash.com/photo-1460353581641-37baddab0fa2?w=600&q=80',
    additionalImages: [
      'https://images.unsplash.com/photo-1603808033192-082d69e9d367?w=600&q=80',
      'https://images.unsplash.com/photo-1491553895911-0055eca6402d?w=600&q=80',
    ],
    description:
        'Sparkling party ballerinas for girls featuring an ankle strap buckle, padded footbed, and flexible anti-skid TPR outsole.',
    sizes: ['IND 8C', 'IND 9C', 'IND 10C', 'IND 11C', 'IND 12C', 'IND 13C', 'IND 1'],
    colors: ['Rose Gold', 'Silver', 'Champagne'],
    rating: 4.6,
    reviewCount: 192,
    isNew: true,
    tags: ['kids', 'girls', 'flats', 'party', 'footwear'],
  ),
  Product(
    id: 'p224',
    name: 'Boys Silk Kurta Jutti',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 849,
    imageUrl:
        'https://images.unsplash.com/photo-1512374382149-233c42b6a83b?w=600&q=80',
    additionalImages: [
      'https://images.unsplash.com/photo-1603808033192-082d69e9d367?w=600&q=80',
      'https://images.unsplash.com/photo-1542385262-cdf06b302c2c?w=600&q=80',
    ],
    description:
        'Classic boys ethnic jutti designed to pair with silk dhoti and kurta sets. Extra soft heel counter prevents shoe bites.',
    sizes: ['IND 9C', 'IND 10C', 'IND 11C', 'IND 12C', 'IND 13C', 'IND 1', 'IND 2'],
    colors: ['Cream', 'Tan', 'Royal Blue'],
    rating: 4.5,
    reviewCount: 141,
    tags: ['kids', 'boys', 'jutti', 'ethnic', 'footwear'],
  ),
  Product(
    id: 'p225',
    name: 'Kids Cushion Running Shoes',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 1199,
    originalPrice: 1599,
    imageUrl:
        'https://images.unsplash.com/photo-1491553895911-0055eca6402d?w=600&q=80',
    additionalImages: [
      'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600&q=80',
      'https://images.unsplash.com/photo-1460353581641-37baddab0fa2?w=600&q=80',
    ],
    description:
        'High-rebound EVA midsole running shoes built for school sports and everyday running with breathable knit fabric.',
    sizes: ['IND 10C', 'IND 11C', 'IND 12C', 'IND 13C', 'IND 1', 'IND 2'],
    colors: ['Black/Volt', 'Sky Blue', 'Grey/Orange'],
    rating: 4.7,
    reviewCount: 276,
    isFeatured: true,
    tags: ['kids', 'running', 'sports', 'shoes', 'footwear'],
  ),
  Product(
    id: 'p226',
    name: 'Kids Pastel Velcro Sandals',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 599,
    imageUrl:
        'https://images.unsplash.com/photo-1603808033192-082d69e9d367?w=600&fit=crop',
    additionalImages: [
      'https://images.unsplash.com/photo-1542385262-cdf06b302c2c?w=600&q=80',
      'https://images.unsplash.com/photo-1460353581641-37baddab0fa2?w=600&q=80',
    ],
    description:
        'Everyday breathable open-toe sandals for kids with adjustable hook-and-loop closures and soft contoured footbed.',
    sizes: ['IND 7C', 'IND 8C', 'IND 9C', 'IND 10C', 'IND 11C', 'IND 12C'],
    colors: ['Mint Green', 'Blush Pink', 'Yellow'],
    rating: 4.4,
    reviewCount: 185,
    isNew: true,
    tags: ['kids', 'sandals', 'casual', 'footwear'],
  ),
  Product(
    id: 'p227',
    name: 'Junior Leather Loafers',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 1299,
    originalPrice: 1699,
    imageUrl:
        'https://images.unsplash.com/photo-1542385262-cdf06b302c2c?w=600&q=80',
    additionalImages: [
      'https://images.unsplash.com/photo-1512374382149-233c42b6a83b?w=600&q=80',
      'https://images.unsplash.com/photo-1629937757554-84e1271f0507?w=600&q=80',
    ],
    description:
        'Smart slip-on loafers for boys and juniors crafted with supple synthetic leather and memory-foam insole for festive and formal outings.',
    sizes: ['IND 10C', 'IND 11C', 'IND 12C', 'IND 13C', 'IND 1', 'IND 2'],
    colors: ['Tan Brown', 'Classic Black', 'Navy'],
    rating: 4.6,
    reviewCount: 119,
    tags: ['kids', 'junior', 'loafers', 'formal', 'footwear'],
  ),
  Product(
    id: 'p228',
    name: 'Girls Embroidered Ethnic Jutti',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 749,
    originalPrice: 999,
    imageUrl:
        'https://images.unsplash.com/photo-1614594678451-41c1bf1ba45e?w=600&q=80',
    additionalImages: [
      'https://images.unsplash.com/photo-1603808033192-082d69e9d367?w=600&q=80',
      'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600&q=80',
    ],
    description:
        'Colourful silk-embroidered ethnic jutti for girls, tailored with soft inner padding to match pattu pavadai and lehenga sets.',
    sizes: ['IND 8C', 'IND 9C', 'IND 10C', 'IND 11C', 'IND 12C', 'IND 13C'],
    colors: ['Magenta', 'Turquoise', 'Gold'],
    rating: 4.8,
    reviewCount: 204,
    isNew: true,
    tags: ['kids', 'girls', 'jutti', 'ethnic', 'footwear'],
  ),
  Product(
    id: 'p229',
    name: 'Kids Waterproof Rain Clogs',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 499,
    imageUrl:
        'https://images.unsplash.com/photo-1512374382149-233c42b6a83b?w=600&fit=crop',
    additionalImages: [
      'https://images.unsplash.com/photo-1491553895911-0055eca6402d?w=600&q=80',
      'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600&q=80',
    ],
    description:
        'Ultra-light waterproof EVA clogs for kids with pivoting heel strap, quick-dry ventilation ports, and anti-slip traction.',
    sizes: ['IND 7C', 'IND 8C', 'IND 9C', 'IND 10C', 'IND 11C', 'IND 12C', 'IND 13C'],
    colors: ['Cobalt Blue', 'Lime Green', 'Coral'],
    rating: 4.5,
    reviewCount: 312,
    tags: ['kids', 'clogs', 'waterproof', 'casual', 'footwear'],
  ),
  Product(
    id: 'p230',
    name: 'Boys Classic Canvas Sneakers',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 899,
    originalPrice: 1199,
    imageUrl:
        'https://images.unsplash.com/photo-1629937757554-84e1271f0507?w=600&q=80',
    additionalImages: [
      'https://images.unsplash.com/photo-1614594678451-41c1bf1ba45e?w=600&q=80',
      'https://images.unsplash.com/photo-1491553895911-0055eca6402d?w=600&q=80',
    ],
    description:
        'Durable canvas low-top sneakers with reinforced rubber toe cap and cushioned insole for daily casual wear.',
    sizes: ['IND 9C', 'IND 10C', 'IND 11C', 'IND 12C', 'IND 13C', 'IND 1', 'IND 2'],
    colors: ['Charcoal Black', 'Denim Blue', 'Olive'],
    rating: 4.6,
    reviewCount: 158,
    isNew: true,
    tags: ['kids', 'boys', 'canvas', 'sneakers', 'footwear'],
  ),
  Product(
    id: 'p231',
    name: 'Kids Zari Work Kolhapuri Sandals',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 699,
    imageUrl:
        'https://images.unsplash.com/photo-1603808033192-082d69e9d367?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1542385262-cdf06b302c2c?w=600&q=80',
      'https://images.unsplash.com/photo-1512374382149-233c42b6a83b?w=600&q=80',
    ],
    description:
        'Traditional kids Kolhapuri sandals with braided zari strap and soft cushioned sole for temple visits and family celebrations.',
    sizes: ['IND 8C', 'IND 9C', 'IND 10C', 'IND 11C', 'IND 12C', 'IND 13C'],
    colors: ['Antique Gold', 'Tan', 'Copper'],
    rating: 4.5,
    reviewCount: 133,
    tags: ['kids', 'kolhapuri', 'sandals', 'ethnic', 'footwear'],
  ),
  Product(
    id: 'p232',
    name: 'Girls Pearl Strap Festive Sandals',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 949,
    originalPrice: 1299,
    imageUrl:
        'https://images.unsplash.com/photo-1460353581641-37baddab0fa2?w=600&fit=crop',
    additionalImages: [
      'https://images.unsplash.com/photo-1603808033192-082d69e9d367?w=600&q=80',
      'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600&q=80',
    ],
    description:
        'Elegant pearl-embellished festive sandals for girls with back zip closure, gentle arch support, and sparkly finish.',
    sizes: ['IND 8C', 'IND 9C', 'IND 10C', 'IND 11C', 'IND 12C', 'IND 13C', 'IND 1'],
    colors: ['Pearl White', 'Peach', 'Gold'],
    rating: 4.7,
    reviewCount: 179,
    isFeatured: true,
    tags: ['kids', 'girls', 'sandals', 'festive', 'footwear'],
  ),
  Product(
    id: 'p233',
    name: 'Kids High-Top Street Sneakers',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 1399,
    originalPrice: 1799,
    imageUrl:
        'https://images.unsplash.com/photo-1614594678451-41c1bf1ba45e?w=600&fit=crop',
    additionalImages: [
      'https://images.unsplash.com/photo-1629937757554-84e1271f0507?w=600&q=80',
      'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600&q=80',
    ],
    description:
        'Trendy high-top street sneakers for kids with padded ankle collar, side zip for easy wear, and grippy rubber cupsole.',
    sizes: ['IND 10C', 'IND 11C', 'IND 12C', 'IND 13C', 'IND 1', 'IND 2'],
    colors: ['Slate Grey/Black', 'Red/White', 'Mustard'],
    rating: 4.8,
    reviewCount: 147,
    isNew: true,
    tags: ['kids', 'sneakers', 'hightop', 'casual', 'footwear'],
  ),
  Product(
    id: 'p234',
    name: 'Junior School Black Lace-Up Shoes',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 799,
    imageUrl:
        'https://images.unsplash.com/photo-1629937757554-84e1271f0507?w=600&fit=crop',
    additionalImages: [
      'https://images.unsplash.com/photo-1542385262-cdf06b302c2c?w=600&q=80',
      'https://images.unsplash.com/photo-1512374382149-233c42b6a83b?w=600&q=80',
    ],
    description:
        'Sturdy everyday school uniform shoes with scuff-resistant upper, breathable inner lining, and shock-absorbing sole.',
    sizes: ['IND 9C', 'IND 10C', 'IND 11C', 'IND 12C', 'IND 13C', 'IND 1', 'IND 2'],
    colors: ['Jet Black'],
    rating: 4.5,
    reviewCount: 289,
    tags: ['kids', 'junior', 'school', 'formal', 'footwear'],
  ),
  Product(
    id: 'p235',
    name: 'Kids Soft Memory Foam Slip-Ons',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 649,
    originalPrice: 899,
    imageUrl:
        'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600&fit=crop',
    additionalImages: [
      'https://images.unsplash.com/photo-1491553895911-0055eca6402d?w=600&q=80',
      'https://images.unsplash.com/photo-1460353581641-37baddab0fa2?w=600&q=80',
    ],
    description:
        'Laceless stretch-knit slip-on shoes for kids with pillowy memory foam footbed for effortless all-day comfort.',
    sizes: ['IND 8C', 'IND 9C', 'IND 10C', 'IND 11C', 'IND 12C', 'IND 13C'],
    colors: ['Teal', 'Navy', 'Lavender'],
    rating: 4.6,
    reviewCount: 211,
    isNew: true,
    tags: ['kids', 'slipon', 'casual', 'comfortable', 'footwear'],
  ),
  Product(
    id: 'p236',
    name: 'Girls Velvet Party Ballerinas',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 899,
    originalPrice: 1199,
    imageUrl:
        'https://images.unsplash.com/photo-1491553895911-0055eca6402d?w=600&fit=crop',
    additionalImages: [
      'https://images.unsplash.com/photo-1460353581641-37baddab0fa2?w=600&q=80',
      'https://images.unsplash.com/photo-1603808033192-082d69e9d367?w=600&q=80',
    ],
    description:
        'Plush velvet ballerinas adorned with a satin bow and cushioned collar, crafted for girls party dresses and festive occasions.',
    sizes: ['IND 8C', 'IND 9C', 'IND 10C', 'IND 11C', 'IND 12C', 'IND 13C'],
    colors: ['Burgundy', 'Midnight Blue', 'Blush'],
    rating: 4.7,
    reviewCount: 146,
    tags: ['kids', 'girls', 'ballerinas', 'party', 'footwear'],
  ),
  Product(
    id: 'p237',
    name: 'Kids Outdoor Trekking Sandals',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 999,
    originalPrice: 1349,
    imageUrl:
        'https://images.unsplash.com/photo-1542385262-cdf06b302c2c?w=600&fit=crop',
    additionalImages: [
      'https://images.unsplash.com/photo-1603808033192-082d69e9d367?w=600&q=80',
      'https://images.unsplash.com/photo-1512374382149-233c42b6a83b?w=600&q=80',
    ],
    description:
        'Closed-toe protective outdoor sandals for kids with dual velcro lock straps and rugged deep-lug rubber sole.',
    sizes: ['IND 9C', 'IND 10C', 'IND 11C', 'IND 12C', 'IND 13C', 'IND 1', 'IND 2'],
    colors: ['Olive/Orange', 'Charcoal/Blue'],
    rating: 4.6,
    reviewCount: 162,
    tags: ['kids', 'sandals', 'outdoor', 'sports', 'footwear'],
  ),
  Product(
    id: 'p238',
    name: 'Boys Tan Ethnic Nagra Shoes',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 949,
    imageUrl:
        'https://images.unsplash.com/photo-1512374382149-233c42b6a83b?w=600&q=80',
    additionalImages: [
      'https://images.unsplash.com/photo-1603808033192-082d69e9d367?w=600&q=80',
      'https://images.unsplash.com/photo-1542385262-cdf06b302c2c?w=600&q=80',
    ],
    description:
        'Traditional curved-toe boys Nagra shoes with fine stitch work and soft cushioned insole for weddings and festive ceremonies.',
    sizes: ['IND 9C', 'IND 10C', 'IND 11C', 'IND 12C', 'IND 13C', 'IND 1'],
    colors: ['Tan', 'Brown', 'Ivory'],
    rating: 4.7,
    reviewCount: 138,
    isNew: true,
    tags: ['kids', 'boys', 'nagra', 'ethnic', 'footwear'],
  ),
  Product(
    id: 'p239',
    name: 'Kids Colourblock Skate Shoes',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 1149,
    originalPrice: 1499,
    imageUrl:
        'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=600',
    additionalImages: [
      'https://images.unsplash.com/photo-1614594678451-41c1bf1ba45e?w=600&q=80',
      'https://images.unsplash.com/photo-1629937757554-84e1271f0507?w=600&q=80',
    ],
    description:
        'Vibrant colourblock skate-inspired sneakers for kids featuring padded tongue, durable suede-finish panels, and flat vulcanized grip sole.',
    sizes: ['IND 9C', 'IND 10C', 'IND 11C', 'IND 12C', 'IND 13C', 'IND 1', 'IND 2'],
    colors: ['Blue/White/Red', 'Green/White', 'Black/White'],
    rating: 4.5,
    reviewCount: 174,
    tags: ['kids', 'skate', 'sneakers', 'casual', 'footwear'],
  ),
  Product(
    id: 'p240',
    name: 'Kids Ankle Zip Winter Boots',
    brand: 'Siva Silks',
    category: 'Footwear',
    price: 1499,
    originalPrice: 1999,
    imageUrl:
        'https://images.unsplash.com/photo-1608256246200-53e635b5b65f?w=600&q=80',
    additionalImages: [
      'https://images.unsplash.com/photo-1629937757554-84e1271f0507?w=600&q=80',
      'https://images.unsplash.com/photo-1542385262-cdf06b302c2c?w=600&q=80',
    ],
    description:
        'Cozy fleece-lined ankle boots for kids with easy side zipper, water-resistant finish, and sturdy lugged outsole.',
    sizes: ['IND 9C', 'IND 10C', 'IND 11C', 'IND 12C', 'IND 13C', 'IND 1', 'IND 2'],
    colors: ['Chestnut Brown', 'Black', 'Tan'],
    rating: 4.8,
    reviewCount: 152,
    isNew: true,
    isFeatured: true,
    tags: ['kids', 'boots', 'winter', 'footwear'],
  ),

//Total new products: 215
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
