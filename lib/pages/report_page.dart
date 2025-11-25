import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import '../services/api_service.dart';

class ReportPage extends StatefulWidget {
  final VoidCallback? onReportSubmitted;
  final VoidCallback? onNavigateToProfileForm;
  final VoidCallback? onRefreshHomePage;
  
  const ReportPage({
    super.key,
    this.onReportSubmitted,
    this.onNavigateToProfileForm,
    this.onRefreshHomePage,
  });
  
  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descController = TextEditingController();
  final _addressController = TextEditingController();

  // 🔹 DROPDOWN KATEGORI
  String? _selectedCategory;
  final List<Map<String, String>> _categories = [
    {'value': 'sampah_menumpuk', 'label': 'Sampah Menumpuk'},
    {'value': 'lingkungan_kotor', 'label': 'Lingkungan Kotor'},
    {'value': 'sampah_liar', 'label': 'Sampah Liar'},
    {'value': 'saluran_air_mampet', 'label': 'Saluran Air Mampet'},
    {'value': 'taman_kotor', 'label': 'Taman Kotor'},
    {'value': 'lainnya', 'label': 'Lainnya'},
  ];

  File? _selectedImage;
  bool submitting = false;
  bool _gettingLocation = false;

  // Map state
  late MapController _mapController;
  LatLng? _selectedLatLng;

  // 🔹 STATE UNTUK MENENTUKAN APAKAH MAP SUDAH DIMUAT
  bool _mapLoaded = false;

  // 🔹 VARIABEL UNTUK MENCEGAH TAP BERULANG
  bool _isProcessingTap = false;

  // 🔹 DEFAULT LOCATION (Palu)
  static const LatLng _defaultLocation = LatLng(-0.894583, 119.874722);
  static const double _defaultZoom = 14.0;

  // 🔥 BATAS WILAYAH KOTA PALU
  static const double _minLat = -1.0;   // Batas selatan
  static const double _maxLat = -0.7;   // Batas utara  
  static const double _minLng = 119.7;  // Batas barat
  static const double _maxLng = 120.0;  // Batas timur

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    // 🔥 TIDAK PERLU CEK PROFIL LAGI - LANGSUNG LOAD MAP
    _loadMapWithDefaultLocation();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    _addressController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  // ======================================================
  // 🔥 METHOD BARU: CEK APAKAH LOKASI DI KOTA PALU DENGAN VALIDASI KOORDINAT
  // ======================================================
  Future<bool> _isLocationInPalu(double lat, double lon) async {
    try {
      // 🔥 VALIDASI 1: CEK BATAS KOORDINAT KOTA PALU
      bool isInPaluBoundary = lat >= _minLat && 
                             lat <= _maxLat && 
                             lon >= _minLng && 
                             lon <= _maxLng;
      
      if (!isInPaluBoundary) {
        debugPrint("📍 Koordinat di luar batas Kota Palu: $lat, $lon");
        return false;
      }

      // 🔥 VALIDASI 2: CEK JARAK DARI PUSAT KOTA (max 15km)
      final distance = _calculateDistance(
        _defaultLocation.latitude, _defaultLocation.longitude, 
        lat, lon
      );
      
      if (distance > 15.0) { // 15 km
        debugPrint("📍 Jarak terlalu jauh dari pusat Kota Palu: ${distance.toStringAsFixed(2)} km");
        return false;
      }

      // 🔥 VALIDASI 3: CEK ALAMAT UNTUK KONFIRMASI GANDA
      final placemarks = await placemarkFromCoordinates(lat, lon);
      if (placemarks.isNotEmpty) {
        final p = placemarks.first;
        final city = p.locality?.toLowerCase() ?? '';
        final subAdminArea = p.subAdministrativeArea?.toLowerCase() ?? '';
        final adminArea = p.administrativeArea?.toLowerCase() ?? '';
        final subLocality = p.subLocality?.toLowerCase() ?? '';
        
        debugPrint("📍 Lokasi terdeteksi: $city, $subLocality, $subAdminArea, $adminArea");
        
        // Cek apakah lokasi berada di Kota Palu berdasarkan alamat
        bool isPaluAddress = city.contains('palu') || 
                            subAdminArea.contains('palu') || 
                            adminArea.contains('palu') ||
                            subLocality.contains('palu') ||
                            adminArea.contains('sulawesi tengah');
        
        return isPaluAddress;
      }
      
      return false;
    } catch (e) {
      debugPrint("⚠️ Error cek lokasi Palu: $e");
      return false;
    }
  }

