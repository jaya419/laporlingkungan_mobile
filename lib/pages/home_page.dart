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

  // 🔥 VARIABLE UNTUK LAPORAN TERBARU
  List<dynamic> _recentReports = [];
  bool _reportsLoading = true;

  // 🔥 VARIABLE BARU UNTUK FOTO PROFIL - SAMA SEPERTI DI HISTORY PAGE
  Map<String, dynamic>? profile;
  String? _profilePhoto;
  String? _userName;

  // 🔥 TAMBAHKAN: Key untuk RefreshIndicator
  final GlobalKey<RefreshIndicatorState> _refreshIndicatorKey = GlobalKey<RefreshIndicatorState>();

  // 🔥 VARIABEL BARU UNTUK OPSI ALAMAT
  bool _showFullAddress = false;
  String _fullAddress = '';

  @override
  void initState() {
    super.initState();
    _mapController = MapController();

    // 🔥 MODIFIKASI: Load SEMUA data termasuk laporan SEBELUM UI tampil
    _initializeAllData();
  }

  // 🔥 INITIALIZE ALL DATA - METHOD BARU
  Future<void> _initializeAllData() async {
    try {
      // 🔹 Step 1: Load data cached terlebih dahulu (TANPA LOKASI)
      await _loadCachedData();

      // 🔹 Step 2: Load laporan terbaru LANGSUNG (prioritas tinggi)
      await _loadRecentReportsImmediately();

      // 🔹 Step 3: Load data fresh di background
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _loadFreshDataInBackground();
        
        // 🔥 PERUBAHAN PENTING: Ambil lokasi SAAT INI setelah UI tampil, bukan dari cache
        _determinePosition();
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

  // 🔥 METHOD REFRESH - UNTUK PULL TO REFRESH
  Future<void> _handleRefresh() async {
    debugPrint("🔄 Pull to refresh triggered");
    
    try {
      // Refresh semua data secara paralel, termasuk lokasi asli
      await Future.wait([
        _loadUserData(),
        _loadRecentReportsImmediately(),
        _determinePosition(), // 🔥 SELALU AMBIL LOKASI ASLI SAAT REFRESH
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

  // 🔥 LOAD USER DAN PROFILE - SAMA SEPERTI DI HISTORY PAGE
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

  // 🔹 Helper: Ambil inisial dari nama - SAMA SEPERTI DI HISTORY PAGE
  String getInitial(String? name) {
    if (name == null || name.isEmpty) return 'U';
    return name[0].toUpperCase();
  }

  // 🔹 LOAD DATA CACHED UNTUK TAMPILAN INSTAN - TANPA LOKASI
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

      // 🔥 TAMBAHKAN: Load cached laporan terbaru jika ada
      await _loadCachedReports();

      debugPrint("🎯 Nama user akhir setelah load cache: $userName");
    } catch (e) {
      debugPrint("⚠️ Error loading cached data: $e");
    }
  }

  // 🔥 LOAD CACHED LAPORAN JIKA ADA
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

  // 🔹 LOAD DATA TERBARU DI BACKGROUND - TANPA LOKASI
  Future<void> _loadFreshDataInBackground() async {
    try {
      await LocalStorage.ensureInitialized();

      // 🔹 Load data user terbaru dari API
      await _loadUserData();

    } catch (e) {
      debugPrint("⚠️ Background data loading error: $e");
    }
  }

  // 🔥 LOAD LAPORAN SAAT INISIALISASI - DIPANGGIL LANGSUNG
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

  // 🔥 REFRESH LAPORAN TERBARU (BISA DIPANGGIL DARI LUAR)
  void refreshRecentReports() {
    if (mounted) {
      debugPrint("🔄 Manual refresh laporan terbaru dipanggil");
      _loadRecentReportsImmediately();
    }
  }

  // 🔹 LOAD DATA USER DARI API - DIPERBARUI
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

  // 🔹 FALLBACK KE CACHED USER JIKA API GAGAL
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

  // 🔥 AMBIL POSISI GPS - DIPERBAIKI UNTUK AKURASI MAKSIMAL
  Future<void> _determinePosition() async {
    if (locationLoading) return;
    
    setState(() => locationLoading = true);

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Layanan lokasi tidak aktif. Mohon aktifkan GPS.')),
          );
        }
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Izin lokasi ditolak. Tidak dapat mengambil lokasi.')),
            );
          }
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Izin lokasi ditolak permanen. Mohon ubah di pengaturan.')),
          );
        }
        return;
      }

      // 🔥 PERBAIKAN: Gunakan pendekatan multi-langkah untuk akurasi maksimal
      Position pos;
      
      // Langkah 1: Coba dapatkan lokasi dengan akurasi tertinggi
      try {
        pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.bestForNavigation, // 🔥 LEBIH AKURAT DARI BEST
          forceAndroidLocationManager: true,
          timeLimit: const Duration(seconds: 25), // 🔥 PERPANJANG TIMEOUT
        );
        
        // 🔥 PERBAIKAN: Validasi akurasi lokasi
        if (pos.accuracy > 2) { // Jika akurasi kurang dari 2 meter, coba lagi
          debugPrint("⚠️ Akurasi lokasi kurang baik (${pos.accuracy}m), mencoba lagi...");
          
          // Coba lagi dengan akurasi tertinggi
          pos = await Geolocator.getCurrentPosition(
            desiredAccuracy: LocationAccuracy.bestForNavigation,
            forceAndroidLocationManager: true,
            timeLimit: const Duration(seconds: 25),
          );
          
          // Jika masih kurang akurat, coba dengan pendekatan berbeda
          if (pos.accuracy > 50) {
            debugPrint("⚠️ Akurasi masih kurang baik (${pos.accuracy}m), mencoba dengan pendekatan berbeda...");
            
            // Tunggu sebentar agar GPS dapat melacak lebih banyak satelit
            await Future.delayed(const Duration(seconds: 2));
            
            // Coba dengan akurasi tinggi
            pos = await Geolocator.getCurrentPosition(
              desiredAccuracy: LocationAccuracy.high,
              forceAndroidLocationManager: true,
              timeLimit: const Duration(seconds: 30),
            );
          }
        }
      } catch (e) {
        debugPrint("⚠️ Error dengan akurasi tertinggi, mencoba dengan akurasi tinggi: $e");
        // Jika gagal dengan akurasi tertinggi, coba dengan akurasi tinggi
        pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
          forceAndroidLocationManager: true,
          timeLimit: const Duration(seconds: 30),
        );
      }
      
      _applyLocationToUI(pos);
      
    } catch (e) {
      debugPrint("⚠️ Error lokasi: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal mengambil lokasi. Pastikan GPS aktif dan coba lagi.')),
        );
      }
    } finally {
      if (mounted) setState(() => locationLoading = false);
    }
  }

  // 🔥 METHOD UNTUK MENERAPKAN LOKASI KE UI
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
    
    debugPrint("📍 Lokasi ASLI diperbarui: ${position.latitude}, ${position.longitude} dengan akurasi ${position.accuracy}m");
  }

  // 🔹 KONVERSI KOORDINAT → ALAMAT (DIMODIFIKASI)
  Future<void> _getAddressFromLatLng(double lat, double lon) async {
    try {
      final placemarks = await placemarkFromCoordinates(lat, lon)
          .timeout(const Duration(seconds: 10)); // 🔥 PERPANJANG TIMEOUT UNTUK GEOCODING

      if (placemarks.isNotEmpty && mounted) {
        final p = placemarks.first;
        final newCity = p.subAdministrativeArea ?? p.locality ?? '-';
        
        // 🔥 PERUBAHAN: Ambil nama jalan dan alamat lengkap
        final streetName = p.street ?? 'Jalan tidak diketahui';
        final fullAddress = "${p.street ?? ''}, ${p.subLocality ?? ''}, ${p.locality ?? ''}";
        
        setState(() {
          city = newCity;
          address = streetName; // Hanya tampilkan nama jalan
          _fullAddress = fullAddress; // Simpan alamat lengkap untuk opsi tampil
        });
      }
    } catch (e) {
      debugPrint("⚠️ Error ambil alamat: $e");
      if (mounted) {
        setState(() {
          address = "Lokasi tidak diketahui";
          _fullAddress = "Lokasi tidak diketahui";
        });
      }
    }
  }

  // 🔥 METHOD BARU: Toggle tampil alamat
  void _toggleAddressView() {
    setState(() {
      _showFullAddress = !_showFullAddress;
    });
  }

  String _getTileUrl() {
    return 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  }

  // 🔹 HELPER METHODS UNTUK LAPORAN - DIPERBARUI
  String getImageUrl(dynamic r) {
    final image = r['image'] ?? '';
    if (image.isEmpty) return '';
    const baseUrl = 'https://03d31d9d683d.ngrok-free.app';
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

  // 🔹 UI - DENGAN DESAIN BARU TANPA FOTO PROFIL DI APP BAR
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
                                  'Menunggu lokasi...',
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
                  crossAxisAlignment: CrossAxisAlignment.start, // 🔥 UBAH KE CROSSAXISSTART
                  children: [
                    Padding(
                      padding: EdgeInsets.only(top: 2), // 🔥 TAMBAHKAN PADDING UNTUK ALIGNMENT
                      child: Icon(
                        FontAwesomeIcons.locationDot,
                        size: 14,
                        color: Color(0xFF6C757D),
                      ),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 🔥 PERUBAHAN: Tampilkan nama jalan dengan gaya yang lebih menonjol
                          Text(
                            _showFullAddress ? _fullAddress : address,
                            style: TextStyle(
                              fontSize: 14,
                              color: Color(0xFF343A40), // Warna teks lebih gelap untuk nama jalan
                              fontWeight: FontWeight.w500, // Berat font lebih untuk menonjolkan
                            ),
                          ),
                          
                          // 🔥 OPSIONAL: Tambahkan tombol untuk toggle alamat lengkap
                          if (_fullAddress.isNotEmpty && _fullAddress != address && _fullAddress != 'Lokasi tidak diketahui')
                            GestureDetector(
                              onTap: _toggleAddressView,
                              child: Padding(
                                padding: EdgeInsets.only(top: 4),
                                child: Text(
                                  _showFullAddress ? 'Tampilkan nama jalan saja' : 'Tampilkan alamat lengkap',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF2E8B57),
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
                              ),
                            ),
                        ],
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

  // 🔥 PERUBAHAN: Widget build report card yang lebih sederhana tanpa gambar dan tombol
  Widget _buildReportCard(dynamic report) {
    final title = report['title'] ?? 'Tanpa Judul';
    final description = report['description'] ?? '-';
    final category = report['category'] ?? '-';
    final address = report['address'] ?? report['location'] ?? '-';
    final time = getRelativeTime(report['created_at']);
    final status = report['status']?.toString().toLowerCase() ?? 'menunggu';

    return Container(
      margin: EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header dengan judul, kategori, dan status
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Status indicator
                Container(
                  width: 4,
                  height: 40,
                  decoration: BoxDecoration(
                    color: getStatusColor(status),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                SizedBox(width: 12),
                
                // Title dan status
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Title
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
                      SizedBox(height: 4),
                      
                      // Category and Status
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
                          
                          // Status badge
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
                    ],
                  ),
                ),
                
                // Time
                Text(
                  time,
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xFF6C757D),
                  ),
                ),
              ],
            ),
            
            // Description
            if (description.isNotEmpty && description != '-') ...[
              SizedBox(height: 12),
              Text(
                description,
                style: TextStyle(
                  fontSize: 14,
                  color: Color(0xFF6C757D),
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            
            // Location
            SizedBox(height: 8),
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
    );
  }
}