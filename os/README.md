# Вместе OS

Домашняя ТВ-система: Debian bookworm + Flutter-лаунчер (tv/) с автологином и автостартом.

## Компоненты
- `installer/` — графический установщик (Flutter) + backend `install.sh` (разметка, debootstrap, grub). Безопасный режим: NTFS/Windows не трогает, `whole` заблокирован при наличии Windows.
- `config/includes.chroot/` — файлы, попадающие в live-образ: `vmeste-autoinstall.sh`, `vmeste-os-setup.sh`, `vmeste-wakeup.sh`, udev/systemd-конфиги.
- `live/` — конфигурация live-сессии (автологин getty, запуск установщика).
- `build-vmeste.sh` — сборка ISO через live-build.

## Сессия (без display manager)
Схема загрузки: **getty(tty1, autologin) → `.bash_profile` → `startx` → `.xinitrc` → openbox-session + `/opt/vmeste/vmeste_tv`**.
LightDM/другие DM не используются и не ставятся. Единый путь бинарника лаунчера — `/opt/vmeste/vmeste_tv` (setup, install.sh, autoinstall, CI).

## Питание / сон
- suspend/hibernate НЕ маскируются — нужен S3 для пробуждения по USB-геймпаду;
- `/etc/systemd/sleep.conf.d/vmeste.conf`: `HandleLidSwitch=ignore` (крышка закрыта — не спать), ручной сон не блокируется;
- `/etc/udev/rules.d/85-vmeste-usb-wakeup.rules` + `vmeste-wakeup.sh`: wakeup включается **прицельно по VID/PID геймпада** (Xbox/Steam Deck/GameSir/DualSense-адаптер), после resume флаги сбрасывает `vmeste-wakeup-reset.service`.

## Сборка ISO
```bash
sudo apt-get install -y live-build squashfs-tools
./build-vmeste.sh            # нужен flutter для сборки лаунчера и установщика
# артефакт: vmeste-os-1.0.0.iso
```
CI: `.github/workflows/build-os.yml` (workflow_dispatch с выбором ветки, артефакт VmesteOS.iso).

## Установка
1. Загрузиться с ISO → live-сессия → установщик (или автоустановка при старте live).
2. После установки: автологин getty → startx → .xinitrc → openbox + `/opt/vmeste/vmeste_tv`.

## Настройка системы после установки (`vmeste-os-setup.sh`)
- хостнейм `vmeste-os`, локаль ru_RU.UTF-8;
- автологин getty + сессия через startx/.xinitrc (без DM);
- NetworkManager, consoleblank=0;
- политика сна logind + точечный USB-wakeup геймпадов;
- fstab по UUID (корень + ESP), motd.
