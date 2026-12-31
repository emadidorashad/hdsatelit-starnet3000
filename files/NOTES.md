# The files I changed or added

One note per file. Everything else in the image is HD Satelit's root filesystem as they published it, or openATV's kernel, modules, firmware and front panel program.

## post-sysroot.sh

Every candidate partition is mounted read-only while it is being probed, and only the partition that is kept as the root filesystem is remounted read-write, so a partition belonging to the internal eMMC can never be written to by the handover.

Runs inside the initramfs, from the FAT, after the root filesystem is mounted, and is the last thing before the switch to HD Satelit's init. Mine differs from the release's in one way: it accepts a partition as the root filesystem when `/usr/bin/enigma2` is executable even if the init marker check fails, and it logs the facts about `/sysroot/sbin` when that happens. Their `/sbin/init` is an absolute symlink, which `test -x` resolves against the initramfs instead of the mount, and that is what stopped the first builds. It also logs every candidate device it tried, so a stick that enumerates as `sdb` can be told apart from one that does not mount at all.

## panel-clock-daemon.sh

The front panel clock loop, in `/usr/lib/gtcombo/panel-clock-daemon.sh`. It pipes the time to openATV's `worker.py` and restarts it when it exits. It is a separate file from the init script on purpose: a process that keeps the init script's command line makes HD Satelit's boot watcher believe that step never finished.

## S50gtx-panel-clock

The init script that starts the loop, in `/etc/init.d/gtx-panel-clock` with a link from `/etc/rcS.d/S50gtx-panel-clock`. It mounts debugfs, starts the daemon with `setsid` and exits immediately. Their image has no panel script of its own, because their own board drives the display differently.

## gtx-wireless-8822cs

The Wi-Fi start script for the Realtek RTL8822CS, in `/etc/init.d/`, linked from `/etc/rcS.d/S40gtx-wireless-8822cs`. It power cycles the chip through `/sys/class/aml_wifi/power`, loads `88x2cs`, waits for `wlan0`, brings the link up and runs `udhcpc` only when the link is associated. It retries the power cycle once if the interface does not appear. It logs to `/home/root/gtx-wireless-8822cs.log` and writes one summary line to the boot log on the FAT. HD Satelit ship no Realtek driver, so this script and the openATV modules are the whole Wi-Fi support.

## gtx-antenna-seq

The antenna power step, in `/etc/init.d/`, linked from `/etc/rcS.d/S49gtx-antenna-seq`. It loads `gtx_antenna_power`, waits two seconds, unloads it and waits one more, which is what the tuner needs before Enigma2 starts, and it writes two lines to the boot log so the step can be seen in it. It is bounded at three seconds, so it cannot hold rcS.

## hds-bootlog, hds-bootlog-done

Two two line init scripts, at the start and the end of rcS, that write `07 rootfs: sysvinit rcS started` and `08 rootfs: rcS finished` to the boot log. They exist so a boot that stops somewhere can be told apart from one that never reached the root filesystem at all.

## gtx-wireless

HD Satelit's own wireless script, in `/etc/init.d/`, with a guard added at the top of `start`: when our driver is loaded or `wlan0` exists it exits 0 without touching the SDIO device. Their script loads the Unisoc stack for a chip this receiver does not have, and letting it run against a Realtek device is what broke the first scan attempt.

## gtxcombo.toml

The remote keymap, in `/etc/rc_keymaps/`. Their file has one table, the GTX Combo remote at NEC address 0x03. This one has six, all measured on this board family: the STARNET handset at NEC 0x6E, the original XCONN remote at extended NEC 0x449b, a second XCONN handset, the GTX Combo remote, one learned with Add Remote on OpenBH, and the Mecool table. It comes from my openATV build, where every button on my remote worked.

## gtx-ir-keymap

The loader the udev rule calls, in `/usr/sbin/`. Their version and mine load the same file the same way; mine raises the kernel printk level before touching the receiver, loads `ir-nec-decoder` with `async_probe` so it does not wait for the SATA scan, and writes one line to the boot log saying whether the keymap loaded.

## hdsatelit-model

The model file their guard reads, in `/etc/`. The comment at the top is four lines and explains the whole trick: the display name is `STARNET 3000 Twin Pro`, while the technical keys stay `gtxcombo` because their guard derives the board from the device tree's compatible string and refuses to start when the two disagree. `machine`, `machinebuild`, `boxtype` and `model_id` are unchanged from their file; `model` and the partition names are ours.

## dtb.img, dtb.dts, dtb-changes.md

The device tree. `dtb.img` is what goes on the FAT, `dtb.dts` is the same tree decompiled to source so it can be read and diffed, and `dtb-changes.md` lists every difference from the X-Cyber tree property by property. The load bearing ones: `gtmedia,gtx-combo` in the compatible string, without which the antenna power driver does not bind and the tuner gets no power, and the CPU supply pointing at the VDDCPU regulator this board uses. `openvfd` is disabled, as it is in the X-Cyber tree; the panel is fed from userspace and the two must never run at once.

## tools/init-patched.sh

The initramfs `/init`, patched from the CoreELEC one in the release, with the boot log lines and the wider countdown before it gives up looking for the root filesystem. It is GPL-2.0-or-later, and the copyright headers in the file are untouched.

## tools/initramfs-edit.py, tools/mkbootimg.py, tools/fat-replace.py

Three small helpers `build.sh` needs: replace `/init` inside the ramdisk without touching any other entry, rebuild `kernel.img` from a header copied from the original image, and replace one file inside the FAT partition in place.
