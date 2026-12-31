# HD Satelit 0.8.2 on a STARNET 3000 Twin Pro

My receiver is a STARNET 3000 Twin Pro. Under the name it is an XCONN board, the same hardware HD Satelit build their image for as the X-CYBER and that GT Media sell as the GTX Combo. HD Satelit make the image and publish their Enigma2 image for the GTX Combo and not for this box, so I built it myself: their root filesystem, on a boot chain, a kernel and a device tree that work here, running from a USB stick and leaving the Android on the internal eMMC alone.

This repository is the recipe and every file I changed. It does not contain HD Satelit's root filesystem, openATV's kernel or anyone else's binaries. You download those yourself and `build.sh` assembles them with my files into the image.

## What the image is

A 4 GiB USB stick image with three partitions:

- a FAT partition labelled COREELEC that holds the boot loader scripts, the kernel image and my device tree,
- an ext4 partition labelled OPENATV_ROOT that holds HD Satelit's root filesystem,
- an ext4 partition labelled STORAGE for recordings.

Inside the root filesystem: HD Satelit 0.8.2 from their GTX Combo package of 29 December 2026, with the openATV 8.1 kernel modules and firmware that match the kernel on the FAT, and openATV's front panel program. The device tree is mine: the tree from the openATV X-Cyber release, which is the GTX Combo tree that openATV's kernel carries, with the root strings, the status LED, the HDMI and CEC names and the smart card pins set for this board.

Nothing is written to the internal eMMC. With the stick out, the box boots what it had before.

## What works on my box

I tested this on 30 December 2026 on my own receiver:

- it boots to HD Satelit's interface,
- the original remote, every button,
- the tuner,
- Wi-Fi, including my hidden network entered by hand,
- the front panel shows the clock,
- the info screen reports STARNET 3000 Twin Pro.

## What I have not tested

- Any other receiver. The board is shared with the X-CYBER and the GTX Combo, but I have only this box.
- Any other remote. The keymap carries six tables, including the one for this handset, so a GTX Combo remote or an XCONN remote should also work, but I have not tried them.
- Menu updates from HD Satelit's feed. Do not take them on this build.
- Multiboot with the other slots, and switching back to Android from the menu.

## Where each piece comes from

HD Satelit supply the root filesystem, the Enigma2 build, the model guard and the panel and wireless scripts I edited. Their package is `hdsatelit-0.8.2-gtxcombo-20261229_multiboot.zip` from https://stb.hdsatelit.com/receptoare/gtmedia-gtx-combo/.

openATV supply the kernel 5.15.196, its modules and firmware, and the front panel program in `/usr/lib/gtcombo/frontpanel`. They come from my own openATV 8.1 build for this box. That image is not in the Releases here; the Releases hold only the HD Satelit image. It is at https://gofile.io/d/0oRvR18h, the file OpenATV-8.1-starnet3000-twinpro-release-r27.7z, about 168 MB, built on 30 December 2026.

XCONN supply the board. The base of the device tree is the device tree of the openATV X-Cyber release, which is the GTX Combo tree that openATV's kernel carries with XCONN's names on it. My tree is that tree with the root strings, the status LED, the HDMI and CEC names and the smart card pins set for this board, and `files/dtb-changes.md` lists every difference, property by property.

The boot chain on the FAT is the CoreELEC style chain that openATV use for these boxes, with the kernel image built from the same release.

## The device tree

`files/dtb.img` is my compiled tree and `files/dtb.dts` is the same tree as source, decompiled so it can be read and diffed. `files/dtb-changes.md` lists every difference from the X-Cyber tree, quoted property by property. In short: the root strings name this board, the status LED is active-low and on by default, the HDMI and CEC names say XCONN, and the smart card lines sit on the always-on GPIO bank. `gtmedia,gtx-combo` has to stay in the compatible string, because the antenna power driver in this kernel checks for it and the tuner gets no power without it.

The seven segment display is not driven by the kernel. `openvfd` is disabled, which is how the X-Cyber tree ships it too, and the panel is fed from userspace instead. The two must never run at once: with the kernel driver and a userspace program both writing to the same lines this board wedges a few seconds into userspace.

## Rebuilding it

You need both packages above, and a Linux machine with `7z`, `tar`, `e2fsprogs` (`mke2fs`, `debugfs`), `python3`, `dd`, and either root or `fakeroot`.

```
HDS_ZIP=/path/to/hdsatelit-0.8.2-gtxcombo-20261229_multiboot.zip \
OATV_IMG=/path/to/openatv-8.1-starnet3000.img \
OUT=star.img \
./build.sh
```

`build.sh` checks its inputs before it starts, stops with a plain message when one is missing, and prints the SHA-256 of the finished image. It needs about 12 GiB of free space in its work directory.

Write the image to a USB stick of 4 GiB or more with `dd` or balenaEtcher. The stick must be at least as large as the image.

## Licence and credits

HD Satelit's licence page says that anyone who builds from their work publishes their own source under GPLv2. This repository is my source: the recipe, the scripts and the files I changed, under GPLv2. The full text of the licence is in LICENSE at the root of this repository. The root filesystem, the Enigma2 binary and HD Satelit's own scripts are theirs and are not included here; download them from HD Satelit. openATV's kernel, modules and panel code are under GPLv2 as well and are not included either. Credit for the board support goes to the X-Cyber technical support at XCONN.

I am not HD Satelit and this is not their release. Do not ask them to support it.
