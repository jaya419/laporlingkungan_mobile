import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import '../services/api_service.dart';
import '../services/local_storage.dart';

class HistoryPage extends StatefulWidget {
  final VoidCallback? onReportSubmitted;
  final VoidCallback? onProfileCompleted;
  final VoidCallback? onReportDeleted;
  
  const HistoryPage({
    super.key,
    this.onReportSubmitted,
    this.onProfileCompleted,
    this.onReportDeleted,
  });

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> with WidgetsBindingObserver {
  List<dynamic> reports = [];
  bool loading = true;
  bool hasError = false;
  String errorMessage = '';

  // 🔥 VARIABLE BARU UNTUK FOTO PROFIL - SAMA SEPERTI DI PROFILE PAGE
  Map<String, dynamic>? user;
  Map<String, dynamic>? profile;
  String? _profilePhoto;
  String? _userName;

  // =========================================================
  // 🔹 Load semua laporan dari backend - DIPERBAIKI
  // =========================================================
  Future<void> load() async {
    if (!mounted) return;
    
    setState(() {
      loading = true;
      hasError = false;
      errorMessage = '';
    });

    try {
      // 🔥 LOAD DATA USER DAN PROFIL UNTUK FOTO - SAMA SEPERTI DI PROFILE PAGE
      await _loadUserAndProfile();

      final res = await ApiService.getReports();
      
      if (!mounted) return;
      
      if (res['success'] == true) {
        setState(() {
          reports = List.from(res['data'] ?? []);
          loading = false;
        });
        
        // DEBUG: Print status semua laporan
        for (int i = 0; i < reports.length; i++) {
          final report = reports[i];
          final status = report['status']?.toString().toLowerCase() ?? 'menunggu';
          debugPrint("📋 Laporan $i - Status: $status - Judul: ${report['title']}");
        }
        
        debugPrint("✅ Berhasil memuat ${reports.length} laporan");
      } else {
        setState(() {
          hasError = true;
          errorMessage = res['message'] ?? 'Gagal memuat laporan';
          loading = false;
        });
        debugPrint("❌ Gagal memuat laporan: ${res['message']}");
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        hasError = true;
        errorMessage = 'Error: $e';
        loading = false;
      });
      debugPrint("❌ Exception saat memuat laporan: $e");
    }
  }

  // =========================================================
  // 🔥 LOAD USER DAN PROFILE - SAMA SEPERTI DI PROFILE PAGE
  // =========================================================
  Future<void> _loadUserAndProfile() async {
    try {
      // SAMA PERSIS DENGAN CARA DI PROFILE PAGE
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
        debugPrint('🔍 Profile Response di HistoryPage: $profileRes');
        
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
      debugPrint('Error loading profile in HistoryPage: $e');
    }
  }

  // =========================================================
  // 🔹 Helper: Ambil inisial dari nama - SAMA SEPERTI DI PROFILE PAGE
  // =========================================================
  String getInitial(String? name) {
    if (name == null || name.isEmpty) return 'U';
    return name[0].toUpperCase();
  }

