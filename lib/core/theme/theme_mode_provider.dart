import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/app_local_storage.dart';

class DarkModeNotifier extends Notifier<bool> {
  @override
  bool build() => AppLocalStorage.loadDarkMode();

  void setDarkMode(bool value) {
    if (state == value) return;
    state = value;
    unawaited(AppLocalStorage.saveDarkMode(value));
  }

  void toggle() => setDarkMode(!state);
}

final darkModeProvider = NotifierProvider<DarkModeNotifier, bool>(
  DarkModeNotifier.new,
);

/// Pilihan "Kurangi animasi" di dalam aplikasi. Digabung dengan pengaturan
/// aksesibilitas sistem oleh `ReducedMotionScope` di `MaterialApp.builder`.
class ReduceMotionNotifier extends Notifier<bool> {
  @override
  bool build() => AppLocalStorage.loadReduceMotion();

  void setReduceMotion(bool value) {
    if (state == value) return;
    state = value;
    unawaited(AppLocalStorage.saveReduceMotion(value));
  }
}

final reduceMotionProvider = NotifierProvider<ReduceMotionNotifier, bool>(
  ReduceMotionNotifier.new,
);
