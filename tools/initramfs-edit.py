#!/usr/bin/env python3
"""Rebuild an initramfs with a different /init.

usage: initramfs.py <ramdisk-in.gz> <init-script> <ramdisk-out.gz>

The cpio is parsed and re-emitted entry by entry so that everything except
/init is preserved byte for byte. The result is gzipped.
"""
import gzip, sys

def parse(d):
    off = 0
    ents = []
    while off + 110 <= len(d):
        if d[off:off + 6] not in (b'070701', b'070702'):
            break
        hdr = d[off:off + 110]
        namesize = int(hdr[94:102], 16)
        filesize = int(hdr[54:62], 16)
        name = d[off + 110:off + 110 + namesize]
        dataoff = off + 110 + namesize
        dataoff += (4 - dataoff % 4) % 4
        body = d[dataoff:dataoff + filesize]
        ents.append((hdr, name, body))
        off = dataoff + filesize
        off += (4 - off % 4) % 4
        if name.rstrip(b'\0') == b'TRAILER!!!':
            break
    return ents, off

def emit(ents, subst):
    out = bytearray()
    for hdr, name, body in ents:
        nm = name.rstrip(b'\0')
        h = bytearray(hdr)
        if nm in subst:
            body = subst[nm]
            h[54:62] = b'%08X' % len(body)
            if bytes(h[:6]) == b'070702':
                h[102:110] = b'%08X' % (sum(body) & 0xFFFFFFFF)
        out += h + name
        out += b'\0' * ((4 - len(out) % 4) % 4)
        out += body
        out += b'\0' * ((4 - len(out) % 4) % 4)
    return bytes(out)

src, init, dst = sys.argv[1:4]
raw = gzip.decompress(open(src, 'rb').read())
ents, used = parse(raw)
names = [n.rstrip(b'\0') for _, n, _ in ents]
if b'init' not in names:
    sys.exit('no /init in the ramdisk')
new = emit(ents, {b'init': open(init, 'rb').read()})
open(dst, 'wb').write(gzip.compress(new, 9))
print('%d entries, init replaced, ramdisk %d -> %d bytes gzip' %
      (len(ents), len(open(src, 'rb').read()), len(gzip.compress(new, 9))))
