// Fetch specific members from the Godot export template .tpz (ZIP) over HTTP
// range requests — same approach as tools/fetch_export_template.py, in Node.
// Usage: node tools/fetch_export_template.mjs <out_dir> <member> [<member>...]
// No args: list members.
import https from "node:https";
import http from "node:http";
import fs from "node:fs";
import path from "node:path";
import zlib from "node:zlib";

const TPZ_URL =
  "https://github.com/godotengine/godot/releases/download/4.2.2-stable/" +
  "Godot_v4.2.2-stable_export_templates.tpz";
const OUT_DIR = process.argv[2];
const WANTED = process.argv.slice(3);

function get(url, headers = {}) {
  return new Promise((resolve, reject) => {
    const mod = url.startsWith("https") ? https : http;
    const req = mod.get(url, { headers: { "User-Agent": "curl/8", ...headers } }, (res) => {
      if (res.statusCode >= 301 && res.statusCode <= 308 && res.headers.location) {
        res.resume();
        resolve(get(new URL(res.headers.location, url).href, headers));
        return;
      }
      resolve(res);
    });
    req.on("error", reject);
  });
}

async function fetchRange(url, start, end) {
  const res = await get(url, { Range: `bytes=${start}-${end}` });
  if (res.statusCode !== 206 && res.statusCode !== 200) {
    throw new Error(`HTTP ${res.statusCode} for range ${start}-${end}`);
  }
  const chunks = [];
  for await (const c of res) chunks.push(c);
  return Buffer.concat(chunks);
}

async function main() {
  const head = await get(TPZ_URL);
  const total = parseInt(head.headers["content-length"] ?? "0", 10);
  // consume HEAD body if any, resolve redirects already followed by get()
  head.resume();
  if (!total) throw new Error("no content-length (redirect not followed?)");
  console.log(`resolved url, size=${total} (${(total / 1048576).toFixed(1)} MB)`);

  // 1) tail -> EOCD
  const tailLen = Math.min(66000, total);
  const tail = await fetchRange(TPZ_URL, total - tailLen, total - 1);
  const eocd = tail.lastIndexOf("PK\x05\x06");
  if (eocd < 0) throw new Error("EOCD not found");
  const cdSize = tail.readUInt32LE(eocd + 12);
  const cdOff = tail.readUInt32LE(eocd + 16);
  const entries = tail.readUInt16LE(eocd + 10);
  console.log(`EOCD: entries=${entries} cd_size=${cdSize} cd_off=${cdOff}`);

  // 2) central directory
  const cd = await fetchRange(TPZ_URL, cdOff, cdOff + cdSize - 1);
  console.log(`central dir fetched (${cd.length} bytes)`);

  // 3) parse
  const members = new Map();
  let p = 0;
  while (p + 46 <= cd.length) {
    if (cd.readUInt32LE(p) !== 0x02014b50) break;
    const method = cd.readUInt16LE(p + 10);
    const csize = cd.readUInt32LE(p + 20);
    const usize = cd.readUInt32LE(p + 24);
    const nlen = cd.readUInt16LE(p + 28);
    const elen = cd.readUInt16LE(p + 30);
    const clen = cd.readUInt16LE(p + 32);
    const lho = cd.readUInt32LE(p + 42);
    const name = cd.subarray(p + 46, p + 46 + nlen).toString("utf8");
    members.set(name, { method, csize, usize, lho });
    p += 46 + nlen + elen + clen;
  }
  console.log(`parsed ${members.size} members`);

  if (WANTED.length === 0) {
    for (const [name, m] of [...members.entries()].sort()) {
      console.log(`  ${name.padEnd(56)} ${String(m.usize).padStart(10)}`);
    }
    console.log("LISTONLY");
    return;
  }

  const missing = WANTED.filter((w) => !members.has(w));
  if (missing.length) console.log(`MISSING: ${missing.join(", ")}`);

  fs.mkdirSync(OUT_DIR, { recursive: true });

  for (const w of WANTED.filter((w) => members.has(w))) {
    const { method, csize, usize, lho } = members.get(w);
    const lh = await fetchRange(TPZ_URL, lho, lho + 30);
    if (lh.readUInt32LE(0) !== 0x04034b50) throw new Error(`bad local header: ${w}`);
    const lnlen = lh.readUInt16LE(26);
    const lelen = lh.readUInt16LE(28);
    const dataOff = lho + 30 + lnlen + lelen;
    const blob = await fetchRange(TPZ_URL, dataOff, dataOff + csize - 1);
    let data;
    if (method === 0) data = blob;
    else if (method === 8) data = zlib.inflateRawSync(blob);
    else throw new Error(`unsupported method ${method} for ${w}`);
    if (data.length !== usize) throw new Error(`size mismatch for ${w}`);
    const dest = path.join(OUT_DIR, path.basename(w));
    fs.writeFileSync(dest, data);
    console.log(`WROTE ${dest} (${data.length} bytes)`);
  }
  console.log("DONE");
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
