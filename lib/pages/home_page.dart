import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' as latLng2;
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import '../services/api_service.dart';
import '../services/local_storage.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  HomePageState createState() => HomePageState();
}

class HomePageState extends State<HomePage> {
  Map<String, dynamic>? user;
  bool loading = true;
  bool locationLoading = false;

  String userName = '-';
  String city = '-';
  String address = '-';
  Position? currentPosition;
  late MapController _mapController;
  latLng2.LatLng? _currentLatLng;

  // 🔥 VARIABLE CACHE UNTUK LOKASI
  Position? _cachedPosition;
  DateTime? _lastLocationFetch;

  // 🔥 VARIABLE UNTUK LAPORAN TERBARU
  List<dynamic> _recentReports = [];
  bool _reportsLoading = true;

  // 🔥 VARIABLE BARU UNTUK FOTO PROFIL - SAMA SEPERTI DI HISTORY PAGE
  Map<String, dynamic>? profile;
  String? _profilePhoto;
  String? _userName;

  // 🔥 TAMBAHKAN: Key untuk RefreshIndicator
  final GlobalKey<RefreshIndicatorState> _refreshIndicatorKey = GlobalKey<RefreshIndicatorState>();

  @override
  void initState() {
    super.initState();
    _mapController = MapController();

    // 🔥 MODIFIKASI: Load SEMUA data termasuk laporan SEBELUM UI tampil
    _initializeAllData();
  }

  // =========================================================
  // 🔥 INITIALIZE ALL DATA - METHOD BARU
  // =========================================================
  Future<void> _initializeAllData() async {
    try {
      // 🔹 Step 1: Load data cached terlebih dahulu
      await _loadCachedData();

      // 🔹 Step 2: Load laporan terbaru LANGSUNG (prioritas tinggi)
      await _loadRecentReportsImmediately();

      // 🔹 Step 3: Load data fresh di background
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _loadFreshDataInBackground();
      });

