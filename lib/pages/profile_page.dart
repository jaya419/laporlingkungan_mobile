import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/local_storage.dart';
import 'auth/login_page.dart';

class ProfilePage extends StatefulWidget {
  final VoidCallback? onProfileUpdated;
  
  const ProfilePage({
    super.key,
    this.onProfileUpdated,
  });

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  Map<String, dynamic>? user;
  Map<String, dynamic>? profile;
  bool loading = true;

  // =========================================================
  // 🔹 Load user data dari LocalStorage dan API
  // =========================================================
  Future<void> load() async {
    setState(() => loading = true);
    
    try {
      final storedUser = await LocalStorage.getUserData();
      if ((storedUser['name'] ?? '').isNotEmpty &&
          (storedUser['email'] ?? '').isNotEmpty) {
        setState(() {
          user = storedUser;
        });
      }

      final res = await ApiService.getUserData();
      if (res['success'] == true) {
        final apiUser = res['data']?['user'] ?? res['data'];
        if (apiUser != null) {
          await LocalStorage.setUserData(apiUser);
          setState(() {
            user = apiUser;
          });
        }
      } else {
        setState(() {
          user = storedUser;
        });
      }

      if (user?['id'] != null) {
        final profileRes = await ApiService.getProfile(user!['id']);
        print('🔍 Profile Response: $profileRes'); // DEBUG
        
        if (profileRes['success'] == true && profileRes['data'] != null) {
          setState(() {
            profile = profileRes['data'];
          });
          
          // DEBUG: Print semua field yang ada di profile
          print('📋 Profile Data Fields:');
          profileRes['data']?.forEach((key, value) {
            print('   $key: $value');
          });
        } else {
          print('❌ Profile not found or error: ${profileRes['message']}');
        }
      }
    } catch (e) {
      debugPrint('Error loading profile: $e');
    } finally {
      setState(() => loading = false);
    }
  }

