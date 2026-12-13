#!/usr/bin/env bash
# Вместе OS — сборка ISO. Запускать на Debian bookworm (или в docker: debian:bookworm).
#   sudo apt-get install -y live-build squashfs-tools
#   sudo ./build-vmeste.sh
# Артефакт: vmeste-os-<версия>.iso в корне os/
set -euo pipefail
cd "$(dirname "$0")"
VERSION="${VERSION:-1.0.0}"
export LB_DISTRIBUTION=bookworm
export LB_DEBIAN_INSTALLER=false

echo "== 1. Подготовка артефактов =="
# Лаунчер (TV-приложение Flutter, linux desktop сборка).
# Единый путь бинарника в системе: /opt/vmeste/vmeste_tv
if [ -d ../tv ] && command -v flutter >/dev/null; then
  echo "-- сборка TV-лаунчера (flutter linux)"
  (cd ../tv && flutter pub get && flutter build linux --release)
  mkdir -p staging/opt/vmeste
  cp -a ../tv/build/linux/x64/release/bundle/. staging/opt/vmeste/
  # унификация имени бинарника (Flutter собирает по имени проекта)
  BIN=$(find staging/opt/vmeste -maxdepth 1 -type f -executable ! -name vmeste_tv | head -1)
  [ -n "$BIN" ] && mv "$BIN" staging/opt/vmeste/vmeste_tv
  [ -f staging/opt/vmeste/vmeste_tv ] || echo "WARNING: vmeste_tv не собран" >&2
else
  echo "-- WARNING: flutter/tv не найдены, лаунчер в ISO не попадёт"
fi
# Установщик (Flutter GUI)
if [ -d installer ] && command -v flutter >/dev/null; then
  echo "-- сборка установщика (flutter linux)"
  (cd installer && flutter pub get && flutter build linux --release)
  mkdir -p staging/opt/vmeste-installer
  cp -a installer/build/linux/x64/release/bundle/. staging/opt/vmeste-installer/
  cp installer/install.sh staging/opt/vmeste-installer/
  cp config/includes.chroot/usr/local/bin/vmeste-os-setup.sh staging/opt/vmeste-installer/
fi

echo "== 2. Копирование конфигов live-build =="
mkdir -p staging/config/includes.chroot/usr/local/bin \
         staging/config/includes.chroot/etc/systemd/system/getty@tty1.service.d \
         staging/config/archives
cp -a config/includes.chroot/. staging/config/includes.chroot/ 2>/dev/null || true
[ -f staging/opt/vmeste/launcher/vmeste_launcher ] || true
cp live/getty-override.conf staging/config/includes.chroot/etc/systemd/system/getty@tty1.service.d/override.conf
cp live/vmeste-live-session.sh staging/config/includes.chroot/usr/local/bin/vmeste-live-session.sh
chmod +x staging/config/includes.chroot/usr/local/bin/*.sh

# Пакеты для live-сессии (GUI + браузер для автоустановки)
cat > staging/config/package-lists/vmeste.list.chroot <<'EOF'
xorg openbox xinit network-manager network-manager-gnome
parted debootstrap grub-efi-amd64 os-prober squashfs-tools
fonts-inter curl ca-certificates
EOF
# display manager НЕ ставим: getty autologin -> startx -> .xinitrc

echo "== 3. lb build =="
(cd staging && sudo lb build)
sudo mv staging/live-image-amd64.hybrid.iso "../vmeste-os-${VERSION}.iso" 2>/dev/null || \
  mv staging/live-image-amd64.hybrid.iso "../vmeste-os-${VERSION}.iso"
echo "Готово: vmeste-os-${VERSION}.iso"