  // =========================================================
  // 🔹 Hapus laporan - DIPERBARUI DENGAN CALLBACK
  // =========================================================
  Future<void> deleteReport(int id, String title) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => _buildDeleteDialog(title),
    );

    if (confirm == true) {
      final res = await ApiService.deleteReport(id);
      if (res['success'] == true) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Laporan "$title" berhasil dihapus'),
              backgroundColor: Color(0xFF2E8B57),
              duration: Duration(seconds: 2),
            ),
          );
        }
        
        // 🔥 HAPUS DARI LIST LOKAL
        setState(() {
          reports.removeWhere((r) => r['id'] == id);
        });
        
        // 🔥 PANGGIL CALLBACK UNTUK REFRESH HOME PAGE
        widget.onReportDeleted?.call();
        
        debugPrint("🗑️ Laporan dihapus, memicu refresh HomePage");
        
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(res['message'] ?? 'Gagal menghapus laporan'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  // =========================================================
  // 🔹 Helper: Buat URL gambar penuh - DIPERBAIKI
  // =========================================================
  String getImageUrl(dynamic r) {
    try {
      final image = r['image'] ?? '';
      if (image.isEmpty) return '';
      
      // Cek jika sudah full URL
      if (image.startsWith('http')) return image;
      
      // Jika relative path, tambahkan base URL
      const baseUrl = 'http://192.168.1.12:8000';
      return '$baseUrl/storage/$image';
    } catch (e) {
      debugPrint("Error getImageUrl: $e");
      return '';
    }
  }

  // =========================================================
  // 🔹 Format waktu relatif - DIPERBAIKI
  // =========================================================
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

  // =========================================================
  // 🔥 METHOD BARU: Tampilkan foto full screen
  // =========================================================
  void _showFullScreenImage(String imageUrl, String title) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: EdgeInsets.all(20),
        child: Stack(
          children: [
            // Background overlay
            Positioned.fill(
              child: Container(
                color: Colors.black87,
              ),
            ),
            
            // Image content
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Title
                  Padding(
                    padding: EdgeInsets.only(bottom: 16),
                    child: Text(
                      title,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  
                  // Image container
                  Container(
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.of(context).size.width * 0.9,
                      maxHeight: MediaQuery.of(context).size.height * 0.7,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black45,
                          blurRadius: 20,
                          offset: Offset(0, 10),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        imageUrl,
                        fit: BoxFit.contain,
                        loadingBuilder: (context, child, loadingProgress) {
                          if (loadingProgress == null) return child;
                          return Container(
                            width: 300,
                            height: 300,
                            child: Center(
                              child: CircularProgressIndicator(
                                valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                              ),
                            ),
                          );
                        },
                        errorBuilder: (context, error, stackTrace) {
                          return Container(
                            width: 300,
                            height: 300,
                            color: Colors.grey[800],
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.error_outline,
                                  color: Colors.white54,
                                  size: 50,
                                ),
                                SizedBox(height: 8),
                                Text(
                                  'Gagal memuat gambar',
                                  style: TextStyle(
                                    color: Colors.white54,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  
                  // Close button
                  Container(
                    margin: EdgeInsets.only(top: 20),
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(25),
                        ),
                        padding: EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      ),
                      child: Text('Tutup'),
                    ),
                  ),
                ],
              ),
            ),
            
            // Close button (X) di pojok kanan atas
            Positioned(
              top: 40,
              right: 20,
              child: IconButton(
                onPressed: () {
                  Navigator.of(context).pop();
                },
                icon: Icon(
                  Icons.close,
                  color: Colors.white,
                  size: 30,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // =========================================================
  // 🔥 METHOD BARU: GET STATUS COLOR - SAMA SEPERTI DI HOME PAGE
  // =========================================================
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
        return Color(0xFFD97706); // 🔥 KUNING TUA
    }
  }

  // =========================================================
  // 🔥 METHOD BARU: GET STATUS TEXT - SAMA SEPERTI DI HOME PAGE
  // =========================================================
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
  // 🔹 Cek perubahan ketika halaman aktif kembali
  // =========================================================
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      load();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  @override
  void didUpdateWidget(HistoryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // =========================================================
  // 🎨 UI COMPONENTS - MENGIKUTI TAMPILAN HOME PAGE
  // =========================================================

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF2E8B57).withOpacity(0.1), Color(0xFF4CAF7D).withOpacity(0.1)],
              ),
              shape: BoxShape.circle,
            ),
            child: Icon(
              FontAwesomeIcons.clipboardList,
              size: 56,
              color: Color(0xFF2E8B57).withOpacity(0.5),
            ),
          ),
          SizedBox(height: 20),
          Text(
            'Tidak ada laporan',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: Color(0xFF343A40),
            ),
          ),
          SizedBox(height: 8),
          Text(
            'Belum ada laporan yang dibuat',
            style: TextStyle(
              color: Color(0xFF6C757D),
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.error_outline,
            size: 64,
            color: Colors.red,
          ),
          SizedBox(height: 16),
          Text(
            'Gagal Memuat Data',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: Color(0xFF343A40),
            ),
          ),
          SizedBox(height: 8),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              errorMessage,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xFF6C757D),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 🔥 WIDGET BUILD REPORT CARD YANG SAMA DENGAN HOME PAGE - TAPI DITAMBAHKAN TOMBOL
  Widget _buildReportCard(dynamic report, int index) {
    final imageUrl = getImageUrl(report);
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
          // Gambar atau placeholder gradient - SAMA DENGAN HOME PAGE + GESTURE DETECTOR
          GestureDetector(
            onTap: imageUrl.isNotEmpty ? () {
              _showFullScreenImage(imageUrl, title);
            } : null,
            child: Container(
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
              ) : Stack(
                children: [
                  // Background image sudah ditangani oleh decoration
                  // Overlay untuk efek hover
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(20),
                          topRight: Radius.circular(20),
                        ),
                        color: Colors.black.withOpacity(0.3),
                      ),
                      child: Center(
                        child: Icon(
                          Icons.zoom_in,
                          color: Colors.white,
                          size: 40,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          
          // Content - SAMA DENGAN HOME PAGE TAPI DITAMBAHKAN TOMBOL
          Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header dengan waktu, kategori, dan status - SAMA DENGAN HOME PAGE
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Kategori dan Status dalam satu row - SAMA DENGAN HOME PAGE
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
                        // 🔥 STATUS BADGE - SAMA DENGAN HOME PAGE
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
                
                // Judul laporan - SAMA DENGAN HOME PAGE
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
                
                // Deskripsi - SAMA DENGAN HOME PAGE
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
                
                // Alamat - SAMA DENGAN HOME PAGE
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
                
                // 🔥 TOMBOL TAMBAHAN KHUSUS UNTUK HISTORY PAGE - PERTAHANKAN FITUR INI
                SizedBox(height: 12),
                Row(
                  children: [
                    // Tombol Lihat Foto - HANYA JIKA ADA GAMBAR
                    if (imageUrl.isNotEmpty) ...[
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            _showFullScreenImage(imageUrl, title);
                          },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Color(0xFF2E8B57),
                            side: BorderSide(color: Color(0xFF2E8B57)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            padding: EdgeInsets.symmetric(vertical: 8),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.photo_library_outlined, size: 16),
                              SizedBox(width: 6),
                              Text(
                                'Lihat Foto',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(width: 12),
                    ],
                    
                    // Tombol Hapus - FITUR KHUSUS HISTORY PAGE
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => deleteReport(report['id'], title),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Color(0xFFE74C3C),
                          side: BorderSide(color: Color(0xFFE74C3C)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          padding: EdgeInsets.symmetric(vertical: 8),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.delete_outline, size: 16),
                            SizedBox(width: 6),
                            Text(
                              'Hapus',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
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

  Widget _buildDeleteDialog(String title) {
    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      child: Container(
        padding: EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Icon
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: Color(0xFFE74C3C).withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.delete_outline,
                color: Color(0xFFE74C3C),
                size: 30,
              ),
            ),
            SizedBox(height: 16),
            
            // Title
            Text(
              'Hapus Laporan',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Color(0xFF343A40),
              ),
            ),
            SizedBox(height: 8),
            
            // Message
            Text(
              'Apakah Anda yakin ingin menghapus laporan "$title"?',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xFF6C757D),
                fontSize: 14,
              ),
            ),
            SizedBox(height: 24),
            
            // Buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      Navigator.of(context).pop(false);
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Color(0xFF6C757D),
                      side: BorderSide(color: Colors.grey.shade300),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: Text('Batal'),
                  ),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).pop(true);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Color(0xFFE74C3C),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: Text('Hapus'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return Scaffold(
        backgroundColor: Color(0xFFF8F9FA),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF2E8B57)),
              ),
              SizedBox(height: 16),
              Text(
                'Memuat riwayat laporan...',
                style: TextStyle(
                  color: Color(0xFF6C757D),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (hasError) {
      return Scaffold(
        backgroundColor: Color(0xFFF8F9FA),
        body: _buildErrorState(),
      );
    }

    return Scaffold(
      backgroundColor: Color(0xFFF8F9FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 2,
        title: Text(
          'Riwayat Laporan',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 20,
            color: Color(0xFF343A40),
          ),
        ),
        centerTitle: false,
        // 🔥 PERUBAHAN: Hapus actions/avatar di AppBar
        actions: [],
      ),
      body: reports.isEmpty
          ? _buildEmptyState()
          : RefreshIndicator(
              onRefresh: load,
              child: ListView.builder(
                padding: EdgeInsets.all(16),
                itemCount: reports.length,
                itemBuilder: (context, index) {
                  return _buildReportCard(reports[index], index);
                },
              ),
            ),
    );
  }
}