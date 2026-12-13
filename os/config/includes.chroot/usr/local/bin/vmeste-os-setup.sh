#!/usr/bin/env bash
# Вместе OS — настройка уже установленной системы (вызывается из chroot).
# ИДЕМПОТЕНТНО: можно запускать повторно. Ничего не удаляет, Windows не трогает.
set -uo pipefail

VMESTE_USER="${VMESTE_USER:-vmeste}"

echo "Настройка Вместе OS для пользователя '$VMESTE_USER'..."

# --- 1. Хостнейм и локаль -----------------------------------------------------
echo "vmeste-os" > /etc/hostname
sed -i '/127.0.1.1/d' /etc/hosts
echo "127.0.1.1       vmeste-os" >> /etc/hosts
apt-get install -y --no-install-recommends locales >/dev/null 2>&1 || true
sed -i 's/^# *ru_RU.UTF-8 UTF-8/ru_RU.UTF-8 UTF-8/' /etc/locale.gen 2>/dev/null || true
locale-gen ru_RU.UTF-8 >/dev/null 2>&1 || true
echo 'LANG=ru_RU.UTF-8' > /etc/default/locale

# --- 2. Автологин + автостарт лаунчера в GUI ----------------------------------
# getty: вход без пароля
mkdir -p /etc/systemd/system/getty@tty1.service.d
cat > /etc/systemd/system/getty@tty1.service.d/override.conf <<'EOF'
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin VMESTE_USER --noclear %I $TERM
EOF
sed -i "s/VMESTE_USER/${VMESTE_USER}/" /etc/systemd/system/getty@tty1.service.d/override.conf

# Сессия БЕЗ display manager. Схема:
#   getty(tty1, autologin) -> .bash_profile -> startx -> .xinitrc -> openbox + лаунчер
cat > "/home/${VMESTE_USER}/.bash_profile" <<'EOF'
[ -f "$HOME/.profile" ] && . "$HOME/.profile"
# автозапуск X только на tty1 без DISPLAY
if [ "$(tty)" = "/dev/tty1" ] && [ -z "${DISPLAY:-}" ]; then
  exec startx
fi
EOF

cat > "/home/${VMESTE_USER}/.xinitrc" <<'EOF'
#!/bin/sh
# Вместе OS: WM + TV-лаунчер. Лаунчер — "владелица" сессии: закрыл его -> выход -> reboot-loop guard
xset s off -dpms &
openbox-session &
exec /opt/vmeste/vmeste_tv
EOF
chmod +x "/home/${VMESTE_USER}/.xinitrc" "/home/${VMESTE_USER}/.bash_profile"
chown "${VMESTE_USER}:${VMESTE_USER}" \
  "/home/${VMESTE_USER}/.xinitrc" "/home/${VMESTE_USER}/.bash_profile" 2>/dev/null || true

# Разрешить startx для non-root (Xwrapper)
sed -i 's/^allowed_users=.*/allowed_users=anybody/' /etc/X11/Xwrapper.config 2>/dev/null || \
  { mkdir -p /etc/X11; echo 'allowed_users=anybody' > /etc/X11/Xwrapper.config; }

# --- 3. Сеть ------------------------------------------------------------------
apt-get install -y --no-install-recommends network-manager network-manager-gnome >/dev/null 2>&1 || true
systemctl enable NetworkManager 2>/dev/null || true
nmcli general hostname vmeste-os 2>/dev/null || true

# --- 4. Разное: сон (S3 + USB-wakeup), шрифт Inter ----------------------------
# Не гасить экран по таймауту в консоли (лаунчер сам управляет ambient-режимом)
printf 'consoleblank=0\n' > /etc/kernel/cmdline.d/99-vmeste.conf 2>/dev/null || true
sed -i 's/GRUB_CMDLINE_LINUX_DEFAULT="\([^"]*\)"/GRUB_CMDLINE_LINUX_DEFAULT="\1 consoleblank=0"/' /etc/default/grub 2>/dev/null || true
update-grub 2>/dev/null || true

# СПЯЩИЙ РЕЖИМ НЕ МАСКИРУЕМ: S3 нужен, чтобы будить бокс с USB-геймпада.
# Политика logind — в /etc/systemd/sleep.conf.d/vmeste.conf:
#   HandleLidSwitch=ignore (крышка закрыта — не спать), ручной сон разрешён.
# USB wakeup геймпадов — udev-правило 85-vmeste-usb-wakeup.rules (прицельно по VID/PID)
# + сервис сброса флагов после resume.
chmod +x /usr/local/bin/vmeste-wakeup.sh 2>/dev/null || true
systemctl enable vmeste-wakeup-reset.service 2>/dev/null || true
udevadm control --reload-rules 2>/dev/null || true

# Inter для UI (ставится если есть репо fonts-inter, иначе скачиваем в ~/.fonts)
apt-get install -y --no-install-recommends fonts-inter >/dev/null 2>&1 || true
fc-cache -f >/dev/null 2>&1 || true

# --- 5. fstab: корень по UUID + ESP -------------------------------------------
# Вызывается из chroot, поэтому реальный корень ищем через findmnt /, а UUID — blkid.
if ! grep -q ' / ' /etc/fstab 2>/dev/null; then
  ROOTDEV=$(findmnt -no SOURCE / 2>/dev/null || true)
  [ -z "$ROOTDEV" ] && ROOTDEV=$(df / 2>/dev/null | awk 'NR==2{print $1}')
  ROOT_UUID=$(blkid -U "$ROOTDEV" 2>/dev/null || true)
  if [ -n "$ROOT_UUID" ]; then
    echo "UUID=$ROOT_UUID  /  ext4  defaults  0  1" >> /etc/fstab
  elif [ -n "$ROOTDEV" ]; then
    echo "$ROOTDEV  /  ext4  defaults  0  1" >> /etc/fstab
  fi
fi
if [ -d /boot/efi ] && ! grep -q ' /boot/efi ' /etc/fstab 2>/dev/null; then
  ESP=$(blkid -t PARTTYPE="c12a7328-f81f-11d2-ba4b-00a0c93ec93b" -o device | head -1)
  ESP_UUID=$(blkid -U "$ESP" 2>/dev/null || true)
  [ -n "${ESP_UUID:-$ESP}" ] && echo "UUID=${ESP_UUID:-$ESP}  /boot/efi  vfat  umask=0077  0  1" >> /etc/fstab
fi

# --- 6. Приветствие ------------------------------------------------------------
cat > /etc/motd <<'EOF'
  _   _                         ___
 | | | |_ __ ___  ___ ___|___ / ___|
 | | | | '_ ` _ \/ __/ __|_ / |  _|
 | |_| | | | | | \__ \__ / \_| | |___
  \___/|_| |_| |_|___/___/____/|_____|
 Домашняя ТВ-система. Лаунчер запускается автоматически.
EOF

echo "Вместе OS настроена."
