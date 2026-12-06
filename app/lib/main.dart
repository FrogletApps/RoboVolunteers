import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/routing/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'core/utils/app_environment.dart';
import 'features/settings/state/server_info_provider.dart' show appEnvironmentProvider;
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy();

  var firebaseInitialized = false;
  if (DefaultFirebaseOptions.isConfigured) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    if (kIsWeb) {
      // Ensure web sessions persist across browser restarts
      await FirebaseAuth.instance.setPersistence(Persistence.LOCAL);
    }
    firebaseInitialized = true;
  }

  SharedPreferences? prefs;
  try {
    prefs = await SharedPreferences.getInstance().timeout(
      const Duration(seconds: 4),
    );
  } catch (_) {
    prefs = null;
  }

  runApp(
    ProviderScope(
      overrides: [
        if (prefs != null) sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: RoboVolunteersApp(firebaseReady: firebaseInitialized),
    ),
  );
}

class RoboVolunteersApp extends ConsumerWidget {
  final bool firebaseReady;
  final String? initialRoute;

  const RoboVolunteersApp({
    super.key,
    this.firebaseReady = true,
    this.initialRoute,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final appEnvironment =
        ref.watch(appEnvironmentProvider) ?? getAppEnvironment();

    return MaterialApp(
      title: getAppTitle(appEnvironment),
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      initialRoute: initialRoute,
      onGenerateRoute: (settings) => AppRouter.onGenerateRoute(
        settings,
        firebaseReady: firebaseReady,
      ),
      onGenerateInitialRoutes: (initialRouteName) =>
          AppRouter.onGenerateInitialRoutes(
        initialRouteName,
        firebaseReady: firebaseReady,
      ),
      onUnknownRoute: (settings) => AppRouter.routeForPath(
        AppRoutes.home,
        firebaseReady: firebaseReady,
      ),
    );
  }
}