  // =========================================================
  // 🔹 Logout
  // =========================================================
  Future<void> logout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => _buildLogoutDialog(),
    );

    if (confirm == true) {
      await ApiService.logout();
      await LocalStorage.clearAll();
      if (mounted) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const LoginPage()),
          (route) => false,
        );
      }
    }
  }

  // =========================================================
  // 🔹 Hapus Akun
  // =========================================================
  Future<void> _confirmDeleteAccount() async {
    final TextEditingController passwordController = TextEditingController();

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => _buildDeleteAccountDialog(passwordController),
    );

    if (result == true) {
      final password = passwordController.text.trim();
      if (password.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Password tidak boleh kosong')),
          );
        }
        return;
      }

      final res = await ApiService.deleteAccount(password);

      if (res['success'] == true) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Akun berhasil dihapus')),
          );
          await Future.delayed(const Duration(seconds: 1));
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => const LoginPage()),
            (route) => false,
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(res['message'] ?? 'Gagal menghapus akun'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(ProfilePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    load();
  }

  // =========================================================
  // 🔹 Helper: Ambil inisial dari nama
  // =========================================================
  String getInitial(String? name) {
    if (name == null || name.isEmpty) return 'U';
    return name[0].toUpperCase();
  }

  // =========================================================
  // 🔹 Helper: Cek apakah profil sudah lengkap
  // =========================================================
  bool get isProfileComplete {
    return profile != null && 
           profile!['nik'] != null && 
           profile!['full_name'] != null;
  }

  // =========================================================
  // 🔹 Helper: Cek apakah field tertentu kosong
  // =========================================================
  bool isFieldEmpty(String? value) {
    return value == null || value.toString().trim().isEmpty || value == '-';
  }

  // =========================================================
  // 🔹 Helper: Get phone number dengan berbagai kemungkinan field
  // =========================================================
  String getPhoneNumber() {
    if (profile == null) return '-';
    
    final possibleFields = [
      'phone', 'phone_number', 'telepon', 'no_telepon', 
      'no_phone', 'mobile', 'mobile_number', 'handphone', 'no_hp'
    ];
    
    for (var field in possibleFields) {
      if (profile![field] != null && profile![field].toString().isNotEmpty) {
        return profile![field].toString();
      }
    }
    
    return '-';
  }

  // =========================================================
  // 🔹 Helper: Format tanggal bergabung
  // =========================================================
  String getJoinDate() {
    if (user?['created_at'] != null) {
      try {
        final date = DateTime.parse(user!['created_at']);
        final months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
        return 'Bergabung sejak ${months[date.month - 1]} ${date.year}';
      } catch (e) {
        return 'Bergabung sejak 2023';
      }
    }
    return 'Bergabung sejak 2023';
  }

  // =========================================================
  // 🎨 UI COMPONENTS - DENGAN TAMPILAN BARU
  // =========================================================

  Widget _buildProfileInfoCard() {
    final displayName = user?['name'] ?? 'User Name';
    final displayEmail = user?['email'] ?? 'user@example.com';
    final profilePhoto = profile?['photo'];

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
          // Header
          Container(
            padding: EdgeInsets.all(20),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: Colors.grey.shade200,
                  width: 1,
                ),
              ),
            ),
            child: Text(
              'Informasi Profil',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Color(0xFF343A40),
              ),
            ),
          ),
          // Content
          Container(
            padding: EdgeInsets.all(20),
            child: Column(
              children: [
                // User Avatar and Info
                Row(
                  children: [
                    Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF2E8B57), Color(0xFF4CAF7D)],
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: profilePhoto != null
                          ? ClipOval(
                              child: Image.network(
                                'http://192.168.1.12:8000/storage/$profilePhoto',
                                width: 80,
                                height: 80,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Center(
                                  child: Text(
                                    getInitial(displayName),
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 28,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                            )
                          : Center(
                              child: Text(
                                getInitial(displayName),
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 28,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                    ),
                    SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            displayName,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF343A40),
                            ),
                          ),
                          SizedBox(height: 6),
                          Text(
                            displayEmail,
                            style: TextStyle(
                              color: Color(0xFF6C757D),
                              fontSize: 14,
                            ),
                          ),
                          SizedBox(height: 6),
                          Row(
                            children: [
                              Icon(
                                Icons.calendar_today,
                                size: 14,
                                color: Color(0xFF6C757D),
                              ),
                              SizedBox(width: 6),
                              Text(
                                getJoinDate(),
                                style: TextStyle(
                                  color: Color(0xFF6C757D),
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 6),
                          Container(
                            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: isProfileComplete ? Color(0xFF2E8B57).withOpacity(0.1) : Color(0xFFFFA726).withOpacity(0.1),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isProfileComplete ? Color(0xFF2E8B57) : Color(0xFFFFA726),
                              ),
                            ),
                            child: Text(
                              isProfileComplete ? 'Profil Lengkap' : 'Profil Belum Lengkap',
                              style: TextStyle(
                                fontSize: 11,
                                color: isProfileComplete ? Color(0xFF2E8B57) : Color(0xFFFFA726),
                                fontWeight: FontWeight.bold,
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

Widget _buildPersonalInfoCard() {
  final nik = profile?['nik'] ?? '-';
  final fullName = profile?['full_name'] ?? '-';
  final address = profile?['address'] ?? '-';
  final phone = getPhoneNumber();
  final gender = profile?['gender'] ?? '-';

  final personalInfoItems = [
    {
      'icon': Icons.credit_card,
      'title': 'NIK',
      'value': nik,
      'color': Color(0xFF3498DB),
      'isEmpty': isFieldEmpty(nik),
    },
    {
      'icon': Icons.person,
      'title': 'Nama Lengkap',
      'value': fullName,
      'color': Color(0xFF9B59B6),
      'isEmpty': isFieldEmpty(fullName),
    },
    {
      'icon': Icons.location_on,
      'title': 'Alamat',
      'value': address,
      'color': Color(0xFFE67E22),
      'isEmpty': isFieldEmpty(address),
    },
    {
      'icon': Icons.phone,
      'title': 'No. Telepon',
      'value': phone,
      'color': Color(0xFF2ECC71),
      'isEmpty': isFieldEmpty(phone),
    },
    {
      'icon': Icons.people,
      'title': 'Jenis Kelamin',
      'value': gender,
      'color': Color(0xFFE74C3C),
      'isEmpty': isFieldEmpty(gender),
    },
  ];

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
        // Header
        Container(
          padding: EdgeInsets.all(20),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: Colors.grey.shade200,
                width: 1,
              ),
            ),
          ),
          child: Text(
            'Informasi Pribadi',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Color(0xFF343A40),
            ),
          ),
        ),
        // Personal Info List
        Column(
          children: personalInfoItems.map((item) => _buildPersonalInfoItem(item)).toList(),
        ),
      ],
    ),
  );
}

Widget _buildPersonalInfoItem(Map<String, dynamic> item) {
  bool isEmpty = item['isEmpty'] ?? false;
  
  return Container(
    decoration: BoxDecoration(
      border: Border(
        bottom: BorderSide(
          color: Colors.grey.shade200,
          width: 1,
        ),
      ),
    ),
    child: ListTile(
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: item['color'].withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(
          item['icon'],
          color: item['color'],
          size: 20,
        ),
      ),
      title: Text(
        item['title'],
        style: TextStyle(
          fontWeight: FontWeight.w500,
          color: Color(0xFF343A40),
        ),
      ),
      subtitle: Text(
        item['value'],
        style: TextStyle(
          fontSize: 14,
          color: isEmpty ? Color(0xFFFFA726) : Color(0xFF6C757D),
          fontWeight: isEmpty ? FontWeight.w500 : FontWeight.normal,
        ),
      ),
      trailing: isEmpty 
          ? Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: Color(0xFFFFA726).withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.warning_amber_rounded,
                size: 14,
                color: Color(0xFFFFA726),
              ),
            )
          : Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.check_circle_rounded,
                size: 16,
                color: Color(0xFF2ECC71),
              ),
            ),
    ),
  );
}

  Widget _buildSettingsCard() {
    final settings = [
      {
        'icon': Icons.delete_outline,
        'title': 'Hapus Akun Anda',
        'isDestructive': true,
        'description': 'Hapus akun dan semua data permanen',
      },
    ];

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
          // Header
          Container(
            padding: EdgeInsets.all(20),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: Colors.grey.shade200,
                  width: 1,
                ),
              ),
            ),
            child: Text(
              'Pengaturan',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Color(0xFF343A40),
              ),
            ),
          ),
          // Settings List
          Column(
            children: settings.map((setting) => _buildSettingItem(setting)).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingItem(Map<String, dynamic> setting) {
    bool isDestructive = setting['isDestructive'] ?? false;
    
    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: Colors.grey.shade200,
            width: 1,
          ),
        ),
      ),
      child: ListTile(
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: isDestructive 
                ? Color(0xFFE74C3C).withOpacity(0.1)
                : Color(0xFF2E8B57).withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            setting['icon'],
            color: isDestructive ? Color(0xFFE74C3C) : Color(0xFF2E8B57),
            size: 20,
          ),
        ),
        title: Text(
          setting['title'],
          style: TextStyle(
            fontWeight: FontWeight.w500,
            color: isDestructive ? Color(0xFFE74C3C) : Color(0xFF343A40),
          ),
        ),
        subtitle: Text(
          setting['description'],
          style: TextStyle(
            fontSize: 12,
            color: Color(0xFF6C757D),
          ),
        ),
        trailing: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: Colors.grey.shade100,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            Icons.arrow_forward_ios_rounded,
            size: 14,
            color: Color(0xFF6C757D),
          ),
        ),
        onTap: () {
          if (setting['title'] == 'Hapus Akun Anda') {
            _confirmDeleteAccount();
          }
        },
      ),
    );
  }

  Widget _buildLogoutButton() {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Color(0xFFE74C3C).withOpacity(0.3),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: ElevatedButton(
        onPressed: logout,
        style: ElevatedButton.styleFrom(
          backgroundColor: Color(0xFFE74C3C),
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          minimumSize: Size(double.infinity, 50),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.logout_rounded, size: 18),
            SizedBox(width: 8),
            Text(
              'Keluar',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLogoutDialog() {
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
                Icons.logout_rounded,
                color: Color(0xFFE74C3C),
                size: 30,
              ),
            ),
            SizedBox(height: 16),
            
            // Title
            Text(
              'Konfirmasi Keluar',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Color(0xFF343A40),
              ),
            ),
            SizedBox(height: 8),
            
            // Message
            Text(
              'Apakah Anda yakin ingin keluar dari aplikasi?',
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
                    onPressed: () => Navigator.of(context).pop(false),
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
                    onPressed: () => Navigator.of(context).pop(true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Color(0xFFE74C3C),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: Text('Keluar'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDeleteAccountDialog(TextEditingController passwordController) {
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
                Icons.warning_amber_rounded,
                color: Color(0xFFE74C3C),
                size: 30,
              ),
            ),
            SizedBox(height: 16),
            
            // Title
            Text(
              'Hapus Akun',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Color(0xFF343A40),
              ),
            ),
            SizedBox(height: 8),
            
            // Message
            Text(
              'Masukkan password untuk menghapus akun Anda. Tindakan ini tidak dapat dibatalkan.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xFF6C757D),
                fontSize: 14,
              ),
            ),
            SizedBox(height: 16),
            
            // Password Field
            TextField(
              controller: passwordController,
              obscureText: true,
              decoration: InputDecoration(
                labelText: 'Password',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Color(0xFF2E8B57)),
                ),
              ),
            ),
            SizedBox(height: 24),
            
            // Buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(false),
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
                    onPressed: () => Navigator.of(context).pop(true),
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

// ... (import dan bagian atas kode tetap sama)

// ... (import dan bagian atas kode tetap sama)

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
                'Memuat profil...',
                style: TextStyle(
                  color: Color(0xFF6C757D),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Color(0xFFF8F9FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 2,
        title: Text(
          'Profil',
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
      body: SingleChildScrollView(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Profile Info Card
            _buildProfileInfoCard(),
            SizedBox(height: 24),
            
            // Personal Information Card (dengan penjelasan seperti pengaturan)
            _buildPersonalInfoCard(),
            SizedBox(height: 24),
            
            // Settings Card
            _buildSettingsCard(),
            SizedBox(height: 24),
            
            // Logout Button
            _buildLogoutButton(),
            SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}