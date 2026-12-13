#!/usr/bin/env bash
# Вместе OS — точечный USB wakeup для геймпадов (прицельно, НЕ на все USB).
# udev (85-vmeste-usb-wakeup.rules) дергает:  vmeste-wakeup.sh enable <udev %k>
# systemd (vmeste-wakeup-reset.service) после resume: vmeste-wakeup.sh restore
# Ход: от %k доходим до usb-устройства, берём его VID/PID и включаем wakeup
# только у этого девайса. Список разрешённых VID:PID — ниже.
set -u
STATE_DIR=/var/lib/vmeste/wakeup.d
mkdir -p "$STATE_DIR"

# Разрешённые геймпады (VID:PID) — синхронно с udev-правилом
ALLOW="045e:02ea 045e:02dd 28de:1142 057c:8500 054c:09cc"

vidpid_of() { # $1 = sysfs-путь usb-устройства -> "vvvv:pppp" или пусто
  local v p
  [ -f "$1/idVendor" ] || return 1
  v=$(cat "$1/idVendor"); p=$(cat "$1/idProduct")
  echo "${v}:${p}"
}

find_usb_dev() { # $1 = %k (например "1-3:1.0" или "1-3") -> путь /sys/bus/usb/devices/<dev>
  local k="$1" base
  for base in "${k%%:*}" "$k"; do   # режем интерфейсную часть: 1-3:1.0 -> 1-3
    [ -d "/sys/bus/usb/devices/$base" ] && { echo "/sys/bus/usb/devices/$base"; return 0; }
  done
  return 1
}

case "${1:-}" in
  enable)
    DEV_PATH=$(find_usb_dev "${2:?udev %k missing}") || exit 0
    VP=$(vidpid_of "$DEV_PATH") || exit 0
    case " $ALLOW " in *" $VP "*) ;; *) exit 0 ;; esac   # чужие устройства не трогаем
    WK=""
    # wakeup-флаг есть у usb-устройства или его родителя-порта
    d="$DEV_PATH"
    while [ "$d" != "/sys" ]; do
      if [ -f "$d/power/wakeup" ]; then WK="$d/power/wakeup"; break; fi
      d=$(dirname "$d")
    done
    if [ -n "$WK" ]; then
      echo enabled > "$WK" 2>/dev/null && \
        echo "$WK" > "$STATE_DIR/$(basename "$DEV_PATH")"
    fi
    ;;
  restore)
    # после выхода из сна: снимаем флаги только с тех девайсов, что включали сами
    for f in "$STATE_DIR"/*; do
      [ -e "$f" ] || continue
      echo disabled > "$(cat "$f")" 2>/dev/null || true
      rm -f "$f"
    done
    ;;
esac
exit 0
