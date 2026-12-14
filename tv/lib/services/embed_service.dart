// tv/lib/services/embed_service.dart
//
// Встраивание внешних окон — фича Windows-клиента, в Вместе OS抛弃ена
// (окна встраивались через SetParent/user32). Оставлен как no-op заглушка,
// чтобы UI-код компилировался и не падал.

import 'package:flutter/foundation.dart';

class EmbedService {
  EmbedService._();
  static final EmbedService instance = EmbedService._();

  /// Всегда false: встраиваний нет.
  final ValueNotifier<bool> active = ValueNotifier(false);

  /// Колбэк «назад» — не используется без встраивания.
  VoidCallback? backCallback;

  String debugInfo = '';

  bool get available => false;
  bool get isFull => false;

  static void init() {}

  Future<String?> embed(String path, String title) async =>
      'Встраивание окон недоступно в Вместе OS';

  void setRect(int x, int y, int w, int h) {}
  void setFull(bool v, int x, int y, int w, int h) {}
  void focusChild() {}
  void detach() {}
  void closeApp() {}
}