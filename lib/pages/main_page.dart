import 'package:flutter/material.dart';
import 'home_page.dart';
import 'report_page.dart';
import 'history_page.dart';
import 'profile_page.dart';
import 'profile_form_page.dart'; // 🔥 IMPORT BARU
import '../services/local_storage.dart'; // 🔥 IMPORT BARU

class MainPage extends StatefulWidget {
  const MainPage({super.key});

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  int _selectedIndex = 0;
  bool _checkingProfile = true; // 🔥 STATE BARU UNTUK CEK PROFIL

  // 🔥 GLOBAL KEY UNTUK HOME PAGE AGAR BISA DIKONTROL DARI LUAR
  final GlobalKey<HomePageState> _homePageKey = GlobalKey<HomePageState>();

  // 🔹 SIMPAN SEMUA HALAMAN DENGAN CALLBACK SUPPORT
  late final List<Widget> _pages;

  // 🔹 UNTUK TRACK REFRESH - gunakan UniqueKey sebagai alternatif
  UniqueKey _historyKey = UniqueKey();
  UniqueKey _profileKey = UniqueKey();

  @override
  void initState() {
    super.initState();
    _checkProfileCompleteness(); // 🔥 CEK PROFIL SAAT PERTAMA KALI
  }

  // 🔥 METHOD BARU: CEK KELENGKAPAN PROFIL
  Future<void> _checkProfileCompleteness() async {
    try {
      final isProfileComplete = await LocalStorage.isProfileComplete();
      
      if (!isProfileComplete) {
        // Jika profil belum lengkap, arahkan ke ProfileFormPage
        if (mounted) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(builder: (_) => const ProfileFormPage()),
              (route) => false,
            );
          });
        }
        return;
      }
      
      // Jika profil sudah lengkap, lanjutkan inisialisasi halaman
      _initializePages();
      
      if (mounted) {
        setState(() {
          _checkingProfile = false;
        });
      }
    } catch (e) {
      debugPrint('Error checking profile completeness: $e');
      // Fallback: lanjutkan dengan inisialisasi halaman
      _initializePages();
      if (mounted) {
        setState(() {
          _checkingProfile = false;
        });
      }
    }
  }

  void _initializePages() {
    _pages = [
      // 🔥 HOME PAGE DENGAN GLOBAL KEY
      HomePage(
        key: _homePageKey,
      ),
      
      // 🔥 REPORT PAGE DENGAN CALLBACK REFRESH HOME PAGE
      ReportPage(
        onReportSubmitted: _refreshHistoryPage,
        onNavigateToProfileForm: _refreshAllPages,
        onRefreshHomePage: _refreshHomePage,
      ),
      
      // 🔥 HISTORY PAGE DENGAN CALLBACK REFRESH HOME PAGE SETELAH HAPUS
      HistoryPage(
        key: _historyKey,
        onReportSubmitted: _refreshHistoryPage,
        onProfileCompleted: _refreshAllPages,
        onReportDeleted: _refreshHomePage,
      ),
      
      // Profile Page dengan key untuk force refresh
      ProfilePage(
        key: _profileKey,
        onProfileUpdated: _refreshProfilePage,
      ),
    ];
  }

  // 🔥 REFRESH FUNCTIONS
  void _refreshHomePage() {
    // Panggil method refresh di HomePage
    _homePageKey.currentState?.refreshRecentReports();
    debugPrint("🔄 Refresh HomePage dipicu");
  }

  void _refreshHistoryPage() {
    // Force rebuild HistoryPage dengan key baru
    setState(() {
      _historyKey = UniqueKey();
      _pages[2] = HistoryPage(
        key: _historyKey,
        onReportSubmitted: _refreshHistoryPage,
        onProfileCompleted: _refreshAllPages,
        onReportDeleted: _refreshHomePage,
      );
    });
    debugPrint("🔄 Refresh HistoryPage dipicu");
  }

  void _refreshProfilePage() {
    // Force rebuild ProfilePage dengan key baru
    setState(() {
      _profileKey = UniqueKey();
      _pages[3] = ProfilePage(
        key: _profileKey,
        onProfileUpdated: _refreshProfilePage,
      );
    });
    debugPrint("🔄 Refresh ProfilePage dipicu");
  }

  void _refreshAllPages() {
    _refreshHomePage();
    _refreshHistoryPage();
    _refreshProfilePage();
    debugPrint("🔄 Refresh semua halaman dipicu");
  }

  void _onItemTapped(int idx) {
    if (idx != _selectedIndex) {
      setState(() => _selectedIndex = idx);
    }
  }

  @override
  Widget build(BuildContext context) {
    // 🔥 TAMPILKAN LOADING JIKA MASIH MENGECEK PROFIL
    if (_checkingProfile) {
      return Scaffold(
        backgroundColor: Color(0xFFF8FAFC),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF2E8B57), Color(0xFF3CB371)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: const CircularProgressIndicator(
                  strokeWidth: 3,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                "Memeriksa kelengkapan profil...",
                style: TextStyle(
                  color: Color(0xFF6B7280),
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: _pages,
      ),
      
      bottomNavigationBar: _buildCustomBottomNavigationBar(),
    );
  }

  // 🔥 TAMBAHKAN METHOD INI UNTUK CUSTOM BOTTOM NAVIGATION BAR
  Widget _buildCustomBottomNavigationBar() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 8,
            offset: Offset(0, -4),
          ),
        ],
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(20),
          topRight: Radius.circular(20),
        ),
      ),
      child: SafeArea(
        child: Row(
          children: [
            _buildNavItem(Icons.home, 'Beranda', 0),
            _buildNavItem(Icons.add_circle, 'Lapor', 1),
            _buildNavItem(Icons.history, 'Riwayat', 2),
            _buildNavItem(Icons.person, 'Profil', 3),
          ],
        ),
      ),
    );
  }

  // 🔥 METHOD UNTUK MEMBUAT ITEM NAVIGASI
  Widget _buildNavItem(IconData icon, String label, int index) {
    bool isActive = index == _selectedIndex;
    
    return Expanded(
      child: GestureDetector(
        onTap: () => _onItemTapped(index),
        child: Container(
          padding: EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            border: isActive
                ? Border(
                    top: BorderSide(
                      color: Color(0xFF2E8B57),
                      width: 3,
                    ),
                  )
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                color: isActive ? Color(0xFF2E8B57) : Colors.grey,
                size: 24,
              ),
              SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: isActive ? Color(0xFF2E8B57) : Colors.grey,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}