  // ======================================================
  // 🔥 METHOD UNTUK MENGHITUNG JARAK ANTAR KOORDINAT (dalam km)
  // ======================================================
  double _calculateDistance(double lat1, double lon1, double lat2, double lon2) {
    const earthRadius = 6371; // Radius bumi dalam km

    final dLat = _degreesToRadians(lat2 - lat1);
    final dLon = _degreesToRadians(lon2 - lon1);

    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(_degreesToRadians(lat1)) * cos(_degreesToRadians(lat2)) *
        sin(dLon / 2) * sin(dLon / 2);
    
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    final distance = earthRadius * c;

    return distance;
  }

  double _degreesToRadians(double degrees) {
    return degrees * pi / 180;
  }

  // ======================================================
  // 🔥 METHOD BARU: CEK CEPAT BATAS WILAYAH (TANPA API CALL)
  // ======================================================
  bool _isInPaluBoundary(double lat, double lon) {
    return lat >= _minLat && lat <= _maxLat && lon >= _minLng && lon <= _maxLng;
  }

  // ======================================================
  // 🔥 METHOD BARU: TAMPILKAN DIALOG PERINGATAN LUAR KOTA PALU
  // ======================================================
  void _showOutsidePaluWarning() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Icon Warning
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.orange.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.warning_amber_rounded,
                    color: Colors.orange,
                    size: 32,
                  ),
                ),
                const SizedBox(height: 16),
                
                // Title
                const Text(
                  'Lokasi di Luar Kota Palu',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF343A40),
                  ),
                ),
                const SizedBox(height: 12),
                
                // Message
                const Text(
                  'Saat ini Anda berada di luar wilayah Kota Palu. Laporan hanya dapat dibuat di dalam wilayah Kota Palu. Silakan pilih lokasi di dalam Kota Palu.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xFF6C757D),
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 20),
                
                // Button
                Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.orange,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        Navigator.of(context).pop();
                      },
                      child: Container(
                        alignment: Alignment.center,
                        child: const Text(
                          'Mengerti',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ======================================================
  // 🔥 METHOD BARU: HANDLE TAP PADA MAP DENGAN VALIDASI KETAT
  // ======================================================
// ======================================================
// 🔥 METHOD BARU: HANDLE TAP PADA MAP TANPA DELAY
// ======================================================
Future<void> _handleMapTap(LatLng latlng) async {
  // 🔥 CEK APAKAH SUDAH PROSES SEBELUMNYA
  if (_isProcessingTap) return;
  
  _isProcessingTap = true;
  
  try {
    // 🔥 VALIDASI CEPAT: CEK BATAS WILAYAH TERLEBIH DAHULU
    if (!_isInPaluBoundary(latlng.latitude, latlng.longitude)) {
      _showOutsidePaluWarning();
      return;
    }

    // 🔥 LANGSUNG SET LOKASI TANPA VALIDASI DETAIL DULU
    setState(() => _selectedLatLng = latlng);
    _getAddressFromLatLng(latlng.latitude, latlng.longitude);
    _showSnackBar('Lokasi dipilih - Kota Palu');

    // 🔥 VALIDASI DETAIL DILAKUKAN DI BACKGROUND (TIDAK MENGHAMBAT UI)
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final isInPalu = await _isLocationInPalu(latlng.latitude, latlng.longitude);
      if (!isInPalu && mounted) {
        // Jika ternyata tidak di Palu, reset lokasi
        setState(() => _selectedLatLng = null);
        _showOutsidePaluWarning();
      }
    });

  } catch (e) {
    debugPrint("Error handling map tap: $e");
    _showSnackBar('Gagal memvalidasi lokasi', isError: true);
  } finally {
    // 🔥 RESET FLAG SETELAH PROSES SELESAI
    _isProcessingTap = false;
  }
}

  // ======================================================
  // 🔹 PILIH GAMBAR
  // ======================================================
  Future<void> pickImage() async {
    try {
      final picker = ImagePicker();
      final pickedFile = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        imageQuality: 80,
      );
      if (pickedFile != null) {
        setState(() {
          _selectedImage = File(pickedFile.path);
        });
      }
    } catch (e) {
      debugPrint('Error picking image: $e');
      if (mounted) {
        _showSnackBar('Gagal memilih gambar', isError: true);
      }
    }
  }

  // ======================================================
  // 🔥 AMBIL LOKASI - DENGAN VALIDASI BOUNDARY KOTA PALU
  // ======================================================
  Future<void> getCurrentLocation() async {
    if (_gettingLocation) return;
    
    setState(() => _gettingLocation = true);

    try {
      // Cek izin dan layanan lokasi
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          _showSnackBar('Aktifkan layanan lokasi terlebih dahulu', isError: true);
        }
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission != LocationPermission.whileInUse && 
            permission != LocationPermission.always) {
          if (mounted) {
            _showSnackBar('Izin lokasi diperlukan untuk mengambil lokasi saat ini', isError: true);
          }
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          _showSnackBar('Izin lokasi ditolak permanen. Silakan aktifkan di pengaturan perangkat', isError: true);
        }
        return;
      }

      // 🔥 GUNAKAN LAST KNOWN POSITION DULU UNTUK LEBIH CEPAT
      Position? lastPosition = await Geolocator.getLastKnownPosition();
      if (lastPosition != null) {
        // 🔥 CEK BOUNDARY TERLEBIH DAHULU UNTUK EFISIENSI
        if (_isInPaluBoundary(lastPosition.latitude, lastPosition.longitude)) {
          // 🔥 CEK DETAIL APAKAH DI KOTA PALU
          final isInPalu = await _isLocationInPalu(
            lastPosition.latitude, 
            lastPosition.longitude
          );
          
          if (isInPalu) {
            _applyLocationToUI(lastPosition);
            _showSnackBar('Lokasi berhasil diambil (cepat) - Kota Palu');
          } else {
            _showOutsidePaluWarning();
          }
        } else {
          _showOutsidePaluWarning();
        }
        return;
      }

      // Jika tidak ada last known, ambil current position
      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.medium,
      );

      // 🔥 CEK BOUNDARY TERLEBIH DAHULU
      if (_isInPaluBoundary(position.latitude, position.longitude)) {
        // 🔥 CEK DETAIL APAKAH DI KOTA PALU
        final isInPalu = await _isLocationInPalu(
          position.latitude, 
          position.longitude
        );
        
        if (isInPalu) {
          _applyLocationToUI(position);
          _showSnackBar('Lokasi berhasil diambil - Kota Palu');
        } else {
          _showOutsidePaluWarning();
        }
      } else {
        _showOutsidePaluWarning();
      }
      
    } catch (e) {
      debugPrint("Error mengambil lokasi: $e");
      if (mounted) {
        _showSnackBar('Gagal mengambil lokasi: ${e.toString()}', isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _gettingLocation = false);
      }
    }
  }

  // ======================================================
  // 🔧 METHOD UNTUK MENERAPKAN LOKASI KE UI
  // ======================================================
  void _applyLocationToUI(Position position) {
    final newLatLng = LatLng(position.latitude, position.longitude);
    
    setState(() {
      _selectedLatLng = newLatLng;
      _mapLoaded = true;
    });

    // Update peta ke lokasi baru dengan zoom yang sama
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _selectedLatLng != null) {
        _mapController.move(_selectedLatLng!, _defaultZoom);
      }
    });

    // Ambil alamat
    _getAddressFromLatLng(position.latitude, position.longitude);
  }

  // ======================================================
  // 🔹 KONVERSI KOORDINAT → ALAMAT
  // ======================================================
  Future<void> _getAddressFromLatLng(double lat, double lon) async {
    try {
      final placemarks = await placemarkFromCoordinates(lat, lon);
      if (placemarks.isNotEmpty && mounted) {
        final p = placemarks.first;
        setState(() {
          _addressController.text =
              "${p.street ?? ''}, ${p.subLocality ?? ''}, ${p.locality ?? ''}";
        });
      }
    } catch (e) {
      debugPrint("⚠️ Gagal ambil alamat: $e");
      if (mounted) {
        setState(() {
          _addressController.text = "Lat: ${lat.toStringAsFixed(4)}, Lng: ${lon.toStringAsFixed(4)}";
        });
      }
    }
  }

  // ======================================================
  // 🔹 LOAD MAP DENGAN LOKASI DEFAULT
  // ======================================================
  void _loadMapWithDefaultLocation() {
    setState(() {
      _mapLoaded = true;
      _selectedLatLng = _defaultLocation;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _mapController.move(_defaultLocation, _defaultZoom);
      }
    });

    // Ambil alamat untuk lokasi default (Palu)
    _getAddressFromLatLng(_defaultLocation.latitude, _defaultLocation.longitude);
  }

  // ======================================================
  // 🔥 KIRIM LAPORAN - DENGAN VALIDASI KOTA PALU DOUBLE CHECK
  // ======================================================
  Future<void> submitReport() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    
    if (_selectedCategory == null) {
      if (mounted) {
        _showSnackBar('Pilih kategori laporan terlebih dahulu', isError: true);
      }
      return;
    }

    if (_selectedLatLng == null) {
      if (mounted) {
        _showSnackBar('Pilih lokasi terlebih dahulu di peta', isError: true);
      }
      return;
    }

    // 🔥 VALIDASI BOUNDARY TERLEBIH DAHULU (CEPAT)
    if (!_isInPaluBoundary(_selectedLatLng!.latitude, _selectedLatLng!.longitude)) {
      if (mounted) {
        _showSnackBar('Lokasi di luar batas wilayah Kota Palu', isError: true);
        _showOutsidePaluWarning();
      }
      return;
    }

    // 🔥 VALIDASI LOKASI PALU DETAIL SEBELUM KIRIM
    final isInPalu = await _isLocationInPalu(
      _selectedLatLng!.latitude, 
      _selectedLatLng!.longitude
    );
    
    if (!isInPalu) {
      if (mounted) {
        _showSnackBar('Laporan hanya dapat dibuat di wilayah Kota Palu', isError: true);
        _showOutsidePaluWarning();
      }
      return;
    }

    setState(() => submitting = true);

    try {
      final categoryLabel = _categories.firstWhere(
        (cat) => cat['value'] == _selectedCategory,
        orElse: () => {'label': _selectedCategory!},
      )['label']!;

      final res = await ApiService.postReport(
        title: _titleController.text,
        description: _descController.text,
        location: "${_selectedLatLng!.latitude}, ${_selectedLatLng!.longitude}",
        address: _addressController.text,
        category: categoryLabel,
        image: _selectedImage,
      );

      setState(() => submitting = false);

      if (res['success'] == true) {
        if (mounted) {
          _showSuccessDialog();
        }
        
        // 🔥 RESET FORM SETELAH BERHASIL KIRIM
        _resetForm();
        
        // 🔥 PANGGIL SEMUA CALLBACK UNTUK REFRESH DATA
        widget.onReportSubmitted?.call();
        widget.onRefreshHomePage?.call();
        
        debugPrint("✅ Laporan berhasil dikirim dan form direset");
        
      } else {
        if (mounted) {
          _showSnackBar(res['message'] ?? 'Gagal mengirim laporan', isError: true);
        }
      }
    } catch (e) {
      setState(() => submitting = false);
      if (mounted) {
        _showSnackBar('Error: $e', isError: true);
      }
    }
  }

  // ======================================================
  // 🔹 RESET FORM - DIPERBAIKI UNTUK MEMBERSIHKAN SEMUA FIELD
  // ======================================================
  void _resetForm() {
    _formKey.currentState?.reset();
    _titleController.clear();
    _descController.clear();
    _addressController.clear();
    
    setState(() {
      _selectedImage = null;
      _selectedLatLng = null;
      _selectedCategory = null;
      _mapLoaded = false;
    });
    
    // Kembali ke lokasi default Palu
    _loadMapWithDefaultLocation();
    
    if (mounted) {
      _showSnackBar('Form telah direset');
    }
    debugPrint("🔄 Form berhasil direset");
  }

  // ======================================================
  // 🎨 UI COMPONENTS
  // ======================================================

  void _showSnackBar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : const Color(0xFF27AE60),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
      ),
    );
  }

  void _showSuccessDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF27AE60).withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    FontAwesomeIcons.check,
                    color: Color(0xFF27AE60),
                    size: 32,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Laporan Berhasil Dikirim!',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF343A40),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Terima kasih telah berkontribusi menjaga kebersihan lingkungan Kota Palu. Laporan Anda akan segera diproses.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xFF6C757D),
                  ),
                ),
                const SizedBox(height: 20),
                Container(
                  height: 48,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF2E8B57), Color(0xFF4CAF7D)],
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        Navigator.of(context).pop();
                      },
                      child: Container(
                        alignment: Alignment.center,
                        child: const Text(
                          'Tutup',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1B5D3E), Color(0xFF2E8B57)],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2E8B57).withOpacity(0.3),
            blurRadius: 15,
            offset: const Offset(0, 8),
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
          
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  FontAwesomeIcons.solidFlag,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Laporkan Masalah',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Bantu jaga kebersihan lingkungan Kota Palu dengan melaporkan masalah yang ditemui',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.9),
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFormCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              // Judul Laporan
              _buildTitleField(),
              const SizedBox(height: 20),
              
              // Kategori
              _buildCategoryField(),
              const SizedBox(height: 20),
              
              // Deskripsi
              _buildDescriptionField(),
              const SizedBox(height: 20),
              
              // Lokasi
              _buildLocationField(),
              const SizedBox(height: 20),
              
              // Foto Bukti
              _buildImageField(),
              const SizedBox(height: 30),
              
              // Tombol Kirim
              _buildSubmitButton(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTitleField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              FontAwesomeIcons.heading,
              size: 16,
              color: Color(0xFF2E8B57),
            ),
            const SizedBox(width: 8),
            Text(
              'Judul Laporan',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: Color(0xFF343A40),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: _titleController,
          decoration: InputDecoration(
            hintText: 'Contoh: Sampah Menumpuk di Taman Kota Palu',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFE9ECEF)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF2E8B57), width: 2),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            filled: true,
            fillColor: Colors.white.withOpacity(0.9),
          ),
          validator: (value) {
            if (value == null || value.isEmpty) {
              return 'Judul laporan harus diisi';
            }
            return null;
          },
        ),
      ],
    );
  }

  Widget _buildCategoryField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              FontAwesomeIcons.tags,
              size: 16,
              color: Color(0xFF2E8B57),
            ),
            const SizedBox(width: 8),
            Text(
              'Kategori',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: Color(0xFF343A40),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: _selectedCategory,
          decoration: InputDecoration(
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFE9ECEF)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF2E8B57), width: 2),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            filled: true,
            fillColor: Colors.white.withOpacity(0.9),
          ),
          items: [
            const DropdownMenuItem(
              value: null,
              child: Text('Pilih kategori', style: TextStyle(color: Color(0xFF6C757D))),
            ),
            ..._categories.map((category) {
              return DropdownMenuItem(
                value: category['value'],
                child: Text(category['label']!),
              );
            }).toList(),
          ],
          onChanged: (value) {
            setState(() {
              _selectedCategory = value;
            });
          },
          validator: (value) {
            if (value == null) {
              return 'Pilih kategori laporan';
            }
            return null;
          },
        ),
      ],
    );
  }

  Widget _buildDescriptionField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              FontAwesomeIcons.fileLines,
              size: 16,
              color: Color(0xFF2E8B57),
            ),
            const SizedBox(width: 8),
            Text(
              'Deskripsi',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: Color(0xFF343A40),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: _descController,
          maxLines: 4,
          decoration: InputDecoration(
            hintText: 'Jelaskan kondisi tempat yang kotor secara detail di Kota Palu...',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFE9ECEF)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF2E8B57), width: 2),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            filled: true,
            fillColor: Colors.white.withOpacity(0.9),
          ),
          validator: (value) {
            if (value == null || value.isEmpty) {
              return 'Deskripsi laporan harus diisi';
            }
            return null;
          },
        ),
      ],
    );
  }

  Widget _buildLocationField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              FontAwesomeIcons.locationDot,
              size: 16,
              color: Color(0xFF2E8B57),
            ),
            const SizedBox(width: 8),
            Text(
              'Lokasi (Kota Palu)',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: Color(0xFF343A40),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        
        // Map Container - UKURAN LEBIH BESAR 200px
        Container(
          height: 200,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE9ECEF)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: _mapLoaded 
                ? FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: _selectedLatLng ?? _defaultLocation,
                      initialZoom: _defaultZoom,
                      interactionOptions: const InteractionOptions(
                        flags: ~InteractiveFlag.rotate,
                      ),
                      onTap: (tapPosition, latlng) {
                        _handleMapTap(latlng);
                      },
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.example.sibersih',
                      ),
                      if (_selectedLatLng != null)
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: _selectedLatLng!,
                              width: 40,
                              height: 40,
                              child: const Icon(
                                Icons.location_pin,
                                size: 40,
                                color: Colors.red,
                              ),
                            ),
                          ],
                        ),
                    ],
                  )
                : Material(
                    color: Colors.grey[100],
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: _loadMapWithDefaultLocation,
                      child: Container(
                        width: double.infinity,
                        height: double.infinity,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.map_outlined,
                              size: 40,
                              color: Colors.grey[400],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Tekan untuk memuat peta Kota Palu',
                              style: TextStyle(
                                color: Colors.grey[600],
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Atau gunakan tombol lokasi',
                              style: TextStyle(
                                color: Colors.grey[500],
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 12),
        
        // Input Alamat
        TextFormField(
          controller: _addressController,
          readOnly: true,
          decoration: InputDecoration(
            hintText: 'Alamat akan terisi otomatis...',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFE9ECEF)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF2E8B57), width: 2),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            filled: true,
            fillColor: Colors.white.withOpacity(0.9),
            suffixIcon: _gettingLocation
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF2E8B57),
                      ),
                    ),
                  )
                : IconButton(
                    onPressed: getCurrentLocation,
                    icon: const Icon(FontAwesomeIcons.locationCrosshairs),
                    color: const Color(0xFF2E8B57),
                  ),
          ),
          validator: (value) {
            if (value == null || value.isEmpty) {
              return 'Alamat lokasi harus diisi';
            }
            return null;
          },
        ),
      ],
    );
  }

  Widget _buildImageField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              FontAwesomeIcons.image,
              size: 16,
              color: Color(0xFF2E8B57),
            ),
            const SizedBox(width: 8),
            Text(
              'Foto Bukti',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: Color(0xFF343A40),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        
        if (_selectedImage != null)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            height: 150,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              image: DecorationImage(
                image: FileImage(_selectedImage!),
                fit: BoxFit.cover,
              ),
            ),
          ),
        
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFFE9ECEF)),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: pickImage,
              child: Container(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2E8B57).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        FontAwesomeIcons.camera,
                        color: Color(0xFF2E8B57),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Tambahkan Foto',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF343A40),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Unggah foto kondisi tempat (opsional)',
                            style: TextStyle(
                              color: Color(0xFF6C757D),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      FontAwesomeIcons.chevronRight,
                      color: Color(0xFF6C757D),
                      size: 16,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSubmitButton() {
    return Container(
      height: 56,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF2E8B57), Color(0xFF4CAF7D)],
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2E8B57).withOpacity(0.3),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: submitting ? null : submitReport,
          child: Container(
            alignment: Alignment.center,
            child: submitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        FontAwesomeIcons.paperPlane,
                        color: Colors.white,
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Kirim Laporan',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  // ======================================================
  // 🔹 BUILD UI UTAMA
  // ======================================================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 2,
        title: Text(
          'Buat Laporan',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 20,
            color: Color(0xFF343A40),
          ),
        ),
        centerTitle: false,
        iconTheme: const IconThemeData(color: Color(0xFF343A40)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            _buildHeader(),
            const SizedBox(height: 24),
            
            // Form Card
            _buildFormCard(),
          ],
        ),
      ),
    );
  }
}