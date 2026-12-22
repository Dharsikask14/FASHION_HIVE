# SIVA SILKS — Fashion & Footwear Storefront & Admin Studio

![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-%3E%3D3.0.0-0175C2?logo=dart&logoColor=white)
![Firebase](https://img.shields.io/badge/Firebase-Auth%20%7C%20Firestore%20%7C%20Storage-FFCA28?logo=firebase&logoColor=black)
![Cloudinary](https://img.shields.io/badge/Media-Cloudinary-3448C5?logo=cloudinary&logoColor=white)
![OpenStreetMap](https://img.shields.io/badge/Maps-OpenStreetMap%20(%60flutter_map%60)-7EBC6F?logo=openstreetmap&logoColor=white)

A complete Flutter fashion & footwear mobile application for **Siva Silks** featuring an interactive customer catalog, **Firebase** authentication with database-driven role routing (`admin` vs `user`), **Cloudinary** cloud media uploads, real-time notifications, and **OpenStreetMap** store location discovery.

---

## Key Highlights

### Customer Storefront
| Area | What's Included |
| :--- | :--- |
| **Pre-Login Showcase & Auth** | Animated multi-slide fashion showcase (`WelcomeShowcaseScreen`) + Firebase Auth Login & Sign-Up (`LoginScreen`, `SignUpScreen`) |
| **Home & Editorial Banners** | Auto-sliding offer banners (built-in + live admin-published banners), category quick pills, **Featured** carousel & **All Products** grid |
| **Explore & Smart Search** | Gender filter tabs (`All`, `Women`, `Men`, `Kids`), custom & built-in categories, multi-token search, price range filter & sorting |
| **Product Details** | Interactive multi-angle image gallery, **Trusted** verified badge beside price, Indian footwear/apparel sizing, reviews, native sharing (`share_plus`) & **Featured Products** strip |
| **Wishlist & Live Alerts** | Size-aware wishlist synced to Firestore + real-time notification panel (`NotificationPanel` & Android system alerts) with persisted `isRead` / `readAt` state |
| **Profile & Addresses** | High-res profile photo upload/preview, inline editing, strict 10-digit Indian phone validation (`PhoneUtils`), Saved Addresses CRUD, Password Change & Account Deletion |
| **Shop Info & Store Map** | Tap the shop logo for animated store stats, story, structured **Weekdays / Weekends** hours, team directory & interactive **OpenStreetMap** with place search + Google Maps directions |

### Admin Catalog Studio (`AdminShellScreen`)
| Module | Capabilities |
| :--- | :--- |
| **Live Dashboard** | Real-time counts for **Total Dresses**, **Out-of-Stock Items**, and **Registered Users**, plus blinking red low-stock dot indicators (`stock < 10`) |
| **Add Product** | Upload 2–3 photos directly to Cloudinary, assign gender/category/colors/sizes, auto-calculate discounted price from MRP + %, set stock & enable **Trusted Product** |
| **Manage Catalog** | Search/filter inventory, edit product details, pricing/discounts, stock counts, cloud images, 1-tap **Trusted** toggle button, and delete items |
| **Manage Categories** | Gender-wise product grouping, custom category creation/deletion with icons & accent colors, inline `+10 Stock` restock & low-stock dot alerts |
| **Offer Banners & Alerts** | Upload & publish Cloudinary promotional banners (`ManageBannersScreen`) and broadcast/manage live store notifications (`ManageNotificationsScreen`) |
| **Users & Store Setup** | View registered users & remove accounts (`AdminUsersScreen`), pin exact store coordinates on map (`AdminPinLocationScreen`), and edit the About page (`Edit Store About Page`) |

---

## Design System (`lib/theme/app_theme.dart`)

Clean Material 3 light theme styled with the **Poppins** font family:
- **Primary / Deep Navy:** `#2E5B8A` / `#1C3F66`
- **Secondary Gold:** `#BF9430`
- **Accent Teal / Aqua:** `#2A8F8F`
- **Warm Sand Background:** `#F0EDE6` & crisp white surface cards (`#FFFFFF`)

---

## Project Structure

```text
fashion_app/
├── android/                            # Android project, NotificationChannel (MainActivity.kt) & manifest
├── assets/
│   └── images/                         # Storefront banners, logos & catalog images (162 files)
├── ios/                                # iOS Runner configuration
├── lib/
│   ├── main.dart                       # App entry point, Firebase & App Check init, text-scale wrapper
│   ├── firebase_options.dart           # FlutterFire platform configuration
│   ├── data/
│   │   └── app_state.dart              # Central ChangeNotifier (auth/role resolution, catalog, banners, categories, alerts, about info)
│   ├── models/
│   │   └── models.dart                 # PhoneUtils, Product (with isTrusted), Review, Address, AppUserRecord, StoreCategory, ShopTeamMember, ShopAboutInfo
│   ├── services/
│   │   ├── cloudinary_service.dart     # Product (2–3 images) & banner image upload helper
│   │   └── local_notification_service.dart # MethodChannel bridge for native Android notifications
│   ├── theme/
│   │   └── app_theme.dart              # Navy / Gold / Teal / Sand Material 3 theme
│   ├── widgets/
│   │   ├── low_stock_blink_indicator.dart # Blinking red low-stock dot indicator
│   │   ├── product_card.dart           # Product grid/carousel card with inline price & Trusted badge
│   │   ├── shop_logo.dart              # Shop logo & brand widgets
│   │   ├── shop_logo_button.dart       # AppBar logo button opening ShopInfoScreen
│   │   └── trusted_product_badge.dart    # Verified "Trusted" badge displayed beside price
│   └── screens/
│       ├── splash_screen.dart          # Animated splash screen
│       ├── welcome_showcase_screen.dart # Pre-login fashion showcase carousel
│       ├── auth_screen.dart            # LoginScreen, SignUpScreen & AuthGateScreen
│       ├── main_shell.dart             # Role-based router (AdminStudio vs Customer Home/Explore/Wishlist/Profile)
│       ├── home_screen.dart            # Banners, categories, Featured strip & All Products grid
│       ├── explore_screen.dart         # Multi-filter product explorer
│       ├── product_detail_screen.dart  # Gallery, sizing, reviews, share, Trusted badge & Featured Products
│       ├── profile_screen.dart         # Exports ProfileScreen
│       ├── other_screens.dart          # WishlistScreen, SearchScreen, ProfileScreen & NotificationPanel
│       ├── shop_info_screen.dart       # Store About view & full-screen Edit Store About Page
│       ├── store_location_map_screens.dart # AdminPinLocationScreen & UserViewLocationScreen (OSM + search + directions)
│       └── admin/
│           ├── admin_shell_screen.dart         # Admin navigation shell
│           ├── admin_dashboard_screen.dart     # Live metrics, stock alerts & quick actions
│           ├── add_product_ai_screen.dart      # New product form with Cloudinary upload & Trusted switch
│           ├── manage_catalog_screen.dart      # Catalog editor & 1-tap Trusted button
│           ├── manage_categories_screen.dart   # Gender-grouped categories, restock & low-stock alerts
│           ├── manage_categories_dialog.dart   # Custom category creation dialog
│           ├── manage_banners_screen.dart      # Offer banner publisher & manager
│           ├── manage_notifications_screen.dart # Live notification composer & history
│           └── admin_users_screen.dart         # Registered users list & account removal
├── test/
│   └── widget_test.dart                # Unit & widget tests (PhoneUtils, ShopAboutInfo, notifications, roles, badges)
├── firebase.json                       # Firebase CLI config
├── pubspec.yaml                        # Package dependencies & asset paths
└── README.md
```

---

## Tech Stack

| Layer | Packages / Services |
| :--- | :--- |
| **Framework** | Flutter (Material 3), Dart (`>=3.0.0 <4.0.0`) |
| **Auth & Database** | `firebase_core`, `firebase_auth`, `cloud_firestore`, `firebase_storage`, `firebase_app_check` |
| **Media & Uploads** | `image_picker`, `http` (Cloudinary unsigned preset uploads) |
| **Maps & Geolocation** | `flutter_map`, `latlong2`, `url_launcher`, OpenStreetMap & Nominatim search |
| **Sharing & Icons** | `share_plus`, `cupertino_icons` |

---

## Setup & Running Locally

### Prerequisites
- **Flutter SDK** (3.x+) and **Android Studio / Android SDK** (minSdk 23)
- A configured **Firebase** project (`google-services.json` under `android/app/` and `lib/firebase_options.dart`) with **Email/Password Auth** enabled and admin account(s) registered in Firebase Auth + Firestore (`users/{uid}.role = "admin"` or `admin` collection)
- **Cloudinary** cloud name & unsigned upload preset configured in [cloudinary_service.dart](lib/services/cloudinary_service.dart)

### Commands

```bash
# 1. Install dependencies
flutter pub get

# 2. Static analysis & unit/widget tests
flutter analyze --no-pub
flutter test --no-pub

# 3. Run on a connected Android device
flutter run -d <device-id>

# 4. Build debug APK
flutter build apk --debug
```
