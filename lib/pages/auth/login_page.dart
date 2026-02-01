import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import '../../services/api_service.dart';
import '../../services/local_storage.dart';
import '../main_page.dart';
import 'register_page.dart';
import '../profile_form_page.dart';

class LoginPage extends StatefulWidget {
  final bool showSplash;
  
  const LoginPage({super.key, this.showSplash = true});
  
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _showSplash = true;
  bool _checkingAuth = true;

  @override
  void initState() {
    super.initState();
    
    if (!widget.showSplash) {
      _showSplash = false;
      _checkingAuth = false;
    } else {
      _checkExistingAuth();
    }
  }

  Future<void> _checkExistingAuth() async {
    try {
      final isLoggedIn = await LocalStorage.isLoggedIn();
      final userData = await LocalStorage.getUserData();
      
      if (isLoggedIn && userData['id'] != null && userData['id'] != 0) {
        final isProfileComplete = await _checkProfileComplete(userData['id']);
        
        if (mounted) {
          if (isProfileComplete) {
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(builder: (_) => const MainPage()),
              (route) => false,
            );
          } else {
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(builder: (_) => const ProfileFormPage()),
              (route) => false,
            );
          }
          return;
        }
      }
    } catch (e) {
      debugPrint('Error checking auth: $e');
    }
    
    if (mounted) {
      setState(() {
        _checkingAuth = false;
      });
    }
  }

  Future<bool> _checkProfileComplete(int userId) async {
    try {
      final profileResponse = await ApiService.getProfile(userId);
      if (profileResponse['success'] == true && profileResponse['data'] != null) {
        final profile = profileResponse['data'];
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
        
        await LocalStorage.setProfileComplete(isComplete);
        return isComplete;
      }
      await LocalStorage.setProfileComplete(false);
      return false;
    } catch (e) {
      debugPrint('Error checking profile completeness: $e');
      await LocalStorage.setProfileComplete(false);
      return false;
    }
  }

  void _navigateToLoginScreen() {
    setState(() {
      _showSplash = false;
    });
  }

  Future<void> _login() async {
    if (_formKey.currentState!.validate()) {
      setState(() => _isLoading = true);

      final res = await ApiService.login(
        _emailController.text.trim(),
        _passwordController.text.trim(),
      );

      setState(() => _isLoading = false);

      if (res['success'] == true) {
        final userData = res['data']?['user'] ?? res['user'] ?? res['data'];
        final token = res['data']?['token'] ?? res['token'];

        if (userData != null && token != null) {
          await LocalStorage.saveLoginSession(token: token, user: userData);
          
          final userId = userData['id'] ?? userData['id'];
          final isProfileComplete = await _checkProfileComplete(userId);
          
          await Future.delayed(const Duration(milliseconds: 200));

          if (context.mounted) {
            if (isProfileComplete) {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const MainPage()),
              );
            } else {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const ProfileFormPage()),
              );
            }
          }
        }
      } else {
        if (context.mounted) {
          _showSnackBar(res['message'] ?? 'Login gagal', isError: true);
        }
      }
    }
  }

  void _navigateToRegister() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const RegisterPage()),
    );
  }

  void _showSnackBar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              isError ? Icons.error_outline : Icons.check_circle,
              color: Colors.white,
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: isError ? Color(0xFFDC2626) : Color(0xFF059669),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_checkingAuth && widget.showSplash) {
      return _buildLoadingScreen();
    }

    return Scaffold(
      backgroundColor: Color(0xFFF8FAFC),
      body: _showSplash ? _buildSplashScreen() : _buildLoginScreen(),
    );
  }

  Widget _buildLoadingScreen() {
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
              "Memeriksa autentikasi...",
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

Widget _buildSplashScreen() {
  return Container(
    color: Color(0xFFF8FAFC),
    child: Stack(
      children: [
        // BACKGROUND DECORATION SAMA DENGAN SEBELUMNYA
        Positioned(
          top: -80,
          left: -80,
          child: Container(
            width: 200,
            height: 200,
            decoration: BoxDecoration(
              color: Color(0xFF2E8B57).withOpacity(0.1),
              shape: BoxShape.circle,
            ),
          ),
        ),
        Positioned(
          bottom: -100,
          right: -80,
          child: Container(
            width: 200,
            height: 200,
            decoration: BoxDecoration(
              color: Color(0xFF3CB371).withOpacity(0.1),
              shape: BoxShape.circle,
            ),
          ),
        ),
        
        Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // LOGO DARI ASSETS - TANPA DAUN DAN LOCATION
            Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                color: Colors.transparent, // HAPUS BACKGROUND CIRCLE
                shape: BoxShape.circle,
              ),
              child: Center(
                child: ClipOval(
                  child: Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.1),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Image.asset(
                      'assets/logo.jpg',
                      fit: BoxFit.cover,
                      width: 120,
                      height: 120,
                      errorBuilder: (context, error, stackTrace) {
                        // FALLBACK JIKA GAMBAR TIDAK DITEMUKAN
                        return Container(
                          color: Color(0xFF2E8B57),
                          child: Center(
                            child: Icon(
                              Icons.report_problem,
                              size: 40,
                              color: Colors.white,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 40),
            Text(
              "Lapor Lingkungan",
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w800,
                color: Color(0xFF1F2937),
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: Text(
                "Sistem Informasi Pelaporan Sampah dan Lingkungan Kotor Berbasis Android dengan Fitur Geo-Tagging",
                style: TextStyle(
                  fontSize: 16,
                  color: Color(0xFF6B7280),
                  fontWeight: FontWeight.w400,
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 30),
            _buildFeaturesList(),
          ],
        ),
        Positioned(
          bottom: 40,
          left: 24,
          right: 24,
          child: _buildContinueButton(),
        ),
      ],
    ),
  );
}

  Widget _buildFeaturesList() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 24),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 25,
            offset: const Offset(0, 10),
          ),
        ],
        border: Border.all(
          color: Color(0xFFD1FAE5),
          width: 1,
        ),
      ),
      child: Column(
        children: [
          _buildFeatureItem(
            icon: FontAwesomeIcons.mapLocationDot,
            text: "Pelaporan dengan Geo-Tagging",
          ),
          const SizedBox(height: 12),
          _buildFeatureItem(
            icon: FontAwesomeIcons.trash,
            text: "Laporkan sampah & lingkungan kotor",
          ),
          const SizedBox(height: 12),
          _buildFeatureItem(
            icon: FontAwesomeIcons.clock,
            text: "Tracking status laporan",
          ),
          const SizedBox(height: 12),
          _buildFeatureItem(
            icon: FontAwesomeIcons.image,
            text: "Upload foto bukti",
          ),
        ],
      ),
    );
  }

  Widget _buildFeatureItem({required IconData icon, required String text}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: const Color(0xFF2E8B57).withOpacity(0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(
            icon,
            size: 12,
            color: const Color(0xFF2E8B57),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: const Color(0xFF1F2937),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildContinueButton() {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton(
        onPressed: _navigateToLoginScreen,
        style: ElevatedButton.styleFrom(
          backgroundColor: Color(0xFF2E8B57),
          foregroundColor: Colors.white,
          elevation: 8,
          shadowColor: Color(0xFF2E8B57).withOpacity(0.3),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              "Lanjutkan",
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              FontAwesomeIcons.arrowRight,
              size: 16,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoginScreen() {
    return Container(
      width: double.infinity,
      height: double.infinity,
      color: Color(0xFFF8FAFC),
      child: Stack(
        children: [
          // BACKGROUND DECORATION FULL SCREEN
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFFF8FAFC),
                    Color(0xFFF8FAFC),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: -MediaQuery.of(context).size.height * 0.15,
            left: -MediaQuery.of(context).size.width * 0.2,
            child: Container(
              width: MediaQuery.of(context).size.width * 0.7,
              height: MediaQuery.of(context).size.width * 0.7,
              decoration: BoxDecoration(
                color: Color(0xFF2E8B57).withOpacity(0.1),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Positioned(
            bottom: -MediaQuery.of(context).size.height * 0.15,
            right: -MediaQuery.of(context).size.width * 0.2,
            child: Container(
              width: MediaQuery.of(context).size.width * 0.7,
              height: MediaQuery.of(context).size.width * 0.7,
              decoration: BoxDecoration(
                color: Color(0xFF3CB371).withOpacity(0.1),
                shape: BoxShape.circle,
              ),
            ),
          ),
          
          // CONTENT CENTERED
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _buildWelcomeSection(),
                  const SizedBox(height: 32),
                  _buildLoginForm(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWelcomeSection() {
    return Container(
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Color(0xFFF0F9FF),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  FontAwesomeIcons.user,
                  color: Color(0xFF2E8B57),
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  "Selamat Datang\nKembali",
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1F2937),
                    height: 1.2,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            "Masuk untuk melanjutkan pelaporan lingkungan",
            style: TextStyle(
              fontSize: 16,
              color: Color(0xFF6B7280),
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoginForm() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 25,
            offset: const Offset(0, 10),
          ),
        ],
        border: Border.all(
          color: Color(0xFFD1FAE5),
          width: 1,
        ),
      ),
      padding: const EdgeInsets.all(20),
      child: Form(
        key: _formKey,
        child: Column(
          children: [
            _buildEmailField(),
            const SizedBox(height: 16),
            _buildPasswordField(),
            // TAMBAH JARAK ANTARA PASSWORD FIELD DAN TOMBOL MASUK
            const SizedBox(height: 20), // 🔥 DITINGKATKAN DARI 20 MENJADI 32
            _buildLoginButton(),
            const SizedBox(height: 24),
            _buildDivider(),
            const SizedBox(height: 24),
            _buildRegisterLink(),
          ],
        ),
      ),
    );
  }

  Widget _buildEmailField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Alamat Email",
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Color(0xFF374151),
          ),
        ),
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              hintText: "masukkan email anda",
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: Color(0xFF2E8B57), width: 2),
              ),
              filled: true,
              fillColor: Color(0xFFF9FAFB),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              prefixIcon: Container(
                margin: const EdgeInsets.all(10),
                padding: const EdgeInsets.all(2),
                child: Icon(
                  FontAwesomeIcons.envelope,
                  color: Color(0xFF6B7280),
                  size: 18,
                ),
              ),
            ),
            style: TextStyle(
              fontSize: 15,
              color: Color(0xFF374151),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Harap masukkan alamat email';
              }
              if (!RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(value)) {
                return 'Format email tidak valid';
              }
              return null;
            },
          ),
        ),
      ],
    );
  }

  Widget _buildPasswordField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Kata Sandi",
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Color(0xFF374151),
          ),
        ),
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: TextFormField(
            controller: _passwordController,
            obscureText: _obscurePassword,
            decoration: InputDecoration(
              hintText: "masukkan kata sandi anda",
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: Color(0xFF2E8B57), width: 2),
              ),
              filled: true,
              fillColor: Color(0xFFF9FAFB),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              prefixIcon: Container(
                margin: const EdgeInsets.all(10),
                padding: const EdgeInsets.all(2),
                child: Icon(
                  FontAwesomeIcons.lock,
                  color: Color(0xFF6B7280),
                  size: 18,
                ),
              ),
              suffixIcon: Container(
                width: 40,
                margin: const EdgeInsets.only(right: 4),
                child: IconButton(
                  icon: Icon(
                    _obscurePassword ? FontAwesomeIcons.eye : FontAwesomeIcons.eyeSlash,
                    color: Color(0xFF6B7280),
                    size: 16,
                  ),
                  onPressed: () {
                    setState(() {
                      _obscurePassword = !_obscurePassword;
                    });
                  },
                  padding: EdgeInsets.zero,
                  constraints: BoxConstraints(
                    minWidth: 40,
                    minHeight: 40,
                  ),
                ),
              ),
            ),
            style: TextStyle(
              fontSize: 15,
              color: Color(0xFF374151),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Harap masukkan kata sandi';
              }
              if (value.length < 8) {
                return 'Kata sandi minimal 8 karakter';
              }
              return null;
            },
          ),
        ),
      ],
    );
  }

  Widget _buildLoginButton() {
    return Container(
      width: double.infinity,
      height: 52,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Color(0xFF2E8B57).withOpacity(0.3),
            blurRadius: 15,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ElevatedButton(
        onPressed: _isLoading ? null : _login,
        style: ElevatedButton.styleFrom(
          backgroundColor: Color(0xFF2E8B57),
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: _isLoading
            ? const SizedBox(
                height: 22,
                width: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    "Masuk",
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(Icons.login_rounded, size: 18),
                ],
              ),
      ),
    );
  }

  Widget _buildDivider() {
    return Row(
      children: [
        Expanded(
          child: Divider(
            color: Color(0xFFE5E7EB),
            thickness: 1,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Text(
            "Atau",
            style: TextStyle(
              color: Color(0xFF6B7280),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Expanded(
          child: Divider(
            color: Color(0xFFE5E7EB),
            thickness: 1,
          ),
        ),
      ],
    );
  }

  Widget _buildRegisterLink() {
    return Column(
      children: [
        Text(
          "Belum punya akun?",
          style: TextStyle(
            color: Color(0xFF6B7280),
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          height: 52,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Color(0xFF2E8B57),
              width: 2,
            ),
          ),
          child: OutlinedButton(
            onPressed: _navigateToRegister,
            style: OutlinedButton.styleFrom(
              foregroundColor: Color(0xFF2E8B57),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              side: BorderSide.none,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  "Daftar Sekarang",
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(
                  Icons.person_add_alt_1,
                  size: 18,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}