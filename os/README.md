# Вместе OS

Домашняя ТВ-система: Debian bookworm + Flutter-лаунчер (tv/) с автологином и автостартом.

## Компоненты
- `installer/` — графический установщик (Flutter) + backend `install.sh` (разметка, debootstrap, grub). Безопасный режим: NTFS/Windows не трогает, `whole` заблокирован при наличии Windows.
- `config/includes.chroot/` — файлы, попадающие в live-образ: `vmeste-autoinstall.sh`, `vmeste-os-setup.sh`.
- `live/` — конфигурация live-сессии (автологин getty, запуск установщика).
- `build-vmeste.sh` — сборка ISO через live-build.

## Сборка ISO
```bash
sudo apt-get install -y live-build squashfs-tools
./build-vmeste.sh            # нужен flutter для сборки лаунчера и установщика
# артефакт: vmeste-os-1.0.0.iso
```

## Установка
1. Загрузиться с ISO → live-сессия → установщик (или автоустановка при старте live).
2. После установки: автологин → systemd user unit `vmeste-launcher.service` запускает `/opt/vmeste/launcher/vmeste_launcher`.

## Настройка системы после установки (`vmeste-os-setup.sh`)
- хостнейм `vmeste-os`, локаль ru_RU.UTF-8;
- автологин getty/lightdm, автостарт лаунчера (+ fallback `.xsession`);
- NetworkManager, отключён suspend/hibernate (ТВ-режим), consoleblank=0;
- fstab по UUID (корень + ESP), motd.
