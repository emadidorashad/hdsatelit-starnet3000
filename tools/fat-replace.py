#!/usr/bin/env python3
"""Replace one file's contents inside a FAT32 image, in place.

usage: fat-replace.py <fat.img> <NAME.EXT> <new-file> [out.img]

Keeps the directory entry (name, attributes, timestamp, start cluster) and reuses
the first clusters of the existing chain; frees and zeroes the rest. Refuses if the
new content does not fit in the space already allocated to the file.
"""
import struct
import sys

FAT_IMG, NAME, NEW = sys.argv[1], sys.argv[2], sys.argv[3]
OUT = sys.argv[4] if len(sys.argv) > 4 else None
base, _, ext = NAME.upper().partition(".")
TARGET = base[:8].ljust(8).encode() + ext[:3].ljust(3).encode()

img = bytearray(open(FAT_IMG, "rb").read())
bs = img[0:512]
bps = struct.unpack_from("<H", bs, 11)[0]
spc = bs[13]
resv = struct.unpack_from("<H", bs, 14)[0]
nfats = bs[16]
fatsz = struct.unpack_from("<I", bs, 36)[0]
rootclus = struct.unpack_from("<I", bs, 44)[0]
clustersz = bps * spc
data_start = (resv + nfats * fatsz) * bps
fat_off = resv * bps

def fat_get(cl):
    return struct.unpack_from("<I", img, fat_off + cl * 4)[0] & 0x0FFFFFFF

def fat_set(cl, val):
    for n in range(nfats):
        off = fat_off + n * fatsz * bps + cl * 4
        old = struct.unpack_from("<I", img, off)[0]
        struct.pack_into("<I", img, off, (old & 0xF0000000) | (val & 0x0FFFFFFF))

def cluster_off(cl):
    return data_start + (cl - 2) * clustersz

def chain(start):
    out, cl = [], start
    while 2 <= cl < 0x0FFFFFF8 and len(out) < 400000:
        out.append(cl)
        cl = fat_get(cl)
    return out

entry = None
lfn_parts = []
for cl in chain(rootclus):
    base = cluster_off(cl)
    for i in range(0, clustersz, 32):
        e = base + i
        if img[e] == 0x00:
            break
        if img[e] == 0xE5:
            lfn_parts = []
            continue
        if img[e + 11] == 0x0F:
            part = bytes(img[e + 1:e + 11]) + bytes(img[e + 14:e + 26]) + bytes(img[e + 28:e + 32])
            lfn_parts.append(part.decode('utf-16-le', 'ignore').split('\x00')[0])
            continue
        short = bytes(img[e:e + 11])
        long_name = ''.join(reversed(lfn_parts)).strip('\uffff') if lfn_parts else ''
        lfn_parts = []
        if short == TARGET or (long_name and long_name.lower() == NAME.lower()):
            entry = e
            break
    if entry is not None:
        break
if entry is None:
    sys.exit("%s not found" % NAME)

start_cl = (struct.unpack_from("<H", img, entry + 20)[0] << 16) | struct.unpack_from("<H", img, entry + 26)[0]
old_size = struct.unpack_from("<I", img, entry + 28)[0]
clist = chain(start_cl)
new = open(NEW, "rb").read()
need = (len(new) + clustersz - 1) // clustersz
print("%s: start cluster %d, %d clusters (%.1f MiB), old size %d" % (NAME, start_cl, len(clist), len(clist) * clustersz / 1048576, old_size))
print("new: %d bytes needs %d clusters" % (len(new), need))
if need > len(clist):
    # grow the chain by allocating free clusters
    total_sec = struct.unpack_from("<I", bs, 32)[0]
    maxclus = total_sec // spc
    extra = need - len(clist)
    free = []
    c = 2
    while c < maxclus and len(free) < extra:
        if fat_get(c) == 0:
            free.append(c)
        c += 1
    if len(free) < extra:
        sys.exit("no free clusters to grow the allocation")
    print("growing: allocating %d clusters %s" % (len(free), free))
    for cl in free:
        off = cluster_off(cl)
        img[off:off + clustersz] = b"\0" * clustersz
    clist = clist + free

for i in range(need):
    off = cluster_off(clist[i])
    chunk = new[i * clustersz:(i + 1) * clustersz]
    img[off:off + len(chunk)] = chunk
    if len(chunk) < clustersz:
        img[off + len(chunk):off + clustersz] = b"\0" * (clustersz - len(chunk))

for i in range(need):
    fat_set(clist[i], 0x0FFFFFFF if i == need - 1 else clist[i + 1])
freed = 0
for cl in clist[need:]:
    fat_set(cl, 0)
    off = cluster_off(cl)
    img[off:off + clustersz] = b"\0" * clustersz
    freed += 1

struct.pack_into("<I", img, entry + 28, len(new))
out = OUT or (FAT_IMG.replace(".fat", "") + "-new.fat")
open(out, "wb").write(img)
print("freed %d clusters, new size %d, wrote %s" % (freed, len(new), out))
