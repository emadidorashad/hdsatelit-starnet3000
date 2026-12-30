#!/bin/sh
# Front panel clock loop for the FD650 (GPIOA_15 clock, GPIOA_14 data), run
# detached from /etc/init.d/gtx-panel-clock so that rcS never waits for the
# panel and no process keeps the init script's command line: HD Satelit's boot
# watcher reads the running step from /proc/*/cmdline and would report a stuck S50.
LOG=/flash/HDS-BOOT-LOG.TXT
printf '%s\n' "13 rootfs: panel daemon up, /dev/env $([ -e /dev/env ] && echo present || echo missing)" >>"$LOG" 2>/dev/null
n=0
while :; do
	( while :; do printf '%s\n' "$(date +%H%M)"; sleep 20; done ) |
		/usr/bin/python3 -u /usr/lib/gtcombo/frontpanel/worker.py >>/tmp/gtx-panel.log 2>&1
	rc=$?
	n=$((n + 1))
	[ "$n" -le 3 ] && printf '%s\n' "13 rootfs: panel worker exited rc=$rc (try $n)" >>"$LOG" 2>/dev/null
	sleep 10
done
