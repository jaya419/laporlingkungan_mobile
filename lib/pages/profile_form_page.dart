import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import '../services/api_service.dart';
import '../services/local_storage.dart';
import 'auth/register_page.dart';
import 'main_page.dart';

class ProfileFormPage extends StatefulWidget {
  const ProfileFormPage({super.key});

  @override
  State<ProfileFormPage> createState() => _ProfileFormPageState();
}

class _ProfileFormPageState extends State<ProfileFormPage> with SingleTickerProviderStateMixin {
  Map<String, dynamic>? user;
  Map<String, dynamic>? profile;
  bool loading = false;
  bool submitting = false;
  bool _isCheckingNik = false;
  bool _isNikValid = false;
  int _currentStep = 0;

  // Controllers untuk form
  final _full = TextEditingController();
  final _address = TextEditingController();
  final _nik = TextEditingController();
  final _phone = TextEditingController();
  String _gender = 'Laki-laki';
  File? _photo;

  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  // Warna tema
  final Color _primaryColor = Color(0xFF2E8B57);
  final Color _secondaryColor = Color(0xFF3CB371);
  final Color _backgroundColor = Color(0xFFF8FAFC);
  final Color _cardColor = Colors.white;
  final Color _textColor = Color(0xFF1F2937);
  final Color _hintColor = Color(0xFF6B7280);
  final Color _borderColor = Color(0xFFD1FAE5);
  final Color _successColor = Color(0xFF059669);
  final Color _errorColor = Color(0xFFDC2626);
  final Color _warningColor = Color(0xFFF59E0B);

  @override
  void initState() {
    super.initState();
    
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );
    
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.3),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _animationController, curve: Curves.easeOut));
    
    _animationController.forward();
    _loadData();
  }

  Future<void> _loadData() async {
    if (user != null || profile != null) return;

    setState(() => loading = true);
    try {
      final u = await ApiService.getUserData();
      final uid = u['data']?['user']?['id'] ?? u['data']?['id'];
      final p = await ApiService.getProfile(uid);

      final bool success = p['success'] == true;
      final existingProfile = p['data'];

      if (success && existingProfile != null) {
        await LocalStorage.setProfileComplete(true);
        if (context.mounted) {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => const MainPage()),
            (route) => false,
          );
        }
        return;
      }

      setState(() {
        user = u['data']?['user'] ?? u['data'];
        profile = null;
        loading = false;
      });
    } catch (e) {
      setState(() => loading = false);
      if (context.mounted) {
        _showSnackBar('Gagal memuat data: $e', isError: true);
      }
    }
  }

  Future<void> pickPhoto() async {
    try {
      final XFile? picked = await ImagePicker().pickImage(
        source: ImageSource.gallery, 
        maxWidth: 800,
        imageQuality: 85,
      );
      if (picked != null) setState(() => _photo = File(picked.path));
    } catch (e) {
      _showSnackBar('Gagal memilih gambar: $e', isError: true);
    }
  }

