// tv/lib/services/festive_service.dart
//
// Новогодний режим: красный фон + гирлянды. Включается автоматически
// в праздничный сезон (1 дек – 15 янв), тумблером в настройках.

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

class FestiveService extends ChangeNotifier {
  FestiveService._();
  static final FestiveService instance = FestiveService._();

  bool enabled = false;

  Future<void> init() async {
    final box = Hive.box('vmeste_tv_prefs');
    var v = box.get('festive_on');
    if (v == null) {
      final n = DateTime.now();
      v = (n.month == 12) || (n.month == 1 && n.day <= 15);
    }
    enabled = v as bool;
    notifyListeners();
  }

  Future<void> setEnabled(bool v) async {
    enabled = v;
    await Hive.box('vmeste_tv_prefs').put('festive_on', v);
    notifyListeners();
  }
}