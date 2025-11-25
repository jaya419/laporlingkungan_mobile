import 'package:flutter/material.dart';

class ReportNotifier extends ChangeNotifier {
  bool _updated = false;

  bool get updated => _updated;

  // Panggil ini ketika ada laporan baru
  void reportAdded() {
    _updated = true;
    notifyListeners();
  }

  // Reset flag setelah refresh
  void reset() {
    _updated = false;
  }
}
