# Build notes

These are the notes I would want if I had to do this again from nothing. They describe the image as it boots on my STARNET 3000 Twin Pro, why it is put together this way, and what went wrong on the way.

## The layout

The stick is one 4 GiB image with three partitions and no Android inside it.

The first 4 MiB before the first partition hold the MBR and the boot loader scripts area. Partition one starts at sector 8192, is 512 MiB, FAT32, labelled COREELEC, and carries the boot loader scripts, `kernel.img`, `dtb.img` and `post-sysroot.sh`. Partition two starts at sector 1056768, is 3 GiB, ext4, labelled OPENATV_ROOT, and is the whole root filesystem. Partition three starts at sector 7348224, is 512 MiB, ext4, labelled STORAGE, and is left empty for recordings.

`kernel.img` is an Android boot image with a kernel and a ramdisk, page size 2048, and an empty command line. The empty command line is not an accident: the boot loader script passes `boot=LABEL=COREELEC` and the rest on the kernel command line, and a non-empty one in the boot image would get in the way. The ramdisk is a CoreELEC style initramfs whose `/init` mounts the FAT on `/flash`, finds the ext4 partition that contains HD Satelit's root filesystem, mounts it on `/sysroot`, runs `post-sysroot.sh` from the FAT, and switches to it.

That handoff is where all the difficulty of this board lives.

## The things that had to be right

**The device tree.** The tree that comes with the openATV X-Cyber release freezes this board a few seconds into userspace: black screen, panel on `boot`, nothing logged. Four changes fixed it, and all four are in `files/dtb.img`.

- `openvfd` is set to `disabled`. It is the kernel driver for the seven segment display, and with it enabled the board wedges a few seconds into userspace. The panel is driven from userspace instead.
- The CPU DVFS tables and the VDDCPU regulator are set to the values the GTX Combo tree uses. The X-Cyber tree declares four OPP tables and the multi-table extension, and this kernel does not use them.
- The card reader's enable pin moves to GPIO 45 and becomes active-low, which is where the vendor drives it.
- `gtmedia,gtx-combo` is added to the compatible string. The antenna power driver checks for that string before it binds, and without it the tuner gets no power and never appears.

**The kernel modules must be the ones the kernel was built with.** The kernel on the FAT is openATV's 5.15.196, so the root filesystem gets openATV's `/lib/modules/5.15.196` and `/lib/firmware`, not HD Satelit's. That is why Wi-Fi works here and why HD Satelit's own wireless script can no longer work: their Unisoc modules are simply not in the image.

**The root filesystem has to be recognised by content, not by device name.** The stick enumerates as `sda`, `sdb` or an mmc device depending on the kernel's probe order, so `post-sysroot.sh` walks the block devices, mounts each one, and takes the first one that has an executable `/usr/bin/enigma2`. Their `/sbin/init` is a symlink to an absolute `/sbin/init.sysvinit`, and an absolute symlink resolves against the initramfs rather than against the mount, so the check also tries the target paths directly and accepts an executable Enigma2 on its own.

## What went wrong, and what fixed it

**The first image never booted.** Black screen from the first moment, panel on `boot`, no network. The FAT, the first 4 MiB and the storage partition were byte identical to the working openATV release, so the boot half was fine and the fault was on the root filesystem side.

**The second image booted but did not hand over.** The diagnostic log on the FAT said the partition mounted and was rejected as a root filesystem. The reason was the symlink above: `test -x` on `/sysroot/sbin/init` followed the link to `/sbin/init.sysvinit`, which exists in the initramfs only if you are lucky. openATV's own `/sbin/init` is a plain script, which is why the openATV image never hit this. The fix is in `files/post-sysroot.sh`, and the acceptance test no longer depends on that marker at all.

**The third image stopped on a boot step that was not really running.** HD Satelit's boot watcher works out which init script is running by reading `/proc/*/cmdline` for `/etc/rcS.d/S??*`. My panel clock script started its loop with `( ... ) &`, which forks without executing anything, so the child kept the parent's command line forever and the watcher kept showing `S50 gtx-panel-clock` until its 40 second and then 90 second thresholds put a diagnostic picture on the screen. The loop now lives in its own file and is started with `setsid`, so nothing carries the init script's command line. The wireless start is detached the same way, because it sleeps through a chip power cycle and rcS has no reason to wait for it.

**The remote did nothing.** Their GTX Combo root filesystem carries a remote keymap with one table, the GTX Combo remote at NEC address 0x03. My handset is the STARNET one at NEC address 0x6E, which is in the openATV keymap I already had, along with five other remotes measured on this board family. Replacing `/etc/rc_keymaps/gtxcombo.toml` with that file, and the loader with the openATV version, brought every button back.

**Wi-Fi did nothing.** The root filesystem ships the Unisoc UWE5621 stack for HD Satelit's own chip. This receiver has a Realtek RTL8822CS on SDIO. With the Unisoc stack loaded, the first `netdev_open` timed out on the SDIO bus, and the sequence that works is: power the chip down through `/sys/class/aml_wifi/power`, power it up, then load `88x2cs`. That is what `files/gtx-wireless-8822cs` does, and it runs detached so rcS never waits for it. HD Satelit's own wireless script now exits immediately when our driver owns the device.

**The panel was dark until Enigma2 started.** Their userspace expects a front display that our kernel does not provide, because the display node is disabled in the tree. The panel is a seven segment display on the FD650 controller, and openATV's front panel program drives it from userspace. `files/panel-clock-daemon.sh` feeds it the time and `files/S50gtx-panel-clock` starts it detached. It logs one line to the boot log when it comes up.

## What I did not solve

The vendor image counts 1 to 5 on the display while it boots, one per second, and this one does not. I compared the device tree in the boot half of my December 26 build, which counted, against mine: both have 620 nodes, neither adds or removes one, and both have the same `openvfd` node with `status = disabled`. The display path is identical, so the count is not in the device tree. The one thing in that older boot half that counts anything is its five second boot menu, which my simpler boot chain does not have. I left it there rather than guess.

## The boot log

Every stage writes to `HDS-BOOT-LOG.TXT` at the root of the COREELEC partition, which is readable on any Windows machine with the stick plugged in. It is how I found the handover fault and the rcS stall without a serial console. The lines are numbered from `02` at the handover to `15` at the remote keymap, with `09` and `10` written by `enigma2.sh`. If a build ever stops booting, that file is the first place to look.
