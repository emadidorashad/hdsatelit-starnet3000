#!/bin/sh
# Mount the openATV rootfs by content, not by device name: the stick can
# enumerate as sda, sdb or an mmc device depending on the kernel's probe order.
# Every stage is appended to HDS-BOOT-LOG.TXT on the boot FAT, readable in Windows.
#
# Safety: every candidate is mounted READ-ONLY while it is being probed, and only
# the partition that is kept as the root filesystem is remounted read-write. A
# partition belonging to the internal eMMC (their Android) can therefore never be
# modified by this handover, whatever order the kernel enumerates devices in.
BB=/usr/bin/busybox
LOG=/flash/HDS-BOOT-LOG.TXT
blog() { printf '%s\n' "$*" >>"$LOG" 2>/dev/null; }

# Their /sbin/init is a symlink to an absolute /sbin/init.sysvinit, and an
# absolute target resolves against the initramfs, not against the mount, so
# the target is followed here as well as tested directly.
hds_init_ok() {
    [ -x /sysroot/sbin/init ] && return 0
    [ -x /sysroot/sbin/init.sysvinit ] && return 0
    [ -x /sysroot/usr/sbin/init ] && return 0
    [ -x /sysroot/usr/lib/systemd/systemd ] && return 0
    if [ -L /sysroot/sbin/init ]; then
        t=$($BB readlink /sysroot/sbin/init 2>/dev/null)
        case "$t" in
            /*) [ -x "/sysroot$t" ] && return 0 ;;
            ?*) [ -x "/sysroot/sbin/$t" ] && return 0 ;;
        esac
    fi
    return 1
}

hds_facts() {
    blog "02f post: sbin=$(ls -ld /sysroot/sbin 2>&1 | cut -c1-28) | entry=$(ls -l /sysroot/sbin/init 2>&1 | cut -c1-64)"
    blog "02g post: readlink=[$($BB readlink /sysroot/sbin/init 2>&1 | cut -c1-50)] initfiles=[$(ls /sysroot/sbin/init* 2>/dev/null | tr '\n' ' ' | cut -c1-70)] sbin_first=[$(ls /sysroot/sbin 2>/dev/null | head -c 90 | tr '\n' ' ')]"
}

echo "GT Combo: OpenATV handoff" >/dev/console
blog "02a post: looking for the rootfs"
$BB umount /sysroot 2>/dev/null || true

ROOTDEV=""
n=0
tried=""
while [ "$n" -lt 90 ] && [ -z "$ROOTDEV" ]; do
    for candidate in /dev/sd?[0-9] /dev/sd?[0-9][0-9] /dev/mmcblk?p[0-9] /dev/mmcblk?p1[0-9]; do
        [ -b "$candidate" ] || continue
        # read-only: nothing is written to a partition that is only being looked at
        if $BB mount -t ext4 -o ro,noatime "$candidate" /sysroot 2>/dev/null; then
            if [ -x /sysroot/usr/bin/enigma2 ]; then
                if hds_init_ok; then
                    ROOTDEV="$candidate"
                    blog "02e post: rootfs=$ROOTDEV (enigma2 and init)"
                else
                    ROOTDEV="$candidate"
                    blog "02e post: accepted on enigma2 only ($candidate), init marker not found"
                    hds_facts
                fi
                if [ -n "$ROOTDEV" ]; then
                    if $BB mount -o remount,rw /sysroot 2>/dev/null; then
                        blog "02h post: $ROOTDEV remounted read-write, it is the root filesystem"
                    else
                        blog "02h post: $ROOTDEV stays read-only, remount failed"
                    fi
                    break
                fi
            fi
            case " $tried " in *" $candidate "*) ;; *) tried="$tried $candidate"
                blog "02b post: $candidate mounts but has no executable /usr/bin/enigma2" ;;
            esac
            $BB umount /sysroot 2>/dev/null || true
        else
            case " $tried " in *" $candidate "*) ;; *) tried="$tried $candidate"; blog "02c post: $candidate does not mount as ext4";; esac
        fi
    done
    [ -n "$ROOTDEV" ] && break
    n=$((n + 1))
    $BB sleep 1
done

if [ -z "$ROOTDEV" ]; then
    blog "02d post: NO ROOTFS FOUND after 90 tries"
    echo "GT Combo ERROR: no partition containing OpenATV was found" >/dev/console
    while true; do $BB sleep 60; done
fi

$BB mkdir -p /sysroot/boot /sysroot/flash /sysroot/storage
echo "GT Combo: root from $ROOTDEV" >/dev/console
return 0
