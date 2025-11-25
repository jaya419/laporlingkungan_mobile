import 'package:flutter/material.dart';
import 'pages/auth/login_page.dart';
import 'services/local_storage.dart';
import 'pages/main_page.dart';
import 'pages/profile_form_page.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LocalStorage.init();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SiBersih',
      theme: ThemeData(
        primarySwatch: Colors.green,
        useMaterial3: true,
      ),
      debugShowCheckedModeBanner: false,

      // ===========================================================
      // 🔹 Tambahkan route ke halaman profil
      // ===========================================================
      routes: {
        '/profile-form': (context) => const ProfileFormPage(),
      },

      // ===========================================================
      // 🔹 Tentukan halaman awal berdasarkan login
      // ===========================================================
      home: FutureBuilder<bool>(
        future: LocalStorage.isLoggedIn(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }

          if (snapshot.hasData && snapshot.data == true) {
            return const MainPage(); // jika sudah login
          } else {
            return const LoginPage(); // jika belum login
          }
        },
      ),
    );
  }
}