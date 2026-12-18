import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'blocs/auth/auth_cubit.dart';
import 'blocs/auth/auth_state.dart';
import 'blocs/cart/cart_bloc.dart';
import 'providers/favorites_provider.dart';
import 'providers/journal_provider.dart';
import 'providers/notes_provider.dart';
import 'providers/orders_provider.dart';
import 'providers/settings_provider.dart';
import 'screens/login_screen.dart';
import 'screens/product_list_screen.dart';
import 'services/deep_link_service.dart';
import 'services/local_storage.dart';
import 'services/product_service.dart';
import 'services/session_storage.dart';
import 'widgets/deep_link_handler.dart';

Future<void> main() async {
  // Needed before any plugin (shared_preferences) is used ahead of runApp().
  WidgetsFlutterBinding.ensureInitialized();
  // Pre-load everything the first frame needs: the saved theme (no white
  // flash for a dark-mode user) and the saved session (a returning user
  // never sees the login screen flash by).
  final prefs = await SharedPreferences.getInstance();
  // The old version kept the e-mail in plain text: delete that leftover.
  await prefs.remove(LocalStorage.authEmail);
  const sessionStorage = SessionStorage();
  // read() never throws and gives up after 3 s, so start-up cannot hang.
  final session = await sessionStorage.read();
  runApp(
    CoffeeApp(
      prefs: prefs,
      sessionStorage: sessionStorage,
      savedSession: session,
    ),
  );
}

/// Bean & Brew: login (LAB 12, AuthCubit), one coffee menu loaded from the
/// cloud (LAB 10), a global cart (LAB 12, CartBloc), favorites and local
/// persistence (LAB 11), encrypted session token, deep links and the
/// order history.
class CoffeeApp extends StatefulWidget {
  /// Already loaded in [main] (tests pass a mock instance).
  final SharedPreferences prefs;

  /// Encrypted storage of the session token (tests pass a fake).
  final SessionStorage sessionStorage;

  /// Session read in [main] before runApp (null = nobody logged in).
  final Session? savedSession;

  /// Injectable for tests (fake HTTP client for the menu).
  final ProductService? productService;

  /// Source of `narxoz://` links (tests pass a fake stream).
  final DeepLinkService deepLinkService;

  /// Simulated login latency (tests pass [Duration.zero]).
  final Duration authDelay;

  const CoffeeApp({
    super.key,
    required this.prefs,
    this.sessionStorage = const SessionStorage(),
    this.savedSession,
    this.productService,
    this.deepLinkService = const DeepLinkService(),
    this.authDelay = const Duration(milliseconds: 1500),
  });

  @override
  State<CoffeeApp> createState() => _CoffeeAppState();
}

class _CoffeeAppState extends State<CoffeeApp> {
  static const _seed = Color(0xFF6F4E37);

  static const _snackBarTheme = SnackBarThemeData(
    behavior: SnackBarBehavior.floating,
  );

  // Lets the deep link handler (which sits above MaterialApp) push routes.
  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    // Everything sits ABOVE MaterialApp, so every screen / route reaches the
    // same blocs and providers.
    //   BLoC     : auth flow (AuthCubit) and cart business logic (CartBloc)
    //   Provider : simple shared state (settings, notes, journal,
    //              favorites, order history)
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (_) => AuthCubit(
            widget.sessionStorage,
            savedSession: widget.savedSession,
            delay: widget.authDelay,
          ),
        ),
        BlocProvider(create: (_) => CartBloc(prefs: widget.prefs)),
      ],
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => SettingsProvider(widget.prefs)),
          ChangeNotifierProvider(create: (_) => NotesProvider(widget.prefs)),
          ChangeNotifierProvider(create: (_) => JournalProvider(widget.prefs)),
          ChangeNotifierProvider(
            create: (_) => OrdersProvider(prefs: widget.prefs),
          ),
          ChangeNotifierProvider(
            create: (_) => FavoritesProvider(prefs: widget.prefs),
          ),
        ],
        child: Builder(
          builder: (context) {
            final isDark = context.select<SettingsProvider, bool>(
              (s) => s.isDarkMode,
            );
            // Decided ONCE from the initial cubit state (a saved session
            // skips the login screen); later navigation is done by screens.
            final loggedIn = context.read<AuthCubit>().state is AuthSuccess;
            return DeepLinkHandler(
              navigatorKey: _navigatorKey,
              service: widget.deepLinkService,
              productService: widget.productService,
              child: MaterialApp(
                navigatorKey: _navigatorKey,
                title: 'Bean & Brew',
                debugShowCheckedModeBanner: false,
                theme: ThemeData(
                  useMaterial3: true,
                  colorScheme: ColorScheme.fromSeed(seedColor: _seed),
                  scaffoldBackgroundColor: const Color(0xFFFBF6F0),
                  snackBarTheme: _snackBarTheme,
                ),
                darkTheme: ThemeData(
                  useMaterial3: true,
                  colorScheme: ColorScheme.fromSeed(
                    seedColor: _seed,
                    brightness: Brightness.dark,
                  ),
                  snackBarTheme: _snackBarTheme,
                ),
                themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
                home: loggedIn
                    ? ProductListScreen(service: widget.productService)
                    : LoginScreen(productService: widget.productService),
              ),
            );
          },
        ),
      ),
    );
  }
}
