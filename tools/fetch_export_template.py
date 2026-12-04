"""Extract specific members from a remote ZIP over HTTP range requests.

The Godot export template .tpz is a ZIP whose central directory lives at the end
of the file. We can therefore fetch just the members we need instead of the
whole ~894 MB archive.
"""
import io
import os
import struct
import sys
import time
import urllib.request
import zlib

URL = ("https://github.com/godotengine/godot/releases/download/4.2.2-stable/"
       "Godot_v4.2.2-stable_export_templates.tpz")
OUT_DIR = sys.argv[1]
WANTED = sys.argv[2:]


def opener():
    class NoRedirect(urllib.request.HTTPRedirectHandler):
        def redirect_request(self, req, fp, code, msg, headers, newurl):
            return urllib.request.Request(newurl, headers=req.headers)

    return urllib.request.build_opener(NoRedirect)


def resolve(url):
    """Follow redirects manually so Range headers survive."""
    op = opener()
    for _ in range(10):
        req = urllib.request.Request(url, headers={"User-Agent": "curl/8"})
        try:
            op.open(req)
            return url
        except urllib.error.HTTPError as e:
            if e.code in (301, 302, 303, 307, 308):
                loc = e.headers.get("Location")
                if loc:
                    url = urllib.parse.urljoin(url, loc)
                    continue
            raise
    raise RuntimeError("too many redirects")


def fetch_range(url, start, end):
    headers = {"Range": "bytes=%d-%d" % (start, end), "User-Agent": "curl/8"}
    req = urllib.request.Request(url, headers=headers)
    with urllib.request.urlopen(req, timeout=120) as r:
        return r.read()


def get_size(url):
    req = urllib.request.Request(url, headers={"User-Agent": "curl/8"}, method="HEAD")
    with urllib.request.urlopen(req, timeout=60) as r:
        return int(r.headers["Content-Length"])


def main():
    import urllib.parse
    real = resolve(URL)
    total = get_size(real)
    print("resolved url, size=%d (%.1f MB)" % (total, total / 1048576.0), flush=True)

    # 1) tail -> EOCD
    tail_len = min(66000, total)
    tail = fetch_range(real, total - tail_len, total - 1)
    eocd = tail.rfind(b"PK\x05\x06")
    if eocd < 0:
        raise RuntimeError("EOCD not found")
    cd_size, cd_off = struct.unpack("<II", tail[eocd + 12:eocd + 20])
    entries = struct.unpack("<H", tail[eocd + 10:eocd + 12])[0]
    print("EOCD: entries=%d cd_size=%d cd_off=%d" % (entries, cd_size, cd_off), flush=True)

    # 2) central directory
    cd = fetch_range(real, cd_off, cd_off + cd_size - 1)
    print("central dir fetched (%d bytes)" % len(cd), flush=True)

    # 3) parse
    members = {}
    p = 0
    while p + 46 <= len(cd):
        if cd[p:p + 4] != b"PK\x01\x02":
            break
        (ver, need, flags, method, mtime, mdate, crc, csize, usize,
         nlen, elen, clen) = struct.unpack("<HHHHHHIIIHHH", cd[p + 4:p + 34])
        name = cd[p + 46:p + 46 + nlen].decode("utf-8", "replace")
        extra = cd[p + 46 + nlen:p + 46 + nlen + elen]
        lho = struct.unpack("<I", cd[p + 42:p + 46])[0]
        members[name] = (method, csize, usize, lho, crc)
        p += 46 + nlen + elen + clen

    print("parsed %d members" % len(members), flush=True)

    if not WANTED:
        for name in sorted(members):
            print("  %-56s %10d" % (name, members[name][2]), flush=True)
        print("LISTONLY", flush=True)
        return

    wanted = [w for w in WANTED if w in members]
    missing = [w for w in WANTED if w not in members]
    if missing:
        print("MISSING: %s" % missing, flush=True)
    for w in wanted:
        print("  %-52s %10d bytes" % (w, members[w][2]), flush=True)

    os.makedirs(OUT_DIR, exist_ok=True)

    for name in wanted:
        method, csize, usize, lho, crc = members[name]
        # local header to learn the real data offset
        lh = fetch_range(real, lho, lho + 30)
        assert lh[:4] == b"PK\x03\x04", name
        lnlen, lelen = struct.unpack("<HH", lh[26:30])
        data_off = lho + 30 + lnlen + lelen
        blob = fetch_range(real, data_off, data_off + csize - 1)
        if method == 0:
            data = blob
        elif method == 8:
            data = zlib.decompressobj(-15).decompress(blob)
        else:
            raise RuntimeError("unsupported method %d for %s" % (method, name))
        assert len(data) == usize, (name, len(data), usize)
        assert (zlib.crc32(data) & 0xFFFFFFFF) == crc, name
        dest = os.path.join(OUT_DIR, os.path.basename(name))
        with open(dest, "wb") as f:
            f.write(data)
        print("WROTE %s (%d bytes)" % (dest, len(data)), flush=True)

    print("DONE", flush=True)


if __name__ == "__main__":
    import urllib.parse
    main()
