"""Minimal Godot .pck lister (PCK v2 format, Godot 4.2)."""
import struct
import sys

path = sys.argv[1]
with open(path, "rb") as f:
    data = f.read()

assert data[:4] == b"GDPC", "not a pck: %r" % data[:4]
off = 4
pack_ver = struct.unpack("<I", data[off:off + 4])[0]
off += 4
vmaj, vmin, vpatch = struct.unpack("<III", data[off:off + 12])
off += 12
print("pck pack_version=%d godot=%d.%d.%d" % (pack_ver, vmaj, vmin, vpatch))

# v2 header: after version triple comes file_base(u64) then reserved space;
# the file table starts at a fixed offset of 96 bytes in this layout.
TABLE_OFF = 96
file_count = struct.unpack("<I", data[TABLE_OFF:TABLE_OFF + 4])[0]
off = TABLE_OFF + 4
print("files: %d" % file_count)

entries = []
for i in range(file_count):
    if i > 0:
        # v2 stores a 4-byte flags/pad word between entries
        if struct.unpack("<I", data[off:off + 4])[0] == 0:
            off += 4
    plen = struct.unpack("<I", data[off:off + 4])[0]
    off += 4
    fpath = data[off:off + plen].decode("utf-8", "replace").rstrip("\x00")
    off += plen
    foff, fsize = struct.unpack("<QQ", data[off:off + 16])
    off += 16
    md5 = data[off:off + 16]
    off += 16
    entries.append((fpath, foff, fsize, md5))

entries.sort()
total = 0
for fpath, foff, fsize, md5 in entries:
    total += fsize
    print("  %10d  @%-10d %s" % (fsize, foff, fpath))

print("TOTAL unpacked: %d bytes (%.2f MB)" % (total, total / 1048576.0))
print("table ended at %d, pck size %d" % (off, len(data)))