      // 🔹 Step 4: Set loading false setelah semua data utama dimuat
      if (mounted) {
        setState(() => loading = false);
      }

    } catch (e) {
      debugPrint("⚠️ Error initializing data: $e");
      if (mounted) {
        setState(() => loading = false);
      }
    }
  }

  // =========================================================
  // 🔥 METHOD REFRESH - UNTUK PULL TO REFRESH
  // =========================================================
  Future<void> _handleRefresh() async {
    debugPrint("🔄 Pull to refresh triggered");
    
    try {
      // Refresh semua data secara paralel
      await Future.wait([
        _loadUserData(),
        _loadRecentReportsImmediately(),
        _determinePositionInBackground(),
      ]);
      
      debugPrint("✅ All data refreshed successfully");
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Data diperbarui'),
            backgroundColor: Color(0xFF2E8B57),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      debugPrint("⚠️ Error during refresh: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal memperbarui data'),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 2),
          ),
        );
      }
    }
  }

  // =========================================================
  // 🔥 LOAD USER DAN PROFILE - SAMA SEPERTI DI HISTORY PAGE
  // =========================================================
  Future<void> _loadUserAndProfile() async {
    try {
      // SAMA PERSIS DENGAN CARA DI HISTORY PAGE
      final storedUser = await LocalStorage.getUserData();
      if ((storedUser['name'] ?? '').isNotEmpty &&
          (storedUser['email'] ?? '').isNotEmpty) {
        setState(() {
          user = storedUser;
          _userName = storedUser['name'] ?? 'User';
        });
      }

      final res = await ApiService.getUserData();
      if (res['success'] == true) {
        final apiUser = res['data']?['user'] ?? res['data'];
        if (apiUser != null) {
          await LocalStorage.setUserData(apiUser);
          setState(() {
            user = apiUser;
            _userName = apiUser['name'] ?? 'User';
          });
        }
      } else {
        setState(() {
          user = storedUser;
          _userName = storedUser['name'] ?? 'User';
        });
      }

      if (user?['id'] != null) {
        final profileRes = await ApiService.getProfile(user!['id']);
        debugPrint('🔍 Profile Response di HomePage: $profileRes');
        
        if (profileRes['success'] == true && profileRes['data'] != null) {
          setState(() {
            profile = profileRes['data'];
            _profilePhoto = profileRes['data']?['photo'];
          });
          
          debugPrint('✅ Profile photo loaded: $_profilePhoto');
          debugPrint('✅ User name: $_userName');
        } else {
          debugPrint('❌ Profile not found or error: ${profileRes['message']}');
        }
      }
    } catch (e) {
      debugPrint('Error loading profile in HomePage: $e');
    }
  }

  // =========================================================
  // 🔹 Helper: Ambil inisial dari nama - SAMA SEPERTI DI HISTORY PAGE
  // =========================================================
  String getInitial(String? name) {
    if (name == null || name.isEmpty) return 'U';
    return name[0].toUpperCase();
  }

  // =========================================================
  // 🔹 LOAD DATA CACHED UNTUK TAMPILAN INSTAN - DIPERBAIKI
  // =========================================================
  Future<void> _loadCachedData() async {
    try {
      await LocalStorage.ensureInitialized();

      // 🔹 Load nama user dari cache - PRIORITAS UTAMA
      final cachedName = LocalStorage.getUserName();
      if (cachedName.isNotEmpty) {
        setState(() => userName = cachedName);
        debugPrint("✅ Nama user dari getUserName(): $userName");
      }

      // 🔹 Load data user lengkap dari cache
      final cachedUser = await LocalStorage.getUserData();
      if (cachedUser.isNotEmpty && mounted) {
        setState(() {
          user = cachedUser;
          
          final nameFromCachedUser = cachedUser['name']?.toString().trim() ?? '';
          if (nameFromCachedUser.isNotEmpty) {
            userName = nameFromCachedUser;
            _userName = nameFromCachedUser;
            debugPrint("✅ Nama user dari getUserData(): $userName");
          } else if (cachedName.isNotEmpty) {
            userName = cachedName;
            _userName = cachedName;
          }
        });
      }

      // 🔹 Jika masih belum ada nama, coba ambil dari storage yang lain
      if ((userName == '-' || userName.isEmpty) && mounted) {
        try {
          final storedUser = await LocalStorage.getStoredUser();
          if (storedUser != null && storedUser['name'] != null) {
            final nameFromStored = storedUser['name']!.toString().trim();
            if (nameFromStored.isNotEmpty) {
              setState(() {
                userName = nameFromStored;
                _userName = nameFromStored;
              });
              debugPrint("✅ Nama user dari getStoredUser(): $userName");
            }
          }
        } catch (e) {
          debugPrint("⚠️ Error getStoredUser: $e");
        }
      }

      // 🔥 TAMBAHKAN: Load data profil untuk foto
      await _loadUserAndProfile();

      // 🔥 OPTIMASI: Load lokasi cached dengan prioritas tinggi
      await _loadCachedLocationFast();

      // 🔥 TAMBAHKAN: Load cached laporan terbaru jika ada
      await _loadCachedReports();

      debugPrint("🎯 Nama user akhir setelah load cache: $userName");
    } catch (e) {
      debugPrint("⚠️ Error loading cached data: $e");
    }
  }

  // =========================================================
  // 🔥 LOAD CACHED LOCATION CEPAT
  // =========================================================
  Future<void> _loadCachedLocationFast() async {
    try {
      final cachedLocation = await LocalStorage.getLastLocation();
      if (cachedLocation != null && mounted) {
        setState(() {
          city = cachedLocation['city'] ?? city;
          address = cachedLocation['address'] ?? address;
          if (cachedLocation['lat'] != null && cachedLocation['lng'] != null) {
            _currentLatLng = latLng2.LatLng(
              cachedLocation['lat']!,
              cachedLocation['lng']!,
            );
          }
        });
        debugPrint("📍 Lokasi cached berhasil dimuat");
      }
    } catch (e) {
      debugPrint("⚠️ Error loading cached location: $e");
    }
  }

  // =========================================================
  // 🔥 LOAD CACHED LAPORAN JIKA ADA
  // =========================================================
  Future<void> _loadCachedReports() async {
    try {
      final cachedReports = await LocalStorage.getLastReports();
      if (cachedReports != null && cachedReports.isNotEmpty && mounted) {
        setState(() {
          _recentReports = cachedReports.take(3).toList();
          _reportsLoading = false;
        });
        debugPrint("📋 Load ${_recentReports.length} laporan dari cache");
      }
    } catch (e) {
      debugPrint("⚠️ Error loading cached reports: $e");
    }
  }

  // =========================================================
  // 🔹 LOAD DATA TERBARU DI BACKGROUND
  // =========================================================
  Future<void> _loadFreshDataInBackground() async {
    try {
      await LocalStorage.ensureInitialized();

      // 🔹 Load data user terbaru dari API
      await _loadUserData();

      // 🔥 OPTIMASI: Load lokasi terbaru di background tanpa blocking UI
      _determinePositionInBackground();

    } catch (e) {
      debugPrint("⚠️ Background data loading error: $e");
    }
  }

  // =========================================================
  // 🔥 LOAD LAPORAN SAAT INISIALISASI - DIPANGGIL LANGSUNG
  // =========================================================
  Future<void> _loadRecentReportsImmediately() async {
    try {
      if (!mounted) return;
      
      if (_recentReports.isEmpty) {
        setState(() => _reportsLoading = true);
      }
      
      final res = await ApiService.getReports();
      
      if (!mounted) return;
      
      if (res['success'] == true && res['data'] != null) {
        final allReports = List.from(res['data']);
        final recentReports = allReports.take(3).toList();
        setState(() {
          _recentReports = recentReports;
          _reportsLoading = false;
        });
        
        try {
          await LocalStorage.setLastReports(allReports);
        } catch (e) {
          debugPrint("⚠️ Error save reports to cache: $e");
        }
        
        debugPrint("✅ Load ${_recentReports.length} laporan terbaru");
      } else {
        setState(() {
          _recentReports = [];
          _reportsLoading = false;
        });
      }
    } catch (e) {
      debugPrint("⚠️ Error load recent reports: $e");
      setState(() {
        _recentReports = [];
        _reportsLoading = false;
      });
    }
  }

  // =========================================================
  // 🔥 REFRESH LAPORAN TERBARU (BISA DIPANGGIL DARI LUAR)
  // =========================================================
  void refreshRecentReports() {
    if (mounted) {
      debugPrint("🔄 Manual refresh laporan terbaru dipanggil");
      _loadRecentReportsImmediately();
    }
  }

  // =========================================================
  // 🔹 LOAD DATA USER DARI API - DIPERBARUI
  // =========================================================
  Future<void> _loadUserData() async {
    try {
      final response = await ApiService.getUserData();
      
      debugPrint("🔍 Response getUserData: $response");
      
      if (response['data'] != null && mounted) {
        final newUser = response['data'];
        
        final newUserName = newUser['name']?.toString().trim() ?? 
                           newUser['user']?['name']?.toString().trim() ?? '';
        
        debugPrint("🔍 Nama user dari API: '$newUserName'");
        
        if (newUserName.isNotEmpty) {
          setState(() {
            user = newUser;
            userName = newUserName;
            _userName = newUserName;
          });
          
          await LocalStorage.setUserData(newUser);
          await LocalStorage.setUserName(newUserName);
          
          debugPrint("✅ Nama user diperbarui di HomePage: $userName");
        } else {
          debugPrint("⚠️ Nama user dari API kosong");
        }
      } else {
        debugPrint("⚠️ Response data dari API null");
        await _fallbackToCachedUser();
      }
    } catch (e) {
      debugPrint("⚠️ Gagal memuat data user: $e");
      await _fallbackToCachedUser();
    }
  }

  // =========================================================
  // 🔹 FALLBACK KE CACHED USER JIKA API GAGAL
  // =========================================================
  Future<void> _fallbackToCachedUser() async {
    try {
      final cachedUser = await LocalStorage.getUserData();
      if (cachedUser.isNotEmpty && mounted) {
        final cachedName = cachedUser['name']?.toString().trim() ?? '';
        if (cachedName.isNotEmpty) {
          setState(() {
            user = cachedUser;
            userName = cachedName;
            _userName = cachedName;
          });
          debugPrint("✅ Fallback ke cache: $userName");
        } else {
          debugPrint("⚠️ Cache juga kosong, tetap menggunakan: $userName");
        }
      }
    } catch (e) {
      debugPrint("⚠️ Error fallback: $e");
    }
  }

  // =========================================================
  // 🔥 AMBIL POSISI GPS - VERSI CEPAT
  // =========================================================
  Future<void> _determinePosition() async {
    if (locationLoading) return;
    
    setState(() => locationLoading = true);

    try {
      final now = DateTime.now();
      if (_cachedPosition != null && 
          _lastLocationFetch != null && 
          now.difference(_lastLocationFetch!).inSeconds < 10) {
        _useCachedLocation(_cachedPosition!);
        return;
      }

      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Layanan lokasi tidak aktif')),
          );
        }
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        return;
      }

      Position? lastPosition = await Geolocator.getLastKnownPosition();
      if (lastPosition != null) {
        _useCachedLocation(lastPosition);
        _cachedPosition = lastPosition;
        _lastLocationFetch = DateTime.now();
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.medium,
      ).timeout(const Duration(seconds: 8));
      
      _applyLocationToUI(pos);
      _cachedPosition = pos;
      _lastLocationFetch = DateTime.now();
      
    } catch (e) {
      debugPrint("⚠️ Error lokasi: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal mengambil lokasi')),
        );
      }
    } finally {
      if (mounted) setState(() => locationLoading = false);
    }
  }

  // =========================================================
  // 🔥 LOAD LOKASI DI BACKGROUND (TANPA LOADING INDICATOR)
  // =========================================================
  Future<void> _determinePositionInBackground() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission != LocationPermission.whileInUse && 
          permission != LocationPermission.always) {
        return;
      }

      Position? lastPosition = await Geolocator.getLastKnownPosition();
      if (lastPosition != null && mounted) {
        _applyLocationToUI(lastPosition);
        _cachedPosition = lastPosition;
        _lastLocationFetch = DateTime.now();
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.medium,
      );

      if (mounted) {
        _applyLocationToUI(pos);
        _cachedPosition = pos;
        _lastLocationFetch = DateTime.now();
      }

    } catch (e) {
      debugPrint("⚠️ Background location error: $e");
    }
  }

  // =========================================================
  // 🔥 METHOD UNTUK GUNAKAN LOKASI CACHED
  // =========================================================
  void _useCachedLocation(Position position) {
    _applyLocationToUI(position);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lokasi diperbarui (dari cache)')),
      );
    }
  }

  // =========================================================
  // 🔥 METHOD UNTUK MENERAPKAN LOKASI KE UI
  // =========================================================
  void _applyLocationToUI(Position position) async {
    final newLatLng = latLng2.LatLng(position.latitude, position.longitude);
    
    setState(() {
      _currentLatLng = newLatLng;
      currentPosition = position;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _currentLatLng != null) {
        _mapController.move(_currentLatLng!, 16.0);
      }
    });

    _getAddressFromLatLng(position.latitude, position.longitude);
    
    debugPrint("📍 Lokasi diperbarui: ${position.latitude}, ${position.longitude}");
  }

  // =========================================================
  // 🔹 KONVERSI KOORDINAT → ALAMAT
  // =========================================================
  Future<void> _getAddressFromLatLng(double lat, double lon) async {
    try {
      final placemarks = await placemarkFromCoordinates(lat, lon)
          .timeout(const Duration(seconds: 5));

      if (placemarks.isNotEmpty && mounted) {
        final p = placemarks.first;
        final newCity = p.subAdministrativeArea ?? p.locality ?? '-';
        final newAddress = "${p.street ?? ''}, ${p.subLocality ?? ''}, ${p.locality ?? ''}";
        
        setState(() {
          city = newCity;
          address = newAddress;
        });

        await LocalStorage.setLastLocation({
          'city': newCity,
          'address': newAddress,
          'lat': lat,
          'lng': lon,
        });
      }
    } catch (e) {
      debugPrint("⚠️ Error ambil alamat: $e");
      if (mounted) {
        setState(() {
          address = "Lat: ${lat.toStringAsFixed(4)}, Lng: ${lon.toStringAsFixed(4)}";
        });
      }
    }
  }

  String _getTileUrl() {
    return 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  }

  // =========================================================
  // 🔹 HELPER METHODS UNTUK LAPORAN - DIPERBARUI
  // =========================================================
  
  String getImageUrl(dynamic r) {
    final image = r['image'] ?? '';
    if (image.isEmpty) return '';
    const baseUrl = 'http://192.168.1.12:8000';
    if (image.startsWith('http')) return image;
    return '$baseUrl/storage/$image';
  }

  // 🔥 FORMAT WAKTU RELATIF SAMA SEPERTI DI HISTORY PAGE
  String getRelativeTime(String? dateString) {
    if (dateString == null) return '-';
    try {
      final date = DateTime.parse(dateString);
      final now = DateTime.now();
      final difference = now.difference(date);
      
      if (difference.inMinutes < 1) return 'Baru saja';
      if (difference.inMinutes < 60) return '${difference.inMinutes} menit lalu';
      if (difference.inHours < 24) return '${difference.inHours} jam lalu';
      if (difference.inDays < 7) return '${difference.inDays} hari lalu';
      if (difference.inDays < 30) return '${(difference.inDays / 7).floor()} minggu lalu';
      return '${(difference.inDays / 30).floor()} bulan lalu';
    } catch (e) {
      debugPrint("Error parsing date: $e");
      return 'Waktu tidak valid';
    }
  }

  // 🔥 METHOD BARU: GET STATUS COLOR - DENGAN MENUNGGU KUNING TUA
  Color getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'selesai':
        return Color(0xFF28A745); // Hijau
      case 'diproses':
        return Color(0xFF17A2B8); // Biru
      case 'ditolak':
        return Color(0xFFDC3545); // Merah
      case 'menunggu':
      default:
        return Color(0xFFD97706); // 🔥 KUNING TUA (Amber/Oren tua)
    }
  }

  // 🔥 METHOD BARU: GET STATUS TEXT
  String getStatusText(String status) {
    switch (status.toLowerCase()) {
      case 'selesai':
        return 'Selesai';
      case 'diproses':
        return 'Diproses';
      case 'ditolak':
        return 'Ditolak';
      case 'menunggu':
      default:
        return 'Menunggu';
    }
  }

  // =========================================================
  // 🔹 UI - DENGAN DESAIN BARU TANPA FOTO PROFIL DI APP BAR
  // =========================================================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 2,
        title: Text(
          'Beranda',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 20,
            color: Color(0xFF343A40),
          ),
        ),
        centerTitle: false,
        // 🔥 HAPUS: Actions yang berisi foto profil dihapus seluruhnya
      ),
      body: loading 
          ? _buildLoadingScreen()
          : RefreshIndicator(
              key: _refreshIndicatorKey,
              color: Color(0xFF2E8B57),
              backgroundColor: Colors.white,
              strokeWidth: 3.0,
              onRefresh: _handleRefresh,
              child: SingleChildScrollView(
                physics: AlwaysScrollableScrollPhysics(), // 🔥 PENTING: Agar pull-to-refresh bekerja
                padding: EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Welcome Banner
                    _buildWelcomeBanner(),
                    SizedBox(height: 24),
                    
                    // Current Location
                    _buildLocationCard(),
                    SizedBox(height: 24),
                    
                    // Recent Reports Header
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Laporan Terbaru',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF343A40),
                          ),
                        ),                
                      ],
                    ),
                    SizedBox(height: 16),
                    
                    // Recent Reports List
                    _buildRecentReports(),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildLoadingScreen() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(
            color: Color(0xFF2E8B57),
          ),
          const SizedBox(height: 16),
          Text(
            "Memuat...",
            style: TextStyle(
              color: Color(0xFF2E8B57),
              fontSize: 16,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWelcomeBanner() {
    return Container(
      padding: EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1B5D3E), Color(0xFF2E8B57)],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Color(0xFF2E8B57).withOpacity(0.3),
            blurRadius: 15,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Background decorative elements
          Positioned(
            top: -20,
            right: -20,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Positioned(
            bottom: -30,
            right: 40,
            child: Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
            ),
          ),
          
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Halo, $userName!',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Mari jaga kebersihan lingkungan',
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.9),
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          FontAwesomeIcons.locationDot,
                          size: 12,
                          color: Colors.white,
                        ),
                        SizedBox(width: 6),
                        Text(
                          city,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLocationCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header - DIKURANGI JARAKNYA
          Container(
            padding: EdgeInsets.all(16), // DIKURANGI DARI 20 MENJADI 16
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: Colors.grey.shade200,
                  width: 1,
                ),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Lokasi Anda',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF343A40),
                  ),
                ),
                IconButton(
                  icon: locationLoading
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFF2E8B57),
                          ),
                        )
                      : Icon(FontAwesomeIcons.locationArrow, color: Color(0xFF2E8B57), size: 16),
                  tooltip: "Perbarui Lokasi",
                  onPressed: locationLoading ? null : _determinePosition,
                ),
              ],
            ),
          ),
          // Content - DIKURANGI JARAKNYA
          Container(
            padding: EdgeInsets.all(16), // DIKURANGI DARI 20 MENJADI 16
            child: Column(
              children: [
                // Map - LANGSUNG TANPA JARAK TAMBAHAN
                Container(
                  height: 200,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: FlutterMap(
                      mapController: _mapController,
                      options: MapOptions(
                        initialCenter: _currentLatLng ?? 
                            const latLng2.LatLng(-6.2, 106.816666),
                        initialZoom: 16,
                      ),
                      children: [
                        TileLayer(
                          urlTemplate: _getTileUrl(),
                          userAgentPackageName: 'com.example.laporlingkungan',
                        ),
                        if (_currentLatLng != null)
                          MarkerLayer(
                            markers: [
                              Marker(
                                point: _currentLatLng!,
                                width: 60,
                                height: 60,
                                child: Icon(
                                  FontAwesomeIcons.locationDot,
                                  color: Color(0xFF2E8B57),
                                  size: 30,
                                ),
                              ),
                            ],
                          ),
                        if (_currentLatLng == null)
                          Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  FontAwesomeIcons.mapLocationDot,
                                  size: 40,
                                  color: Color(0xFF6C757D),
                                ),
                                SizedBox(height: 12),
                                Text(
                                  'Lokasi saat ini',
                                  style: TextStyle(
                                    color: Color(0xFF6C757D),
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: 12), // DIKURANGI DARI 16 MENJADI 12
                Row(
                  children: [
                    Icon(
                      FontAwesomeIcons.locationDot,
                      size: 14,
                      color: Color(0xFF6C757D),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        address,
                        style: TextStyle(
                          fontSize: 14,
                          color: Color(0xFF6C757D),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentReports() {
    if (_reportsLoading) {
      return Center(
        child: Column(
          children: [
            CircularProgressIndicator(color: Color(0xFF2E8B57)),
            SizedBox(height: 16),
            Text(
              'Memuat laporan terbaru...',
              style: TextStyle(color: Color(0xFF6C757D)),
            ),
          ],
        ),
      );
    }

    if (_recentReports.isEmpty) {
      return Center(
        child: Column(
          children: [
            Icon(
              FontAwesomeIcons.history,
              size: 60,
              color: Color(0xFF6C757D),
            ),
            SizedBox(height: 12),
            Text(
              'Belum ada laporan',
              style: TextStyle(fontSize: 16, color: Color(0xFF6C757D)),
            ),
            SizedBox(height: 8),
            Text(
              'Laporan yang Anda buat akan muncul di sini',
              style: TextStyle(color: Color(0xFF6C757D)),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return Column(
      children: _recentReports.map((report) => _buildReportCard(report)).toList(),
    );
  }

  // 🔥 WIDGET BUILD REPORT CARD YANG SUDAH DITAMBAHKAN STATUS
  Widget _buildReportCard(dynamic report) {
    final imageUrl = getImageUrl(report);
    final title = report['title'] ?? 'Tanpa Judul';
    final description = report['description'] ?? '-';
    final category = report['category'] ?? '-';
    final address = report['address'] ?? report['location'] ?? '-';
    final time = getRelativeTime(report['created_at']);
    final status = report['status'] ?? 'menunggu'; // 🔥 TAMBAHKAN STATUS

    return Container(
      margin: EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Gambar atau placeholder gradient - SAMA DENGAN HISTORY PAGE
          Container(
            height: 140,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF2E8B57).withOpacity(0.7), Color(0xFF4CAF7D).withOpacity(0.7)],
              ),
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20),
              ),
              image: imageUrl.isNotEmpty ? DecorationImage(
                image: NetworkImage(imageUrl),
                fit: BoxFit.cover,
              ) : null,
            ),
            child: imageUrl.isEmpty ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    FontAwesomeIcons.image,
                    size: 40,
                    color: Colors.white.withOpacity(0.8),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Tidak ada gambar',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.8),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ) : null,
          ),
          
          // Content - SUDAH DITAMBAHKAN STATUS
          Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header dengan waktu, kategori, dan STATUS - DITAMBAHKAN STATUS
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Kategori dan Status dalam satu row
                    Row(
                      children: [
                        // Kategori
                        Container(
                          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Color(0xFF2E8B57).withOpacity(0.1),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            category,
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF2E8B57),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        SizedBox(width: 8),
                        // 🔥 STATUS BADGE - TAMBAHAN BARU
                        Container(
                          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: getStatusColor(status).withOpacity(0.1),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            getStatusText(status),
                            style: TextStyle(
                              fontSize: 12,
                              color: getStatusColor(status),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                    // Waktu
                    Text(
                      time,
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF6C757D),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 12),
                
                // Judul laporan - SAMA
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF343A40),
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                SizedBox(height: 8),
                
                // Deskripsi - SAMA
                if (description.isNotEmpty && description != '-')
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        description,
                        style: TextStyle(
                          fontSize: 14,
                          color: Color(0xFF6C757D),
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      SizedBox(height: 8),
                    ],
                  ),
                
                // Alamat - SAMA
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(
                        FontAwesomeIcons.locationDot,
                        size: 12,
                        color: Color(0xFF6C757D),
                      ),
                    ),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        address,
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF6C757D),
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}