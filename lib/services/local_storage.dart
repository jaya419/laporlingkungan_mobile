import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:flutter/foundation.dart';

class LocalStorage {
  static SharedPreferences? _prefs;

  // =========================================================
  // 🔹 Keys
  // =========================================================
  static const _keyToken = 'auth_token';
  static const _keyUserId = 'user_id';
  static const _keyUserName = 'user_name';
  static const _keyUserEmail = 'user_email';
  static const _keyLastLocation = 'last_location';
  static const _keyRecentReports = 'recent_reports';
  static const _keyUserData = 'user_data';
  static const _keyLastReports = 'last_reports';
  static const _keyProfileComplete = 'profile_complete'; // 🔑 KEY BARU UNTUK STATUS PROFIL

  // =========================================================
  // 🔹 Inisialisasi
  // =========================================================
  static Future<void> init() async {
    _prefs ??= await SharedPreferences.getInstance();
  }

  static Future<void> ensureInitialized() async {
    if (_prefs == null) {
      await init();
    }
  }

  // =========================================================
  // 🔹 TOKEN
  // =========================================================
  static String? get token => _prefs?.getString(_keyToken);

  static Future<void> setToken(String? token) async {
    await ensureInitialized();
    if (token == null || token.isEmpty) {
      await _prefs?.remove(_keyToken);
    } else {
      await _prefs?.setString(_keyToken, token);
    }
  }

  static Future<void> clearToken() async {
    await ensureInitialized();
    await _prefs?.remove(_keyToken);
  }

  static Future<bool> isLoggedIn() async {
    await ensureInitialized();
    return (_prefs?.getString(_keyToken) ?? '').isNotEmpty;
  }

  // =========================================================
  // 🔹 PROFILE COMPLETION STATUS - METHOD BARU
  // =========================================================
  static Future<void> setProfileComplete(bool isComplete) async {
    await ensureInitialized();
    await _prefs?.setBool(_keyProfileComplete, isComplete);
    debugPrint("✅ Profile completion status set to: $isComplete");
  }

  static Future<bool> isProfileComplete() async {
    await ensureInitialized();
    return _prefs?.getBool(_keyProfileComplete) ?? false;
  }

  // =========================================================
  // 🔹 SAVE USER DATA (untuk register)
  // =========================================================
  static Future<void> saveUserData(Map<String, dynamic> user) async {
    await ensureInitialized();
    
    // Simpan data individual untuk akses cepat
    await _prefs?.setInt(_keyUserId, user['id'] ?? 0);
    await _prefs?.setString(_keyUserName, user['name'] ?? '');
    await _prefs?.setString(_keyUserEmail, user['email'] ?? '');
    
    // Simpan data lengkap sebagai JSON untuk caching
    await _prefs?.setString(_keyUserData, json.encode(user));
    
    debugPrint("✅ User data saved: ${user['name']} (ID: ${user['id']})");
  }

  // =========================================================
  // 🔹 USER DATA (Lengkap - untuk caching)
  // =========================================================
  static Future<void> setUserData(Map<String, dynamic> user) async {
    await ensureInitialized();
    if (user.isEmpty) return;

    // Simpan data individual untuk akses cepat
    await _prefs?.setInt(_keyUserId, user['id'] ?? 0);
    await _prefs?.setString(_keyUserName, user['name'] ?? '');
    await _prefs?.setString(_keyUserEmail, user['email'] ?? '');

    // Simpan data lengkap sebagai JSON untuk caching
    await _prefs?.setString(_keyUserData, json.encode(user));
  }

