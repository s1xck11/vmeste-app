// tv/lib/services/app_library_service.dart
//
// Библиотека установленных приложений Together OS.
// Сканирует .desktop-файлы системы (apt / flatpak / local / snap-exports)
// и отдаёт списком — чтобы показывать их карточками на главном экране,
// как приложения в Android TV / HarmonyOS.

import 'dart:io';

import 'package:flutter/foundation.dart';

class InstalledApp {
  final String id; // desktop-id (имя файла без .desktop)
  final String name; // Name= *** локализация
  final String exec; // Exec=
  final String icon; // Icon= *** имя темы или путь
  final String path; // полный путь к .desktop
  final List<String> categories;

  const InstalledApp({
    required this.id,
    required this.name,
    required this.exec,
    required this.icon,
    required this.path,
    required this.categories,
  });
}

class AppLibraryService extends ChangeNotifier {
  AppLibraryService._();
  static final AppLibraryService instance = AppLibraryService._();

  List<InstalledApp> apps = [];
  bool scanning = false;
  String? lastError;

  static const List<String> _dirs = [
    '/usr/share/applications',
    '/usr/local/share/applications',
    '/var/lib/flatpak/exports/share/applications',
    '/var/lib/snapd/desktop/applications',
  ];

  String get _home => Platform.environment['HOME'] ?? '';

  Future<void> scan() async {
    if (scanning) return;
    scanning = true;
    lastError = null;
    notifyListeners();

    final dirs = [
      ..._dirs,
      if (_home.isNotEmpty) '$_home/.local/share/applications',
      if (_home.isNotEmpty)
        '$_home/.local/share/flatpak/exports/share/applications',
      if (_home.isNotEmpty) '$_home/snap/desktop/applications',
    ];

    final result = <InstalledApp>[];
    final seen = <String>{};
    for (final dir in dirs) {
      final d = Directory(dir);
      if (!d.existsSync()) continue;
      try {
        await for (final ent in d.list()) {
          if (!ent.path.endsWith('.desktop')) continue;
          final app = _parseDesktop(File(ent.path));
          if (app != null && seen.add(app.id)) result.add(app);
        }
      } catch (_) {}
    }

    result.sort((a, b) =>
        a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    apps = result;
    scanning = false;
    notifyListeners();
  }

  InstalledApp? _parseDesktop(File file) {
    try {
      final lines = file.readAsLinesSync();
      String? name, exec, icon, type;
      bool noDisplay = false;
      final categories = <String>[];
      var inDesktopEntry = false;

      for (final raw in lines) {
        final line = raw.trim();
        if (line.startsWith('[')) {
          inDesktopEntry = line == '[Desktop Entry]';
          continue;
        }
        if (!inDesktopEntry || line.isEmpty || line.startsWith('#')) continue;
        final eq = line.indexOf('=');
        if (eq < 0) continue;
        final key = line.substring(0, eq).trim();
        final val = line.substring(eq + 1).trim();

        switch (key) {
          case 'Type':
            type = val;
          case 'Name':
          case 'Name[ru]':
            // Prefer generic Name, but keep ru as fallback via ordering.
            name ??= val;
          case 'Exec':
            exec = val;
          case 'Icon':
            icon = val;
          case 'Categories':
            categories.addAll(val.split(';').where((c) => c.isNotEmpty));
          case 'NoDisplay':
            noDisplay = val.toLowerCase() == 'true';
        }
      }

      if (type != null && type != 'Application') return null;
      if (noDisplay) return null;
      if (exec == null || exec.isEmpty) return null;
      if (name == null || name.isEmpty) name = _basename(file.path);

      final id = _basename(file.path);
      return InstalledApp(
        id: id,
        name: name,
        exec: exec,
        icon: icon ?? '',
        path: file.path,
        categories: categories,
      );
    } catch (_) {
      return null;
    }
  }

  String _basename(String p) {
    final i = p.lastIndexOf('/');
    var b = i >= 0 ? p.substring(i + 1) : p;
    if (b.endsWith('.desktop')) b = b.substring(0, b.length - 8);
    return b;
  }

  /// Запуск приложения. Пытаемся gtk-launch (правильно парсит Exec),
  /// затем xdg-open по пути .desktop. Возвращает текст ошибки или null.
  Future<String?> launch(InstalledApp app) async {
    // 1) gtk-launch <desktop-id>
    try {
      final r = await Process.run('gtk-launch', [app.id]);
      if (r.exitCode == 0) return null;
    } catch (_) {}
    // 2) xdg-open по .desktop
    try {
      await Process.start('xdg-open', [app.path],
          mode: ProcessStartMode.detached);
      return null;
    } catch (_) {}
    return 'Не удалось запустить ${app.name}';
  }
}