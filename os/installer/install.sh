#!/usr/bin/env bash
# Вместе OS backend. MODE=free|whole DISK USER PASS
# НИКОГДА не ужимает существующие разделы. Windows(NTFS) не трогаем.
set -euo pipefail
MODE="$1"; DISK="$2"; USER="$3"; PASS="$4"
say(){ echo "PROGRESS $1"; echo "$2"; }

[ -b "$DISK" ] || { echo "Диск не найден"; exit 1; }
# защита: whole запрещён если на диске есть NTFS
if [ "$MODE" = whole ] && lsblk -no FSTYPE "$DISK" | grep -qi ntfs; then
  echo "На диске есть Windows — режим 'весь диск' запрещён"; exit 1
fi

say 5 "Подготовка разделов"
if [ "$MODE" = whole ]; then
  parted -s "$DISK" mklabel gpt
  parted -s "$DISK" mkpart ESP fat32 1MiB 513MiB set 1 esp on
  parted -s "$DISK" mkpart vmeste ext4 513MiB 100%
  ESP="${DISK}1"; ROOT="${DISK}2"
  mkfs.fat -F32 "$ESP"
else
  FREE=$(parted -s "$DISK" unit MiB print free | awk '/Free Space/{print $1" "$2}' | tail -1)
  [ -n "$FREE" ] || { echo "Нет свободного места"; exit 1; }
  S=$(echo "$FREE"|awk '{print $1}'); E=$(echo "$FREE"|awk '{print $2}')
  parted -s "$DISK" mkpart vmeste ext4 "$S" "$E"
  ROOT="${DISK}$(parted -s "$DISK" print | awk '/vmeste/{print $1}')"
  ESP=$(lsblk -no NAME,PARTTYPE "$DISK" | awk '$2=="c12a7328-f81f-11d2-ba4b-00a0c93ec93b"{print "/dev/"$1}' | head -1)
fi
mkfs.ext4 -F "$ROOT"
mount "$ROOT" /mnt
say 15 "Базовая система (debootstrap)"
debootstrap --include=sudo,network-manager,grub-efi-amd64,os-prober bookworm /mnt http://deb.debian.org/debian
say 45 "Копирование лаунчера"
# Единый путь бинарника: /opt/vmeste/vmeste_tv (setup, install, autoinstall, CI — везде так)
mkdir -p /mnt/opt/vmeste
cp -a /opt/vmeste/. /mnt/opt/vmeste/ 2>/dev/null || true
[ -f /mnt/opt/vmeste/vmeste_tv ] || echo "WARNING: /opt/vmeste/vmeste_tv не найден в источнике" >&2
for d in dev proc sys; do mount --bind /$d /mnt/$d; done
if [ -n "${ESP:-}" ]; then mkdir -p /mnt/boot/efi; mount "$ESP" /mnt/boot/efi; fi
say 60 "Настройка системы"
cp /opt/vmeste-installer/vmeste-os-setup.sh /mnt/usr/local/bin/ 2>/dev/null || true
# сам backend тоже кладём в систему — пригодится для переустановки/починки
cp "$0" /mnt/usr/local/bin/vmeste-install-backend.sh 2>/dev/null || true
chroot /mnt bash -lc "
  useradd -m -s /bin/bash '$USER' && echo '$USER:$PASS' | chpasswd
  usermod -aG sudo,input,video,audio,netdev '$USER'
  echo '$USER ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/vmeste
  VMESTE_USER='$USER' bash /usr/local/bin/vmeste-os-setup.sh || true
  grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=VmesteOS || true
  update-grub || true
"
say 90 "Завершение"
umount -R /mnt || true
say 100 "Готово"