  static Future<Map<String, dynamic>?> getStoredUser() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userString = prefs.getString('user');
      if (userString != null) {
        return Map<String, dynamic>.from(json.decode(userString));
      }
    } catch (e) {
      debugPrint('Error getting stored user: $e');
    }
    return null;
  }

  static Future<Map<String, dynamic>> getUserData() async {
    await ensureInitialized();
    
    // Coba ambil dari data lengkap terlebih dahulu
    final userDataString = _prefs?.getString(_keyUserData);
    if (userDataString != null && userDataString.isNotEmpty) {
      try {
        return Map<String, dynamic>.from(json.decode(userDataString));
      } catch (e) {
        debugPrint("⚠️ Error parsing user data: $e");
      }
    }
    
    // Fallback ke data individual
    return {
      'id': _prefs?.getInt(_keyUserId) ?? 0,
      'name': _prefs?.getString(_keyUserName) ?? '',
      'email': _prefs?.getString(_keyUserEmail) ?? '',
    };
  }

  // =========================================================
  // 🔹 Getter individual untuk mempermudah
  // =========================================================
  static int getUserId() => _prefs?.getInt(_keyUserId) ?? 0;
  
  static String getUserName() => _prefs?.getString(_keyUserName) ?? '';
  
  static String getUserEmail() => _prefs?.getString(_keyUserEmail) ?? '';

  static Future<void> setUserName(String name) async {
    await ensureInitialized();
    await _prefs?.setString(_keyUserName, name);
    
    // Update juga di data lengkap
    final userData = await getUserData();
    userData['name'] = name;
    await _prefs?.setString(_keyUserData, json.encode(userData));
  }

  static Future<void> setUserEmail(String email) async {
    await ensureInitialized();
    await _prefs?.setString(_keyUserEmail, email);
    
    // Update juga di data lengkap
    final userData = await getUserData();
    userData['email'] = email;
    await _prefs?.setString(_keyUserData, json.encode(userData));
  }

  // =========================================================
  // 🔹 LOCATION CACHING
  // =========================================================
  static Future<void> setLastLocation(Map<String, dynamic> location) async {
    await ensureInitialized();
    try {
      await _prefs?.setString(_keyLastLocation, json.encode(location));
    } catch (e) {
      debugPrint("⚠️ Error saving location: $e");
    }
  }

  static Future<Map<String, dynamic>?> getLastLocation() async {
    await ensureInitialized();
    try {
      final locationString = _prefs?.getString(_keyLastLocation);
      if (locationString != null && locationString.isNotEmpty) {
        return Map<String, dynamic>.from(json.decode(locationString));
      }
    } catch (e) {
      debugPrint("⚠️ Error loading location: $e");
    }
    return null;
  }

  static Future<void> clearLastLocation() async {
    await ensureInitialized();
    await _prefs?.remove(_keyLastLocation);
  }

  // =========================================================
  // 🔹 RECENT REPORTS CACHING
  // =========================================================
  static Future<void> setRecentReports(List<dynamic> reports) async {
    await ensureInitialized();
    try {
      await _prefs?.setString(_keyRecentReports, json.encode(reports));
    } catch (e) {
      debugPrint("⚠️ Error saving recent reports: $e");
    }
  }

  static Future<List<dynamic>> getRecentReports() async {
    await ensureInitialized();
    try {
      final reportsString = _prefs?.getString(_keyRecentReports);
      if (reportsString != null && reportsString.isNotEmpty) {
        return List<dynamic>.from(json.decode(reportsString));
      }
    } catch (e) {
      debugPrint("⚠️ Error loading recent reports: $e");
    }
    return [];
  }

  static Future<void> clearRecentReports() async {
    await ensureInitialized();
    await _prefs?.remove(_keyRecentReports);
  }

  // =========================================================
  // 🔥 LAST REPORTS CACHING
  // =========================================================
  static Future<void> setLastReports(List<dynamic> reports) async {
    await ensureInitialized();
    try {
      await _prefs?.setString(_keyLastReports, json.encode(reports));
      debugPrint("✅ Saved ${reports.length} reports to cache");
    } catch (e) {
      debugPrint("⚠️ Error saving last reports: $e");
    }
  }

  static Future<List<dynamic>?> getLastReports() async {
    await ensureInitialized();
    try {
      final reportsString = _prefs?.getString(_keyLastReports);
      if (reportsString != null && reportsString.isNotEmpty) {
        final reports = List<dynamic>.from(json.decode(reportsString));
        debugPrint("✅ Loaded ${reports.length} reports from cache");
        return reports;
      }
    } catch (e) {
      debugPrint("⚠️ Error loading last reports: $e");
    }
    return null;
  }

  static Future<void> clearLastReports() async {
    await ensureInitialized();
    await _prefs?.remove(_keyLastReports);
  }

  // =========================================================
  // 🔹 SIMPAN SESSION (token + user) setelah login/register
  // =========================================================
  static Future<void> saveLoginSession({
    required String token,
    required Map<String, dynamic> user,
  }) async {
    await ensureInitialized();
    await setToken(token);
    await setUserData(user);
    debugPrint("✅ Login session saved for user: ${user['name']}");
  }

  // =========================================================
  // 🔹 HAPUS SEMUA DATA / LOGOUT
  // =========================================================
  static Future<void> clearUserData() async {
    await ensureInitialized();
    await _prefs?.remove(_keyUserId);
    await _prefs?.remove(_keyUserName);
    await _prefs?.remove(_keyUserEmail);
    await _prefs?.remove(_keyUserData);
    await _prefs?.remove(_keyProfileComplete); // 🔥 HAPUS STATUS PROFIL JUGA
  }

  static Future<void> clearAll() async {
    await ensureInitialized();
    await _prefs?.clear();
    debugPrint("✅ All local storage data cleared");
  }

  // =========================================================
  // 🔹 CLEAR CACHE DATA (tapi tetap login)
  // =========================================================
  static Future<void> clearCacheData() async {
    await ensureInitialized();
    await _prefs?.remove(_keyLastLocation);
    await _prefs?.remove(_keyRecentReports);
    await _prefs?.remove(_keyLastReports);
  }

  // =========================================================
  // 🔹 DEBUG INFO
  // =========================================================
  static Future<void> printDebugInfo() async {
    await ensureInitialized();
    debugPrint("=== LOCAL STORAGE DEBUG INFO ===");
    debugPrint("Token: ${_prefs?.getString(_keyToken)?.substring(0, 20)}...");
    debugPrint("User ID: ${_prefs?.getInt(_keyUserId)}");
    debugPrint("User Name: ${_prefs?.getString(_keyUserName)}");
    debugPrint("User Email: ${_prefs?.getString(_keyUserEmail)}");
    debugPrint("Profile Complete: ${_prefs?.getBool(_keyProfileComplete) ?? false}");
    debugPrint("Has Location: ${_prefs?.getString(_keyLastLocation) != null}");
    debugPrint("Has Recent Reports: ${_prefs?.getString(_keyRecentReports) != null}");
    debugPrint("Has Last Reports: ${_prefs?.getString(_keyLastReports) != null}");
    debugPrint("=================================");
  }
}