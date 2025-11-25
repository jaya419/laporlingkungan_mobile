import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'local_storage.dart';

class ApiService {
  static const String baseUrl = 'http://192.168.1.12:8000/api';
  static const Duration _timeout = Duration(seconds: 15);

  // ======================================================
  // 🔹 TOKEN & HEADER
  // ======================================================
  static Future<String?> getToken() async => LocalStorage.token;

  static Future<Map<String, String>> getHeaders({bool isJson = false}) async {
    final token = await getToken();
    return {
      'Accept': 'application/json',
      if (isJson) 'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  // ======================================================
  // 🔹 SAFE JSON DECODE
  // ======================================================
  static Map<String, dynamic> _safeDecode(String body) {
    try {
      return jsonDecode(body);
    } catch (_) {
      return {'success': false, 'message': 'Format respons tidak valid'};
    }
  }

  // ======================================================
  // 🔹 RESPONSE HANDLER
  // ======================================================
  static Map<String, dynamic> _response(http.Response res) {
    final data = _safeDecode(res.body);
    final bool success = res.statusCode >= 200 && res.statusCode < 300;

    String message = data['message'] ??
        (data['errors'] != null
            ? data['errors'].values.first[0]
            : (success ? 'Berhasil' : 'Terjadi kesalahan pada server'));

    // Jangan hapus token kalau endpoint login/register
    final path = res.request?.url.path ?? '';
    if (res.statusCode == 401 &&
        !path.contains('/login') &&
        !path.contains('/register')) {
      LocalStorage.clearToken();
      message = 'Sesi telah berakhir, silakan login kembali';
    }

    return {
      'success': data['success'] ?? success,
      'status': res.statusCode,
      'data': data['data'] ?? data,
      'message': message,
    };
  }

  // ======================================================
  // 🔹 ERROR HANDLER
  // ======================================================
  static Map<String, dynamic> _error(dynamic e) {
    String message = 'Koneksi gagal: ${e.toString()}';
    if (e is SocketException) message = 'Tidak ada koneksi internet';
    else if (e is HttpException) message = 'Gagal terhubung ke server';
    else if (e is FormatException) message = 'Format data tidak valid';
    return {'success': false, 'message': message};
  }

  // ======================================================
  // 🔹 SAFE REQUEST (Timeout + Retry)
  // ======================================================
  static Future<http.Response> _safeRequest(Future<http.Response> Function() call) async {
    try {
      return await call().timeout(_timeout);
    } on SocketException {
      return await call().timeout(_timeout);
    }
  }

  // ======================================================
  // 🔹 DELETE USER BY EMAIL
  // ======================================================
  static Future<Map<String, dynamic>> deleteUserByEmail(String email) async {
    try {
      final headers = await getHeaders(isJson: true);
      final res = await _safeRequest(() => http.post(
            Uri.parse('$baseUrl/delete-user-by-email'),
            headers: headers,
            body: jsonEncode({'email': email}),
          ));

      final result = _response(res);
      if (result['success'] == true) {
        await LocalStorage.clearAll();
      }
      return result;
    } catch (e) {
      return _error(e);
    }
  }

  // ======================================================
  // 🔹 REGISTER - UPDATE DENGAN PROFIL COMPLETE STATUS
  // ======================================================
  static Future<Map<String, dynamic>> register(
      String name, String email, String password) async {
    try {
      final res = await _safeRequest(() => http.post(
            Uri.parse('$baseUrl/register'),
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'name': name, 'email': email, 'password': password}),
          ));

      final result = _response(res);

      if (result['success'] == true) {
        final data = result['data'] ?? {};
        final user = data['user'] ?? result['user'] ?? data;
        final token = data['token'] ?? result['token'] ?? '';
        
        if (token.isNotEmpty) {
          await LocalStorage.saveLoginSession(token: token, user: user);
          // 🔥 SET PROFIL BELUM LENGKAP SETELAH REGISTER
          await LocalStorage.setProfileComplete(false);
          print('✅ Register berhasil, profil status: BELUM LENGKAP');
        } else {
          print('⚠️ Token kosong pada register');
        }
      }

      return result;
    } catch (e) {
      return _error(e);
    }
  }

