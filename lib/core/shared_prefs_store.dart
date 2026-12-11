import 'package:dreamfall/core/profil_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// [KeyValueStore] auf `shared_preferences` (D4).
class SharedPreferencesStore implements KeyValueStore {
  SharedPreferences? _prefs;

  Future<SharedPreferences> get _p async =>
      _prefs ??= await SharedPreferences.getInstance();

  @override
  Future<String?> lesen(String key) async => (await _p).getString(key);

  @override
  Future<bool> schreiben(String key, String value) async =>
      (await _p).setString(key, value);

  @override
  Future<bool> entfernen(String key) async => (await _p).remove(key);
}