Future<void> _checkNik(String nik) async {

  print('🔍 Debug Info:');
  print('  - API Base URL: ${ApiService.baseUrl}');
  print('  - NIK untuk verifikasi: $nik');
  print('🔄 Memulai verifikasi NIK: $nik (${nik.length} digit)');
  
  // VALIDASI: MINIMAL 10 DIGIT, MAKSIMAL 16 DIGIT
  if (nik.length < 10) {
    setState(() {
      _isNikValid = false;
      _isCheckingNik = false;
    });
    print('❌ NIK kurang dari 10 digit');
    _showSnackBar('NIK minimal 10 digit', isError: true);
    return;
  }
  
  if (nik.length > 16) {
    setState(() {
      _isNikValid = false;
      _isCheckingNik = false;
    });
    print('❌ NIK lebih dari 16 digit');
    _showSnackBar('NIK maksimal 16 digit', isError: true);
    return;
  }

  // Validasi format NIK (harus angka)
  if (!RegExp(r'^[0-9]+$').hasMatch(nik)) {
    setState(() {
      _isNikValid = false;
      _isCheckingNik = false;
    });
    print('❌ NIK bukan angka');
    _showSnackBar('NIK harus berupa angka', isError: true);
    return;
  }

  setState(() => _isCheckingNik = true);
  print('⏳ Menunggu respons API...');
  
  try {
    final result = await ApiService.verifyNik(nik);
    print('📥 Respons API: ${result['success']} - ${result['message']}');
    
    setState(() {
      _isCheckingNik = false;
      _isNikValid = result['success'] == true;
      print('✅ NIK valid: $_isNikValid');
      
      if (_isNikValid && _full.text.isEmpty) {
        final fullName = result['data']?['full_name'] ?? '';
        if (fullName.isNotEmpty) {
          _full.text = fullName;
          _showSnackBar('Nama otomatis diisi sesuai data NIK', isError: false);
        }
      }
    });
    
    if (!_isNikValid) {
      _showSnackBar('NIK tidak sebagai warga kota palu.', isError: true);
    } else {
      _showSnackBar('NIK valid (${nik.length} digit)', isError: false);
    }
  } catch (e) {
    setState(() => _isCheckingNik = false);
    print(' Error verifikasi NIK: $e');
    _showSnackBar('Gagal memverifikasi NIK: $e', isError: true);
  }
}

  bool _validateStep1() {
    if (_full.text.isEmpty) {
      _showSnackBar('Nama lengkap harus diisi', isError: true);
      return false;
    }

    if (_address.text.isEmpty) {
      _showSnackBar('Alamat harus diisi', isError: true);
      return false;
    }

    return true;
  }

