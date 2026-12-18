# Bean & Brew

A coffee-ordering app built with Flutter: a menu loaded from a REST API, a global cart, favorites,
dark mode, notes, and a photo journal with GPS. Everything the user saves survives an app restart.

Final project, Mobile Development (RMPFlutter 3301), Narxoz University.

## Screenshots

| Login | Menu | Product | Cart |
|---|---|---|---|
| ![Login](docs/screenshots/login.png) | ![Menu](docs/screenshots/menu.png) | ![Product](docs/screenshots/detail.png) | ![Cart](docs/screenshots/cart.png) |

| No internet + Retry | Grid | Profile, dark mode | Photo journal |
|---|---|---|---|
| ![Error](docs/screenshots/error.png) | ![Grid](docs/screenshots/grid.png) | ![Profile](docs/screenshots/profile_dark.png) | ![Journal](docs/screenshots/journal.png) |

## Features

- **Login** with loading and error states. Demo account: `student@narxoz.kz` / `123456`.
- **Menu from the network**: spinner, list, error screen with **Retry Connection**; pull-to-refresh.
- **Search** by name, category or tag (300 ms debounce), category filter, sorting, favorites, list or grid.
- **Menu cards** with a round **+** that shows how many are in the cart; a floating **View cart** bar with the count and total.
- **Swipes** (each strip shows an icon and a word), the same in the menu and in Favorites: right = favorite (in Favorites it takes the item off the list, with UNDO), left = quick add to cart.
- **Product screen**: Hero animation, photo carousel, size, quantity, share link.
- **Cart**: pickup info, a compact stepper (at 1 the minus becomes a trash can), quantity 1 to 99 per line, swipe to delete with UNDO, **Clear All** (asks first, then UNDO), price summary, checkout. The badge in the menu updates at once.
- **Order history**: every checkout is saved; **Order again** puts the same drinks back into the cart; delete one order (swipe or trash button) or all of them, with UNDO.
- **Profile**: name, settings in one rounded group (dark mode, photo journal, order history), notes (tick a note as done; delete it with a swipe left or the trash button, with UNDO).
- **One Clear All everywhere** (cart, notes, photo journal, order history): the same red pill next to the section title, the question **Cancel / Clear**, then UNDO.
- **Photo journal**: camera or gallery, GPS coordinates, caption, full-screen view; delete an entry with the trash button (in the list or on the full-screen photo) or a swipe, with UNDO. In a browser the camera starts with the main back camera; the switch button goes front / back in one tap; **0.5× / 1× / 2×** buttons and pinch zoom work like a phone camera (0.5× opens the ultra wide lens when the browser lists it; if the browser cannot zoom, the preview is enlarged and the photo is cropped to match). Photo files of deleted entries and discarded drafts are removed from the phone.
- **Deep links**: `narxoz://store/product/3` opens the product.

## Run

```
flutter pub get
flutter run          # Android emulator, iOS simulator or a phone
flutter test
```

The menu is `api/menu.json` in this repository. To use the FakeStore API instead:

```
flutter run --dart-define=MENU_URL=https://fakestoreapi.com/products
```

Open a deep link on a running Android emulator:

```
adb shell am start -a android.intent.action.VIEW -d "narxoz://store/product/3"
```

## Dependencies

| Package | Why it is used |
|---|---|
| `flutter_bloc`, `equatable` | login (`AuthCubit`) and cart (`CartBloc`); states compared by value |
| `provider` | theme, name, notes, favorites, journal (`ChangeNotifier`) |
| `http` | REST requests for the menu |
| `shared_preferences` | theme, name, notes, cart, favorites, journal (JSON) |
| `flutter_secure_storage` | session token in Keychain (iOS) / KeyStore (Android) |
| `app_links` | deep links `narxoz://store/product/<id>` |
| `image_picker`, `camera` | photos: system camera and gallery; webcam in the browser |
| `web` | crops the photo for the digital zoom of the browser camera |
| `geolocator`, `permission_handler` | GPS position and runtime permissions |
| `path_provider` | folder where journal photos are kept |
| `flutter_launcher_icons`, `flutter_native_splash` (dev) | app icon and launch screen |
| `camera_platform_interface` (dev) | a fake camera for the camera screen tests |

## Architecture

The UI reads state from a bloc or provider; these use services and models. Screens never call HTTP
or the disk directly; the menu and deep-link screens load their data through `ProductService`.

```
lib/
  main.dart     loads saved settings before runApp(), registers blocs and providers
  models/       Product (fromJson), Drink, CartItem, Order, NoteItem, JournalEntry
  blocs/        auth/ (AuthCubit), cart/ (CartBloc, events, state)
  providers/    settings, notes, favorites, journal, orders (history)
  services/     product_service (HTTP), session_storage (secure token), deep_link_service,
                photo_service, location_service, local_storage (keys),
                camera_lenses (which lens, flip, zoom), image_crop (digital zoom)
  screens/      login, product_list (menu), product_detail, product_link, cart, profile,
                order_history, journal, photo_viewer, web_camera
  widgets/      cards, list tiles, carousel, error view, clear_all + confirm_dialog,
                deep_link_handler, ...
  utils/        showSnack (one SnackBar style for the app), formatDateTime
api/menu.json   the menu served to the app
test/           unit and widget tests
```

## What is saved on the device

| Data | Where |
|---|---|
| Theme, name, notes, cart, favorites, journal, order history | `shared_preferences`, lists as JSON |
| Session token and e-mail | `flutter_secure_storage` (encrypted) |
| Password | never saved |
| Menu | not saved: without internet the app shows the error screen with Retry |

The login is a demo without a server: the account is checked in the app and the token is generated locally.

## Offline and restart check

1. Switch on dark mode, add drinks to the cart, write a note.
2. Close the app completely and open it again: the theme, cart, note and login are restored.
3. Switch on airplane mode and restart: the error screen appears.
4. Switch airplane mode off and press **Retry Connection**: the menu loads.
