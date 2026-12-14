#!/usr/bin/env bash
# Сборка Linux-лаунчера Вместе OS (tv/).
#
# Делает всё necessary для `flutter build linux`:
#   1. копирует общий код из корневого lib/ (models, supabase_config, budget_service)
#   2. скачивает шрифт Inter (его нет в репо)
#   3. включает linux-платформу (flutter create --platforms linux)
#   4. flutter pub get + flutter build linux --release
#
# Артефакт: tv/build/linux/x64/release/bundle/  (бинарь переименуй в vmeste_tv при стейджинге в ISO).
# Используется os/build-vmeste.sh и CI .github/workflows/build-os.yml.
set -euo pipefail

cd "$(dirname "$0")/.."   # корень репо

if ! command -v flutter >/dev/null 2>&1; then
  echo "ERROR: flutter не найден в PATH" >&2
  exit 1
fi

cd tv

echo "== 1. общий код из корневого lib/ =="
mkdir -p lib/models lib/services assets/fonts
cp ../lib/models/*.dart lib/models/
cp ../lib/supabase_config.dart lib/
cp ../lib/services/budget_service.dart lib/services/ 2>/dev/null || true

echo "== 2. шрифт Inter =="
if [ ! -f assets/fonts/Inter.ttf ]; then
  curl -sL --fail -o assets/fonts/Inter.ttf \
    "https://github.com/google/fonts/raw/main/ofl/inter/Inter%5Bopsz%2Cwght%5D.ttf"
fi

echo "== 3. linux-платформа =="
flutter config --enable-linux-desktop --no-analytics >/dev/null 2>&1 || true
flutter create --platforms linux --no-pub . >/dev/null

echo "== 4. pub get + build =="
flutter pub get
flutter build linux --release

echo "== Готово: $(pwd)/build/linux/x64/release/bundle/ =="