  // ======================================================
  // 🔹 LOGIN - UPDATE DENGAN PROFIL CHECK
  // ======================================================
  static Future<Map<String, dynamic>> login(
      String email, String password) async {
    try {
      final res = await _safeRequest(() => http.post(
            Uri.parse('$baseUrl/login'),
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'email': email, 'password': password}),
          ));

      final result = _response(res);

      if (result['success'] == true) {
        final data = result['data'] ?? {};
        final user = data['user'] ?? result['user'] ?? data;
        final token = data['token'] ?? result['token'] ?? '';

        if (token.isNotEmpty) {
          await LocalStorage.saveLoginSession(token: token, user: user);
          
          // 🔥 CEK APAKAH PROFIL SUDAH LENGKAP
          final userId = user['id'] ?? user['id'];
          final isProfileComplete = await _checkProfileCompleteFromAPI(userId);
          await LocalStorage.setProfileComplete(isProfileComplete);
          
          print('✅ Login berhasil, profil status: ${isProfileComplete ? "LENGKAP" : "BELUM LENGKAP"}');
        } else {
          print('⚠️ Token kosong saat login');
        }
      }

      return result;
    } catch (e) {
      return _error(e);
    }
  }

  // 🔥 METHOD BARU: CEK KELENGKAPAN PROFIL DARI API
  static Future<bool> _checkProfileCompleteFromAPI(int userId) async {
    try {
      final profileResponse = await getProfile(userId);
      if (profileResponse['success'] == true && profileResponse['data'] != null) {
        final profile = profileResponse['data'];
        // Cek apakah semua field penting sudah terisi
        final bool isComplete = profile['nik'] != null && 
            profile['nik'].toString().isNotEmpty &&
            profile['full_name'] != null && 
            profile['full_name'].toString().isNotEmpty &&
            profile['address'] != null && 
            profile['address'].toString().isNotEmpty &&
            profile['phone'] != null && 
            profile['phone'].toString().isNotEmpty &&
            profile['photo'] != null && 
            profile['photo'].toString().isNotEmpty;
        
        return isComplete;
      }
      return false;
    } catch (e) {
      print('Error checking profile completeness from API: $e');
      return false;
    }
  }

  // ======================================================
  // 🔹 LOGOUT
  // ======================================================
  static Future<void> logout() async {
    try {
      final headers = await getHeaders();
      await http.post(Uri.parse('$baseUrl/logout'), headers: headers).timeout(_timeout);
    } catch (_) {}
    await LocalStorage.clearAll();
  }

  // ======================================================
  // 🔹 GET USER DATA
  // ======================================================
  static Future<Map<String, dynamic>> getUserData() async {
    try {
      final headers = await getHeaders();
      final res = await http.get(Uri.parse('$baseUrl/user'), headers: headers);
      return _response(res);
    } catch (e) {
      return _error(e);
    }
  }

  // ======================================================
  // 🔹 DELETE ACCOUNT
  // ======================================================
  static Future<Map<String, dynamic>> deleteAccount(String password) async {
    try {
      final headers = await getHeaders(isJson: true);
      final res = await _safeRequest(() => http.post(
            Uri.parse('$baseUrl/delete-account'),
            headers: headers,
            body: jsonEncode({'password': password}),
          ));

      final result = _response(res);
      if (result['success'] == true) await LocalStorage.clearAll();
      return result;
    } catch (e) {
      return _error(e);
    }
  }

  // ======================================================
  // 🔹 GET PROFILE
  // ======================================================
  static Future<Map<String, dynamic>> getProfile(int? userId) async {
    if (userId == null) return {'success': false, 'message': 'User ID kosong'};
    try {
      final headers = await getHeaders();
      final res = await _safeRequest(() =>
          http.get(Uri.parse('$baseUrl/profile/$userId'), headers: headers));
      return _response(res);
    } catch (e) {
      return _error(e);
    }
  }

  // ======================================================
  // 🔹 COMPLETE PROFILE - UPDATE DENGAN PROFIL COMPLETE STATUS
  // ======================================================
  static Future<Map<String, dynamic>> completeProfile({
    required String nik,
    required String fullName,
    required String address,
    required String gender,
    required String phone,
    File? photo,
  }) async {
    try {
      final token = await getToken();
      final req = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/profile/complete'),
      );

      if (token != null && token.isNotEmpty) {
        req.headers['Authorization'] = 'Bearer $token';
      }
      req.headers['Accept'] = 'application/json';

      req.fields.addAll({
        'nik': nik,
        'full_name': fullName,
        'address': address,
        'gender': gender,
        'phone_number': phone,
      });

      if (photo != null && await photo.exists()) {
        req.files.add(await http.MultipartFile.fromPath('photo', photo.path));
      }

      final res = await http.Response.fromStream(await req.send());
      final result = _response(res);

      // 🔥 SET PROFIL LENGKAP JIKA BERHASIL
      if (result['success'] == true) {
        await LocalStorage.setProfileComplete(true);
        print('✅ Profile completed successfully');
      }

      return result;
    } catch (e) {
      return _error(e);
    }
  }

  // ======================================================
  // 🔹 UPDATE PROFILE
  // ======================================================
  static Future<Map<String, dynamic>> updateProfile({
    required int id,
    required String nik,
    required String fullName,
    required String address,
    required String gender,
    required String phone,
    File? photo,
  }) async {
    try {
      final token = await getToken();
      final req = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/profile/update/$id'),
      );

      if (token != null && token.isNotEmpty) {
        req.headers['Authorization'] = 'Bearer $token';
      }
      req.headers['Accept'] = 'application/json';

      req.fields.addAll({
        'nik': nik,
        'full_name': fullName,
        'address': address,
        'gender': gender,
        'phone_number': phone,
      });

      if (photo != null && await photo.exists()) {
        req.files.add(await http.MultipartFile.fromPath('photo', photo.path));
      }

      final res = await http.Response.fromStream(await req.send());
      return _response(res);
    } catch (e) {
      return _error(e);
    }
  }

  // ======================================================
  // 🔹 GET ALL REPORTS
  // ======================================================
  static Future<Map<String, dynamic>> getReports() async {
    try {
      final headers = await getHeaders();
      final res = await _safeRequest(
          () => http.get(Uri.parse('$baseUrl/reports'), headers: headers));
      return _response(res);
    } catch (e) {
      return _error(e);
    }
  }

  // ======================================================
  // 🔹 GET RECENT REPORTS
  // ======================================================
  static Future<Map<String, dynamic>> getRecentReports() async {
    try {
      final headers = await getHeaders();
      final res = await _safeRequest(
          () => http.get(Uri.parse('$baseUrl/reports/recent'), headers: headers));
      return _response(res);
    } catch (e) {
      return _error(e);
    }
  }

  // ======================================================
  // 🔹 CREATE REPORT
  // ======================================================
  static Future<Map<String, dynamic>> postReport({
    required String title,
    required String description,
    required String location,
    required String address,
    required String category,
    File? image,
  }) async {
    try {
      final token = await getToken();
      final req = http.MultipartRequest('POST', Uri.parse('$baseUrl/reports'));

      if (token != null && token.isNotEmpty) {
        req.headers['Authorization'] = 'Bearer $token';
      }
      req.headers['Accept'] = 'application/json';

      req.fields.addAll({
        'title': title,
        'description': description,
        'location': location,
        'address': address,
        'category': category,
      });

      if (image != null && await image.exists()) {
        req.files.add(await http.MultipartFile.fromPath('image', image.path));
      }

      final res = await http.Response.fromStream(await req.send());
      return _response(res);
    } catch (e) {
      return _error(e);
    }
  }

  // ======================================================
  // 🔹 DELETE REPORT
  // ======================================================
  static Future<Map<String, dynamic>> deleteReport(int id) async {
    try {
      final headers = await getHeaders();
      final res = await _safeRequest(
          () => http.delete(Uri.parse('$baseUrl/reports/$id'), headers: headers));
      return _response(res);
    } catch (e) {
      return _error(e);
    }
  }
}