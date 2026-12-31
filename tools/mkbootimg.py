#!/usr/bin/env python3
"""Build kernel.img for the COREELEC-style boot chain.

usage: mkbootimg.py <header-source.img> <kernel.gz> <ramdisk.gz> <out.img>

The header, and with it the load addresses, the page size and the empty
command line, is copied from the XCEnigma kernel image. The empty command line
matters: it is what lets cfgload's bootargs reach the kernel.
"""
import struct, sys

hsrc, kpath, rpath, out = sys.argv[1:5]
xc = open(hsrc, 'rb').read()
if xc[:8] != b'ANDROID!':
    sys.exit('%s is not an Android boot image' % hsrc)
ks, ka, rs, ra, ss, sa, ta, page, hv, osv = struct.unpack_from('<10I', xc, 8)
kernel = open(kpath, 'rb').read()
ramdisk = open(rpath, 'rb').read()

def pad(b):
    return b + b'\0' * ((page - len(b) % page) % page)

h = bytearray(xc[:page])
struct.pack_into('<I', h, 8, len(kernel))
struct.pack_into('<I', h, 12, ka)
struct.pack_into('<I', h, 16, len(ramdisk))
struct.pack_into('<I', h, 20, ra)
struct.pack_into('<I', h, 24, 0)
struct.pack_into('<I', h, 28, 0)
struct.pack_into('<I', h, 32, ta)
struct.pack_into('<I', h, 36, page)
h[48:64] = b'\0' * 16
h[64:64 + 512] = b'\0' * 512
h[608:608 + 1024] = b'\0' * 1024

img = bytes(h) + pad(kernel) + pad(ramdisk)
open(out, 'wb').write(img)
print('wrote %s, %d bytes (kernel %d, ramdisk %d, page %d)' %
      (out, len(img), len(kernel), len(ramdisk), page))
