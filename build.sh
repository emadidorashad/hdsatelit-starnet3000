#!/bin/bash
# Build the HD Satelit 0.8.2 USB stick image for the STARNET 3000 Twin Pro.
#
# Inputs (both are downloads, neither is in this repository):
#   HDS_ZIP   HD Satelit's GTX Combo package,
#             hdsatelit-0.8.2-gtxcombo-20261229_multiboot.zip
#   OATV_IMG  my openATV 8.1 release for this board, the .7z or the .img inside it
#   BT_DIR    optional: Realtek's rtk_hciattach and the two RTL8822CS firmware
#             files, for Bluetooth. Without it the image is built without it.
#
# Output: OUT (default star.img), 4 GiB exactly.
#
# Layout of the result, identical to the release it is built from:
#   sectors 8192..1056767     FAT32 COREELEC     boot chain, kernel.img, dtb.img
#   sectors 1056768..7348223  ext4 OPENATV_ROOT  HD Satelit root filesystem, rebuilt here
#   sectors 7348224..8388607  ext4 STORAGE       kept from the release
set -euo pipefail

HDS_ZIP=${HDS_ZIP:-}
OATV_IMG=${OATV_IMG:-}
OUT=${OUT:-star.img}
WORK=${WORK:-$PWD/work}

die() { echo "error: $*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "$1 is missing, install it first"; }

[ -n "$HDS_ZIP" ] || die "set HDS_ZIP to HD Satelit's hdsatelit-0.8.2-gtxcombo-20261229_multiboot.zip (https://stb.hdsatelit.com/receptoare/gtmedia-gtx-combo/)"
[ -n "$OATV_IMG" ] || die "set OATV_IMG to my openATV 8.1 release for this board (https://gofile.io/d/0oRvR18h), either the .7z or the .img"
[ -f "$HDS_ZIP" ] || die "HDS_ZIP does not exist: $HDS_ZIP"
[ -f "$OATV_IMG" ] || die "OATV_IMG does not exist: $OATV_IMG"
for t in 7z tar dd mke2fs debugfs python3 sha256sum awk sed; do need "$t"; done
if [ "$(id -u)" != 0 ]; then need fakeroot; fi

mkdir -p "$WORK"
HDS=$(cd "$WORK" && mkdir -p hds && cd hds && pwd)
ROOT=$WORK/root
OATV=$WORK/oatv
mkdir -p "$OATV"

echo "== HD Satelit package"
7z x -y -o"$HDS" "$HDS_ZIP" >/dev/null
[ -f "$HDS/gtxcombo/rootfs.tar.bz2" ] || die "no gtxcombo/rootfs.tar.bz2 inside $HDS_ZIP, is this the GTX Combo package?"
[ -f "$HDS/gtxcombo/imageversion" ] || die "no gtxcombo/imageversion inside $HDS_ZIP"
grep -q 'gtxcombo-20261229' "$HDS/gtxcombo/imageversion" || \
	echo "warning: this package says $(cat "$HDS/gtxcombo/imageversion"), the build was made against 20261229"

echo "== my openATV release"
case "$OATV_IMG" in
	*.7z|*.7Z)
		7z x -y -o"$OATV" "$OATV_IMG" >/dev/null
		REL=$(ls "$OATV"/*.img 2>/dev/null | head -n 1)
		;;
	*)	REL=$OATV_IMG ;;
esac
[ -n "${REL:-}" ] && [ -f "$REL" ] || die "no .img found in $OATV_IMG"
[ "$(stat -c%s "$REL")" = 4294967296 ] || die "$REL is not the 4 GiB release image"

echo "== splitting the release"
P1=$WORK/p1.fat
P2REL=$WORK/p2-rel.ext4
P3=$WORK/p3.ext4
HEAD=$WORK/head.bin
dd if="$REL" of="$HEAD" bs=512 count=8192 status=none
dd if="$REL" of="$P1" bs=512 skip=8192 count=1048576 status=none
dd if="$REL" of="$P2REL" bs=512 skip=1056768 count=6291456 status=none
dd if="$REL" of="$P3" bs=512 skip=7348224 count=1040384 status=none
for f in "$HEAD" "$P1" "$P3"; do [ -s "$f" ] || die "could not split $REL"; done
7z l "$P1" kernel.img dtb.img post-sysroot.sh >/dev/null 2>&1 || die "the FAT in $REL does not look like my release (kernel.img, dtb.img, post-sysroot.sh)"

echo "== HD Satelit root filesystem"
rm -rf "$ROOT"; mkdir -p "$ROOT"
tar -xjf "$HDS/gtxcombo/rootfs.tar.bz2" -C "$ROOT"
[ -x "$ROOT/usr/bin/enigma2" ] || die "the root filesystem in the package has no /usr/bin/enigma2"

echo "== kernel modules, firmware and the panel program from the release"
# debugfs rdump refuses to write into a directory that already exists, and HD
# Satelit's package already carries /lib/modules and /lib/firmware, so those two
# are removed first and the result is checked afterwards rather than trusted.
rm -rf "$ROOT/lib/modules" "$ROOT/lib/firmware"
mkdir -p "$ROOT/lib" "$ROOT/usr/lib/gtcombo"
for d in /lib/modules /lib/firmware /usr/lib/gtcombo/frontpanel; do
	debugfs -R "rdump $d $ROOT${d%/*}" "$P2REL" >/dev/null 2>&1 || true
done
[ -d "$ROOT/lib/modules/5.15.196" ] || die "the release modules were not copied: $ROOT/lib/modules/5.15.196 is missing"
[ -f "$ROOT/lib/modules/5.15.196/extra/88x2cs.ko" ] || die "88x2cs.ko is missing after copying the release modules"
[ -f "$ROOT/lib/modules/5.15.196/modules.dep" ] || die "modules.dep is missing after copying the release modules"
[ "$(find "$ROOT/lib/firmware" -type f 2>/dev/null | wc -l)" -gt 100 ] || die "the release firmware was not copied, /lib/firmware has too few files"
[ -f "$ROOT/usr/lib/gtcombo/frontpanel/worker.py" ] || die "the front panel program was not copied"
echo "   modules: $(find "$ROOT/lib/modules" -name '*.ko' | wc -l) files, firmware: $(find "$ROOT/lib/firmware" -type f | wc -l) files"

echo "== my files"
install -m 0755 files/S50gtx-panel-clock            "$ROOT/etc/init.d/gtx-panel-clock"
install -m 0755 files/panel-clock-daemon.sh         "$ROOT/usr/lib/gtcombo/panel-clock-daemon.sh"
install -m 0755 files/gtx-wireless-8822cs           "$ROOT/etc/init.d/gtx-wireless-8822cs"
install -m 0755 files/gtx-wireless                  "$ROOT/etc/init.d/gtx-wireless"
install -m 0755 files/gtx-ir-keymap                 "$ROOT/usr/sbin/gtx-ir-keymap"
install -m 0644 files/gtxcombo.toml                 "$ROOT/etc/rc_keymaps/gtxcombo.toml"
install -m 0755 files/gtx-antenna-seq               "$ROOT/etc/init.d/gtx-antenna-seq"
install -m 0755 files/hds-bootlog                   "$ROOT/etc/init.d/hds-bootlog"
install -m 0755 files/hds-bootlog-done              "$ROOT/etc/init.d/hds-bootlog-done"
install -m 0644 files/hdsatelit-model               "$ROOT/etc/hdsatelit-model"

# The initramfs's last step is switch_root to /usr/lib/systemd/systemd, and this
# root filesystem runs sysvinit. Without this three line shim the kernel panics
# at the end of the initramfs and the box stops with a black screen, which is
# exactly what a build that forgets it looks like. It is generated here rather
# than shipped as a file so it cannot go missing again.
mkdir -p "$ROOT/usr/lib/systemd"
cat > "$ROOT/usr/lib/systemd/systemd" <<'SHIM'
#!/bin/sh
printf '%s\n' "06 shim: running /sbin/init" >>/flash/HDS-BOOT-LOG.TXT 2>/dev/null
exec /sbin/init "$@"
SHIM
chmod 0755 "$ROOT/usr/lib/systemd/systemd"
[ -x "$ROOT/usr/lib/systemd/systemd" ] || die "the systemd shim was not written"
printf 'STARNET3000-TwinPro\n' > "$ROOT/etc/hostname"
ln -sfn ../init.d/gtx-panel-clock       "$ROOT/etc/rcS.d/S50gtx-panel-clock"
ln -sfn ../init.d/gtx-antenna-seq       "$ROOT/etc/rcS.d/S49gtx-antenna-seq"
ln -sfn ../init.d/gtx-wireless-8822cs   "$ROOT/etc/rcS.d/S40gtx-wireless-8822cs"
ln -sfn ../init.d/hds-bootlog           "$ROOT/etc/rcS.d/S01hds-bootlog"
ln -sfn ../init.d/hds-bootlog-done      "$ROOT/etc/rcS.d/S99hds-bootlog-done"

# Bluetooth. Realtek's attach tool and the two firmware files are in neither
# download, so they come from BT_DIR when it is set. With BT_DIR unset the build
# runs exactly as before and the image simply has no Bluetooth.
if [ -n "${BT_DIR:-}" ]; then
	[ -f "$BT_DIR/rtk_hciattach" ] || die "BT_DIR is set but rtk_hciattach is missing from it"
	# Realtek's firmware files carry no extension and the tool looks for them in
	# /lib/firmware/rtlbt, so both spellings are accepted here.
	for f in rtl8822cs_fw rtl8822cs_config; do
		[ -f "$BT_DIR/$f" ] || [ -f "$BT_DIR/$f.bin" ] || die "BT_DIR is set but $f is missing from it"
	done
	install -m 0755 "$BT_DIR/rtk_hciattach" "$ROOT/usr/bin/rtk_hciattach"
	mkdir -p "$ROOT/lib/firmware/rtlbt" "$ROOT/usr/libexec"
	for f in rtl8822cs_fw rtl8822cs_config; do
		src="$BT_DIR/$f"
		[ -f "$src" ] || src="$BT_DIR/$f.bin"
		install -m 0644 "$src" "$ROOT/lib/firmware/rtlbt/$f"
	done
	install -m 0755 files/hds-bluetooth "$ROOT/etc/init.d/hds-bluetooth"
	install -m 0755 files/hds-bt-attach.sh "$ROOT/usr/libexec/hds-bt-attach.sh"
	ln -sfn ../init.d/hds-bluetooth "$ROOT/etc/rc3.d/S17hds-bluetooth"
	echo "   bluetooth: rtk_hciattach and two firmware files from $BT_DIR"
else
	echo "warning: BT_DIR is not set, the image is built without Bluetooth"
fi

# Two lines in enigma2.sh, so the boot log on the FAT says whether Enigma2 was
# reached and what the model guard decided.
awk 'NR==1{print; print "printf '"'"'%s\\n'"'"' \"09 enigma2.sh started\" >>/flash/HDS-BOOT-LOG.TXT 2>/dev/null"; next} {print}' \
	"$ROOT/usr/bin/enigma2.sh" > "$ROOT/usr/bin/enigma2.sh.new"
grep -q '09 enigma2.sh started' "$ROOT/usr/bin/enigma2.sh.new" || die "could not patch enigma2.sh"
awk '{print} /mv -f "\$HDS_PAZA_STARE.nou" "\$HDS_PAZA_STARE"/{print "\t\tprintf '"'"'%s\\n'"'"' \"10 guard: $(sed -n '"'"'s/^stare=//p'"'"' \"$HDS_PAZA_STARE\" 2>/dev/null)\" >>/flash/HDS-BOOT-LOG.TXT 2>/dev/null"}' \
	"$ROOT/usr/bin/enigma2.sh.new" > "$ROOT/usr/bin/enigma2.sh.new2"
grep -q '10 guard:' "$ROOT/usr/bin/enigma2.sh.new2" || die "could not patch the model guard log in enigma2.sh"
mv -f "$ROOT/usr/bin/enigma2.sh.new2" "$ROOT/usr/bin/enigma2.sh"
chmod 0755 "$ROOT/usr/bin/enigma2.sh"
rm -f "$ROOT/usr/bin/enigma2.sh.new"

echo "== root filesystem image"
P2=$WORK/p2.ext4
if [ "$(id -u)" = 0 ]; then
	chown -R 0:0 "$ROOT"
	mke2fs -q -F -t ext4 -b 4096 -L OPENATV_ROOT -d "$ROOT" "$P2" 3G
else
	fakeroot -- bash -c "chown -R 0:0 '$ROOT' && mke2fs -q -F -t ext4 -b 4096 -L OPENATV_ROOT -d '$ROOT' '$P2' 3G"
fi
[ -s "$P2" ] || die "mke2fs did not produce $P2"

echo "== boot partition: my device tree, the patched handoff script, the kernel with the patched init"
cp "$P1" "$WORK/p1-new.fat"
python3 tools/fat-replace.py "$WORK/p1-new.fat" dtb.img files/dtb.img "$WORK/p1-new.fat"
python3 tools/fat-replace.py "$WORK/p1-new.fat" post-sysroot.sh files/post-sysroot.sh "$WORK/p1-new.fat"

mkdir -p "$WORK/kernel"
7z x -y -o"$WORK/kernel" "$P1" kernel.img >/dev/null
python3 - "$WORK/kernel/kernel.img" "$WORK/kernel" <<'PY'
import struct, sys, gzip, os
img, out = sys.argv[1], sys.argv[2]
d = open(img, 'rb').read()
ks, ka, rs, ra, ss, sa, ta, page = struct.unpack_from('<8I', d, 8)
off = page
off = ((off + ks + page - 1) // page) * page
open(os.path.join(out, 'kernel.gz'), 'wb').write(d[page:page + ks])
open(os.path.join(out, 'ramdisk.gz'), 'wb').write(d[off:off + rs])
print('kernel %d bytes, ramdisk %d bytes, page %d' % (ks, rs, page))
PY
python3 tools/initramfs-edit.py "$WORK/kernel/ramdisk.gz" tools/init-patched.sh "$WORK/kernel/ramdisk-new.gz"
python3 tools/mkbootimg.py "$WORK/kernel/kernel.img" "$WORK/kernel/kernel.gz" "$WORK/kernel/ramdisk-new.gz" "$WORK/kernel/kernel-new.img"
python3 tools/fat-replace.py "$WORK/p1-new.fat" kernel.img "$WORK/kernel/kernel-new.img" "$WORK/p1-new.fat"

echo "== assembling"
cat "$HEAD" "$WORK/p1-new.fat" "$P2" "$P3" > "$OUT"
SIZE=$(stat -c%s "$OUT")
[ "$SIZE" = 4294967296 ] || die "the image is $SIZE bytes, it must be 4294967296"
echo
echo "image:  $OUT"
sha256sum "$OUT"
echo
echo "Write it to a USB stick of 4 GiB or more. The internal eMMC is not touched by it."