bool _validateStep2() {
  print('Memvalidasi Step 2...');
  print('NIK: ${_nik.text} (${_nik.text.length} digit)');
  print('NIK Valid: $_isNikValid');
  print('No Telepon: ${_phone.text} (${_phone.text.length} digit)');
  print('Foto: ${_photo != null}');
  
  if (_nik.text.isEmpty) {
    print('NIK kosong');
    _showSnackBar('NIK harus diisi', isError: true);
    return false;
  }
  
  // VALIDASI: MINIMAL 10 DIGIT, MAKSIMAL 16 DIGIT
  if (_nik.text.length < 10) {
    print('NIK kurang dari 10 digit');
    _showSnackBar('NIK minimal 10 digit', isError: true);
    return false;
  }
  
  if (_nik.text.length > 16) {
    print('NIK lebih dari 16 digit');
    _showSnackBar('NIK maksimal 16 digit', isError: true);
    return false;
  }

  // Validasi NIK harus angka
  if (!RegExp(r'^[0-9]+$').hasMatch(_nik.text)) {
    print(' NIK bukan angka');
    _showSnackBar('NIK harus berupa angka', isError: true);
    return false;
  }

  if (!_isNikValid) {
    print('NIK tidak valid di database');
    _showSnackBar('NIK tidak valid. NIK bukan warga kota Palu.', isError: true);
    return false;
  }

  if (_phone.text.isEmpty) {
    print(' No telepon kosong');
    _showSnackBar('Nomor telepon harus diisi', isError: true);
    return false;
  }

  // Validasi nomor telepon
  if (_phone.text.length < 10 || _phone.text.length > 15) {
    print(' No telepon tidak valid panjang');
    _showSnackBar('Nomor telepon harus 10-15 digit', isError: true);
    return false;
  }

  if (!RegExp(r'^[0-9]+$').hasMatch(_phone.text)) {
    print('No telepon bukan angka');
    _showSnackBar('Nomor telepon harus berupa angka', isError: true);
    return false;
  }

  if (_photo == null) {
    print(' Foto belum dipilih');
    _showSnackBar('Foto profil harus diisi', isError: true);
    return false;
  }

  print(' Step 2 valid');
  return true;
}

  void _nextStep() {
    if (_currentStep == 0 && _validateStep1()) {
      setState(() {
        _currentStep = 1;
      });
    }
  }

  void _previousStep() {
    if (_currentStep == 1) {
      setState(() {
        _currentStep = 0;
      });
    }
  }

  Future<void> submit() async {
    if (!_validateStep2()) return;

    setState(() => submitting = true);

    try {
      final res = await ApiService.completeProfile(
        nik: _nik.text.trim(),
        fullName: _full.text.trim(),
        address: _address.text.trim(),
        gender: _gender,
        phone: _phone.text.trim(),
        photo: _photo!,
      );

      if (res['success'] == true) {
        await LocalStorage.setProfileComplete(true);
        
        if (context.mounted) {
          _showSnackBar('Profil berhasil disimpan!', isError: false);
          await Future.delayed(Duration(milliseconds: 500));
          
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => const MainPage()),
            (route) => false,
          );
        }
      } else {
        if (context.mounted) {
          _showSnackBar(res['message'] ?? 'Gagal menyimpan profil', isError: true);
        }
      }
    } catch (e) {
      if (context.mounted) {
        _showSnackBar('Error: $e', isError: true);
      }
    } finally {
      setState(() => submitting = false);
    }
  }

  Future<void> _deleteUserAndBackToRegister() async {
    try {
      final userData = await LocalStorage.getUserData();
      final userEmail = userData['email']?.toString() ?? '';
      
      if (userEmail.isNotEmpty) {
        final deleteResponse = await ApiService.deleteUserByEmail(userEmail);
        
        if (deleteResponse['success'] == true) {
          debugPrint('✅ User berhasil dihapus dari database');
        } else {
          debugPrint('⚠️ Gagal menghapus user dari database: ${deleteResponse['message']}');
        }
      } else {
        debugPrint('⚠️ Email tidak ditemukan, tidak bisa menghapus user');
      }
      
      await LocalStorage.clearAll();
      
      if (mounted) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const RegisterPage()),
          (route) => false,
        );
      }
    } catch (e) {
      debugPrint('❌ Error saat kembali ke register: $e');
      await LocalStorage.clearAll();
      if (mounted) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const RegisterPage()),
          (route) => false,
        );
      }
    }
  }

  void _backToRegister() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return Dialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: Color(0xFFFEF2F2),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.warning_amber_rounded,
                    color: _errorColor,
                    size: 30,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  "Konfirmasi Kembali",
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: _textColor,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  "Data user akan dihapus permanen dari sistem. Anda perlu mendaftar ulang.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _hintColor,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _hintColor,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          side: BorderSide(color: Color(0xFFD1D5DB)),
                        ),
                        child: Text("Batal"),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () async {
                          Navigator.of(context).pop();
                          if (mounted) setState(() => submitting = true);
                          await _deleteUserAndBackToRegister();
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _errorColor,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        child: submitting
                            ? SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text("Ya, Hapus"),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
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
        backgroundColor: isError ? _errorColor : _successColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  void dispose() {
    _nik.dispose();
    _full.dispose();
    _address.dispose();
    _phone.dispose();
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _backgroundColor,
      body: loading 
          ? _buildLoadingScreen()
          : Column(
              children: [
                _buildAppBar(),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        _buildHeader(),
                        const SizedBox(height: 32),
                        _buildProgressIndicator(),
                        const SizedBox(height: 24),
                        _currentStep == 0 ? _buildStep1Form() : _buildStep2Form(),
                        const SizedBox(height: 24),
                        _buildInfoCard(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildLoadingScreen() {
    return Scaffold(
      backgroundColor: _backgroundColor,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [_primaryColor, _secondaryColor],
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
              "Memuat data...",
              style: TextStyle(
                color: _hintColor,
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppBar() {
    return AppBar(
      backgroundColor: _cardColor,
      elevation: 0,
      title: Text(
        'Lengkapi Profil',
        style: TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 20,
          color: _textColor,
        ),
      ),
      centerTitle: false,
      automaticallyImplyLeading: false,
    );
  }

  Widget _buildHeader() {
    return FadeTransition(
      opacity: _fadeAnimation,
      child: SlideTransition(
        position: _slideAnimation,
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [_primaryColor, _secondaryColor],
            ),
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: _primaryColor.withOpacity(0.3),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  _currentStep == 0 ? FontAwesomeIcons.user : FontAwesomeIcons.idCard,
                  color: Colors.white,
                  size: 28,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _currentStep == 0 ? 'Data Pribadi' : 'Data Identitas',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _currentStep == 0 
                          ? 'Lengkapi data pribadi Anda terlebih dahulu'
                          : 'Lengkapi data identitas untuk verifikasi',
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
        ),
      ),
    );
  }

  Widget _buildProgressIndicator() {
    return FadeTransition(
      opacity: _fadeAnimation,
      child: SlideTransition(
        position: _slideAnimation,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _cardColor,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: _currentStep >= 0 ? _primaryColor : Color(0xFFE5E7EB),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.check,
                        color: Colors.white,
                        size: 16,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Data Pribadi',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _currentStep >= 0 ? _primaryColor : _hintColor,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Container(
                  height: 2,
                  color: _currentStep >= 1 ? _primaryColor : Color(0xFFE5E7EB),
                ),
              ),
              Expanded(
                child: Column(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: _currentStep >= 1 ? _primaryColor : Color(0xFFE5E7EB),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.check,
                        color: Colors.white,
                        size: 16,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Identitas',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _currentStep >= 1 ? _primaryColor : _hintColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStep1Form() {
    return FadeTransition(
      opacity: _fadeAnimation,
      child: SlideTransition(
        position: _slideAnimation,
        child: Container(
          decoration: BoxDecoration(
            color: _cardColor,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.08),
                blurRadius: 25,
                offset: const Offset(0, 10),
              ),
            ],
            border: Border.all(
              color: _borderColor,
              width: 1,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                _buildFullNameField(),
                const SizedBox(height: 20),
                _buildAddressField(),
                const SizedBox(height: 20),
                _buildGenderField(),
                const SizedBox(height: 32),
                _buildNextButton(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStep2Form() {
    return FadeTransition(
      opacity: _fadeAnimation,
      child: SlideTransition(
        position: _slideAnimation,
        child: Container(
          decoration: BoxDecoration(
            color: _cardColor,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.08),
                blurRadius: 25,
                offset: const Offset(0, 10),
              ),
            ],
            border: Border.all(
              color: _borderColor,
              width: 1,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                _buildPhotoField(),
                const SizedBox(height: 20),
                _buildNIKField(),
                const SizedBox(height: 20),
                _buildPhoneField(),
                const SizedBox(height: 32),
                _buildStep2Buttons(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFullNameField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              FontAwesomeIcons.user,
              size: 16,
              color: _primaryColor,
            ),
            const SizedBox(width: 8),
            Text(
              'Nama Lengkap *',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: _textColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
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
            controller: _full,
            decoration: InputDecoration(
              hintText: 'Masukkan nama lengkap Anda',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: _primaryColor, width: 2),
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              filled: true,
              fillColor: Color(0xFFF9FAFB),
              prefixIcon: Container(
                margin: const EdgeInsets.all(12),
                child: Icon(FontAwesomeIcons.user, size: 18, color: _hintColor),
              ),
            ),
            style: TextStyle(fontSize: 16, color: _textColor),
          ),
        ),
      ],
    );
  }

  Widget _buildAddressField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              FontAwesomeIcons.locationDot,
              size: 16,
              color: _primaryColor,
            ),
            const SizedBox(width: 8),
            Text(
              'Alamat *',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: _textColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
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
            controller: _address,
            maxLines: 3,
            minLines: 3,
            decoration: InputDecoration(
              hintText: 'Masukkan alamat lengkap di Kota Palu',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: _primaryColor, width: 2),
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              filled: true,
              fillColor: Color(0xFFF9FAFB),
              prefixIcon: Container(
                margin: const EdgeInsets.all(12),
                child: Icon(FontAwesomeIcons.locationDot, size: 18, color: _hintColor),
              ),
            ),
            style: TextStyle(fontSize: 16, color: _textColor),
          ),
        ),
      ],
    );
  }

  Widget _buildGenderField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              FontAwesomeIcons.venusMars,
              size: 16,
              color: _primaryColor,
            ),
            const SizedBox(width: 8),
            Text(
              'Jenis Kelamin *',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: _textColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: Color(0xFFF9FAFB),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _gender,
                isExpanded: true,
                icon: Icon(FontAwesomeIcons.chevronDown, size: 16, color: _hintColor),
                items: const [
                  DropdownMenuItem(
                    value: 'Laki-laki',
                    child: Text('Laki-laki'),
                  ),
                  DropdownMenuItem(
                    value: 'Perempuan',
                    child: Text('Perempuan'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _gender = value);
                  }
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPhotoField() {
    return Column(
      children: [
        Stack(
          children: [
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: _photo == null ? _primaryColor : _primaryColor,
                  width: 4,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.1),
                    blurRadius: 15,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: ClipOval(
                child: _photo != null 
                    ? Image.file(_photo!, fit: BoxFit.cover)
                    : Container(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFF8FAFC), Color(0xFFE5E7EB)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                        child: Icon(
                          FontAwesomeIcons.solidUser,
                          size: 40,
                          color: _hintColor,
                        ),
                      ),
              ),
            ),
            Positioned(
              bottom: 0,
              right: 0,
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: _primaryColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 3),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.2),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: IconButton(
                  icon: Icon(
                    FontAwesomeIcons.camera,
                    color: Colors.white,
                    size: 16,
                  ),
                  onPressed: pickPhoto,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          'Foto Profil *',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: _photo == null ? _primaryColor : _textColor,
          ),
        ),
        if (_photo == null)
          const SizedBox(height: 4),
          Text(
            'Wajib diisi untuk verifikasi',
            style: TextStyle(
              color: _primaryColor, 
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
      ],
    );
  }

Widget _buildNIKField() {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Icon(
            FontAwesomeIcons.idCard,
            size: 16,
            color: _primaryColor,
          ),
          const SizedBox(width: 8),
          Text(
            'NIK *',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: _textColor,
            ),
          ),
          if (_isCheckingNik)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: _primaryColor,
                ),
              ),
            ),
          if (_nik.text.isNotEmpty && !_isCheckingNik)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Icon(
                _isNikValid ? Icons.verified : Icons.error_outline,
                color: _nik.text.isEmpty 
                    ? _hintColor
                    : _nik.text.length < 10 
                        ? _errorColor 
                        : _nik.text.length > 16 
                            ? _errorColor 
                            : _isNikValid 
                                ? _successColor 
                                : _warningColor,
                size: 16,
              ),
            ),
        ],
      ),
      const SizedBox(height: 8),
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
          controller: _nik,
          decoration: InputDecoration(
            hintText: 'Masukkan 10-16 digit NIK',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: _nik.text.isEmpty
                    ? _primaryColor
                    : _nik.text.length < 10 
                        ? _errorColor 
                        : _nik.text.length > 16 
                            ? _errorColor 
                            : _isNikValid 
                                ? _successColor 
                                : _warningColor,
                width: 2
              ),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            filled: true,
            fillColor: Color(0xFFF9FAFB),
            prefixIcon: Container(
              margin: const EdgeInsets.all(12),
              child: Icon(FontAwesomeIcons.idCard, size: 18, color: _hintColor),
            ),
            suffixIcon: _nik.text.isNotEmpty && !_isCheckingNik
                ? Icon(
                    _nik.text.length < 10 ? Icons.error : 
                    _nik.text.length > 16 ? Icons.error : 
                    _isNikValid ? Icons.check_circle : Icons.info_outline,
                    color: _nik.text.isEmpty 
                        ? _hintColor
                        : _nik.text.length < 10 
                            ? _errorColor 
                            : _nik.text.length > 16 
                                ? _errorColor 
                                : _isNikValid 
                                    ? _successColor 
                                    : _warningColor,
                  )
                : null,
          ),
          keyboardType: TextInputType.number,
          maxLength: 16, // MAKSIMAL 16 DIGIT
          style: TextStyle(fontSize: 16, color: _textColor),
          onChanged: (value) {
            setState(() {});
            
            // Hanya terima angka
            if (value.isNotEmpty && !RegExp(r'^[0-9]*$').hasMatch(value)) {
              _nik.text = value.replaceAll(RegExp(r'[^0-9]'), '');
              _nik.selection = TextSelection.fromPosition(
                TextPosition(offset: _nik.text.length)
              );
              return;
            }
            
            // Reset validasi NIK jika panjang berubah
            if (value.length < 10 || value.length > 16) {
              setState(() => _isNikValid = false);
            }
            
            // Cek NIK otomatis ketika sudah 10-16 digit
            if (value.length >= 10 && value.length <= 16) {
              _checkNik(value);
            }
          },
        ),
      ),
      const SizedBox(height: 4),
      Row(
        children: [
          Text(
            '${_nik.text.length}/16 digit',
            style: TextStyle(
              color: _nik.text.isEmpty ? _hintColor :
                     _nik.text.length < 10 ? _errorColor :
                     _nik.text.length > 16 ? _errorColor :
                     _isNikValid ? _successColor : _warningColor,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
          const Spacer(),
          if (_nik.text.isNotEmpty)
            Text(
              _nik.text.length < 10 ? 'Minimal 10 digit' :
              _nik.text.length >= 10 && _nik.text.length <= 16 && _isCheckingNik 
                ? 'Memverifikasi...' :
              _nik.text.length >= 10 && _nik.text.length <= 16 && !_isCheckingNik
                ? (_isNikValid ? '✓ NIK Valid' : '✗ NIK Tidak Terdaftar')
                : 'Maksimal 16 digit',
              style: TextStyle(
                color: _nik.text.isEmpty ? _hintColor :
                       _nik.text.length < 10 ? _errorColor :
                       _nik.text.length > 16 ? _errorColor :
                       _isNikValid ? _successColor : _warningColor,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
        ],
      ),
    ],
  );
}

  Widget _buildPhoneField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              FontAwesomeIcons.phone,
              size: 16,
              color: _primaryColor,
            ),
            const SizedBox(width: 8),
            Text(
              'No. Telepon *',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: _textColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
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
            controller: _phone,
            keyboardType: TextInputType.phone,
            maxLength: 15,
            decoration: InputDecoration(
              hintText: 'Masukkan 10-15 digit nomor telepon',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: _primaryColor, width: 2),
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              filled: true,
              fillColor: Color(0xFFF9FAFB),
              prefixIcon: Container(
                margin: const EdgeInsets.all(12),
                child: Icon(FontAwesomeIcons.phone, size: 18, color: _hintColor),
              ),
            ),
            style: TextStyle(fontSize: 16, color: _textColor),
            onChanged: (value) {
              if (value.isNotEmpty && !RegExp(r'^[0-9]*$').hasMatch(value)) {
                _phone.text = value.replaceAll(RegExp(r'[^0-9]'), '');
                _phone.selection = TextSelection.fromPosition(
                  TextPosition(offset: _phone.text.length)
                );
                return;
              }
              setState(() {});
            },
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Text(
              '${_phone.text.length}/15 digit',
              style: TextStyle(
                color: _phone.text.length < 10 ? _errorColor : _successColor,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
            const Spacer(),
            if (_phone.text.isNotEmpty)
              Text(
                _phone.text.length < 10 ? 'Minimal 10 digit' : '✓ Valid',
                style: TextStyle(
                  color: _phone.text.length < 10 ? _errorColor : _successColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildNextButton() {
    final isStep1Valid = _full.text.isNotEmpty && _address.text.isNotEmpty;

    return Container(
      width: double.infinity,
      height: 56,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: isStep1Valid
            ? [
                BoxShadow(
                  color: _primaryColor.withOpacity(0.3),
                  blurRadius: 15,
                  offset: const Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: ElevatedButton(
        onPressed: isStep1Valid ? _nextStep : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: isStep1Valid ? _primaryColor : Color(0xFF9CA3AF),
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              "Lanjutkan ke Identitas",
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.arrow_forward_rounded, size: 20),
          ],
        ),
      ),
    );
  }

Widget _buildStep2Buttons() {
  // NIK HARUS 10-16 DIGIT DAN VALID
  final isStep2Valid = _nik.text.isNotEmpty && 
                      _nik.text.length >= 10 && // MINIMAL 10 DIGIT
                      _nik.text.length <= 16 && // MAKSIMAL 16 DIGIT
                      _isNikValid && 
                      _phone.text.length >= 10 &&
                      _phone.text.length <= 15 &&
                      _photo != null;

  print('🎯 Tombol Simpan Profil - Valid: $isStep2Valid');
  print('  - NIK: ${_nik.text.isNotEmpty} (${_nik.text.length} digit)');
  print('  - NIK Valid: $_isNikValid');
  print('  - No HP: ${_phone.text.length >= 10 && _phone.text.length <= 15}');
  print('  - Foto: ${_photo != null}');

  return Column(
    children: [
      Container(
        width: double.infinity,
        height: 56,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: isStep2Valid
              ? [
                  BoxShadow(
                    color: _primaryColor.withOpacity(0.3),
                    blurRadius: 15,
                    offset: const Offset(0, 8),
                  ),
                ]
              : null,
        ),
        child: ElevatedButton(
          onPressed: isStep2Valid && !submitting ? submit : null,
          style: ElevatedButton.styleFrom(
            backgroundColor: isStep2Valid ? _primaryColor : Color(0xFF9CA3AF),
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          child: submitting
              ? SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.save_rounded, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      "Simpan Profil",
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
        ),
      ),
      const SizedBox(height: 16),
      
      Row(
        children: [
          Expanded(
            child: Container(
              height: 48,
              decoration: BoxDecoration(
                border: Border.all(color: _primaryColor),
                borderRadius: BorderRadius.circular(12),
              ),
              child: OutlinedButton(
                onPressed: _previousStep,
                style: OutlinedButton.styleFrom(
                  foregroundColor: _primaryColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  side: BorderSide.none,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.arrow_back_rounded, size: 16),
                    const SizedBox(width: 6),
                    Text(
                      "Data Pribadi",
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          
          Expanded(
            child: Container(
              height: 48,
              decoration: BoxDecoration(
                border: Border.all(color: _hintColor),
                borderRadius: BorderRadius.circular(12),
              ),
              child: OutlinedButton(
                onPressed: submitting ? null : _backToRegister,
                style: OutlinedButton.styleFrom(
                  foregroundColor: _hintColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  side: BorderSide.none,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      FontAwesomeIcons.arrowLeft,
                      color: _hintColor,
                      size: 14,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      "Ke Register",
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ],
  );
}

Widget _buildInfoCard() {
  return Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: _currentStep == 0 ? Color(0xFFEFF6FF) : Color(0xFFFEF7ED),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(
        color: _currentStep == 0 ? Color(0xFF60A5FA) : Color(0xFFFDBA74),
      ),
    ),
    child: Row(
      children: [
        Icon(
          _currentStep == 0 ? FontAwesomeIcons.circleInfo : FontAwesomeIcons.triangleExclamation,
          color: _currentStep == 0 ? Color(0xFF3B82F6) : Color(0xFFEA580C),
          size: 20,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            _currentStep == 0 
                ? 'Pastikan data pribadi Anda sudah benar sebelum melanjutkan'
                : 'Data yang sudah disimpan tidak dapat diubah. Pastikan NIK valid (10-16 digit) dan semua informasi sudah benar.', // UPDATE: 15 -> 16
            style: TextStyle(
              color: _currentStep == 0 ? Color(0xFF1E40AF) : Color(0xFF92400E),
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    ),
  );
}
}