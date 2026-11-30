import 'package:flutter/material.dart';

import '../services/storage_service.dart';

class ThemeController extends ChangeNotifier {
  ThemeController(this.storage);
  static final instance = ThemeController(StorageService());
  final StorageService storage;
  ThemeMode mode = ThemeMode.system;
  Future<void> restore() async {
    String? value;
    try {
      value = await storage.getCustomValue('theme_mode');
    } catch (_) {
      return;
    }
    mode =
        ThemeMode.values.where((m) => m.name == value).firstOrNull ??
        ThemeMode.system;
    notifyListeners();
  }

  Future<void> select(ThemeMode next) async {
    mode = next;
    notifyListeners();
    await storage.saveCustomValue('theme_mode', next.name);
  }
}
