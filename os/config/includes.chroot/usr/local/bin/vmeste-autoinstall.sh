#!/usr/bin/env bash
# Автоустановка из live: ставим ТОЛЬКО в свободное место / весь диск VM.
# Windows-разделы (NTFS) НЕ трогаем. Запуск автоматически при старте live.
set -euo pipefail
DISK=$(lsblk -dnpo NAME,TYPE | awk '$2=="disk"{print $1}' | head -1)
[ -n "$DISK" ] || { echo "Диск не найден"; exit 1; }

# Если есть неразмеченное место — туда; иначе (чистая VM) — весь диск.
FREE=$(parted -s "$DISK" unit MiB print free | awk '/Free Space/{print $1" "$2}' | tail -1)
apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y debootstrap grub-efi-amd64 os-prober

TARGET="${DISK}3"
if [ -n "$FREE" ]; then
  START=$(echo "$FREE" | awk '{print $1}')
  END=$(echo "$FREE" | awk '{print $2}')
  parted -s "$DISK" mkpart vmeste ext4 "${START}" "${END}"
  TARGET="${DISK}$(parted -s "$DISK" print | awk '/vmeste/{print $1}')"
fi
mkfs.ext4 -F "$TARGET"
mount "$TARGET" /mnt
debootstrap --include=sudo,network-manager bookworm /mnt http://deb.debian.org/debian
mount --bind /dev /mnt/dev; mount --bind /proc /mnt/proc; mount --bind /sys /mnt/sys
# Единый путь лаунчера: /opt/vmeste/vmeste_tv (без подкаталога launcher)
mkdir -p /mnt/opt/vmeste
cp -a /opt/vmeste/. /mnt/opt/vmeste/ 2>/dev/null || true
cp /usr/local/bin/vmeste-os-setup.sh /mnt/usr/local/bin/ 2>/dev/null || true
chroot /mnt bash -lc '
  echo "vmeste ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/vmeste
  useradd -m -s /bin/bash vmeste && echo "vmeste:vmeste" | chpasswd
  usermod -aG sudo,input,video,audio,netdev vmeste
  VMESTE_USER=vmeste bash /usr/local/bin/vmeste-os-setup.sh || true
  grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=VmesteOS || true
  update-grub || true
'
umount -R /mnt
echo "Готово. Перезагрузка в Вместе OS через 10с..."
sleep 10 && reboot
