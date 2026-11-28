import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Optional SharedPreferences instance initialized in `main()`.
/// Nullable so widget tests do not have to override SharedPreferences unless testing persistence.
final sharedPreferencesProvider = Provider<SharedPreferences?>((ref) => null);

class ThemeModeNotifier extends Notifier<ThemeMode> {
  static const String storageKey = 'theme_mode';

  SharedPreferences? get _prefs => ref.read(sharedPreferencesProvider);

  @override
  ThemeMode build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return _loadThemeMode(prefs);
  }

  static ThemeMode _loadThemeMode(SharedPreferences? prefs) {
    final modeStr = prefs?.getString(storageKey);
    switch (modeStr) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      case 'system':
      default:
        return ThemeMode.system;
    }
  }

  void setThemeMode(ThemeMode mode) {
    state = mode;
    final prefs = _prefs;
    if (prefs == null) return;
    switch (mode) {
      case ThemeMode.light:
        prefs.setString(storageKey, 'light');
        break;
      case ThemeMode.dark:
        prefs.setString(storageKey, 'dark');
        break;
      case ThemeMode.system:
        prefs.setString(storageKey, 'system');
        break;
    }
  }
}

final themeModeProvider =
    NotifierProvider<ThemeModeNotifier, ThemeMode>(ThemeModeNotifier.new);
