#!/bin/sh
# Realtek RTL8822CS Bluetooth on the three wire (H5) transport over ttyS1.
# This is the sequence that brought hci0 up on the box: load bluetooth and
# hci_uart, pulse the radio's rfkill switch, then attach with Realtek's tool.
# Started detached from /etc/init.d/hds-bluetooth: a slow or failed attach must
# never hold rcS, bluetoothd or the interface. Idempotent: it does nothing when
# the controller is already there.
LOG=/home/root/hds-bluetooth.log
FATLOG=/flash/HDS-BOOT-LOG.TXT
log() { printf '%s %s\n' "$(date '+%H:%M:%S')" "$*" >>"$LOG" 2>/dev/null; }
fat() { printf '18 bt: %s\n' "$*" >>"$FATLOG" 2>/dev/null; }

if [ -d /sys/class/bluetooth/hci0 ]; then
	log "hci0 already present, nothing to do"
	fat "hci0 already present"
	exit 0
fi
[ -c /dev/ttyS1 ] || { log "no /dev/ttyS1, skipping"; fat "no /dev/ttyS1"; exit 0; }
[ -x /usr/bin/rtk_hciattach ] || { log "rtk_hciattach is not installed, skipping"; fat "rtk_hciattach missing"; exit 0; }

modprobe bluetooth 2>>"$LOG" || log "modprobe bluetooth failed"
modprobe hci_uart 2>>"$LOG" || log "modprobe hci_uart failed"

# reset pulse through rfkill, then a moment to settle
for r in /sys/class/rfkill/rfkill*; do
	[ -e "$r" ] || continue
	[ "$(cat "$r/type" 2>/dev/null)" = bluetooth ] || continue
	echo 1 > "$r/soft" 2>/dev/null
	sleep 1
	echo 0 > "$r/soft" 2>/dev/null
done
sleep 1

log "attaching on ttyS1"
/usr/bin/rtk_hciattach -n -s 115200 ttyS1 rtk_h5 >>"$LOG" 2>&1 &
pid=$!
n=0
while [ "$n" -lt 15 ]; do
	[ -d /sys/class/bluetooth/hci0 ] && break
	n=$((n + 1))
	sleep 1
done
if [ -d /sys/class/bluetooth/hci0 ]; then
	log "hci0 up after ${n}s"
	fat "hci0 up after ${n}s"
	exit 0
fi
log "hci0 did not appear after 15s, stopping the attach"
kill "$pid" 2>/dev/null
fat "hci0 did not appear, attach stopped"
exit 1
