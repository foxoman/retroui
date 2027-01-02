// Retro Nim UI in a browser: the page's side of a program built with
// `retrokit web` (WebAssembly from Nim's C by clang alone -- no
// Emscripten). It gives the program's C library its files, clock, console
// and randomness (`RetroFS`, the `rl_*` imports), the toolkit's browser
// driver a canvas, the keyboard and mouse, text, the clipboard, sound,
// pages, videos and fetches (the `rw_*` imports), and runs the program's
// frames (`retro_frame`) when something happened or it asked for one.
//
// Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

"use strict";

(function (root) {

// (0.99.63: this script run on the browser's sound thread (an AudioWorklet), for the microphone: its samples a few
// hundred at a time, and nothing else of this. This script, for a page's security policy lets no other in)
if (typeof registerProcessor === "function") {
  registerProcessor("retro-mic", class extends AudioWorkletProcessor {
    constructor(o) { super(); this.ch = o.processorOptions.ch; this.b = null; this.n = 0; }
    process(inputs) {
      const i = inputs[0];
      if (!i || !i.length) return true;
      const k = i[0].length;
      if (!this.b) { this.b = new Float32Array(4 * k * this.ch); this.n = 0; }
      for (let f = 0; f < k; f++) for (let c = 0; c < this.ch; c++) this.b[this.n++] = (i[c] || i[0])[f];
      if (this.n >= this.b.length) { this.port.postMessage(this.b, [this.b.buffer]); this.b = null; }
      return true;
    }
  });
  return;
}

const textDecoder = new TextDecoder("utf-8");
const textEncoder = new TextEncoder();
// (a memory shared with threads cannot be decoded in place: copied first)
const decodeAt = (m, a, b) =>
  textDecoder.decode(typeof SharedArrayBuffer !== "undefined" && m.buffer instanceof SharedArrayBuffer
                     ? m.slice(a, b) : m.subarray(a, b));
// (iconv in the C library: a character set to UTF-8, the browser's
// TextDecoder knows them all; -1 when it did not fit, nothing written)
const charsets = new Map();
const charsetOk = (name) => {
  if (!charsets.has(name)) { try { charsets.set(name, new TextDecoder(name)); } catch (e) { charsets.set(name, null); } }
  return charsets.get(name);
};
const charsetDecode = (m, from, p, n, out, cap) => {
  const d = charsetOk(from);
  if (!d) return -1;
  const b = textEncoder.encode(d.decode(m.slice(p, p + n)));
  if (b.length > cap) return -1;
  m.set(b, out);
  return b.length;
};
// (0.99.59, retroui/timezones: when a zone's clocks changed and will, from 1970 to thirty years on, as the
// browser knows them -- "seconds offset summer name" lines, the first for what was before; "" for no such
// zone. Every 20 days looked at, a change then found to its quarter of an hour: about 30 ms a zone, once)
const zoneChanges = (name) => {
  let far, long, short;
  try {
    const f = (n) => new Intl.DateTimeFormat("en-US", { timeZone: name, timeZoneName: n });
    far = f("longOffset"); long = f("long"); short = f("short");
  } catch (e) { return ""; }
  const tail = (f, t) => { const s = f.format(t * 1000); return s.slice(s.indexOf(", ") + 2); };
  const at = (t) => tail(far, t) + "\t" + tail(short, t);
  // (American English writes most zones GMT+1: CET is British, IST Indian, AEDT Australian English's)
  const others = [];
  const named = (abbr, t) => {
    if (!/^(GMT|UTC)[+-]/.test(abbr)) return abbr;
    if (!others.length) for (const l of ["en-GB", "en-IN", "en-AU", "en-NZ", "en-ZA"])
      others.push(new Intl.DateTimeFormat(l, { timeZone: name, timeZoneName: "short" }));
    for (const f of others) {
      const p = f.formatToParts(t * 1000).find((x) => x.type === "timeZoneName");
      if (p && !/^(GMT|UTC)[+-]/.test(p.value)) return p.value;
    }
    return abbr;
  };
  const line = (from, t) => {
    const [off, plain] = at(t).split("\t"), m = /([+-])(\d+):?(\d*):?(\d*)/.exec(off), abbr = named(plain, t);
    const s = m ? (m[1] === "-" ? -1 : 1) * (m[2] * 3600 + (m[3] || 0) * 60 + +(m[4] || 0)) : 0;
    return from + " " + s + " " + (/Daylight|Summer/.test(tail(long, t)) ? 1 : 0) + " " + abbr.replace(/ /g, "_");
  };
  const step = 20 * 86400, end = Math.floor(Date.now() / 1000) + 30 * 366 * 86400;
  const out = [line("-", 0)];
  for (let t = 0, was = at(0); t < end; t += step) {
    const now = at(t + step);
    if (now === was) continue;
    let a = t / 900, b = (t + step) / 900;
    while (b - a > 1) { const m = Math.floor((a + b) / 2); if (at(m * 900) === was) a = m; else b = m; }
    out.push(line(b * 900, b * 900));
    // (two changes in the twenty days: the second looked for from the first)
    was = at(b * 900);
    if (was !== now) t = b * 900 - step; else was = now;
  }
  return out.join("\n");
};
const isWorker = typeof WorkerGlobalScope !== "undefined" && self instanceof WorkerGlobalScope;
// (this script's own address: a thread's worker runs it too)
const scriptUrl = isWorker ? self.location.href
  : typeof document !== "undefined" && document.currentScript ? document.currentScript.src : "retro.js";

// ---- errors (Linux's numbers, as the C library has them) ----
const E = { PERM: 1, NOENT: 2, IO: 5, BADF: 9, AGAIN: 11, NOMEM: 12, ACCES: 13, EXIST: 17,
            NOTDIR: 20, ISDIR: 21, INVAL: 22, MFILE: 24, NOSPC: 28, SPIPE: 29, ROFS: 30,
            NOSYS: 38, NOTEMPTY: 39 };
const S_IFDIR = 0o040000, S_IFREG = 0o100000;

// ---- a file system in the page ----------------------------------------------------------------
// Folders and files in memory; what is under the folders kept (`persist`,
// the app's data and home) is stored in IndexedDB a moment after it
// changes, and brought back before the program starts. /app holds the
// files the app came with (read only). A file the app writes in
// /downloads is handed to the user when it is done (the browser's "Save
// as", or a download): that is where a web app's "Save as" goes.
// A big file (8 MB or more: dropped on the page, picked, kept from an
// earlier visit) stays in the browser's own storage -- a Blob, on its disk
// -- and is read a piece at a time (4 MB pieces, the last eight kept): the
// page holds no copy of it until the app writes to it.

const BIG_FILE = 8 << 20, PIECE = 4 << 20, PIECES_KEPT = 8;

class RetroFS {
  constructor(name, persist) {
    this.name = name;
    this.persist = persist || ["/home", "/data", "/tmp/keep"];
    this.nodes = new Map();
    this.fds = new Map();
    this.nextFd = 3;
    this.nextIno = 1;
    this.dirty = new Set();
    this.saveTimer = 0;
    this.fresh = new Set();          // (files written in /downloads, to hand to the user)
    for (const d of ["/", "/home", "/home/web", "/data", "/tmp", "/app", "/downloads"]) this.mkdirp(d);
  }
  norm(p) {
    const parts = [];
    for (const s of p.split("/")) {
      if (!s || s === ".") continue;
      if (s === "..") parts.pop(); else parts.push(s);
    }
    return "/" + parts.join("/");
  }
  parent(p) { const i = p.lastIndexOf("/"); return i <= 0 ? "/" : p.slice(0, i); }
  mkdirp(p) {
    p = this.norm(p);
    if (this.nodes.has(p)) return;
    if (p !== "/") this.mkdirp(this.parent(p));
    this.nodes.set(p, { dir: true, mtime: Date.now(), ino: this.nextIno++ });
  }
  kept(p) { return this.persist.some(r => p === r || p.startsWith(r + "/")); }
  touch(p) {
    if (p.startsWith("/downloads/")) this.fresh.add(p);
    if (!this.kept(p) || !this.db) return;
    if (!this.askedPersist) {
      // (kept for good: the browser may otherwise clear a site's storage when space runs short)
      this.askedPersist = true;
      if (typeof navigator !== "undefined" && navigator.storage && navigator.storage.persist)
        navigator.storage.persisted().then((on) => { if (!on) navigator.storage.persist(); }).catch(() => {});
    }
    this.dirty.add(p);
    if (!this.saveTimer) this.saveTimer = setTimeout(() => this.save(), 400);
  }
  // a big file left where the browser keeps it (a File the user gave, a Blob from IndexedDB)
  addBlob(p, blob, mtime) {
    p = this.norm(p);
    this.mkdirp(this.parent(p));
    this.nodes.set(p, { dir: false, data: null, blob, size: blob.size, mtime: mtime || blob.lastModified || Date.now(),
                        ino: this.nextIno++, pieces: new Map() });
  }
  // a file the user gave: a big one left in the browser's storage, a small one read in
  async addGiven(p, f) {
    if (f.size >= BIG_FILE) this.addBlob(p, f);
    else this.addFile(p, new Uint8Array(await f.arrayBuffer()));
  }
  // bytes a..b of a big file's Blob: in a worker with FileReaderSync, on the page with a request
  // of the Blob's address for those bytes (it waits, as reading a file does)
  blobRange(n, a, b) {
    if (typeof FileReaderSync !== "undefined")
      return new Uint8Array(new FileReaderSync().readAsArrayBuffer(n.blob.slice(a, b)));
    if (!n.burl) n.burl = URL.createObjectURL(n.blob);
    try {
      const x = new XMLHttpRequest();
      x.open("GET", n.burl, false);
      x.overrideMimeType("text/plain; charset=x-user-defined");
      if (a > 0 || b < n.size) x.setRequestHeader("Range", "bytes=" + a + "-" + (b - 1));
      x.send();
      const t = x.responseText || "";
      // (a browser that sends it all: the part asked for taken from it)
      const off = t.length === n.size && b - a !== n.size ? a : 0;
      if (t.length < off + (b - a)) return null;
      const d = new Uint8Array(b - a);
      for (let i = 0; i < d.length; i++) d[i] = t.charCodeAt(off + i) & 255;
      return d;
    } catch (e) {
      return null;
    }
  }
  // (bytes a..b of a big file: its 4 MB pieces fetched as they are needed, the last eight kept)
  piece(n, a, b) {
    if (!n.pieces) n.pieces = new Map();
    const out = new Uint8Array(Math.max(0, b - a));
    let o = 0;
    for (let c = Math.floor(a / PIECE); c * PIECE < b; c++) {
      let d = n.pieces.get(c);
      if (d) n.pieces.delete(c);          // (kept as the latest)
      else {
        d = this.blobRange(n, c * PIECE, Math.min(n.size, (c + 1) * PIECE));
        if (!d) return null;
      }
      n.pieces.set(c, d);
      if (n.pieces.size > PIECES_KEPT) n.pieces.delete(n.pieces.keys().next().value);
      const s0 = Math.max(a, c * PIECE) - c * PIECE, e0 = Math.min(b, (c + 1) * PIECE) - c * PIECE;
      out.set(d.subarray(s0, e0), o);
      o += e0 - s0;
    }
    return out;
  }
  // a big file's bytes brought into the page (the app writes to it): an ordinary file from then on
  own(n) {
    if (!n.blob || n.data) return true;
    const d = this.blobRange(n, 0, n.size);
    if (!d) return false;
    n.data = d;
    if (n.burl) URL.revokeObjectURL(n.burl);
    n.blob = null; n.burl = null; n.pieces = null;
    return true;
  }
  // a file as a Blob (to give, share, show): a big one's own
  blobOf(n, type) {
    if (n.blob && !n.data) return type ? new Blob([n.blob], { type }) : n.blob;
    return new Blob([n.data.slice(0, n.size)], type ? { type } : undefined);
  }
  addFile(p, bytes, readOnly, url) {
    p = this.norm(p);
    this.mkdirp(this.parent(p));
    this.nodes.set(p, { dir: false, data: bytes, size: bytes.length, mtime: Date.now(),
                        ino: this.nextIno++, ro: !!readOnly, url: url || null });
  }
  // a file the app came with that is only fetched when it is first read
  // (a big one: videos, maps, models); `url` is where the page has it
  addLater(p, url, size) {
    p = this.norm(p);
    this.mkdirp(this.parent(p));
    this.nodes.set(p, { dir: false, data: null, size: size, mtime: Date.now(),
                        ino: this.nextIno++, ro: true, url: url, later: true });
  }
  load(n) {
    if (!n.later) return true;
    // (it waits, as reading a file does everywhere)
    try {
      const x = new XMLHttpRequest();
      x.open("GET", n.url, false);
      x.overrideMimeType("text/plain; charset=x-user-defined");
      x.send();
      if (x.status !== 200 && x.status !== 0) return false;
      const t = x.responseText || "";
      const d = new Uint8Array(t.length);
      for (let i = 0; i < t.length; i++) d[i] = t.charCodeAt(i) & 255;
      n.data = d;
      n.size = d.length;
      n.later = false;
      return true;
    } catch (e) {
      return false;
    }
  }
  // IndexedDB
  async open() {
    if (typeof indexedDB === "undefined") return;
    this.db = await new Promise((ok) => {
      const r = indexedDB.open("retro-fs-" + this.name, 1);
      r.onupgradeneeded = () => r.result.createObjectStore("nodes");
      r.onsuccess = () => ok(r.result);
      r.onerror = () => ok(null);
    });
    if (!this.db) return;
    const all = await new Promise((ok) => {
      const out = [];
      const tx = this.db.transaction("nodes", "readonly");
      const req = tx.objectStore("nodes").openCursor();
      req.onsuccess = () => {
        const c = req.result;
        if (c) { out.push([c.key, c.value]); c.continue(); } else ok(out);
      };
      req.onerror = () => ok(out);
    });
    all.sort((a, b) => a[0].length - b[0].length);
    for (const [p, v] of all) {
      if (v.dir) this.mkdirp(p);
      else if (v.blob) this.addBlob(p, v.blob, v.mtime);         // (a big one: left on the disk)
      else {
        this.mkdirp(this.parent(p));
        this.nodes.set(p, { dir: false, data: new Uint8Array(v.data), size: v.data.byteLength,
                            mtime: v.mtime, ino: this.nextIno++ });
      }
    }
    if (typeof addEventListener !== "undefined")
      addEventListener("pagehide", () => this.save());
  }
  save() {
    this.saveTimer = 0;
    if (!this.db || !this.dirty.size) return;
    const tx = this.db.transaction("nodes", "readwrite");
    const st = tx.objectStore("nodes");
    for (const p of this.dirty) {
      const n = this.nodes.get(p);
      if (!n) st.delete(p);
      else if (n.dir) st.put({ dir: true, mtime: n.mtime }, p);
      else if (n.blob && !n.data) st.put({ dir: false, mtime: n.mtime, blob: n.blob }, p);
      // (a big one as a Blob: the next visit leaves it on the disk until it is read)
      else if (n.size >= BIG_FILE) st.put({ dir: false, mtime: n.mtime, blob: new Blob([n.data.subarray(0, n.size)]) }, p);
      else st.put({ dir: false, mtime: n.mtime, data: n.data.slice(0, n.size).buffer }, p);
    }
    this.dirty.clear();
  }
  // what the C library asks
  open_(p, flags) {
    p = this.norm(p);
    const acc = flags & 3, creat = flags & 0o100, excl = flags & 0o200, trunc = flags & 0o1000;
    let n = this.nodes.get(p);
    if (n && creat && excl) return -E.EXIST;
    if (!n) {
      if (!creat) return -E.NOENT;
      const dir = this.nodes.get(this.parent(p));
      if (!dir || !dir.dir) return -E.NOENT;
      if (p.startsWith("/app/")) return -E.ROFS;
      n = { dir: false, data: new Uint8Array(0), size: 0, mtime: Date.now(), ino: this.nextIno++ };
      this.nodes.set(p, n);
      this.touch(p);
    }
    if (n.dir && acc !== 0) return -E.ISDIR;
    if (n.ro && acc !== 0) return -E.ROFS;
    if (!n.dir && !this.load(n)) return -E.IO;
    if (trunc && acc !== 0 && !n.dir && n.blob && !n.data) { n.data = new Uint8Array(0); n.blob = null; n.pieces = null; }
    if (acc !== 0 && !n.dir && !this.own(n)) return -E.IO;
    if (trunc && acc !== 0 && !n.dir) { n.size = 0; n.mtime = Date.now(); this.touch(p); }
    if (this.fds.size > 1000) return -E.MFILE;
    const fd = this.nextFd++;
    this.fds.set(fd, { p, n, pos: 0, flags });
    return fd;
  }
  // a whole file the page itself writes (a recording of the microphone)
  writeWhole(p, bytes) {
    p = this.norm(p);
    this.mkdirp(this.parent(p));
    const old = this.nodes.get(p);
    this.nodes.set(p, { dir: false, data: bytes, size: bytes.length, mtime: Date.now(),
                        ino: old ? old.ino : this.nextIno++ });
    this.touch(p);
  }
  ensure(n, size) {
    this.own(n);
    if (n.data.length >= size) return;
    const d = new Uint8Array(Math.max(size, n.data.length * 2, 256));
    d.set(n.data.subarray(0, n.size));
    n.data = d;
  }
}

// ---- the runtime ------------------------------------------------------------------------------

// (0.99.3) The browser draws WebGL 2 with a real GPU: its renderer's name asked of a small canvas
// of its own -- SwiftShader, llvmpipe, a "software" or "basic render" one is not (asked once)
let realGpuSeen = null;
function realGpu() {
  if (realGpuSeen !== null) return realGpuSeen;
  realGpuSeen = false;
  try {
    if (typeof document === "undefined") return false;
    const gl = document.createElement("canvas").getContext("webgl2");
    if (!gl) return false;
    const ext = gl.getExtension("WEBGL_debug_renderer_info");
    const name = String(ext ? gl.getParameter(ext.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER));
    realGpuSeen = !/swiftshader|llvmpipe|softpipe|software|basic render|microsoft basic/i.test(name);
    const lose = gl.getExtension("WEBGL_lose_context");
    if (lose) lose.loseContext();
  } catch (e) { realGpuSeen = false; }
  return realGpuSeen;
}

class Retro {
  constructor(opts) {
    this.opts = opts || {};
    this.fs = new RetroFS(this.opts.name || "app", this.opts.persist);
    this.env = Object.assign({
      HOME: "/home/web", USER: "web", LANG: (typeof navigator !== "undefined" &&
        navigator.language ? navigator.language.replace("-", "_") : "en_US") + ".UTF-8",
      XDG_DATA_HOME: "/data", XDG_CONFIG_HOME: "/data/config", XDG_CACHE_HOME: "/tmp/cache",
      TMPDIR: "/tmp", PATH: "/app"
    }, this.opts.env || {});
    // (?gpu=1: frames drawn with the GPU, whatever it is -- to try it)
    if (typeof location !== "undefined" && /[?&]gpu=1\b/.test(location.search) && !this.env.RETRO_GPU)
      this.env.RETRO_GPU = "1";
    // (0.99.6, ?gpudebug=1: what the GPU renderer tries, and why, on the console; ?testgpu=webgpu: a
    // kit's test draws its GPU frames with that backend -- tests/harness.nim)
    if (typeof location !== "undefined" && /[?&]gpudebug=1\b/.test(location.search)) this.env.RETRO_GPU_DEBUG = "1";
    const tg = typeof location !== "undefined" && /[?&]testgpu=(webgpu|gl)\b/.exec(location.search);
    if (tg) this.env.RETRO_TEST_GPU_API = tg[1];
    this.lineBuf = ["", "", ""];
    this.exited = null;
    this.driver = null;            // (the toolkit's browser driver, retro-web.js)
  }
  get mem() { return this.memory || this.instance.exports.memory; }
  u8() { return new Uint8Array(this.mem.buffer); }
  str(p) {
    const m = this.u8();
    let e = p;
    while (m[e]) e++;
    return decodeAt(m, p, e);
  }
  putStr(s, p, cap) {
    const b = textEncoder.encode(s);
    const n = Math.min(b.length, cap - 1);
    this.u8().set(b.subarray(0, n), p);
    this.u8()[p + n] = 0;
    return n;
  }
  console(fd, bytes) {
    const text = this.lineBuf[fd] + textDecoder.decode(bytes, { stream: false });
    const lines = text.split("\n");
    this.lineBuf[fd] = lines.pop();
    for (const l of lines) {
      if (fd === 2) {
        // (the last lines of stderr: shown when the program stops on an error)
        this.errLines = (this.errLines || []).concat([l]).slice(-30);
        this.lastError = this.errLines.join("\n");
      }
      if (this.opts.onOutput) this.opts.onOutput(fd, l);
      else if (fd === 2) console.warn(l); else console.log(l);
    }
  }
  flushConsole() {
    for (const fd of [1, 2]) if (this.lineBuf[fd]) { this.console(fd, new Uint8Array([10])); }
  }
  imports() {
    const rt = this, fs = this.fs;
    const statOut = (n, buf) => {
      const dv = new DataView(rt.mem.buffer);
      dv.setUint32(buf, n.dir ? S_IFDIR | 0o755 : S_IFREG | (n.ro ? 0o444 : 0o644), true);
      dv.setUint32(buf + 4, 1, true);
      dv.setFloat64(buf + 8, n.dir ? 4096 : n.size, true);
      dv.setFloat64(buf + 16, n.mtime, true);
      dv.setFloat64(buf + 24, n.ino, true);
      return 0;
    };
    const env = {
      // WebGPU for a thread (see `webgpuStart`): 1 a device is ready; its name; a product started
      rw_gpu_ready: () => webgpu.dev ? (webgpu.fallback ? 2 : 1) : 0,
      rw_gpu_info: (p, cap) => rt.putStr(webgpu.info, p, cap),
      rw_gpu_matmul: (a, b, c, m, k, n, flag) => {
        const g = webgpu;
        if (!g.dev || !g.pipe) return 0;
        const ba = m * k * 4, bb = k * n * 4, bc = m * n * 4;
        const lim = g.dev.limits.maxStorageBufferBindingSize;
        if (ba > lim || bb > lim || bc > lim || n > 65535 * 16 || m > 65535 * 16) return 0;
        (async () => {
          let ok = false;
          const made = [];
          try {
            const dev = g.dev, S = GPUBufferUsage;
            const buf = (size, usage) => { const x = dev.createBuffer({ size: Math.max(16, size), usage }); made.push(x); return x; };
            const A = buf(ba, S.STORAGE | S.COPY_DST), B = buf(bb, S.STORAGE | S.COPY_DST);
            const C = buf(bc, S.STORAGE | S.COPY_SRC), D = buf(16, S.UNIFORM | S.COPY_DST);
            const R = buf(bc, S.MAP_READ | S.COPY_DST);
            // (copies out of the shared memory: WebGPU takes no view of it)
            dev.queue.writeBuffer(A, 0, new Uint8Array(rt.mem.buffer, a, ba).slice());
            dev.queue.writeBuffer(B, 0, new Uint8Array(rt.mem.buffer, b, bb).slice());
            dev.queue.writeBuffer(D, 0, new Uint32Array([m, k, n, 0]));
            const bind = dev.createBindGroup({ layout: g.pipe.getBindGroupLayout(0), entries: [
              { binding: 0, resource: { buffer: A } }, { binding: 1, resource: { buffer: B } },
              { binding: 2, resource: { buffer: C } }, { binding: 3, resource: { buffer: D } }] });
            const enc = dev.createCommandEncoder();
            const pass = enc.beginComputePass();
            pass.setPipeline(g.pipe);
            pass.setBindGroup(0, bind);
            pass.dispatchWorkgroups(Math.ceil(n / 16), Math.ceil(m / 16));
            pass.end();
            enc.copyBufferToBuffer(C, 0, R, 0, bc);
            dev.queue.submit([enc.finish()]);
            await R.mapAsync(GPUMapMode.READ);
            new Uint8Array(rt.mem.buffer, c, bc).set(new Uint8Array(R.getMappedRange(0, bc)));
            R.unmap();
            ok = true;
          } catch (e) {
            console.warn("retro: WebGPU product", e);
          }
          for (const x of made) x.destroy();
          const w = new Int32Array(rt.mem.buffer);
          Atomics.store(w, flag >> 2, ok ? 1 : 2);
          Atomics.notify(w, flag >> 2);
        })();
        return 1;
      },
      rl_open: (p, flags, mode) => fs.open_(rt.str(p), flags),
      rl_close: (fd) => {
        const f = fs.fds.get(fd);
        if (!f) return -E.BADF;
        fs.fds.delete(fd);
        return 0;
      },
      rl_read: (fd, p, n) => {
        if (fd === 0) return 0;
        const f = fs.fds.get(fd);
        if (!f) return -E.BADF;
        if (f.n.dir) return -E.ISDIR;
        const k = Math.max(0, Math.min(n, f.n.size - f.pos));
        if (f.n.data) rt.u8().set(f.n.data.subarray(f.pos, f.pos + k), p);
        else if (k > 0) {
          // (a big file left in the browser's storage: the pieces it needs)
          const d = fs.piece(f.n, f.pos, f.pos + k);
          if (!d) return -E.IO;
          rt.u8().set(d, p);
        }
        f.pos += k;
        return k;
      },
      rl_write: (fd, p, n) => {
        const bytes = rt.u8().slice(p, p + n);
        if (fd === 1 || fd === 2) { rt.console(fd, bytes); return n; }
        const f = fs.fds.get(fd);
        if (!f) return -E.BADF;
        if ((f.flags & 3) === 0) return -E.BADF;
        if (f.flags & 0o2000) f.pos = f.n.size;
        fs.ensure(f.n, f.pos + n);
        f.n.data.set(bytes, f.pos);
        f.pos += n;
        if (f.pos > f.n.size) f.n.size = f.pos;
        f.n.mtime = Date.now();
        fs.touch(f.p);
        return n;
      },
      rl_seek: (fd, off, whence) => {
        const f = fs.fds.get(fd);
        if (!f) return -E.BADF;
        const at = whence === 0 ? off : whence === 1 ? f.pos + off : f.n.size + off;
        if (at < 0) return -E.INVAL;
        f.pos = at;
        return at;
      },
      rl_stat: (p, buf) => {
        const n = fs.nodes.get(fs.norm(rt.str(p)));
        return n ? statOut(n, buf) : -E.NOENT;
      },
      rl_fstat: (fd, buf) => {
        const f = fs.fds.get(fd);
        return f ? statOut(f.n, buf) : -E.BADF;
      },
      rl_mkdir: (p) => {
        const path = fs.norm(rt.str(p));
        if (fs.nodes.has(path)) return -E.EXIST;
        const par = fs.nodes.get(fs.parent(path));
        if (!par) return -E.NOENT;
        if (!par.dir) return -E.NOTDIR;
        fs.nodes.set(path, { dir: true, mtime: Date.now(), ino: fs.nextIno++ });
        fs.touch(path);
        return 0;
      },
      rl_rmdir: (p) => {
        const path = fs.norm(rt.str(p));
        const n = fs.nodes.get(path);
        if (!n) return -E.NOENT;
        if (!n.dir) return -E.NOTDIR;
        for (const k of fs.nodes.keys()) if (k.startsWith(path + "/")) return -E.NOTEMPTY;
        fs.nodes.delete(path);
        fs.touch(path);
        return 0;
      },
      rl_unlink: (p) => {
        const path = fs.norm(rt.str(p));
        const n = fs.nodes.get(path);
        if (!n) return -E.NOENT;
        if (n.dir) return -E.ISDIR;
        if (n.ro) return -E.ROFS;
        fs.nodes.delete(path);
        fs.touch(path);
        return 0;
      },
      rl_rename: (a, b) => {
        const pa = fs.norm(rt.str(a)), pb = fs.norm(rt.str(b));
        const n = fs.nodes.get(pa);
        if (!n) return -E.NOENT;
        if (!fs.nodes.get(fs.parent(pb))) return -E.NOENT;
        const moves = [[pa, n]];
        if (n.dir) for (const [k, v] of fs.nodes) if (k.startsWith(pa + "/")) moves.push([k, v]);
        for (const [k] of moves) { fs.nodes.delete(k); fs.touch(k); }
        for (const [k, v] of moves) {
          const nk = pb + k.slice(pa.length);
          fs.nodes.set(nk, v);
          fs.touch(nk);
        }
        for (const f of fs.fds.values()) if (f.p === pa) f.p = pb;
        return 0;
      },
      rl_truncate: (fd, size) => {
        const f = fs.fds.get(fd);
        if (!f) return -E.BADF;
        fs.ensure(f.n, size);
        if (size > f.n.size) f.n.data.fill(0, f.n.size, size);
        f.n.size = size;
        fs.touch(f.p);
        return 0;
      },
      rl_utime: (p, ms) => {
        const path = fs.norm(rt.str(p));
        const n = fs.nodes.get(path);
        if (!n) return -E.NOENT;
        n.mtime = ms;
        fs.touch(path);
        return 0;
      },
      rl_listdir: (p, buf, cap) => {
        const path = fs.norm(rt.str(p));
        const n = fs.nodes.get(path);
        if (!n) return -E.NOENT;
        if (!n.dir) return -E.NOTDIR;
        const pre = path === "/" ? "/" : path + "/";
        const parts = [];
        for (const [k, v] of fs.nodes) {
          if (k === path || !k.startsWith(pre)) continue;
          const rest = k.slice(pre.length);
          if (rest.includes("/")) continue;
          const name = textEncoder.encode(rest);
          const e = new Uint8Array(name.length + 2);
          e[0] = v.dir ? 4 : 8;
          e.set(name, 1);
          parts.push(e);
        }
        const total = parts.reduce((a, e) => a + e.length, 0);
        if (total > cap) return total;
        const m = rt.u8();
        let at = buf;
        for (const e of parts) { m.set(e, at); at += e.length; }
        return total;
      },
      rl_now: (clock) => clock === 0 ? Date.now() : performance.now(),
      rl_charset: (name) => charsetOk(rt.str(name)) ? 1 : 0,
      rl_decode: (from, p, n, out, cap) => charsetDecode(rt.u8(), rt.str(from), p, n, out, cap),
      rl_tzoffset: (ms) => new Date(ms).getTimezoneOffset(),
      rl_random: (p, n) => {
        const b = new Uint8Array(n);
        for (let i = 0; i < n; i += 65536) crypto.getRandomValues(b.subarray(i, Math.min(n, i + 65536)));
        rt.u8().set(b, p);
      },
      rl_exit: (code) => {
        rt.flushConsole();
        rt.exited = code;
        throw new RetroExit(code);
      },
      rl_abort: (why) => {
        rt.flushConsole();
        const msg = rt.str(why);
        rt.exited = 134;
        throw new Error("The program stopped: " + msg);
      },
      rl_env: (buf, cap) => {
        const parts = Object.entries(rt.env).map(([k, v]) => textEncoder.encode(k + "=" + v + "\0"));
        const total = parts.reduce((a, e) => a + e.length, 0);
        if (buf && total <= cap) {
          const m = rt.u8();
          let at = buf;
          for (const e of parts) { m.set(e, at); at += e.length; }
        }
        return total;
      },
    };
    for (const f of ["sin", "cos", "tan", "asin", "acos", "atan", "sinh", "cosh", "tanh", "asinh",
                     "acosh", "atanh", "exp", "expm1", "log", "log2", "log10", "log1p", "cbrt",
                     "atan2", "pow", "hypot"])
      env["m_" + f] = Math[f];
    env.m_fmod = (x, y) => x % y;
    // threads (a build with them): workers started, their calls served
    env.rl_cpus = () => (typeof navigator !== "undefined" && navigator.hardwareConcurrency) || 1;
    env.rl_thread_spawn = (t, top, tls) => rt.threads ? rt.threads.spawn(t, top, tls) : -1;
    env.rl_thread_exit = () => { throw new Error("the page's own thread cannot end as a thread"); };
    env.rl_thread_serve = () => { if (rt.threads) rt.threads.serve(); };
    if (this.driver) Object.assign(env, this.driver.imports(this));
    if (this.opts.imports) Object.assign(env, this.opts.imports);
    if (this.memory) env.memory = this.memory;
    return { env };
  }
  async start(wasm, threads) {
    await (this.fsOpening || this.fs.open());
    if (threads) {
      // one memory for the page and its workers, made at its largest (by the loader, which
      // knows then it could be had)
      const [initial, maximum] = threads.memory || [512, 16384];
      this.memory = threads.made || new WebAssembly.Memory({ initial, maximum, shared: true });
    }
    const imports = this.imports();
    let module;
    if (wasm instanceof WebAssembly.Module) module = wasm;
    else if (typeof Response !== "undefined" && wasm instanceof Response)
      module = await WebAssembly.compileStreaming(wasm);
    else module = await WebAssembly.compile(wasm);
    this.module = module;
    this.instance = await WebAssembly.instantiate(module, imports);
    const ex = this.instance.exports;
    if (threads) {
      // (the workers after the page's instance: it set up the memory)
      this.threads = new RetroThreads(this, threads.workers > 0 ? threads.workers
        : Math.max(2, Math.min(8, env_cpus())));
      await this.threads.start(module, imports.env);
    }
    // (0.99.6: WebGPU's device asked for before the app starts, where the GPU renderer draws)
    if (this.driver && this.driver.prepareGpu) await this.driver.prepareGpu(this);
    try {
      if (ex._initialize) ex._initialize();
      if (ex.NimMain) ex.NimMain();
      else if (ex.main) ex.main(0, 0);
    } catch (e) {
      if (!(e instanceof RetroExit)) throw e;
    }
    this.flushConsole();
    // (0.99.48: the kit's font the first frame draws in, still on its way: waited for here, not read by
    // that frame with the page held. None for an app with a font of its own)
    if (this.driver && this.exited === null && ex.retro_faces_first) await kitFaces(this, ex.retro_faces_first());
    // (a program without windows has no frames: it ran in NimMain)
    if (this.driver && this.exited === null && ex.retro_frame) this.driver.run(this);
    return this;
  }
}

// ---- the toolkit's browser driver: a canvas, input, text, sound, pages ----------------------------

const CURSORS = ["default", "default", "text", "wait", "crosshair", "pointer", "ns-resize",
                 "ew-resize", "nwse-resize", "nesw-resize", "move"];
const EV = { move: 1, down: 2, up: 3, wheel: 4, keyDown: 5, keyUp: 6, text: 7, resize: 8,
             focus: 9, blur: 10, hide: 11, show: 12, compose: 13, leave: 14, close: 15, drop: 16,
             full: 17, gesture: 18 };

class RetroWeb {
  constructor(root) {
    this.root = root;                 // the element the app fills
    this.events = [];
    this.lastText = "";
    this.pending = false;
    this.timer = 0;
    this.fonts = [null];
    this.images = new Map();
    this.pages = new Map();
    this.clip = "";
    this.wheelAcc = [0, 0];
    this.wantText = 0;           // (0.99.43: the keyboard the app wants: 0 none, its kind | Enter's << 4)
    this.touchSeen = false;      // (0.99.43: a finger came down on the canvas)
    this.stopped = false;
    // (0.99.48: the words over the canvas)
    this.words = [];
    this.wordsText = "";
    this.wordsDue = false;
    this.wordsAt = 0;            // (when they were laid last)
    this.wordsTimer = 0;
    this.sel = null;             // (the words chosen: { a, b }, each a word and a place in it)
    this.choosing = false;
    this.faces = new Map();      // (the program's fonts given to the page: number -> ready)
    this.fieldOpen = false;      // (the browser's menu is a text box's: the hidden box is under it)
  }
  touchy() {
    // (a touch screen: a finger's drag scrolls, a long press is a right click, the keyboard comes up for a
    // text box -- as on a phone. 0.99.43: or a finger came down -- a tablet's browser asking for desktop
    // sites says it has no touch points and a fine pointer: no scroll, no keyboard there)
    return this.touchSeen || (navigator.maxTouchPoints || 0) > 0 ||
           (typeof matchMedia === "function" && matchMedia("(pointer: coarse)").matches);
  }
  keysFor(code, force) {
    // (0.99.43) The keyboard of a touch screen: up while a text box of the app has the keys -- its
    // kind, its Enter key --, down when none has; the hidden box focused anew for it to show (inside
    // the tap's activation, as Chromium wants). Before, the box was focused at each press, which a
    // finger's press may not do: no keyboard came. A desktop's box keeps the keys as it was.
    if (code === this.wantText && !force) return;
    this.wantText = code;
    const t = this.input;
    if (!t || !this.touchy()) return;
    const kinds = ["none", "text", "numeric", "decimal", "tel", "email", "url", "text"];
    const enters = ["", "next", "done", "search", "go", "send"];
    t.inputMode = kinds[code & 15] || "text";
    t.enterKeyHint = enters[(code >> 4) & 15] || "";
    if (document.activeElement === t) t.blur();
    t.focus({ preventScroll: true });
  }
  dpr() { return (typeof devicePixelRatio === "number" && devicePixelRatio > 0) ? devicePixelRatio : 1; }
  push(e) {
    this.askedAt = performance.now();
    this.events.push(e);
    this.schedule();
    if (this.wantFull && (e.kind === EV.up || e.kind === EV.keyDown)) this.fullScreen(true);
  }
  // (0.99.53) The whole screen for the app's part of the page, and back (`fullScreenWindow`). A browser gives it
  // to a press alone: asked for outside one, it is taken with the next. "0": there is none here.
  fullScreen(on) {
    const root = this.root, ask = root.requestFullscreen || root.webkitRequestFullscreen;
    const isOn = () => (document.fullscreenElement || document.webkitFullscreenElement) === root;
    const told = () => this.push({ kind: EV.full, x: isOn() ? 1 : 0 });
    if (!this.fullHeard) {
      this.fullHeard = true;
      for (const n of ["fullscreenchange", "webkitfullscreenchange"]) document.addEventListener(n, told);
    }
    this.wantFull = false;
    if (!on) {
      if (isOn()) Promise.resolve((document.exitFullscreen || document.webkitExitFullscreen).call(document)).catch(() => {});
      return "1";
    }
    if (!ask || document.fullscreenEnabled === false) return "0";
    if (isOn()) return "1";
    const act = navigator.userActivation;
    if (act && !act.isActive) { this.wantFull = true; return "1"; }
    Promise.resolve(ask.call(root, { navigationUI: "hide" })).catch(told);
    return "1";
  }
  mods(e) {
    let m = 0;
    if (e.shiftKey) m |= 1;
    // (Cmd on a Mac is the app's Ctrl, as on the native macOS driver)
    const mac = typeof navigator !== "undefined" && /Mac|iPhone|iPad/.test(navigator.platform || "");
    if (mac ? e.metaKey : e.ctrlKey) m |= 2;
    if (e.altKey) m |= 4;
    if (mac ? e.ctrlKey : e.metaKey) m |= 8;
    return m;
  }
  at(e) {
    const r = this.canvas.getBoundingClientRect();
    const k = this.dpr();
    return [Math.floor((e.clientX - r.left) * k), Math.floor((e.clientY - r.top) * k)];
  }
  open(flags) {
    const root = this.root;
    // (0.99.30: the program's RETRO_LOW_LATENCY=1 -- `setLowLatency` -- or the page's: a canvas
    // drawn past the page's compositor, `desynchronized`, where the browser has it)
    this.lowLat = ((flags | 0) & 1) !== 0 || (this.rt.env || {}).RETRO_LOW_LATENCY === "1";
    if (getComputedStyle(root).position === "static") root.style.position = "relative";
    const c = this.canvas = document.createElement("canvas");
    c.style.cssText = "position:absolute;left:0;top:0;width:100%;height:100%;touch-action:none;outline:none";
    c.tabIndex = -1;
    root.appendChild(c);
    // (0.99.48) a page that acts as a page: a layer over the canvas takes the pointer and holds the
    // program's words as text (`layWords`) -- chosen and copied, found, their links links --;
    // `Retro.boot({ page: false })` or `?page=0`: the canvas alone, as before
    const ex = this.rt.instance && this.rt.instance.exports;
    const asPage = this.rt.opts.page !== false && !!(ex && ex.retro_page) &&
                   !/[?&]page=0\b/.test(typeof location !== "undefined" ? location.search : "");
    const s = this.surface = asPage ? document.createElement("div") : c;
    if (asPage) {
      s.className = "retro-words notranslate";
      s.setAttribute("translate", "no");
      s.setAttribute("aria-hidden", "true");         // (a screen reader has the controls: accessTree)
      s.style.cssText = "position:absolute;left:0;top:0;width:100%;height:100%;overflow:hidden;outline:none;" +
                        "touch-action:none;color:transparent;-webkit-user-select:none;user-select:none;" +
                        "-webkit-tap-highlight-color:transparent;white-space:pre";
      root.appendChild(s);
      ex.retro_page(1);
    }
    // (0.99.1) the frame put by a worker of its own: the canvas an OffscreenCanvas there, its
    // WebGL 2 reading the program's memory -- shared, a build with threads -- the page's own thread
    // only asking. Not with the GPU renderer, which draws on the page's thread. (0.99.2) Where it
    // can be, always: `Retro.boot({ offscreen: false })` or `?offscreen=0` keeps it on the page.
    const env = this.rt.env || {};
    const search = typeof location !== "undefined" ? location.search : "";
    // (0.99.3: the GPU renderer first wherever the browser has a real GPU -- a software one,
    // SwiftShader or llvmpipe, keeps the CPU's frames; `Retro.boot({ gpu: false })`, `?gpu=0` or
    // RETRO_GPU=cpu the CPU's always, `?gpu=1` the GPU whatever it is)
    const gpuOff = this.rt.opts.gpu === false || env.RETRO_GPU === "cpu" || env.RETRO_GPU === "0" ||
                   /[?&]gpu=0\b/.test(search);
    const gpuWanted = this.gpuWanted = !gpuOff && (this.rt.opts.gpu === true || env.RETRO_GPU === "1" ||
                      env.RETRO_GPU === "gpu" || realGpu());
    const offAsked = this.rt.opts.offscreen !== false && !/[?&]offscreen=0/.test(search);
    // (0.99.2) the frame put through WebGPU, on the page's thread: `Retro.boot({ webgpu: true })`,
    // `?webgpu=1` (WebGL 2 where it has no adapter)
    const gpuAsked = (this.rt.opts.webgpu === true || /[?&]webgpu=1/.test(search)) && !gpuWanted &&
                     typeof navigator !== "undefined" && !!navigator.gpu;
    if (gpuAsked) this.startGpuPresent(c);
    if (offAsked && !gpuAsked && !gpuWanted && this.rt.opts.gl !== false && typeof c.transferControlToOffscreen === "function" &&
        this.rt.memory && typeof SharedArrayBuffer !== "undefined" && this.rt.memory.buffer instanceof SharedArrayBuffer) {
      try {
        const off = c.transferControlToOffscreen();
        const pw = new Worker(scriptUrl, { name: "retro-present" });
        pw.postMessage({ retroPresent: true, canvas: off, memory: this.rt.memory, lowLat: this.lowLat }, [off]);
        this.presenter = pw;
        this.cw = this.ch = 0;
      } catch (e) { this.presenter = null; }
    }
    // the frame through WebGL 2 (the changed rows uploaded straight from
    // the program's memory, no copy in script); a 2D canvas where there is
    // none (or `Retro.boot({ gl: false })`). (0.99.6) With a WebGPU device the canvas is left free
    // until the renderer's first frame: WebGPU's then, else WebGL 2's (`ensureCanvas`).
    if (!(gpuWanted && this.wg && this.wg.dev)) this.ensureCanvas();
    c.addEventListener("webglcontextlost", (e) => {
      e.preventDefault();
      this.glLost = true;
      if (this.gu) { this.gu.epoch++; this.gu.objs = [null]; this.gu.free = []; this.gu.unpack = 4; }
    });
    c.addEventListener("webglcontextrestored", () => {
      this.glLost = false;
      this.gl = this.startGl(c);
      this.push({ kind: EV.resize, full: true });   // (everything drawn again)
    });
    // a text box out of sight: where the keyboard types (dead keys, input methods, phones' keyboards)
    const t = this.input = document.createElement("textarea");
    t.setAttribute("autocapitalize", "off");
    t.setAttribute("autocomplete", "off");
    t.setAttribute("autocorrect", "off");
    t.setAttribute("spellcheck", "false");
    t.setAttribute("aria-hidden", "true");
    t.style.cssText = "position:absolute;left:0;top:0;width:2px;height:20px;opacity:0;padding:0;border:0;" +
                      "resize:none;overflow:hidden;font-size:16px;z-index:-1";
    root.appendChild(t);
    this.size();
    this.listen();
    setTimeout(() => t.focus({ preventScroll: true }), 0);
  }
  ensureCanvas() {
    // (the canvas's context for the CPU's frames or the WebGL 2 renderer, made the first time it is
    // needed -- the WebGPU backend's device draws on it where it took it)
    const c = this.canvas;
    if (!c || this.presenter || this.gp || this.gl || this.ctx2d) return;
    if (this.wgCanvas) {
      const w = this.wg;
      this.gp = { ready: !!w.dev, dev: w.dev, ctx: w.ctx, tex: null, w: 0, h: 0 };
      return;
    }
    if (this.rt.opts.gl !== false) this.gl = this.startGl(c);
    if (!this.gl) this.ctx2d = c.getContext("2d", { alpha: false, desynchronized: !!this.lowLat });
  }
  async prepareGpu(rt) {
    // (0.99.6) WebGPU's device, before the app starts: where the GPU renderer will draw (a real GPU,
    // `?gpu=1`), not `Retro.boot({ webgpu: false })` or `?webgpu=0`
    const env = rt.env || {};
    const search = typeof location !== "undefined" ? location.search : "";
    const opts = rt.opts || {};
    const gpuOff = opts.gpu === false || env.RETRO_GPU === "cpu" || env.RETRO_GPU === "0" || /[?&]gpu=0\b/.test(search);
    const forced = opts.gpu === true || env.RETRO_GPU === "1" || env.RETRO_GPU === "gpu" || /[?&]gpu=1\b/.test(search);
    const wgOff = opts.webgpu === false || /[?&]webgpu=0\b/.test(search) || env.RETRO_GPU_API === "gl";
    if (gpuOff || wgOff || (!forced && !realGpu())) return;
    this.wg = new RetroWg(this);
    await this.wg.prepare();
  }
  startGl(c) {
    let gl;
    try { gl = c.getContext("webgl2", { alpha: false, antialias: false, depth: false, stencil: false,
                                         preserveDrawingBuffer: true, premultipliedAlpha: false,
                                         desynchronized: !!this.lowLat }); }
    catch (e) { gl = null; }
    if (!gl) return null;
    const sh = (kind, src) => {
      const o = gl.createShader(kind);
      gl.shaderSource(o, src);
      gl.compileShader(o);
      return gl.getShaderParameter(o, gl.COMPILE_STATUS) ? o : null;
    };
    const vs = sh(gl.VERTEX_SHADER, `#version 300 es
in vec2 p; out vec2 uv;
void main() { uv = vec2(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5); gl_Position = vec4(p, 0.0, 1.0); }`);
    // (the program's pixels are 0x..RRGGBB: bytes B, G, R, x -- swapped here)
    const fs = sh(gl.FRAGMENT_SHADER, `#version 300 es
precision mediump float; uniform sampler2D t; in vec2 uv; out vec4 o;
void main() { vec4 c = texture(t, uv); o = vec4(c.b, c.g, c.r, 1.0); }`);
    if (!vs || !fs) return null;
    const prog = gl.createProgram();
    gl.attachShader(prog, vs);
    gl.attachShader(prog, fs);
    gl.linkProgram(prog);
    if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) return null;
    gl.useProgram(prog);
    const buf = gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER, buf);
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]), gl.STATIC_DRAW);
    const at = gl.getAttribLocation(prog, "p");
    gl.enableVertexAttribArray(at);
    gl.vertexAttribPointer(at, 2, gl.FLOAT, false, 0, 0);
    this.glProg = prog;
    this.glBuf = buf;
    this.glAt = at;
    this.tex = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, this.tex);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    this.texW = this.texH = 0;
    return gl;
  }
  startGpuPresent(c) {
    // (0.99.2) WebGPU's device, asked for once: until it comes the frames go nowhere, then all of
    // the frame is drawn again; with none, WebGL 2 (or a 2D canvas) as without it
    const g = this.gp = { ready: false, dev: null, ctx: null, tex: null, w: 0, h: 0 };
    const fallBack = () => {
      if (this.gp !== g) return;
      this.gp = null;
      if (this.rt.opts.gl !== false) this.gl = this.startGl(c);
      if (!this.gl) this.ctx2d = c.getContext("2d", { alpha: false, desynchronized: !!this.lowLat });
      this.push({ kind: EV.resize, full: true });
    };
    navigator.gpu.requestAdapter().then((a) => (a ? a.requestDevice() : null)).then((dev) => {
      if (!dev) { fallBack(); return; }
      const ctx = c.getContext("webgpu");
      // (the program's pixels are bytes B, G, R, x: bgra8unorm as they are; the canvas opaque)
      ctx.configure({ device: dev, format: "bgra8unorm", alphaMode: "opaque",
                      usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.COPY_DST });
      g.dev = dev;
      g.ctx = ctx;
      g.ready = true;
      dev.lost.then(() => { g.ready = false; });
      this.push({ kind: EV.resize, full: true });
    }).catch(fallBack);
  }
  presentGpu(px, stride, x, y, w, h, fullW, fullH) {
    // (the changed rows written into the frame's texture straight from the program's memory, the
    // texture copied into the canvas's)
    const g = this.gp;
    if (!g.ready) return;
    if (!g.tex || g.w !== fullW || g.h !== fullH) {
      if (g.tex) g.tex.destroy();
      g.tex = g.dev.createTexture({ size: [fullW, fullH], format: "bgra8unorm",
                                    usage: GPUTextureUsage.COPY_DST | GPUTextureUsage.COPY_SRC });
      g.w = fullW;
      g.h = fullH;
      x = 0; y = 0; w = fullW; h = fullH;               // (all of it, the first time)
    }
    g.dev.queue.writeTexture({ texture: g.tex, origin: [x, y] },
                             new Uint8Array(this.rt.mem.buffer, px + (y * stride + x) * 4, ((h - 1) * stride + w) * 4),
                             { bytesPerRow: stride * 4 }, [w, h]);
    const enc = g.dev.createCommandEncoder();
    enc.copyTextureToTexture({ texture: g.tex }, { texture: g.ctx.getCurrentTexture() }, [fullW, fullH]);
    g.dev.queue.submit([enc.finish()]);
  }
  presentGl(px, stride, x, y, w, h, fullW, fullH) {
    const gl = this.gl;
    if (this.glLost || gl.isContextLost()) return;
    if (this.guUsed) {
      // (the GPU renderer drew on this context: what this needs put back)
      this.guUsed = false;
      gl.bindFramebuffer(gl.FRAMEBUFFER, null);
      gl.disable(gl.BLEND);
      gl.disable(gl.SCISSOR_TEST);
      gl.colorMask(true, true, true, true);
      gl.useProgram(this.glProg);
      gl.bindBuffer(gl.ARRAY_BUFFER, this.glBuf);
      for (let k = 0; k < 8; k++) gl.disableVertexAttribArray(k);
      gl.enableVertexAttribArray(this.glAt);
      gl.vertexAttribPointer(this.glAt, 2, gl.FLOAT, false, 0, 0);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, this.tex);
      gl.pixelStorei(gl.UNPACK_ALIGNMENT, 4);
      this.texW = this.texH = 0;
    }
    if (this.texW !== fullW || this.texH !== fullH) {
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, fullW, fullH, 0, gl.RGBA, gl.UNSIGNED_BYTE, null);
      this.texW = fullW;
      this.texH = fullH;
      x = 0; y = 0; w = fullW; h = fullH;               // (all of it, the first time)
    }
    gl.pixelStorei(gl.UNPACK_ROW_LENGTH, stride);
    gl.pixelStorei(gl.UNPACK_SKIP_PIXELS, x);
    gl.pixelStorei(gl.UNPACK_SKIP_ROWS, y);
    gl.texSubImage2D(gl.TEXTURE_2D, 0, x, y, w, h, gl.RGBA, gl.UNSIGNED_BYTE,
                     new Uint8Array(this.rt.mem.buffer, px, stride * (y + h) * 4));
    gl.viewport(0, 0, fullW, fullH);
    gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
  }
  size() {
    const r = this.root.getBoundingClientRect();
    const k = this.dpr();
    const w = Math.max(1, Math.round(r.width * k)), h = Math.max(1, Math.round(r.height * k));
    if (this.presenter) {
      // (the canvas is the worker's: sized there)
      if (this.cw !== w || this.ch !== h) {
        this.cw = w;
        this.ch = h;
        this.presenter.postMessage({ size: [w, h] });
      }
    } else if (this.canvas.width !== w || this.canvas.height !== h) {
      this.canvas.width = w;
      this.canvas.height = h;
      this.img = null;
    }
    this.w = w;
    this.h = h;
    this.scale = Math.round(k * 100);
  }
  listen() {
    const c = this.surface, t = this.input, page = c !== this.canvas;
    // (0.99.63) two fingers on the glass are a gesture, as Android's: the first one's press let go of far away, so
    // nothing is clicked; then their middle, how far apart and where each is; after it the finger left is no press
    // until all are up
    const fingers = new Map();             // (each finger down: its place)
    let two = null, rest = false;
    const gesture = (phase) => {
      const [a, b] = two.ids.map((id) => fingers.get(id));
      const mx = (a[0] + b[0]) / 2, my = (a[1] + b[1]) / 2, far = Math.max(1, Math.hypot(a[0] - b[0], a[1] - b[1]));
      const e = { kind: EV.gesture, x: Math.round(mx), y: Math.round(my), button: phase, pressure: 1, dx: 0, dy: 0 };
      e.clicks = Math.round(a[0]) - e.x;
      e.flags = Math.round(a[1]) - e.y;
      if (phase === 1) {
        e.pressure = far / two.far;
        e.dx = mx - two.x;
        e.dy = my - two.y;
        // (moves not read yet become one: their changes multiplied and added)
        const l = this.events[this.events.length - 1];
        if (l && l.kind === EV.gesture && l.button === 1) {
          e.pressure *= l.pressure;
          e.dx += l.dx;
          e.dy += l.dy;
          this.events.pop();
        }
      }
      two.x = mx;
      two.y = my;
      two.far = far;
      this.push(e);
    };
    // (true: the gesture's, not a press or a move of the page's)
    const gestured = (kind, e) => {
      if (e.pointerType !== "touch") return false;
      if (kind === EV.move && !fingers.has(e.pointerId)) return false;
      const was = fingers.size;
      if (kind === EV.up) {
        if (two && two.ids.includes(e.pointerId)) {
          gesture(2);
          two = null;
          rest = true;
        }
        fingers.delete(e.pointerId);
        const mine = rest || !!two;
        if (!fingers.size) rest = false;
        return mine;
      }
      fingers.set(e.pointerId, this.at(e));
      if (kind === EV.down) {
        if (!was) { rest = false; return false; }
        if (two || rest) return true;
        const first = fingers.keys().next().value;
        this.unchoose();
        this.push({ kind: EV.move, x: -100000, y: -100000, mods: 0, flags: 0 });
        this.push({ kind: EV.up, x: -100000, y: -100000, button: 0, mods: 0, flags: 0 });
        two = { ids: [first, e.pointerId], x: 0, y: 0, far: 1 };
        try { c.setPointerCapture(e.pointerId); } catch (x) {}
        gesture(0);
        return true;
      }
      if (two && two.ids.includes(e.pointerId)) gesture(1);
      return !!two || rest;
    };
    // (Safari tells of two fingers on a touch pad -- how far they spread and turned, against their beginning --: two
    // made round the pointer that do the same. On an iPhone's glass it tells of them too: those are counted above)
    const padded = (phase) => (e) => {
      if (phase === 0 ? fingers.size || two : !two || two.ids[0] !== -1) return;
      e.preventDefault();
      const [x, y] = phase === 0 ? this.at(e) : [two.x, two.y];
      const a = phase === 0 ? 0 : (e.rotation || 0) * Math.PI / 180, far = phase === 0 ? 100 : 100 * (e.scale || 1);
      fingers.set(-1, [x - Math.cos(a) * far, y - Math.sin(a) * far]);
      fingers.set(-2, [x + Math.cos(a) * far, y + Math.sin(a) * far]);
      if (phase === 0) two = { ids: [-1, -2], x, y, far: 200 };
      gesture(phase);
      if (phase === 2) { fingers.delete(-1); fingers.delete(-2); two = null; }
    };
    ["gesturestart", "gesturechange", "gestureend"].forEach((n, i) => c.addEventListener(n, padded(i), { passive: false }));
    const pointer = (kind) => (e) => {
      if (gestured(kind, e)) { if (kind !== EV.move) e.preventDefault(); return; }
      const [x, y] = this.at(e);
      // (0.99.54: a pen's eraser end, 4, and the button on its side, 8; how it leans in dx and dy)
      const pen = e.pointerType === "pen";
      const flags = (e.pointerType === "touch" ? 0 : 1) | (pen ? 2 | (e.buttons & 32 ? 4 : 0) | (e.buttons & 2 ? 8 : 0) : 0);
      const button = kind === EV.move ? 0 : [0, 1, 2, 3, 4][e.button] || 0;
      if (kind === EV.down) {
        this.lastPointer = e.pointerType;
        this.fieldEnd();
        // (the middle button on a link: the browser's, a new tab)
        if (page && button === 1 && e.target.closest && e.target.closest("a")) return;
        // (not the right button's: the browser's menu is for what is under it, a link's a link's)
        if (!page || button !== 2) c.setPointerCapture(e.pointerId);
        if (e.pointerType === "touch" && !this.touchSeen) {
          // (0.99.43: the first finger on a page that said it had no touch screen: the app told before
          // the press -- its drags scroll from this one on, its text boxes bring up the keyboard)
          const was = this.touchy();
          this.touchSeen = true;
          if (!was) {
            this.push({ kind: EV.resize });
            this.keysFor(this.wantText, true);
          }
        }
        // (what a hardware keyboard types goes to the hidden box: a touch screen shows no keyboard of
        // its own for it while no text box has the keys -- inputmode none)
        if (e.pointerType === "touch" && this.wantText === 0) t.inputMode = "none";
        // (0.99.50: a word still being composed is settled before the press, as in the browser's own
        // boxes: a button pressed had the text without its last word)
        if (this.composes) t.blur();
        t.focus({ preventScroll: true });
        this.resumeAudio();
        if (page) {
          if (button === 0) this.chooseFrom(e);
          c.style.opacity = "";
        }
      }
      if (page && this.choosing) {
        if (kind === EV.move) this.chooseTo(e);
        else if (kind === EV.up) this.chooseEnd();
      }
      // (0.99.30: with the browser's time of it -- performance.now()'s, the program's clock --: the
      // kit's own finger prediction runs on the page too)
      this.push({ kind, x, y, button, mods: this.mods(e), flags, pressure: e.pressure || 0, t: e.timeStamp || 0,
                  dx: pen ? e.tiltX || 0 : 0, dy: pen ? e.tiltY || 0 : 0 });
      // (a right click: taken by the program at once, so it is known whether it has a menu there
      // before the browser asks whether to show its own)
      if (page && kind === EV.down && button === 2) {
        this.runNow();
        if (this.ask(3) === 2) this.fieldMenu(e);
      }
      if (kind !== EV.move && !(page && e.pointerType === "touch")) e.preventDefault();
      if (page && kind === EV.move && !e.buttons && this.wordsDue && performance.now() - this.wordsAt > 150) this.layWords();
    };
    c.addEventListener("pointerdown", pointer(EV.down));
    c.addEventListener("pointerup", pointer(EV.up));
    c.addEventListener("pointercancel", pointer(EV.up));
    c.addEventListener("pointermove", (e) => {
      // (the newest sample the browser kept, its place and time: the driver joins a frame's moves
      // into one anyway -- input.Event's `moveUs` the latest's. 0.99.54: all of a pen's, each a move of its own)
      const list = e.getCoalescedEvents ? e.getCoalescedEvents() : [e];
      if (e.pointerType === "pen") for (const p of list) pointer(EV.move)(p);
      if (e.pointerType !== "pen" || !list.length) pointer(EV.move)(list.length ? list[list.length - 1] : e);
    });
    c.addEventListener("pointerleave", (e) => {
      if (!e.buttons) this.push({ kind: EV.leave, mods: this.mods(e) });
    });
    if (page) {
      // (what the browser would do itself with a press on text: the choosing is ours)
      c.addEventListener("mousedown", (e) => e.preventDefault());
      c.addEventListener("dragstart", (e) => e.preventDefault());
      c.addEventListener("click", (e) => { if (e.target.closest("a")) e.preventDefault(); });
    }
    c.addEventListener("contextmenu", (e) => {
      if (!page) { e.preventDefault(); return; }
      if (this.lastPointer === "touch") {
        // (a finger held: on words, the browser's own way to choose them; else the program's menu)
        if (!this.wordAt(e, false, false)) e.preventDefault();
        return;
      }
      if (this.ask(3) === 1) { e.preventDefault(); return; }       // (the program has a menu there)
      this.chooseUnder(e);
    });
    c.addEventListener("wheel", (e) => {
      e.preventDefault();
      // (0.99.48) a touch pad's fingers, pixel for pixel, the browser going on after a flick; a
      // wheel's notches as notches -- whole 120ths, or lines
      const lines = e.deltaMode !== 0;
      const wd = Math.abs(e.wheelDeltaY || e.wheelDeltaX || 0);
      const d = Math.abs(e.deltaY) || Math.abs(e.deltaX);
      const now = performance.now();
      const notch = lines || (wd >= 120 && wd % 120 === 0 && d >= 50 && !(this.padAt && now - this.padAt < 300));
      if (!notch && (e.deltaX || e.deltaY)) {
        this.padAt = now;
        const k = this.dpr();
        this.push({ kind: EV.wheel, dx: e.deltaX * k, dy: -e.deltaY * k, mods: this.mods(e), flags: 1 });
        return;
      }
      // notches: a wheel's line is a notch's third; its pixels, a hundredth
      const unit = e.deltaMode === 1 ? 1 / 3 : e.deltaMode === 2 ? 3 : 1 / 100;
      this.wheelAcc[0] += e.deltaX * unit;
      this.wheelAcc[1] += -e.deltaY * unit;
      const dx = Math.trunc(this.wheelAcc[0]), dy = Math.trunc(this.wheelAcc[1]);
      if (dx || dy) {
        this.wheelAcc[0] -= dx;
        this.wheelAcc[1] -= dy;
        this.push({ kind: EV.wheel, dx, dy, mods: this.mods(e) });
      }
    }, { passive: false });
    // keys
    let pasteKey = null;
    const keyDown = (e) => {
      if (e.isComposing || e.keyCode === 229) return;
      this.fieldEnd();
      const ev = { kind: EV.keyDown, key: e.code || e.key, mods: this.mods(e) };
      const m = ev.mods;
      const printable = e.key.length === 1 && !(m & 2) && !(m & 8);
      if (page && (m & 2) && e.code === "KeyC" && this.chosen()) return;      // (the words chosen: `copy`)
      if (page && this.browsers(e, m)) {
        // (0.99.48: a key of the browser's -- F5, F12, Find, Print, the zoom -- is the browser's
        // where the program did not take it)
        this.push(ev);
        this.runNow();
        if (this.ask(4)) { e.preventDefault(); return; }
        if ((m & 2) && e.code === "KeyF" || e.code === "F3") {
          this.layWords();
          c.style.opacity = "0.4";       // (what is found is marked over the picture: seen through)
        }
        return;
      }
      if (page && (m & 2) && e.code === "KeyA") {
        this.push(ev);
        this.runNow();
        e.preventDefault();
        if (!this.ask(4) && !this.wantText) this.chooseAll();
        return;
      }
      if (page && this.sel && !(m & 1) && e.key !== "Shift" && e.key !== "Control" && e.key !== "Meta") this.unchoose();
      if ((m & 2) && (e.code === "KeyV")) {
        // (the paste that follows brings the clipboard's text first)
        pasteKey = ev;
        setTimeout(() => { if (pasteKey) { this.push(pasteKey); pasteKey = null; } }, 60);
        return;
      }
      if ((m & 2) && (e.code === "KeyC" || e.code === "KeyX")) {
        // (the app puts the text on the clipboard, rw_clip_put: at once, so the browser's copy that
        // follows has it -- and nothing, where nothing was chosen: the clipboard stays as it is)
        this.clipFresh = false;
        this.push(ev);
        this.runNow();
        return;
      }
      this.push(ev);
      if (!printable) e.preventDefault();
    };
    t.addEventListener("keydown", keyDown);
    if (page) {
      // (words chosen may leave the page with the keys: they are the program's still)
      document.addEventListener("keydown", (e) => {
        if (e.target === t || !(this.chosen() || c.contains(e.target)) || (e.target !== document.body && !this.root.contains(e.target))) return;
        if (!((this.mods(e) & 2) && e.code === "KeyC")) t.focus({ preventScroll: true });
        keyDown(e);
      });
      document.addEventListener("copy", (e) => {
        if (!this.chosen() || !e.clipboardData) return;
        e.clipboardData.setData("text/plain", this.chosenText());
        e.preventDefault();
      });
    }
    t.addEventListener("keyup", (e) => {
      this.push({ kind: EV.keyUp, key: e.code || e.key, mods: this.mods(e) });
    });
    // (0.99.49: a phone's keyboard takes back a letter with no key told of -- the hidden box is empty: the
    // letter is the program's --, the browser saying only what it would do)
    t.addEventListener("beforeinput", (e) => {
      if (e.isComposing || this.fieldOpen || t.value || !/^delete(Content|Word)Backward$/.test(e.inputType || "")) return;
      const mods = e.inputType === "deleteWordBackward" ? 2 : 0;
      this.push({ kind: EV.keyDown, key: "Backspace", mods });
      this.push({ kind: EV.keyUp, key: "Backspace", mods: 0 });
    });
    t.addEventListener("input", (e) => {
      // (what is composed comes with `compositionend`, Safari's `insertFromComposition` too)
      if (e.isComposing || /Composition/.test(e.inputType || "")) return;
      const v = t.value;
      t.value = "";
      if (v) this.push({ kind: EV.text, text: v });
      // (Delete in the browser's menu for a text box)
      else if (this.fieldOpen && /^deleteContent/.test(e.inputType || "")) this.push({ kind: EV.keyDown, key: "Delete", mods: 0 });
      this.fieldEnd();
    });
    t.addEventListener("compositionupdate", (e) => {
      this.composes = !!e.data;
      this.push({ kind: EV.compose, text: e.data || "", x: textEncoder.encode(e.data || "").length });
    });
    t.addEventListener("compositionend", (e) => {
      this.composes = false;
      this.push({ kind: EV.compose, text: "", x: 0 });
      t.value = "";
      if (e.data) this.push({ kind: EV.text, text: e.data });
    });
    t.addEventListener("paste", (e) => {
      const s = e.clipboardData ? e.clipboardData.getData("text/plain") : "";
      if (s) this.clip = s;
      this.clipHtml = e.clipboardData ? e.clipboardData.getData("text/html") : "";      // (0.99.63: `getClipboardHtml`)
      e.preventDefault();
      // (0.99.11: a picture pasted -- read, then the key that pasted it: retroui/imaging's
      // pastePicture has it by then)
      const items = e.clipboardData && e.clipboardData.items ? Array.from(e.clipboardData.items) : [];
      const pic = items.find((i) => i.kind === "file" && /^image\/(png|jpeg)$/.test(i.type));
      this.clipPicture = "";
      if (pic && pic.getAsFile()) {
        const key = pasteKey;
        pasteKey = null;
        pic.getAsFile().arrayBuffer().then((buf) => {
          const b = new Uint8Array(buf);
          let bin = "";
          for (let i = 0; i < b.length; i += 32768) bin += String.fromCharCode.apply(null, b.subarray(i, i + 32768));
          this.clipPicture = btoa(bin);
        }).catch(() => {}).then(() => { if (key) this.push(key); });
        return;
      }
      if (pasteKey) { this.push(pasteKey); pasteKey = null; }
      // (Paste in the browser's menu for a text box)
      else if (this.fieldOpen) this.push({ kind: EV.keyDown, key: "KeyV", mods: 2 });
      this.fieldEnd();
    });
    const copied = (cut) => (e) => {
      if (this.chosen()) return;               // (the words chosen on the page: the document's)
      if (this.fieldOpen) {
        // (the browser's menu for a text box: what was chosen in it, and Cut the program's to do)
        if (e.clipboardData) { e.clipboardData.setData("text/plain", t.value); e.preventDefault(); }
        this.clip = t.value;
        if (cut) this.push({ kind: EV.keyDown, key: "KeyX", mods: 2 });
        this.fieldEnd();
        return;
      }
      if (e.clipboardData && this.clip && this.clipFresh) {
        e.clipboardData.setData("text/plain", this.clip);
        if (this.clipHtml) e.clipboardData.setData("text/html", this.clipHtml);
        e.preventDefault();
      }
    };
    t.addEventListener("copy", copied(false));
    t.addEventListener("cut", copied(true));
    // the window
    const resized = () => {
      const was = [this.w, this.h, this.scale];
      this.size();
      if (was[0] !== this.w || was[1] !== this.h || was[2] !== this.scale) this.push({ kind: EV.resize });
    };
    if (typeof ResizeObserver !== "undefined") new ResizeObserver(resized).observe(this.root);
    addEventListener("resize", resized);
    addEventListener("focus", () => this.push({ kind: EV.focus }));
    addEventListener("blur", () => this.push({ kind: EV.blur }));
    // (Back, Forward, a link to another place of the page: a frame, which reads it)
    addEventListener("hashchange", () => this.push({ kind: EV.resize }));
    addEventListener("popstate", () => this.push({ kind: EV.resize }));
    document.addEventListener("visibilitychange", () => {
      if (this.pip && this.pip.on) { this.pending = false; this.schedule(); return; }     // (seen still, in its small window)
      this.push({ kind: document.hidden ? EV.hide : EV.show });
    });
    // files dropped on the page: into /tmp/dropped (a big one left in the browser's storage), their
    // paths to the app
    c.addEventListener("dragover", (e) => e.preventDefault());
    c.addEventListener("drop", async (e) => {
      e.preventDefault();
      const [x, y] = this.at(e);
      const paths = [];
      for (const f of e.dataTransfer ? e.dataTransfer.files : []) {
        const p = "/tmp/dropped/" + f.name.replace(/[\/\\]/g, "_");
        await this.rt.fs.addGiven(p, f);
        paths.push(p);
      }
      if (paths.length) this.push({ kind: EV.drop, x, y, text: paths.join("\n") });
    });
  }
  // the frames
  schedule() {
    if (this.pending || this.stopped || !this.rt) return;
    this.pending = true;
    // (0.99.59: in the browser's small window over the others while its tab is out of sight: no pictures are
    // asked for there -- a worker's clock runs the frames, `pipClock`)
    if (this.pip && document.hidden) return;
    this.raf = requestAnimationFrame(() => { this.raf = 0; this.frame(); });
  }
  // (0.99.59) picture in picture (retroui/device's `pictureInPicture`): the canvas as a video the browser floats
  // over the other windows -- Chrome, Edge, Safari --, the middle of it of the shape asked for
  startPip(aw, ah) {
    const c = this.canvas;
    if (this.pip) return true;
    if (this.presenter || !c || !c.captureStream || !document.pictureInPictureEnabled || typeof Worker === "undefined") return false;
    const v = document.createElement("video");
    if (!v.requestPictureInPicture) return false;
    v.muted = true;
    v.playsInline = true;
    v.style.cssText = "position:absolute;left:0;top:0;width:2px;height:2px;opacity:0;pointer-events:none;z-index:-2";
    const p = { v, cut: null, worker: null };
    if (aw > 0 && ah > 0) {
      p.cut = document.createElement("canvas");
      p.g = p.cut.getContext("2d", { alpha: false });
      p.aw = aw;
      p.ah = ah;
      this.pipDraw(p);
    }
    const end = (told) => {
      if (this.pip !== p) return;
      this.pip = null;
      if (p.worker) p.worker.terminate();
      for (const t of v.srcObject ? v.srcObject.getTracks() : []) t.stop();
      v.remove();
      if (told) this.pipTurns = (this.pipTurns || 0) + 1;
      if (document.hidden) this.push({ kind: EV.hide });
      this.pending = false;
      this.schedule();
    };
    this.pip = p;
    v.srcObject = (p.cut || c).captureStream();
    this.root.appendChild(v);
    v.addEventListener("leavepictureinpicture", () => end(true));
    v.play().then(() => v.requestPictureInPicture()).then(() => {
      p.on = true;
      this.pipTurns = (this.pipTurns || 0) + 1;
      const code = URL.createObjectURL(new Blob(["setInterval(() => postMessage(0), 33)"], { type: "text/javascript" }));
      p.worker = new Worker(code);
      p.worker.onmessage = () => this.pipClock();
      URL.revokeObjectURL(code);
      this.push({ kind: EV.resize, full: true });       // (all of it drawn: its first picture)
    }).catch(() => end(false));
    return true;
  }
  pipDraw(p) {
    // (the middle of the picture, of the shape asked for)
    const c = this.canvas, k = Math.min(c.width / p.aw, c.height / p.ah);
    const w = Math.max(1, Math.round(p.aw * k)), h = Math.max(1, Math.round(p.ah * k));
    if (p.cut.width !== w || p.cut.height !== h) { p.cut.width = w; p.cut.height = h; }
    p.g.drawImage(c, (c.width - w) >> 1, (c.height - h) >> 1, w, h, 0, 0, w, h);
  }
  pipClock() {
    if (!this.pip || !document.hidden || this.stopped) return;
    if (this.pending || (this.dueAt && performance.now() >= this.dueAt)) this.frame();
  }
  runNow() {
    // (0.99.48: what came is taken now, not with the next picture: a key or a click whose answer the
    // browser waits for)
    if (this.inFrame) return;
    this.ask(7);
    // (a frame may take one input and leave the next: until none waits)
    this.lastWait = 1;
    for (let i = 0; i < 6 && (this.events.length || this.lastWait === 0) && !this.stopped; i++) this.frame();
  }
  ask(what) {
    const ex = this.rt && this.rt.instance && this.rt.instance.exports;
    return ex && ex.retro_page && !this.stopped ? ex.retro_page(what) : 0;
  }
  asked(what) {
    // (... an answer in words)
    const n = this.ask(what);
    if (n <= 0) return "";
    const p = this.rt.instance.exports.retro_page_out();
    return decodeAt(this.rt.u8(), p, p + n);
  }
  frame() {
    if (this.raf) { cancelAnimationFrame(this.raf); this.raf = 0; }
    this.pending = false;
    if (this.stopped) return;
    if (this.timer) { clearTimeout(this.timer); this.timer = 0; }
    let wait;
    this.inFrame = true;
    try {
      wait = this.lastWait = this.rt.instance.exports.retro_frame();
      this.inFrame = false;
    } catch (e) {
      this.inFrame = false;
      this.stopped = true;
      this.rt.flushConsole();
      if (e instanceof RetroExit) return;
      this.fail(e);
      return;
    }
    this.rt.flushConsole();
    this.handOff();
    if (this.pip) {
      if (this.pip.cut) this.pipDraw(this.pip);
      this.dueAt = wait > 0 ? performance.now() + wait : 0;
    }
    if (wait === -2) {
      this.stopped = true;
      if (this.rt.threads) this.rt.threads.stop();
      this.rt.fs.save();
      if (this.rt.opts.onExit) this.rt.opts.onExit();
      else this.ended();
      return;
    }
    if (wait === -3) {
      // an error the program did not catch (its message went to the console)
      this.stopped = true;
      this.fail(this.rt.lastError || "an error the program did not catch");
      return;
    }
    // (0.99.48: something moves -- a frame within a picture's time -- goes on with the next picture:
    // a timer first, then the picture after it, was every second one, 30 a second; a longer wait
    // ends a little early, the picture after it in time)
    if (wait >= 0 && (wait <= 20 || this.events.length)) this.schedule();
    else if (wait > 0) this.timer = setTimeout(() => { this.timer = 0; this.schedule(); }, Math.max(1, wait - 8));
    if (!this.ready) this.settled(wait);
    if (this.surface && this.surface !== this.canvas) {
      this.wordsDue = true;
      const now = performance.now();
      // (0.99.49, the website's 4: not the first frame's words, on a page that took two seconds to load:
      // where they are is known once the app's first frames are done)
      if (!this.wordsAt) this.wordsAt = now;
      // (what is chosen moves with its words; a program that never rests -- a clock's hand, a picture
      // loading -- has them laid every other second while nobody scrolls or types)
      if (this.sel || now - Math.max(this.wordsAt, this.askedAt || 0) > 2000) this.layWords();
      else {
        clearTimeout(this.wordsTimer);
        this.wordsTimer = setTimeout(() => this.layWords(), 150);
      }
    }
  }
  // (0.99.49, the website's 6) The first frame that stands: said to the page, which may have shown a
  // headline of its own until now. `<html data-retro="ready">` for its style sheet, an event `retroready` of
  // the document for its scripts, `Retro.boot({ onReady })`.
  // 0.99.51: the first one laid at its final size -- one that asks for the next at once (`wait` 0) measured
  // something, four of those at most. What moves in it, a font that comes later for a letter further down
  // -- nothing is waited for but the interface's own first font, half a second at most: the page's headline stood
  // 0.6 s over an app that was there.
  settled(wait) {
    const now = performance.now();
    if (!this.firstAt) this.firstAt = now;
    const lays = wait === 0 && (this.laid = (this.laid || 0) + 1) < 4;
    const waits = (this.rt.opts.kit || []).some(([url]) => {
      const f = /(^|\/)FreeSans\.ttf/.test(url) && this.rt.fs.nodes.get("/" + url);
      return f && f.told && !f.came;
    });
    if ((lays || waits) && now - this.firstAt < 500) {
      if (waits && !this.readyTimer) this.readyTimer = setTimeout(() => { this.readyTimer = 0; if (!this.ready) this.settled(-1); }, 500);
      return;
    }
    this.ready = true;
    // (after the browser has put that frame on the screen)
    requestAnimationFrame(() => setTimeout(() => {
      if (typeof document === "undefined") return;
      document.documentElement.dataset.retro = "ready";
      this.root.dispatchEvent(new CustomEvent("retroready", { bubbles: true }));
      if (this.rt.opts.onReady) this.rt.opts.onReady(this.rt);
    }, 0));
  }
  // (0.99.48) The program's words as the page's own: laid over the canvas where they are drawn, in the
  // program's fonts and as wide, seen by nobody -- the canvas shows them -- but the browser: chosen
  // with the mouse, copied, found, a link's a link. Done once the program rests: nothing while it
  // scrolls or moves, unless something is chosen.
  layWords() {
    clearTimeout(this.wordsTimer);
    if (!this.surface || this.surface === this.canvas || this.stopped || this.inFrame) return;
    this.wordsDue = false;
    this.wordsAt = performance.now();
    const t = this.asked(2);
    const k = this.dpr();
    if (t === this.wordsText && k === this.wordsDpr) return;
    this.wordsText = t;
    this.wordsDpr = k;
    const lines = t.split("\n");
    this.markWith(lines[0] || "0 0 128");
    const old = new Map();
    for (const w of this.words) { const l = old.get(w.key); if (l) l.push(w); else old.set(w.key, [w]); }
    const sel = this.chosen() ? getSelection() : null;
    const now = [];
    let prev = null;
    for (let i = 1; i < lines.length; i++) {
      const f = lines[i].split("\t");
      if (f.length < 11) continue;
      const fl = +f[4], url = f[9], text = f[10];
      const key = (fl & 1) + "\t" + url + "\t" + text;
      const l = old.get(key);
      let w = l && l.length ? l.shift() : null;
      const isNew = !w;
      if (isNew) {
        const el = document.createElement(url ? "a" : "span");
        const node = document.createTextNode(text);
        el.appendChild(node);
        el.style.cssText = "position:absolute;transform-origin:0 0;margin:0;padding:0;color:transparent;text-decoration:none;" +
                           "-webkit-user-drag:none;" + ((fl & 1) && !url ? "cursor:text;" : "cursor:inherit;") +
                           ((fl & 1) ? "-webkit-user-select:text;user-select:text" : "");
        if (url) {
          el.href = url;
          el.target = "_blank";
          el.rel = "noopener noreferrer";
          el.tabIndex = -1;
        }
        w = { key, el, node, text, free: !!(fl & 1), url, at: "" };
      }
      w.gone = false;
      w.rtl = !!(fl & 16);
      w.x = +f[0] / k; w.y = +f[1] / k; w.w = +f[2] / k; w.h = +f[3] / k;
      w.font = +f[5]; w.em = +f[6] / 100 / k; w.bold = !!(fl & 2); w.italic = !!(fl & 4);
      w.cut = [(+f[7] - +f[0]) / k, (+f[0] + +f[2] - +f[7] - +f[8]) / k];
      // (a new line of words, or the same as the word before: for what is copied)
      w.line = !prev || Math.abs(w.y + w.h / 2 - prev.y - prev.h / 2) > Math.min(w.h, prev.h) / 2;
      w.gap = prev && !w.line ? w.x - prev.x - prev.w : 0;
      this.placeWord(w);
      if (isNew) this.surface.insertBefore(w.el, prev ? prev.el.nextSibling : this.surface.firstChild);
      else if (prev && !(prev.el.compareDocumentPosition(w.el) & 4)) prev.el.after(w.el);
      now.push(w);
      prev = w;
    }
    for (const l of old.values()) for (const w of l) {
      // (words chosen and scrolled out of sight stay chosen)
      if (sel && w.free && sel.containsNode(w.node, true)) {
        w.gone = true;
        w.el.style.left = "-99999px";
        w.at = "";
        now.push(w);
      } else w.el.remove();
    }
    this.words = now;
  }
  placeWord(w) {
    const ready = this.faces.get(w.font) === true;
    const st = [w.x, w.y, w.w, w.h, w.em, w.font, ready, w.rtl, w.cut].join();
    if (st === w.at) return;
    w.at = st;
    const font = ready ? w.em + "px 'retro-face-" + w.font + "'"
      : (w.italic ? "italic " : "") + (w.bold ? "bold " : "") + w.em + "px " +
        (w.font >= 8 && w.font < 12 ? "monospace" : w.font >= 4 && w.font < 8 ? "serif" : "sans-serif");
    const c = this.measureCtx();
    c.font = font;
    const wide = c.measureText(w.text).width || 1;
    const s = w.el.style;
    s.font = font;
    s.lineHeight = s.height = w.h + "px";
    s.left = w.x + "px";
    s.top = w.y + "px";
    s.direction = w.rtl ? "rtl" : "";
    s.transform = Math.abs(w.w - wide) > 0.3 ? "scaleX(" + (w.w / wide).toFixed(4) + ")" : "";
    s.clipPath = w.cut[0] > 0.5 || w.cut[1] > 0.5 ? "inset(0 " + (w.cut[1] * wide / w.w) + "px 0 " + (w.cut[0] * wide / w.w) + "px)" : "";
  }
  wantFaces() {
    // (the program's own fonts given to the page the first time words are chosen: each letter as wide
    // as it is drawn)
    if (typeof FontFace === "undefined" || !document.fonts) return;
    for (const n of new Set(this.words.map((w) => w.font))) {
      if (this.faces.has(n)) continue;
      this.faces.set(n, false);
      const size = this.ask(100 + n);
      if (size <= 0) continue;
      const p = this.rt.instance.exports.retro_page_out();
      const face = new FontFace("retro-face-" + n, this.rt.u8().slice(p, p + size));
      face.load().then(() => {
        document.fonts.add(face);
        this.faces.set(n, true);
        for (const w of this.words) if (w.font === n && !w.gone) this.placeWord(w);
      }).catch(() => {});
    }
  }
  markWith(rgb) {
    // (what is chosen, in the program's own color for it, seen through)
    if (this.markRgb === rgb) return;
    this.markRgb = rgb;
    const css = ".retro-words ::selection{color:transparent;background:rgba(" + rgb.trim().split(" ").join(",") + ",0.38)}" +
                ".retro-words::selection{background:transparent}";
    try {
      if (!this.markSheet) {
        this.markSheet = new CSSStyleSheet();
        document.adoptedStyleSheets = document.adoptedStyleSheets.concat(this.markSheet);
      }
      this.markSheet.replaceSync(css);
    } catch (e) {
      if (!this.markTag) { this.markTag = document.createElement("style"); document.head.appendChild(this.markTag); }
      this.markTag.textContent = css;
    }
  }
  wordAt(e, near, any) {
    // (the word under the pointer, a free one unless `any`; `near`: the nearest, its own line first)
    const r = this.canvas.getBoundingClientRect();
    const x = e.clientX - r.left, y = e.clientY - r.top;
    let best = null, least = Infinity;
    for (const w of this.words) {
      if (w.gone || !(w.free || any)) continue;
      const dx = Math.max(w.x - x, 0, x - w.x - w.w), dy = Math.max(w.y - y, 0, y - w.y - w.h);
      const far = dy * 8 + dx;
      if (far < least && (near || far <= 0)) { least = far; best = w; }
    }
    return best;
  }
  placeIn(w, e) {
    // (between which letters of `w` the pointer is)
    const r = this.canvas.getBoundingClientRect();
    if (e.clientY < r.top + w.y) return 0;
    if (e.clientY > r.top + w.y + w.h) return w.text.length;
    const range = document.createRange();
    let lo = 0, hi = w.text.length;
    while (lo < hi) {
      const m = (lo + hi) >> 1;
      range.setStart(w.node, m);
      range.setEnd(w.node, m + 1);
      const q = range.getBoundingClientRect();
      const mid = q.left + q.width / 2;
      if (w.rtl ? e.clientX < mid : e.clientX > mid) lo = m + 1; else hi = m;
    }
    const code = w.text.charCodeAt(lo);
    return code >= 0xDC00 && code < 0xE000 ? lo + 1 : lo;
  }
  mark() {
    const s = this.sel;
    if (s) getSelection().setBaseAndExtent(s.a.w.node, Math.min(s.a.i, s.a.w.text.length), s.b.w.node, Math.min(s.b.i, s.b.w.text.length));
  }
  chosen() {
    // (words of the program are chosen on the page now)
    if (!this.surface || this.surface === this.canvas) return false;
    const s = typeof getSelection === "function" ? getSelection() : null;
    return !!s && s.rangeCount > 0 && !s.isCollapsed && this.surface.contains(s.anchorNode);
  }
  wordAround(w, i) {
    const is = (ch) => ch !== undefined && /[\p{L}\p{M}\p{N}_'\u2019]/u.test(ch);
    let a = i, b = i;
    if (!is(w.text[i]) && is(w.text[i - 1])) { a = i - 1; b = i; }
    if (!is(w.text[a])) return [a, Math.min(w.text.length, a + 1)];
    while (a > 0 && is(w.text[a - 1])) a--;
    while (b < w.text.length && is(w.text[b])) b++;
    return [a, b];
  }
  chooseFrom(e) {
    // (a press on free words: they are chosen from there -- two clicks a word, three its line)
    if (e.pointerType === "touch") { this.unchoose(); return; }
    if (this.wordsDue) this.layWords();
    const w = this.wordAt(e, false, false);
    if (!w || w.url) { this.unchoose(); return; }
    this.wantFaces();
    const now = performance.now(), last = this.lastChoose;
    const n = last && now - last.t < 500 && Math.abs(e.clientX - last.x) < 5 && Math.abs(e.clientY - last.y) < 5 ? last.n + 1 : 1;
    this.lastChoose = { t: now, x: e.clientX, y: e.clientY, n };
    const i = this.placeIn(w, e);
    if (e.shiftKey && this.sel) this.sel.b = { w, i };
    else if (n === 2) { const [a, b] = this.wordAround(w, i); this.sel = { a: { w, i: a }, b: { w, i: b } }; }
    else if (n > 2) this.sel = { a: { w, i: 0 }, b: { w, i: w.text.length } };
    else this.sel = { a: { w, i }, b: { w, i } };
    this.choosing = n === 1 || e.shiftKey;
    this.mark();
  }
  chooseTo(e) {
    const w = this.sel && this.wordAt(e, true, false);
    if (!w) return;
    this.sel.b = { w, i: this.placeIn(w, e) };
    this.mark();
  }
  chooseEnd() {
    this.choosing = false;
    const s = this.sel;
    if (s && s.a.w === s.b.w && s.a.i === s.b.i) this.unchoose();
  }
  chooseUnder(e) {
    // (a right click on words nobody chose: the word, or all a control says, so there is what to copy)
    if (this.wordsDue) this.layWords();
    const w = this.wordAt(e, false, true);
    if (!w || w.url || (this.chosen() && getSelection().containsNode(w.node, true))) return;
    this.wantFaces();
    if (w.free) {
      const [a, b] = this.wordAround(w, this.placeIn(w, e));
      this.sel = { a: { w, i: a }, b: { w, i: b } };
    } else {
      w.el.style.webkitUserSelect = w.el.style.userSelect = "text";
      this.sel = { a: { w, i: 0 }, b: { w, i: w.text.length } };
    }
    this.mark();
  }
  chooseAll() {
    this.layWords();
    const l = this.words.filter((w) => w.free);
    if (!l.length) return;
    this.wantFaces();
    this.sel = { a: { w: l[0], i: 0 }, b: { w: l[l.length - 1], i: l[l.length - 1].text.length } };
    this.mark();
  }
  unchoose() {
    this.choosing = false;
    if (this.chosen()) getSelection().removeAllRanges();
    if (!this.sel) return;
    this.sel = null;
    this.words = this.words.filter((w) => { if (w.gone) w.el.remove(); return !w.gone; });
    this.input.focus({ preventScroll: true });
  }
  chosenText() {
    // (as a page's: the words of a line on a line)
    const s = getSelection(), r = s.getRangeAt(0);
    let out = "", first = true;
    const l = this.words.filter((w) => s.containsNode(w.node, true));
    l.sort((a, b) => (a.el.compareDocumentPosition(b.el) & 4) ? -1 : 1);
    for (const w of l) {
      if (!w.free && l.length > 1) continue;
      const a = w.node === r.startContainer ? r.startOffset : 0;
      const b = w.node === r.endContainer ? r.endOffset : w.text.length;
      if (!first) out += w.line ? "\n" : w.gap > w.em * 0.12 && !/\s$/.test(out) && !/^\s/.test(w.text) ? " " : "";
      out += w.text.slice(a, b);
      first = false;
    }
    return out.replace(/[ \t]+$/gm, "").replace(/\u200b/g, "");
  }
  browsers(e, m) {
    // (a key the browser has a use for)
    const c = e.code;
    if (/^F(3|5|11|12)$/.test(c)) return true;
    if ((m & 4) && !(m & 2) && /^(ArrowLeft|ArrowRight|Home)$/.test(c)) return true;
    if (!(m & 2) || (m & 4)) return false;
    if (m & 1) return /^(Key[IJCRTNBKMP]|Delete|Tab)$/.test(c);
    return /^(Key[RFGPDULTNWHJ]|Equal|Minus|Digit\d|Numpad(Add|Subtract|0)|Tab)$/.test(c);
  }
  fieldMenu(e) {
    // (a right click on a text box of the program's: the browser's own menu for one -- the hidden box
    // under the pointer with what is chosen in the program's --, Cut and Paste told as keys)
    const t = this.input, r = this.root.getBoundingClientRect();
    t.value = this.asked(5);
    t.readOnly = !this.ask(6);
    this.fieldOpen = true;
    Object.assign(t.style, { left: (e.clientX - r.left - 12) + "px", top: (e.clientY - r.top - 12) + "px",
                             width: "24px", height: "24px", zIndex: "5" });
    t.focus({ preventScroll: true });
    t.select();
  }
  fieldEnd() {
    if (!this.fieldOpen) return;
    this.fieldOpen = false;
    const t = this.input;
    t.value = "";
    t.readOnly = false;
    Object.assign(t.style, { width: "2px", zIndex: "-1" });
  }
  // the program ended (File, Exit): the window closes when the browser
  // lets it (a page opened by a script, an installed app); else the page
  // says so and offers to start it again
  ended() {
    for (const v of (this.videos || new Map()).values()) v.v.pause();
    if (this.audio) this.audio.suspend().catch(() => {});
    try { window.close(); } catch (e) {}
    setTimeout(() => {
      const d = document.createElement("div");
      d.setAttribute("role", "dialog");
      d.style.cssText = "position:absolute;inset:0;display:flex;align-items:center;justify-content:center;" +
                        "background:#008080;font:14px system-ui,sans-serif;z-index:10";
      const box = document.createElement("div");
      box.style.cssText = "background:#c0c0c0;border:2px solid;border-color:#fff #000 #000 #fff;" +
                          "box-shadow:2px 2px 0 #000;min-width:260px;text-align:center";
      const title = document.createElement("div");
      title.style.cssText = "background:#000080;color:#fff;font-weight:bold;padding:3px 6px;text-align:left";
      title.textContent = document.title || "The app";
      const text = document.createElement("p");
      text.style.cssText = "margin:18px 16px";
      text.textContent = (document.title || "The app") + " has ended.";
      const again = document.createElement("button");
      again.textContent = "Start again";
      again.style.cssText = "margin:0 0 14px;padding:4px 18px;font:inherit;background:#c0c0c0;" +
                            "border:2px solid;border-color:#fff #000 #000 #fff;cursor:pointer";
      again.onclick = () => location.reload();
      box.append(title, text, again);
      d.appendChild(box);
      this.root.appendChild(d);
      again.focus();
    }, 150);
  }
  // files written in /downloads, done (not open, not a temporary name):
  // to the user -- the browser's "Save as" while the click that asked is
  // fresh (Chrome, Edge), a download else
  handOff() {
    const fs = this.rt.fs;
    if (!fs.fresh.size) return;
    for (const p of Array.from(fs.fresh)) {
      const name = p.slice(p.lastIndexOf("/") + 1);
      if (!name || name.startsWith(".") || /(\.tmp|\.part|~)$/.test(name)) { fs.fresh.delete(p); continue; }
      let open = false;
      for (const f of fs.fds.values()) if (f.p === p) open = true;
      if (open) continue;
      fs.fresh.delete(p);
      const n = fs.nodes.get(p);
      if (!n || n.dir) continue;
      this.give(name, fs.blobOf(n));
    }
  }
  give(name, data) {
    const download = () => {
      const a = document.createElement("a");
      a.href = URL.createObjectURL(new Blob([data]));
      a.download = name;
      document.body.appendChild(a);
      a.click();
      a.remove();
      setTimeout(() => URL.revokeObjectURL(a.href), 30000);
    };
    const fresh = typeof navigator !== "undefined" && navigator.userActivation ? navigator.userActivation.isActive : false;
    if (typeof showSaveFilePicker === "function" && fresh && !navigator.webdriver && !this.rt.opts.downloads) {
      showSaveFilePicker({ suggestedName: name })
        .then((h) => h.createWritable())
        .then(async (w) => { await w.write(data); await w.close(); })
        .catch((e) => { if (!e || e.name !== "AbortError") download(); });
    } else download();
  }
  fail(e) {
    console.error(e);
    const d = document.createElement("pre");
    d.style.cssText = "position:absolute;left:8px;right:8px;bottom:8px;margin:0;padding:8px;" +
                      "background:#fff;color:#a00;border:2px solid #a00;font:12px monospace;white-space:pre-wrap";
    d.textContent = "The program stopped: " + (e && e.stack || e);
    this.root.appendChild(d);
    this.ready = true;                 // (0.99.49: seen, whatever the page showed until now)
    document.documentElement.dataset.retro = "failed";
  }
  run(rt) {
    this.rt = rt;
    this.schedule();
  }
  // sound: the program mixes (retro_audio), an AudioWorklet plays; the
  // worklet asks for more when its buffer runs low (asked by message, so
  // a page in the background keeps playing), a ScriptProcessor where
  // there are no worklets (an old browser, a page not served over https)
  startAudio(rate, channels) {
    if (this.audio || typeof AudioContext === "undefined") return;
    let ctx;
    try { ctx = new AudioContext({ sampleRate: rate, latencyHint: "interactive" }); } catch (e) { ctx = new AudioContext(); }
    this.audio = ctx;
    const ex = this.rt.instance.exports;
    const chunk = 1024;
    const buf = ex.malloc(chunk * 2 * 2);
    const pull = () => {
      ex.retro_audio(buf, chunk * 2);
      const s = new Int16Array(this.rt.mem.buffer, buf, chunk * 2);
      const out = new Float32Array(chunk * 2);
      for (let i = 0; i < chunk * 2; i++) out[i] = s[i] / 32768;
      return out;
    };
    const scriptProcessor = () => {
      const node = ctx.createScriptProcessor(chunk, 0, 2);
      node.onaudioprocess = (e) => {
        if (this.stopped) return;
        const f = pull();
        const l = e.outputBuffer.getChannelData(0), r = e.outputBuffer.getChannelData(1);
        for (let i = 0; i < chunk; i++) { l[i] = f[2 * i]; r[i] = f[2 * i + 1]; }
      };
      node.connect(ctx.destination);
    };
    if (ctx.audioWorklet && typeof AudioWorkletNode !== "undefined") {
      const code = `class RetroSound extends AudioWorkletProcessor {
  constructor() {
    super();
    this.q = []; this.at = 0; this.queued = 0; this.asked = false;
    this.port.onmessage = (e) => { this.q.push(e.data); this.queued += e.data.length / 2; this.asked = false; };
  }
  process(inputs, outputs) {
    const l = outputs[0][0], r = outputs[0][1] || outputs[0][0];
    for (let i = 0; i < l.length; i++) {
      if (!this.q.length) { l[i] = 0; r[i] = 0; continue; }
      const b = this.q[0];
      l[i] = b[this.at]; r[i] = b[this.at + 1];
      this.at += 2; this.queued--;
      if (this.at >= b.length) { this.q.shift(); this.at = 0; }
    }
    if (this.queued < 3072 && !this.asked) { this.asked = true; this.port.postMessage(0); }
    return true;
  }
}
registerProcessor("retro-sound", RetroSound);`;
      const url = URL.createObjectURL(new Blob([code], { type: "text/javascript" }));
      ctx.audioWorklet.addModule(url).then(() => {
        const node = new AudioWorkletNode(ctx, "retro-sound", { numberOfInputs: 0, outputChannelCount: [2] });
        node.port.onmessage = () => {
          if (this.stopped) return;
          // (a few chunks: about 70 ms ahead)
          for (let k = 0; k < 3; k++) { const f = pull(); node.port.postMessage(f, [f.buffer]); }
        };
        node.connect(ctx.destination);
        node.port.onmessage();
      }).catch(() => scriptProcessor());
    } else scriptProcessor();
    this.resumeAudio();
  }
  resumeAudio() {
    if (this.audio && this.audio.state === "suspended") this.audio.resume().catch(() => {});
  }
  // the system's features (`systemCall(name, arg)` in the program,
  // `retroui/system`): each answers a string; what the browser answers
  // later (a place, a battery, a file picked) is asked again each frame
  call(name, arg) {
    const nav = typeof navigator !== "undefined" ? navigator : {};
    const json = () => { try { return JSON.parse(arg || "{}"); } catch (e) { return {}; } };
    const st = this.sys = this.sys || {};
    switch (name) {
    // Retro packages' glue (retroui/glue): what a package's script registered, called; what it
    // posted, taken; its element shown over the canvas where the app lays it out
    case "glue.call": {
      const [target, what, ...args] = String(arg).split("\t");
      const o = Retro.glue.registered[target];
      if (!o || typeof o[what] !== "function") return undefined;
      const r = o[what](...args);
      return r === undefined || r === null ? "" : String(r);
    }
    case "glue.take": {
      const q = Retro.glue.posted.splice(0);
      return q.map((e) => e.join("\u0002")).join("\u0001");
    }
    case "glue.show": case "glue.hide": {
      const [key, x, y, w, h] = String(arg).split("\t");
      const el = Retro.glue.views[key];
      if (!el) return undefined;
      if (name === "glue.hide") { el.style.display = "none"; return "1"; }
      if (!el.parentNode) { el.style.position = "absolute"; this.root.appendChild(el); }
      const k = this.dpr();                       // (the app's pixels are the screen's: CSS's are bigger)
      Object.assign(el.style, { display: "", left: x / k + "px", top: y / k + "px", width: w / k + "px", height: h / k + "px" });
      return "1";
    }
    case "notify": {
      if (typeof Notification === "undefined") return "0";
      const o = json();
      const opts = { body: o.body || "", tag: o.tag || undefined, icon: o.icon || "icon-192.png", silent: !!o.silent };
      // (through the service worker: Chrome on Android shows no other; 0.99.59: and only its have buttons --
      // sw.js tells the page which was pressed, and opens the page when it is closed)
      const byWorker = (r) => {
        const acts = (o.actions || []).slice(0, Notification.maxActions || 2);
        return r.showNotification(o.title || document.title, Object.assign({}, opts, {
          actions: acts.map((t, i) => ({ action: String(i), title: t })),
          data: { retro: true, tag: o.tag || "", actions: acts, stay: !!o.stay } }));
      };
      const plain = () => {
        try {
          const n = new Notification(o.title || document.title, opts);
          n.onclick = () => { try { window.focus(); } catch (e) {} n.close(); };
          (st.notes = st.notes || new Map()).set(o.tag || "", n);
        } catch (e) {
          if (nav.serviceWorker) nav.serviceWorker.ready.then(byWorker).catch(() => {});
        }
      };
      const show = () => {
        if (!o.actions || !o.actions.length || !nav.serviceWorker) { plain(); return; }
        nav.serviceWorker.getRegistration().then((r) => r && r.active ? byWorker(r) : plain()).catch(plain);
      };
      if (Notification.permission === "granted") { show(); return "1"; }
      if (Notification.permission === "denied") return "0";
      Notification.requestPermission().then((p) => { if (p === "granted") show(); this.schedule(); });
      return "1";
    }
    case "notify.close": {
      const n = st.notes && st.notes.get(arg || "");
      if (n) { n.close(); st.notes.delete(arg || ""); }
      if (nav.serviceWorker && nav.serviceWorker.getRegistration)
        nav.serviceWorker.getRegistration().then((r) => r && r.getNotifications && r.getNotifications())
          .then((l) => (l || []).forEach((w) => { if (w.tag === (arg || "")) w.close(); })).catch(() => {});
      return "1";
    }
    case "notify.actions":
      // (0.99.59: the buttons pressed since, "tag\taction" lines; one pressed with the page closed is kept
      // by the service worker until the page it opened asks)
      if (!st.noteHooked) {
        st.noteHooked = true;
        st.noteActs = [];
        if (nav.serviceWorker && nav.serviceWorker.addEventListener) {
          nav.serviceWorker.addEventListener("message", (e) => {
            const n = e.data && e.data.retroNote;
            if (!n) return;
            st.noteActs.push(n.tag + "\t" + n.action);
            this.schedule();
          });
          if (nav.serviceWorker.startMessages) nav.serviceWorker.startMessages();
          nav.serviceWorker.ready.then((r) => { if (r.active) r.active.postMessage({ retroNotes: 1 }); }).catch(() => {});
        }
      }
      return st.noteActs.splice(0).join("\n");
    case "sharedIn":
      // (0.99.59, retroweb --share-target, --opens: what another app shared with this page -- sw.js took it and
      // opened the page --, and a file the system opened with it; "t" words or "f" a file's path, as on Android)
      if (!st.shareHooked) {
        st.shareHooked = true;
        st.sharedIn = [];
        const file = async (name, blob) => {
          const p = "/tmp/shared/" + (st.sharedCount = (st.sharedCount || 0) + 1) + "/" + String(name || "file").replace(/[\/\\\x00-\x1f]/g, "_");
          await this.rt.fs.addGiven(p, blob);
          st.sharedIn.push("f" + p);
        };
        const kept = async () => {
          const c = await caches.open("shared-in");
          for (const k of await c.keys()) {
            if (!k.url.endsWith("-list")) continue;
            const l = await (await c.match(k)).json();
            await c.delete(k);
            if (l.text) st.sharedIn.push("t" + l.text);
            for (const [at, name] of l.files) {
              const r = await c.match("./shared/" + at);
              if (r) { await file(name, await r.blob()); await c.delete("./shared/" + at); }
            }
          }
          if (location.search === "?shared") history.replaceState(history.state, "", location.pathname + location.hash);
          if (st.sharedIn.length) this.schedule();
        };
        if (typeof caches !== "undefined") kept().catch(() => {});
        if (typeof launchQueue !== "undefined" && launchQueue.setConsumer) launchQueue.setConsumer(async (l) => {
          for (const h of l.files || []) try { const f = await h.getFile(); await file(f.name, f); } catch (e) {}
          this.schedule();
        });
      }
      return st.sharedIn.splice(0).join("\x01");
    // (0.99.59) how far something is, on the tab's icon: a ring filling, the page's own icon back after it
    case "icon.progress": {
      const v = parseFloat(arg);
      let l = document.querySelector("link[rel~=icon]");
      if (!l) { l = document.createElement("link"); l.rel = "icon"; document.head.appendChild(l); }
      if (st.iconWas === undefined) st.iconWas = l.getAttribute("href") || "";
      if (!(v >= 0)) {
        if (st.iconWas) l.setAttribute("href", st.iconWas); else l.remove();
        st.iconWas = undefined;
        return "1";
      }
      const c = st.iconCanvas = st.iconCanvas || document.createElement("canvas");
      c.width = c.height = 64;
      const g = c.getContext("2d");
      if (!g) return "0";
      const full = Math.PI * 2;
      g.clearRect(0, 0, 64, 64);
      g.lineWidth = 12;
      g.strokeStyle = "#8888"; g.beginPath(); g.arc(32, 32, 24, 0, full); g.stroke();
      g.strokeStyle = "#0a64d8"; g.beginPath(); g.arc(32, 32, 24, -full / 4, -full / 4 + full * Math.min(1, v)); g.stroke();
      l.setAttribute("href", c.toDataURL("image/png"));
      return "1";
    }
    // ---- (0.99.59) the world's time zones (retroui/timezones): the browser's own, read once each ----
    case "zones":
      try { return Intl.supportedValuesOf("timeZone").join("\n"); } catch (e) { return ""; }
    case "zone":
      return zoneChanges(arg);
    // ---- (0.99.59) how the device is held and moved (retroui/device): asked of the user on an iPhone ----
    case "motion.start": {
      if (typeof DeviceMotionEvent === "undefined") return "0";
      if (st.motionOn) return "1";
      const on = () => {
        st.motionOn = true;
        // (Safari's gravity points the other way)
        const way = /iPhone|iPad|iPod/.test(nav.userAgent || "") || (/Mac/.test(nav.platform || "") && nav.maxTouchPoints > 1) ? -1 : 1;
        st.motionTake = (e) => {
          const g = e.accelerationIncludingGravity, a = e.acceleration || {};
          if (!g || g.x === null) return;
          const j = [(a.x || 0) * way, (a.y || 0) * way, (a.z || 0) * way];
          const now = Math.round(performance.now());
          // (a shake: three hard jolts within a second, as on Android; it alone makes a frame by itself)
          let shook = false;
          if (Math.hypot(j[0], j[1], j[2]) > 12) {
            st.jolts = now - (st.joltAt || 0) > 1000 ? 1 : (st.jolts || 0) + 1;
            st.joltAt = now;
            if (st.jolts >= 3) { st.jolts = 0; st.shakenAt = now; shook = true; }
          }
          st.motion = [g.x * way - j[0], g.y * way - j[1], g.z * way - j[2]].concat(j).map((v) => v.toFixed(3))
            .concat(String(st.shakenAt || 0)).join(" ");
          if (shook) this.schedule();
        };
        window.addEventListener("devicemotion", st.motionTake);
      };
      on();
      // (a browser that asks its user first asks from a tap: refused outside one, the next tap asks)
      if (typeof DeviceMotionEvent.requestPermission === "function") {
        const ask = () => DeviceMotionEvent.requestPermission();
        try { ask().catch(() => window.addEventListener("click", () => { if (st.motionOn) ask().catch(() => {}); }, { once: true, capture: true })); } catch (e) {}
      }
      return "1";
    }
    case "motion.stop":
      if (st.motionTake) window.removeEventListener("devicemotion", st.motionTake);
      st.motionTake = null; st.motionOn = false; st.motion = "";
      return "1";
    case "motion":
      return st.motion || "";
    case "pip.start": {
      const [w, h] = String(arg).split(" ").map(Number);
      return this.startPip(w, h) ? "1" : "0";
    }
    case "pip.on":
      return this.pip && this.pip.on ? "1" : "0";
    case "pip.turns":
      return String(this.pipTurns || 0);
    // ---- (0.99.59) the device's own lock asked (retroui/device's askUnlock): a passkey of this page's that
    // the fingerprint, the face or the PIN opens -- made the first time. Nothing leaves the device ----
    case "unlock.can":
      if (typeof PublicKeyCredential === "undefined" || !nav.credentials || !PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable) return "0";
      if (st.canUnlock === undefined) {
        st.canUnlock = "";
        PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable()
          .then((ok) => { st.canUnlock = ok ? "1" : "0"; this.schedule(); }).catch(() => { st.canUnlock = "0"; });
      }
      return st.canUnlock;
    case "unlock.ask": {
      if (typeof PublicKeyCredential === "undefined" || !nav.credentials) return "0";
      const turn = st.unlockTurn = (st.unlockTurn || 0) + 1;
      st.unlock = "asking";
      const done = (s) => {
        if (turn !== st.unlockTurn) return;
        st.unlock = s;
        // (a passkey the user took out of the browser fails like a Cancel: after two of them another is made)
        st.unlockFails = s === "failed" ? (st.unlockFails || 0) + 1 : 0;
        if (st.unlockFails >= 2) try { localStorage.removeItem("retro-unlock:" + location.pathname); } catch (e) {}
        this.schedule();
      };
      const some = (n) => crypto.getRandomValues(new Uint8Array(n));
      const b64 = (b) => btoa(String.fromCharCode(...new Uint8Array(b)));
      // (the 33rd byte's third bit: the user was verified, not only there)
      const seen = (d) => d && d.byteLength > 32 && (new Uint8Array(d)[32] & 4) !== 0;
      let id = "";
      try { id = localStorage.getItem("retro-unlock:" + location.pathname) || ""; } catch (e) {}
      const make = () => nav.credentials.create({ publicKey: {
        challenge: some(32), rp: { name: document.title || "App" },
        user: { id: some(16), name: document.title || "App", displayName: arg || document.title || "App" },
        pubKeyCredParams: [{ type: "public-key", alg: -7 }, { type: "public-key", alg: -257 }],
        authenticatorSelection: { authenticatorAttachment: "platform", userVerification: "required", residentKey: "discouraged" },
        timeout: 120000 } }).then((c) => {
          try { localStorage.setItem("retro-unlock:" + location.pathname, b64(c.rawId)); } catch (e) {}
          const d = c.response.getAuthenticatorData ? c.response.getAuthenticatorData() : null;
          done(!d || seen(d) ? "ok" : "failed");
        });
      const ask = () => nav.credentials.get({ publicKey: {
        challenge: some(32), userVerification: "required", timeout: 120000,
        allowCredentials: [{ type: "public-key", id: Uint8Array.from(atob(id), (c) => c.charCodeAt(0)), transports: ["internal"] }] } })
        .then((c) => done(seen(c.response.authenticatorData) ? "ok" : "failed"));
      Promise.resolve().then(id ? ask : make)
        .catch((e) => done(e && (e.name === "NotSupportedError" || e.name === "SecurityError") ? "none" : "failed"));
      return "1";
    }
    case "unlock.state":
      return st.unlock || "none";
    case "notify.allowed":
      return typeof Notification === "undefined" ? "no" : Notification.permission;
    case "badge":
      if (!nav.setAppBadge) return "0";
      (+arg > 0 ? nav.setAppBadge(+arg) : nav.clearAppBadge()).catch(() => {});
      return "1";
    case "vibrate":
      return nav.vibrate && nav.vibrate(arg.split(",").map(Number)) ? "1" : "0";
    case "wakelock":
      if (!nav.wakeLock) return "0";
      st.wantAwake = arg === "1";
      if (!st.awakeHooked) {
        st.awakeHooked = true;
        document.addEventListener("visibilitychange", () => {
          if (st.wantAwake && document.visibilityState === "visible")
            nav.wakeLock.request("screen").then((l) => { st.wake = l; }).catch(() => {});
        });
      }
      if (st.wantAwake) nav.wakeLock.request("screen").then((l) => { st.wake = l; }).catch(() => {});
      else if (st.wake) { st.wake.release().catch(() => {}); st.wake = null; }
      return "1";
    case "battery":
      if (!nav.getBattery) return "-1";
      if (!st.battery) {
        st.battery = { level: -1, charging: false };
        nav.getBattery().then((b) => {
          const upd = () => { st.battery = { level: Math.round(b.level * 100), charging: b.charging }; this.schedule(); };
          b.addEventListener("levelchange", upd);
          b.addEventListener("chargingchange", upd);
          upd();
        }).catch(() => {});
      }
      return st.battery.level + (st.battery.charging ? " charging" : "");
    case "clip.picture":
      return this.clipPicture || "";
    case "clip.paste":
      // (0.99.48: Paste in a menu of the program's: the browser gives the clipboard's text when it is
      // asked -- it may ask the user first --, and it comes to the box as Ctrl+V)
      if (!nav.clipboard || !nav.clipboard.readText) return "0";
      // (0.99.63: its HTML with it, where the browser gives more than text)
      (async () => {
        try {
          if (nav.clipboard.read) {
            let plain = null, html = "";
            for (const i of await nav.clipboard.read()) {
              if (i.types.includes("text/plain")) plain = await (await i.getType("text/plain")).text();
              if (i.types.includes("text/html")) html = await (await i.getType("text/html")).text();
            }
            if (plain !== null) this.clip = plain;
            this.clipHtml = html;
            return;
          }
        } catch (e) { /* (only text, or only after a question: asked as before) */ }
        this.clip = await nav.clipboard.readText();
        this.clipHtml = "";
      })().catch(() => {}).then(() => this.push({ kind: EV.keyDown, key: "KeyV", mods: 2 }));
      return "1";
    // (0.99.63) the clipboard's HTML (`getClipboardHtml`, `putClipboardHtml`): what the last paste brought, or the
    // program put there itself
    case "clip.html":
      return this.clipHtml || "";
    case "clip.puthtml": {
      // (the plain words, a byte 1, the HTML)
      const cut = arg.indexOf("\u0001");
      this.clip = arg.slice(0, cut);
      this.clipHtml = arg.slice(cut + 1);
      this.clipFresh = true;
      if (nav.clipboard && nav.clipboard.write && typeof ClipboardItem !== "undefined")
        nav.clipboard.write([new ClipboardItem({ "text/html": new Blob([this.clipHtml], { type: "text/html" }),
                                                 "text/plain": new Blob([this.clip], { type: "text/plain" }) })])
          .catch(() => { if (nav.clipboard.writeText) nav.clipboard.writeText(this.clip).catch(() => {}); });
      else if (nav.clipboard && nav.clipboard.writeText) nav.clipboard.writeText(this.clip).catch(() => {});
      return "1";
    }
    case "dark":
      return typeof matchMedia !== "undefined" && matchMedia("(prefers-color-scheme: dark)").matches ? "1" : "0";
    case "online":
      return nav.onLine === false ? "0" : "1";
    case "metered": {
      const c = nav.connection;
      return c && (c.saveData || c.type === "cellular") ? "1" : "0";
    }
    case "prefs": {
      const m = (q) => typeof matchMedia !== "undefined" && matchMedia(q).matches ? "1" : "0";
      return m("(prefers-reduced-motion: reduce)") + " " + m("(prefers-contrast: more)");
    }
    case "language":
      return nav.language || "en";
    case "device": {
      const ua = nav.userAgentData;
      const brand = ua && ua.brands ? (ua.brands.find((b) => !/Not.A|Chromium/i.test(b.brand)) || ua.brands[0]) : null;
      const m = /(Firefox|Edg|OPR|Chrome|Safari)\/(\d+)/.exec(nav.userAgent || "");
      const name = brand ? brand.brand + " " + brand.version : m ? m[1].replace("Edg", "Edge").replace("OPR", "Opera") + " " + m[2] : "A browser";
      const os = ua && ua.platform ? ua.platform : /Android/.test(nav.userAgent) ? "Android" :
                 /iPhone|iPad/.test(nav.userAgent) ? "iOS" : /Mac/.test(nav.platform || "") ? "macOS" :
                 /Win/.test(nav.platform || "") ? "Windows" : /Linux/.test(nav.platform || "") ? "Linux" : "";
      return name + (os ? " on " + os : "");
    }
    case "cpus":
      return String(nav.hardwareConcurrency || 1);
    case "share": {
      const o = json();
      if (!nav.share) return "0";
      const data = {};
      if (o.title) data.title = o.title;
      if (o.text) data.text = o.text;
      if (o.url) data.url = o.url;
      if (o.files && o.files.length && typeof File !== "undefined") {
        const files = [];
        for (const p of o.files) {
          const n = this.rt.fs.nodes.get(this.rt.fs.norm(p));
          if (n && !n.dir && this.rt.fs.load(n)) files.push(new File([this.rt.fs.blobOf(n)], p.slice(p.lastIndexOf("/") + 1)));
        }
        if (files.length && (!nav.canShare || nav.canShare({ files }))) data.files = files;
      }
      nav.share(data).catch(() => {});
      return "1";
    }
    case "location": {
      if (!nav.geolocation) return "none";
      if (!st.place) {
        st.place = "waiting";
        st.placeWatch = nav.geolocation.watchPosition((p) => {
          st.place = "ok " + p.coords.latitude + " " + p.coords.longitude + " " + Math.round(p.coords.accuracy);
          this.schedule();
        }, (e) => { st.place = e.code === 1 ? "denied" : "none"; this.schedule(); },
        { enableHighAccuracy: arg === "fine", maximumAge: 30000, timeout: 30000 });
      }
      return st.place;
    }
    case "location.stop":
      if (st.placeWatch !== undefined && nav.geolocation) nav.geolocation.clearWatch(st.placeWatch);
      st.place = null;
      return "1";
    case "speak": {
      if (typeof speechSynthesis === "undefined") return "0";
      const o = json();
      const u = new SpeechSynthesisUtterance(o.text || "");
      if (o.lang) u.lang = o.lang;
      if (o.rate) u.rate = o.rate;
      u.onend = () => this.schedule();
      speechSynthesis.speak(u);
      return "1";
    }
    case "speak.stop":
      if (typeof speechSynthesis !== "undefined") speechSynthesis.cancel();
      return "1";
    case "speaking":
      return typeof speechSynthesis !== "undefined" && speechSynthesis.speaking ? "1" : "0";
    case "attention": {
      if (document.hasFocus()) return "1";
      const was = document.title;
      let on = false;
      clearInterval(st.blink);
      st.blink = setInterval(() => {
        if (document.hasFocus()) { clearInterval(st.blink); document.title = was; return; }
        on = !on;
        document.title = on ? "\u2022 " + (arg || was) : was;
      }, 900);
      return "1";
    }
    case "pick": {
      // the browser's own file chooser (the click that asked is still fresh)
      const o = json();
      const inp = document.createElement("input");
      inp.type = "file";
      if (o.accept) inp.accept = o.accept;
      if (o.multiple) inp.multiple = true;
      if (o.folder) inp.webkitdirectory = true;
      inp.style.display = "none";
      st.pick = "";
      inp.addEventListener("change", async () => {
        const paths = [];
        for (const f of inp.files) {
          const p = "/tmp/opened/" + (f.webkitRelativePath || f.name).replace(/[\\]/g, "_");
          await this.rt.fs.addGiven(p, f);
          paths.push(p);
        }
        st.pick = paths.length ? paths.join("\n") : "\u0001";
        inp.remove();
        this.schedule();
      });
      inp.addEventListener("cancel", () => { st.pick = "\u0001"; inp.remove(); this.schedule(); });
      document.body.appendChild(inp);
      inp.click();
      return "1";
    }
    case "pick.result": {
      const r = st.pick || "";
      if (r) st.pick = "";
      return r;
    }
    case "fullscreen":
      return this.fullScreen(arg === "1");
    case "beep": {
      if (typeof AudioContext === "undefined") return "0";
      const c = st.beepCtx = st.beepCtx || new AudioContext();
      const o = c.createOscillator(), g = c.createGain();
      o.frequency.value = 880;
      g.gain.setValueAtTime(0.25, c.currentTime);
      g.gain.exponentialRampToValueAtTime(0.001, c.currentTime + 0.12);
      o.connect(g).connect(c.destination);
      o.start();
      o.stop(c.currentTime + 0.13);
      return "1";
    }
    case "canplay": {
      const v = document.createElement("video");
      return v.canPlayType && v.canPlayType(arg) ? "1" : "0";
    }
    case "print": {
      // a PDF in a frame of its own, printed by the browser (its print dialog)
      const n = this.rt.fs.nodes.get(this.rt.fs.norm(arg));
      if (!n || n.dir || !this.rt.fs.load(n)) return "0";
      const url = URL.createObjectURL(this.rt.fs.blobOf(n, "application/pdf"));
      const f = document.createElement("iframe");
      f.style.cssText = "position:fixed;right:0;bottom:0;width:1px;height:1px;border:0;opacity:0";
      f.onload = () => {
        setTimeout(() => {
          try { f.contentWindow.focus(); f.contentWindow.print(); }
          catch (e) { window.open(url, "_blank"); }         // (a browser that will not print a frame: the PDF in a tab)
          setTimeout(() => { f.remove(); URL.revokeObjectURL(url); }, 60000);
        }, 300);
      };
      f.src = url;
      document.body.appendChild(f);
      return "1";
    }
    // ---- updates (retroui/update): the newest build through the service
    // worker, the page loaded again with it ----
    case "update.web": {
      if (!nav.serviceWorker || !nav.serviceWorker.getRegistration) return "0";
      nav.serviceWorker.getRegistration().then((reg) => {
        if (!reg) { location.reload(); return; }
        nav.serviceWorker.addEventListener("controllerchange", () => location.reload(), { once: true });
        reg.update().then(() => { if (!reg.installing && !reg.waiting) location.reload(); })
          .catch(() => location.reload());
      });
      return "1";
    }
    case "update.reload":
      setTimeout(() => location.reload(), 50);
      return "1";
    // ---- signing in (retroui/oauth): the sign-in page in a window of its
    // own; oauth.html (beside the page) posts back where it came to ----
    case "page.url":
      try { return new URL(arg, document.baseURI).href; } catch (e) { return ""; }
    // ---- the page's own place in its address: what comes after # (`pageLink`) ----
    case "page.hash":
      try { return decodeURI(location.hash.slice(1)); } catch (e) { return location.hash.slice(1); }
    case "page.sethash": {
      // (arg: "1" or "0" -- a step Back goes back to --, a space, then the link)
      const step = arg.charAt(0) === "1";
      const h = arg.slice(2);
      const to = location.pathname + location.search + (h ? "#" + encodeURI(h) : "");
      try {
        if (step) history.pushState(null, "", to); else history.replaceState(null, "", to);
      } catch (e) { return "0"; }
      return "1";
    }
    case "oauth.open": {
      const id = (st.nextSignIn = (st.nextSignIn || 0) + 1);
      const w = typeof window !== "undefined" ? window.open(arg, "retro-signin-" + id, "popup,width=520,height=680") : null;
      if (!w) return "0";
      (st.signIns = st.signIns || new Map()).set(id, { w, got: "" });
      if (!st.signInHooked) {
        // (the answer: posted by oauth.html to its opener, and on a
        // BroadcastChannel -- a page kept apart for threads has no opener
        // once the window went to the sign-in's site)
        st.signInHooked = true;
        const take = (q) => {
          const all = [...st.signIns.values()].filter((v) => !v.got);
          if (all.length) all[all.length - 1].got = q || "?";
          this.schedule();
        };
        window.addEventListener("message", (e) => {
          if (e.origin === location.origin && e.data && e.data.retroSignIn != null) take(e.data.retroSignIn);
        });
        try { new BroadcastChannel("retro-signin").onmessage = (e) => take(e.data); } catch (e) {}
      }
      return String(id);
    }
    case "oauth.result": {
      const s = st.signIns && st.signIns.get(+arg);
      if (!s) return "\x01";
      if (s.got) { st.signIns.delete(+arg); return s.got; }
      // (closed by the user; a window cut off from an isolated page says
      // closed while it is open: there the time it has decides)
      if (s.w.closed && !self.crossOriginIsolated) { st.signIns.delete(+arg); return "\x01"; }
      return "";
    }
    case "oauth.close": {
      const s = st.signIns && st.signIns.get(+arg);
      if (s) { try { s.w.close(); } catch (e) {} st.signIns.delete(+arg); }
      return "1";
    }
    // ---- WebSockets (chat: XMPP over a WebSocket, retroui/xmpp): what
    // comes kept until the program takes it ----
    case "ws.open": {
      if (typeof WebSocket === "undefined") return "0";
      const id = (st.nextWs = (st.nextWs || 0) + 1);
      const w = { got: [], state: "connecting" };
      (st.ws = st.ws || new Map()).set(id, w);
      try {
        w.s = new WebSocket(arg, /xmpp/i.test(arg) ? "xmpp" : undefined);
        w.s.onopen = () => { w.state = "open"; };
        w.s.onmessage = (e) => { w.got.push(typeof e.data === "string" ? e.data : ""); this.schedule(); };
        w.s.onclose = () => { w.state = "closed"; this.schedule(); };
        w.s.onerror = () => { w.state = "closed"; };
      } catch (e) { w.state = "closed"; }
      return String(id);
    }
    case "ws.state": {
      const w = st.ws && st.ws.get(+arg);
      return w ? w.state : "closed";
    }
    case "ws.send": {
      const i = arg.indexOf("\n"), w = st.ws && st.ws.get(+arg.slice(0, i));
      if (!w || w.state !== "open") return "0";
      w.s.send(arg.slice(i + 1));
      return "1";
    }
    case "ws.recv": {
      const w = st.ws && st.ws.get(+arg);
      if (!w) return "\x01";
      if (w.got.length) return w.got.splice(0).join("");
      return w.state === "closed" ? "\x01" : "";
    }
    case "ws.close": {
      const w = st.ws && st.ws.get(+arg);
      if (w) { try { w.s.close(); } catch (e) {} st.ws.delete(+arg); }
      return "1";
    }
    // ---- screen readers: the window's controls mirrored as ARIA ----
    case "access.on":
      return this.rt.opts.accessible === false ? "0" : "1";
    case "access.take":
      return (st.accessAsked || []).splice(0).join("\n");
    case "access.say": {
      this.accessSay(arg, true);
      return "1";
    }
    case "installed":
      return typeof matchMedia !== "undefined" && matchMedia("(display-mode: standalone)").matches ? "1" : "0";
    // ---- (0.99.63) the microphone as it comes (retroui/soundstream): an AudioWorklet's pieces of 10 ms, kept until
    // the program takes them, written into its memory as 16-bit numbers ----
    case "mic.open": {
      if (!nav.mediaDevices || !nav.mediaDevices.getUserMedia || typeof AudioContext === "undefined") return "0";
      const [rate, ch, call, keep] = String(arg).split(" ").map(Number);
      const id = (st.nextMic = (st.nextMic || 0) + 1);
      const mic = { state: "waiting", q: [], n: 0, at: 0, lost: 0, ch, part: 0 };
      (st.mics = st.mics || new Map()).set(id, mic);
      // (`f`: samples, the channels one beside the other, `step` of them for one of the program's)
      const came = (f, step) => {
        let out;
        const n = f.length / ch;
        if (step === 1) {
          out = new Int16Array(f.length);
          for (let i = 0; i < f.length; i++) out[i] = Math.max(-32768, Math.min(32767, f[i] * 32767));
        } else {
          // (a browser that keeps the device's rate: between the two samples each place is)
          const l = [];
          let p = mic.part;
          for (; p < n - 1; p += step) {
            const i = Math.floor(p), k = p - i;
            for (let c = 0; c < ch; c++) {
              const a = i < 0 ? (mic.last ? mic.last[c] : f[c]) : f[i * ch + c];
              l.push(Math.max(-32768, Math.min(32767, (a + (f[(i + 1) * ch + c] - a) * k) * 32767)));
            }
          }
          mic.part = p - n;
          mic.last = f.slice((n - 1) * ch);
          out = Int16Array.from(l);
        }
        mic.q.push(out);
        mic.n += out.length / ch;
        while (mic.n > keep && mic.q.length > 1) {
          const k = (mic.q.shift().length - mic.at) / ch;
          mic.at = 0;
          mic.n -= k;
          mic.lost += k;
        }
      };
      const fail = (e) => {
        mic.state = e && e.name === "NotAllowedError" ? "denied" : "error " + (e && e.message || e);
        this.schedule();
      };
      nav.mediaDevices.getUserMedia({ audio: { channelCount: { ideal: ch }, echoCancellation: !!call, noiseSuppression: !!call,
                                               autoGainControl: !!call } }).then(async (stream) => {
        if (mic.closed) { stream.getTracks().forEach((t) => t.stop()); return; }
        mic.stream = stream;
        stream.getAudioTracks()[0].addEventListener("ended", () => { mic.state = "gone"; this.schedule(); });
        let ctx, src;
        try {
          ctx = new AudioContext({ sampleRate: rate, latencyHint: "interactive" });
          src = ctx.createMediaStreamSource(stream);
        } catch (e) {
          // (Firefox joins no microphone to a context of another rate than its own)
          if (ctx) ctx.close().catch(() => {});
          ctx = new AudioContext({ latencyHint: "interactive" });
          src = ctx.createMediaStreamSource(stream);
        }
        mic.ctx = ctx;
        const step = ctx.sampleRate / rate;
        ctx.resume().catch(() => {});
        const worklet = ctx.audioWorklet && typeof AudioWorkletNode !== "undefined" &&
          await ctx.audioWorklet.addModule(scriptUrl).then(() => true, () => false);
        if (worklet) {
          const node = mic.node = new AudioWorkletNode(ctx, "retro-mic", { numberOfInputs: 1, numberOfOutputs: 0, processorOptions: { ch } });
          node.port.onmessage = (e) => { if (!mic.closed) came(e.data, step); };
          src.connect(node);
        } else {
          const node = mic.node = ctx.createScriptProcessor(1024, ch, 1);
          node.onaudioprocess = (e) => {
            if (mic.closed) return;
            const b = e.inputBuffer, f = new Float32Array(b.length * ch);
            for (let c = 0; c < ch; c++) {
              const d = b.getChannelData(Math.min(c, b.numberOfChannels - 1));
              for (let i = 0; i < b.length; i++) f[i * ch + c] = d[i];
            }
            came(f, step);
          };
          src.connect(node);
          node.connect(ctx.destination);
        }
        if (mic.closed) { ctx.close().catch(() => {}); return; }
        mic.state = "ok";
        this.schedule();
      }).catch(fail);
      return String(id);
    }
    case "mic.take": {
      // (arg: which, where in the program's memory, how many frames there is room for; the answer: how many were
      // written, how many were let go of since, how it is)
      const [id, at, most] = String(arg).split(" ").map(Number);
      const mic = st.mics && st.mics.get(id);
      if (!mic) return "0 0 gone";
      if (mic.ctx && mic.ctx.state === "suspended" && typeof navigator !== "undefined" && navigator.userActivation &&
          navigator.userActivation.hasBeenActive) mic.ctx.resume().catch(() => {});
      const room = most * mic.ch, out = new Int16Array(this.rt.mem.buffer, at, room);
      let n = 0;
      while (n < room && mic.q.length) {
        const b = mic.q[0], k = Math.min(room - n, b.length - mic.at);
        out.set(b.subarray(mic.at, mic.at + k), n);
        n += k;
        mic.at += k;
        if (mic.at >= b.length) { mic.q.shift(); mic.at = 0; }
      }
      mic.n -= n / mic.ch;
      const lost = mic.lost;
      mic.lost = 0;
      return n / mic.ch + " " + lost + " " + mic.state;
    }
    case "mic.close": {
      const mic = st.mics && st.mics.get(+arg);
      if (!mic) return "0";
      mic.closed = true;
      st.mics.delete(+arg);
      if (mic.node) { if (mic.node.port) mic.node.port.onmessage = null; try { mic.node.disconnect(); } catch (e) {} }
      if (mic.stream) mic.stream.getTracks().forEach((t) => t.stop());
      if (mic.ctx) mic.ctx.close().catch(() => {});
      return "1";
    }
    // ---- (0.99.63) live video (retroui/livevideo): the browser's decoder fed a packet at a time, its newest picture
    // kept as the kit's pixels until a frame takes it ----
    case "live.can": {
      const can = st.liveCan = st.liveCan || ["", ""], k = +arg ? 1 : 0;
      if (can[k] === "") {
        can[k] = "0";
        if (typeof VideoDecoder === "function")
          VideoDecoder.isConfigSupported({ codec: k ? "hev1.1.6.L93.B0" : "avc1.42E01E", optimizeForLatency: true })
            .then((r) => { if (r.supported) { can[k] = "1"; this.schedule(); } }).catch(() => {});
      }
      return can[k];
    }
    case "live.open": {
      if (typeof VideoDecoder !== "function" || typeof EncodedVideoChunk !== "function") return "0";
      const id = (st.nextLive = (st.nextLive || 0) + 1);
      (st.lives = st.lives || new Map()).set(id, { which: +arg ? "H.265" : "H.264", codec: "", d: null, at: new Map(), pictures: 0, n: 0,
        w: 0, h: 0, px: null, spare: null, fresh: false, ms: 0, err: "", next: null, copying: false });
      return String(id);
    }
    case "live.feed": {
      // (arg: which, the parameter sets' place and length, the packet's, 1 for a key picture, its number, its codec)
      const a = String(arg).split(" "), v = st.lives && st.lives.get(+a[0]);
      if (!v) return "0";
      const head = +a[2], len = +a[4], key = a[5] === "1", n = +a[6];
      // (one copied at a time; those that came meanwhile but the newest are let go of)
      const copy = async () => {
        v.copying = true;
        while (v.next && !v.closed) {
          const f = v.next;
          v.next = null;
          const w = f.displayWidth, h = f.displayHeight, r = f.visibleRect;
          const b = v.spare && v.spare.length === w * h * 4 ? v.spare : new Uint8Array(w * h * 4);
          let ok = false;
          v.spare = null;
          if (!v.noCopy && r && r.width === w && r.height === h) {
            try {
              await f.copyTo(b, { format: "BGRA", layout: [{ offset: 0, stride: w * 4 }] });
              ok = true;
            } catch (e) { v.noCopy = true; }              // (an older browser: no other format than its own)
          }
          if (!ok) {
            if (!v.cv || v.cv.width !== w || v.cv.height !== h) {
              v.cv = new OffscreenCanvas(w, h);
              v.cx = v.cv.getContext("2d", { willReadFrequently: true });
            }
            try {
              v.cx.drawImage(f, 0, 0, w, h);
              const d = new Uint32Array(v.cx.getImageData(0, 0, w, h).data.buffer), o = new Uint32Array(b.buffer);
              for (let i = 0; i < d.length; i++) { const p = d[i]; o[i] = (p & 0xFF00FF00) | (p & 255) << 16 | (p >>> 16 & 255); }
              ok = true;
            } catch (e) { /* (this one is lost) */ }
          }
          const at = f.timestamp;
          f.close();
          if (!ok) { v.spare = b; continue; }
          v.spare = v.px;
          v.px = b; v.w = w; v.h = h; v.n = at; v.fresh = true;
          this.schedule();
        }
        v.copying = false;
      };
      const made = (frame) => {
        const t = v.at.get(frame.timestamp);
        for (const k of v.at.keys()) if (k <= frame.timestamp) v.at.delete(k);
        v.pictures++;
        if (t !== undefined) { const ms = performance.now() - t; v.ms = v.pictures < 2 ? ms : v.ms * 0.9 + ms * 0.1; }
        if (v.next) v.next.close();
        v.next = frame;
        if (!v.copying) copy();
      };
      if (key && (!v.d || v.d.state === "closed" || v.codec !== a[7])) {
        try {
          if (v.d && v.d.state !== "closed") v.d.close();
          v.d = new VideoDecoder({ output: made, error: (e) => {
            v.err = e && e.name === "NotSupportedError" ? "!This browser does not decode this " + v.which + " video." : ".";
            v.at.clear();
            this.schedule();
          } });
          v.d.configure({ codec: a[7], optimizeForLatency: true });
          v.codec = a[7];
        } catch (e) { v.err = "!This browser does not decode this " + v.which + " video."; return "0"; }
      }
      if (!v.d || v.d.state !== "configured") return "0";
      const m = new Uint8Array(this.rt.mem.buffer), data = new Uint8Array(head + len);
      if (head) data.set(m.subarray(+a[1], +a[1] + head));
      data.set(m.subarray(+a[3], +a[3] + len), head);
      v.at.set(n, performance.now());
      try { v.d.decode(new EncodedVideoChunk({ type: key ? "key" : "delta", timestamp: n, data })); }
      catch (e) { v.at.delete(n); return "0"; }
      return "1";
    }
    case "live.waiting": {
      const v = st.lives && st.lives.get(+arg);
      return v && v.d && v.d.state === "configured" ? String(v.d.decodeQueueSize) : "0";
    }
    case "live.state": {
      // (how many pictures, the newest's number, its width and height, 1 when it is new, milliseconds a picture, what
      // decodes it, "." for a decoder that stopped or "!" and why there is none)
      const v = st.lives && st.lives.get(+arg);
      if (!v) return "";
      const err = v.err;
      v.err = "";
      return [v.pictures, v.n, v.w, v.h, v.fresh ? 1 : 0, v.ms.toFixed(3), v.codec ? "WebCodecs " + v.codec : "", err].join("\t");
    }
    case "live.take": {
      const a = String(arg).split(" "), v = st.lives && st.lives.get(+a[0]);
      if (!v || !v.px || !v.fresh) return "0";
      v.fresh = false;
      new Uint8Array(this.rt.mem.buffer, +a[1], v.px.length).set(v.px);
      return "1";
    }
    case "live.close": {
      const v = st.lives && st.lives.get(+arg);
      if (!v) return "0";
      v.closed = true;
      st.lives.delete(+arg);
      if (v.next) v.next.close();
      try { if (v.d && v.d.state !== "closed") v.d.close(); } catch (e) {}
      return "1";
    }
    // ---- the camera (retroui/capture): a stream into a hidden <video>,
    // its pictures read by rw_camera_frame ----
    case "camera.list": {
      // ("id\tname\tfacing" lines; the names once the user allowed a camera)
      if (!nav.mediaDevices || !nav.mediaDevices.enumerateDevices) return "";
      if (!st.camList) {
        st.camList = "";
        nav.mediaDevices.enumerateDevices().then((ds) => {
          st.camList = ds.filter((d) => d.kind === "videoinput").map((d, i) => {
            const l = d.label || "Camera " + (i + 1);
            const f = /back|rear|environment/i.test(l) ? "back" : /front|user|face/i.test(l) ? "front" : "any";
            return (d.deviceId || String(i)) + "\t" + l + "\t" + f;
          }).join("\n");
          this.schedule();
        }).catch(() => {});
      }
      return st.camList;
    }
    case "camera.open": {
      if (!nav.mediaDevices || !nav.mediaDevices.getUserMedia) return "0";
      const o = json();
      const id = (st.nextCam = (st.nextCam || 0) + 1);
      const cam = { state: "waiting", v: document.createElement("video"), frames: 0, seen: 0 };
      cam.v.muted = true;
      cam.v.playsInline = true;
      (st.cams = st.cams || new Map()).set(id, cam);
      const video = { width: { ideal: o.width || 1280 }, height: { ideal: o.height || 720 } };
      if (o.id) video.deviceId = { exact: o.id };
      else if (o.facing === "front") video.facingMode = "user";
      else if (o.facing === "back") video.facingMode = "environment";
      nav.mediaDevices.getUserMedia({ video, audio: false }).then((stream) => {
        if (cam.closed) { stream.getTracks().forEach((t) => t.stop()); return; }
        cam.stream = stream;
        cam.v.srcObject = stream;
        const tick = () => {
          if (cam.closed) return;
          cam.frames++;
          this.schedule();
          if (cam.v.requestVideoFrameCallback) cam.v.requestVideoFrameCallback(tick);
          else setTimeout(tick, 33);
        };
        cam.v.play().then(() => { cam.state = "ok"; tick(); }).catch((e) => { cam.state = "error " + e.message; });
        st.camList = null;                    // (the names, now that it is allowed)
      }).catch((e) => {
        cam.state = e && e.name === "NotAllowedError" ? "denied" : "error " + (e && e.message || e);
        this.schedule();
      });
      return String(id);
    }
    case "camera.state": {
      const cam = st.cams && st.cams.get(+arg);
      return cam ? cam.state : "none";
    }
    // (0.99.59) what the camera lets the page set, as Android's ("zoomMin\tzoomMax\ttorch\tfocus\tevMin\tevMax\tevStep\tphotoW\tphotoH")
    case "camera.caps": {
      const cam = st.cams && st.cams.get(+arg);
      const t = cam && cam.stream && cam.stream.getVideoTracks()[0];
      if (!t || !t.getCapabilities) return "";
      const c = t.getCapabilities() || {}, may = nav.mediaDevices.getSupportedConstraints();
      if (cam.photo === undefined) {
        cam.photo = null;
        if (typeof ImageCapture !== "undefined") {
          try {
            cam.shot = new ImageCapture(t);
            cam.shot.getPhotoCapabilities().then((p) => { cam.photo = p; this.schedule(); }).catch(() => {});
          } catch (e) { cam.shot = null; }
        }
      }
      const p = cam.photo || {}, z = c.zoom, ev = c.exposureCompensation, modes = c.focusMode || [];
      const point = may.pointsOfInterest && (modes.includes("single-shot") || modes.includes("continuous"));
      return [z ? z.min : 1, z ? z.max : 1, c.torch || (p.fillLightMode || []).includes("flash") ? 1 : 0, point ? 1 : 0,
              ev ? ev.min : 0, ev ? ev.max : 0, ev ? ev.step : 0,
              p.imageWidth ? p.imageWidth.max : 0, p.imageHeight ? p.imageHeight.max : 0].join("\t");
    }
    case "camera.set": {
      const [id, what, value] = String(arg).split("\t");
      const cam = st.cams && st.cams.get(+id);
      const t = cam && cam.stream && cam.stream.getVideoTracks()[0];
      if (!t || !t.applyConstraints || !t.getCapabilities) return "0";
      const c = t.getCapabilities() || {}, now = cam.set = cam.set || {};
      if (what === "zoom" && c.zoom) now.zoom = Math.min(c.zoom.max, Math.max(c.zoom.min, +value));
      else if (what === "flash") {
        cam.flash = value === "on" ? "flash" : value === "auto" ? "auto" : "off";
        if (!c.torch) return "1";
        now.torch = value === "torch";
      } else if (what === "exposure" && c.exposureCompensation) {
        const e = c.exposureCompensation;
        now.exposureCompensation = Math.min(e.max, Math.max(e.min, +value));
      } else if (what === "focus") {
        const at = value ? value.split(" ").map(Number) : null, modes = c.focusMode || [];
        if (at) now.pointsOfInterest = [{ x: at[0], y: at[1] }]; else delete now.pointsOfInterest;
        const m = at && modes.includes("single-shot") ? "single-shot" : "continuous";
        if (modes.includes(m)) now.focusMode = m;
      } else return "0";
      // (each asked for by itself: one the camera refuses does not take the others with it)
      t.applyConstraints({ advanced: Object.keys(now).map((k) => ({ [k]: now[k] })) }).catch(() => {});
      return "1";
    }
    case "camera.photo": {
      const i = arg.indexOf("\t"), cam = st.cams && st.cams.get(+arg.slice(0, i)), path = arg.slice(i + 1);
      if (!cam || !cam.shot || !cam.photo || !cam.photo.imageWidth || !/\.jpe?g$/i.test(path)) return "0";
      const o = { imageWidth: cam.photo.imageWidth.max, imageHeight: cam.photo.imageHeight.max };
      if (cam.flash && (cam.photo.fillLightMode || []).includes(cam.flash)) o.fillLightMode = cam.flash;
      const take = (how) => cam.shot.takePhoto(how).then((b) => b.arrayBuffer().then((d) => {
        const u = new Uint8Array(d);
        if (u.length < 4 || u[0] !== 0xff || u[1] !== 0xd8) throw new Error("not a JPEG");
        this.rt.fs.writeWhole(path, u);
        cam.shotDone = path;
        this.schedule();
      }));
      // (a camera that will not take it so: as it does by itself; not at all: the view's next picture)
      take(o).catch(() => take()).catch(() => { cam.shotDone = "\t"; this.schedule(); });
      return "1";
    }
    case "camera.photoDone": {
      const cam = st.cams && st.cams.get(+arg), r = cam && cam.shotDone || "";
      if (r) cam.shotDone = "";
      return r;
    }
    case "camera.close": {
      const cam = st.cams && st.cams.get(+arg);
      if (cam) {
        cam.closed = true;
        if (cam.stream) cam.stream.getTracks().forEach((t) => t.stop());
        cam.v.srcObject = null;
        st.cams.delete(+arg);
      }
      return "1";
    }
    // ---- the microphone: its sound kept as 16-bit WAV, written to the
    // app's file when it stops ----
    case "mic.start": {
      if (!nav.mediaDevices || !nav.mediaDevices.getUserMedia || st.mic) return "0";
      const mic = st.mic = { path: arg, state: "waiting", chunks: [], level: 0, rate: 44100, t0: 0 };
      nav.mediaDevices.getUserMedia({ audio: { channelCount: 1, echoCancellation: false }, video: false }).then((stream) => {
        if (mic.stopped) { stream.getTracks().forEach((t) => t.stop()); return; }
        const ctx = new AudioContext();
        const src = ctx.createMediaStreamSource(stream);
        const node = ctx.createScriptProcessor(4096, 1, 1);
        node.onaudioprocess = (e) => {
          const d = e.inputBuffer.getChannelData(0);
          mic.chunks.push(new Float32Array(d));
          let sum = 0;
          for (let i = 0; i < d.length; i++) sum += d[i] * d[i];
          mic.level = Math.min(1, Math.sqrt(sum / d.length) * 3);
        };
        src.connect(node);
        node.connect(ctx.destination);
        Object.assign(mic, { stream, ctx, node, src, rate: ctx.sampleRate, state: "ok", t0: performance.now() });
      }).catch((e) => { mic.state = e && e.name === "NotAllowedError" ? "denied" : "none"; st.mic = null; });
      return "1";
    }
    case "mic.state":
      return st.mic ? st.mic.state : "none";
    case "mic.level":
      return st.mic ? String(st.mic.level) : "0";
    case "mic.stop": {
      const mic = st.mic;
      if (!mic) return "0";
      st.mic = null;
      mic.stopped = true;
      if (!mic.stream) return "0";
      mic.stream.getTracks().forEach((t) => t.stop());
      try { mic.node.disconnect(); mic.src.disconnect(); mic.ctx.close(); } catch (e) {}
      let n = 0;
      for (const c of mic.chunks) n += c.length;
      const wav = new Uint8Array(44 + n * 2), dv = new DataView(wav.buffer);
      const tag = (at, t) => { for (let i = 0; i < 4; i++) wav[at + i] = t.charCodeAt(i); };
      tag(0, "RIFF"); dv.setUint32(4, 36 + n * 2, true); tag(8, "WAVE"); tag(12, "fmt ");
      dv.setUint32(16, 16, true); dv.setUint16(20, 1, true); dv.setUint16(22, 1, true);
      dv.setUint32(24, mic.rate, true); dv.setUint32(28, mic.rate * 2, true);
      dv.setUint16(32, 2, true); dv.setUint16(34, 16, true); tag(36, "data"); dv.setUint32(40, n * 2, true);
      let at = 44;
      for (const c of mic.chunks)
        for (let i = 0; i < c.length; i++, at += 2) dv.setInt16(at, Math.max(-1, Math.min(1, c[i])) * 32767, true);
      this.rt.fs.writeWhole(mic.path, wav);
      return String(Math.round(n * 1000 / mic.rate));
    }
    // ---- the system's media controls (a lock screen, a headset's keys):
    // what plays, its buttons; a button pressed is asked for each frame ----
    case "media.set": {
      if (!nav.mediaSession) return "0";
      const o = json();
      try {
        // (its picture: a file of the app's, handed to the browser as a blob)
        let art = [];
        if (o.art) {
          const n = this.rt.fs.nodes.get(this.rt.fs.norm(o.art));
          if (n && !n.dir && this.rt.fs.load(n)) {
            if (st.artPath !== o.art) {
              if (st.artUrl) URL.revokeObjectURL(st.artUrl);
              st.artPath = o.art;
              st.artUrl = URL.createObjectURL(this.rt.fs.blobOf(n, /\.png$/i.test(o.art) ? "image/png" : "image/jpeg"));
            }
            art = [{ src: st.artUrl, sizes: "512x512" }];
          }
        }
        nav.mediaSession.metadata = new MediaMetadata({ title: o.title || "", artist: o.artist || "",
          album: o.album || "", artwork: art });
        nav.mediaSession.playbackState = o.playing ? "playing" : "paused";
        st.mediaPressed = st.mediaPressed || [];
        const can = { previoustrack: o.previous, nexttrack: o.next, seekto: o.seek, seekbackward: o.seek,
                      seekforward: o.seek, play: true, pause: true, stop: true };
        for (const a of Object.keys(can)) {
          try {
            nav.mediaSession.setActionHandler(a, can[a] ? (d) => {
              st.mediaPressed.push(a === "seekto" ? "seekto\t" + Math.round((d.seekTime || 0) * 1000) : a);
              this.schedule();
            } : null);
          } catch (e) {}
        }
        if (o.duration > 0 && nav.mediaSession.setPositionState)
          nav.mediaSession.setPositionState({ duration: o.duration, position: Math.min(o.position || 0, o.duration),
                                              playbackRate: 1 });
      } catch (e) { return "0"; }
      return "1";
    }
    case "media.pressed":
      return st.mediaPressed && st.mediaPressed.length ? st.mediaPressed.shift() : "";
    case "media.clear":
      if (nav.mediaSession) { nav.mediaSession.metadata = null; nav.mediaSession.playbackState = "none"; }
      return "1";
    // ---- secrets (retroui/secrets): kept in the page's storage, sealed with
    // a key the browser keeps and will not hand out (WebCrypto, AES-GCM, a
    // key that cannot be exported, in IndexedDB) ----
    case "secret.get": case "secret.set": case "secret.delete": {
      // (opened before the program started: `openSecrets`)
      const sec = st.secrets;
      if (!sec || sec.state !== "ok") return "\x01";
      const o = json();
      if (name === "secret.get") return o.key in sec.values ? "=" + sec.values[o.key] : "";
      if (name === "secret.set") sec.values[o.key] = o.value;
      else if (o.key in sec.values) delete sec.values[o.key];
      else return "1";
      this.saveSecrets(sec);
      return "1";
    }
    }
    return undefined;
  }
  // the 3D view's GPU (`retroui/webgl3d`): a WebGL 2 context of its own,
  // its objects kept here by number; what it draws is read back
  gl3(op, a, b, c, d, e, f, g, h, i) {
    let x = this.g3;
    if (!x) {
      x = this.g3 = { gl: null, objs: [null], free: [], epoch: 1, unpack: 4 };
      try {
        const cv = typeof OffscreenCanvas !== "undefined" ? new OffscreenCanvas(1, 1) : document.createElement("canvas");
        x.gl = cv.getContext("webgl2", { alpha: false, antialias: false, depth: false, stencil: false,
                                          premultipliedAlpha: false, preserveDrawingBuffer: false });
        if (x.gl) cv.addEventListener("webglcontextlost", (ev) => { ev.preventDefault(); x.epoch++; x.objs = [null]; x.free = []; });
      } catch (err) { x.gl = null; }
    }
    if (!x.gl) return 0;
    if (op === 0) return x.gl.isContextLost() ? 0 : 1;
    if (op === 1) return x.epoch;
    return this.glRun(x, op, a, b, c, d, e, f, g, h, i);
  }
  // the window's own GPU (the kit's GPU renderer, through
  // `retroui/uirelays/drivers/webgles`): the canvas's WebGL 2 context drawn
  // on as OpenGL ES 2 -- only when the page asks for it
  // (`Retro.boot({ gpu: true })`, `?gpu=1`); else the frames stay the CPU's
  glu(op, a, b, c, d, e, f, g, h, i) {
    let x = this.gu;
    if (!x) x = this.gu = { gl: null, objs: [null], free: [], epoch: 1, unpack: 4 };
    if (op === 0) this.ensureCanvas();     // (0.99.6: WebGL 2's where WebGPU did not take the canvas)
    x.gl = this.gl;
    if (op === 0) {
      if (!this.gpuWanted || !x.gl || this.glLost || x.gl.isContextLost()) return 0;
      // (presentGl's rows as they were: from the start of the memory given)
      x.gl.pixelStorei(x.gl.UNPACK_ROW_LENGTH, 0);
      x.gl.pixelStorei(x.gl.UNPACK_SKIP_PIXELS, 0);
      x.gl.pixelStorei(x.gl.UNPACK_SKIP_ROWS, 0);
      return 1;
    }
    if (op === 1) return x.epoch;
    if (!x.gl || this.glLost) return 0;
    this.guUsed = true;                 // (presentGl puts its own state back)
    return this.glRun(x, op, a, b, c, d, e, f, g, h, i);
  }
  // an OpenGL ES 2 call on a WebGL 2 context: its objects by number (0: none)
  glRun(x, op, a, b, c, d, e, f, g, h, i) {
    const gl = x.gl;
    const o = (k) => x.objs[k] || null;
    const put = (v) => {
      if (x.free.length) { const k = x.free.pop(); x.objs[k] = v; return k; }
      x.objs.push(v);
      return x.objs.length - 1;
    };
    const drop = (k) => { if (k > 0 && x.objs[k]) { x.objs[k] = null; x.free.push(k); } };
    const rt = this.rt;
    const mem = () => rt.mem.buffer;
    const shared = typeof SharedArrayBuffer !== "undefined" && mem() instanceof SharedArrayBuffer;
    const gen = (k, at, make) => { const dv = new DataView(mem()); for (let n = 0; n < k; n++) dv.setUint32(at + 4 * n, put(make()), true); };
    const del = (k, at, kill) => {
      const dv = new DataView(mem());
      for (let n = 0; n < k; n++) {
        const id = dv.getUint32(at + 4 * n, true);
        if (x.objs[id]) { kill(x.objs[id]); drop(id); }
      }
    };
    const bytes = (at, len) => shared ? new Uint8Array(mem(), at, len).slice() : new Uint8Array(mem(), at, len);
    // (a picture's bytes in memory: its rows as long as UNPACK_ALIGNMENT makes them)
    const pix = (at, w, h, fmt, typ) => {
      const ch = fmt === 0x1908 ? 4 : fmt === 0x1907 ? 3 : (fmt === 0x190A || fmt === 0x8227) ? 2 : 1;
      const sz = typ === 0x1406 ? 4 : (typ === 0x140B || typ === 0x1403) ? 2 : 1;
      const px = ch * sz, row = Math.ceil(w * px / x.unpack) * x.unpack;
      const u = bytes(at, w > 0 && h > 0 ? row * (h - 1) + w * px : 0);
      return sz === 4 ? new Float32Array(u.buffer, u.byteOffset, u.length >> 2)
           : sz === 2 ? new Uint16Array(u.buffer, u.byteOffset, u.length >> 1) : u;
    };
    const int = (at, v) => new DataView(mem()).setInt32(at, v, true);
    const num = (v) => typeof v === "boolean" ? (v ? 1 : 0) : (Number(v) | 0);
    switch (op) {
    case 2: gl.viewport(a, b, c, d); break;
    case 3: gl.clearColor(a, b, c, d); break;
    case 4: gl.clear(a); break;
    case 5: gl.enable(a); break;
    case 6: gl.disable(a); break;
    case 7: gl.blendFunc(a, b); break;
    case 8: gl.colorMask(!!a, !!b, !!c, !!d); break;
    case 9: gen(a, b, () => gl.createTexture()); break;
    case 10: del(a, b, (t) => gl.deleteTexture(t)); break;
    case 11: gl.bindTexture(a, o(b)); break;
    case 12: gl.activeTexture(a); break;
    case 13: gl.texImage2D(a, b, c, d, e, f, g, h, i ? pix(i, d, e, g, h) : null); break;
    case 14: gl.texParameteri(a, b, c); break;
    case 15: gl.pixelStorei(a, b); if (a === 0x0CF5) x.unpack = b; break;
    case 16: {
      const out = new Uint8Array(c * d * 4);
      gl.readPixels(a, b, c, d, e, f, out);
      new Uint8Array(mem(), g, out.length).set(out);
      break;
    }
    case 17: gl.useProgram(o(a)); break;
    case 18: if (o(a)) { gl.deleteProgram(o(a)); drop(a); } break;
    case 19: {
      const loc = gl.getUniformLocation(o(a), rt.str(b));
      return loc ? put(loc) : -1;
    }
    case 20: if (a > 0) gl.uniform1i(o(a), b); break;
    case 21: if (a > 0) gl.uniform1f(o(a), b); break;
    case 22: if (a > 0) gl.uniform2f(o(a), b, c); break;
    case 23: if (a > 0) gl.uniform3f(o(a), b, c, d); break;
    case 24: if (a > 0) gl.uniform4f(o(a), b, c, d, e); break;
    case 25: gen(a, b, () => gl.createBuffer()); break;
    case 26: del(a, b, (t) => gl.deleteBuffer(t)); break;
    case 27: gl.bindBuffer(a, o(b)); break;
    case 28: gl.bufferData(a, c ? bytes(c, b) : b, d); break;
    case 29: gl.vertexAttribPointer(a, b, c, !!d, e, f); break;
    case 30: gl.enableVertexAttribArray(a); break;
    case 31: gl.disableVertexAttribArray(a); break;
    case 32: gl.drawArrays(a, b, c); break;
    case 33: gl.drawElements(a, b, c, d); break;
    case 34: gen(a, b, () => gl.createFramebuffer()); break;
    case 35: del(a, b, (t) => gl.deleteFramebuffer(t)); break;
    case 36: gl.bindFramebuffer(a, o(b)); break;
    case 37: gl.framebufferTexture2D(a, b, c, o(d), e); break;
    case 38: return gl.checkFramebufferStatus(a);
    case 39: gen(a, b, () => gl.createRenderbuffer()); break;
    case 40: del(a, b, (t) => gl.deleteRenderbuffer(t)); break;
    case 41: gl.bindRenderbuffer(a, o(b)); break;
    case 42: gl.renderbufferStorage(a, b, c, d); break;
    case 43: gl.framebufferRenderbuffer(a, b, c, o(d)); break;
    case 44: gl.depthFunc(a); break;
    case 45: gl.depthMask(!!a); break;
    case 46: {
      // a program: GLSL ES 1.0 shaders (the precision put first), the
      // attributes at 0, 1... in the order named
      const sh = (kind, src) => {
        const s = gl.createShader(kind);
        gl.shaderSource(s, src);
        gl.compileShader(s);
        if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) {
          console.warn("retro: a 3D shader did not compile: " + gl.getShaderInfoLog(s));
          gl.deleteShader(s);
          return null;
        }
        return s;
      };
      const vs = sh(gl.VERTEX_SHADER, "precision highp float;\n" + rt.str(a));
      const fs = sh(gl.FRAGMENT_SHADER, "precision highp float;\n" + rt.str(b));
      if (!vs || !fs) return 0;
      const pr = gl.createProgram();
      gl.attachShader(pr, vs);
      gl.attachShader(pr, fs);
      rt.str(c).split("\n").filter((n) => n).forEach((n, k) => gl.bindAttribLocation(pr, k, n));
      gl.linkProgram(pr);
      gl.deleteShader(vs);
      gl.deleteShader(fs);
      if (!gl.getProgramParameter(pr, gl.LINK_STATUS)) {
        console.warn("retro: a 3D program did not link: " + gl.getProgramInfoLog(pr));
        gl.deleteProgram(pr);
        return 0;
      }
      return put(pr);
    }
    case 47: gl.finish(); break;
    // (the rest of OpenGL ES 2, for the GPU renderer: its own shaders and programs)
    case 48: gl.scissor(a, b, c, d); break;
    case 49: gl.texSubImage2D(a, b, c, d, e, f, g, h, pix(i, e, f, g, h)); break;
    case 50: {
      const v = gl.getParameter(a);
      if (v && typeof v === "object" && "length" in v) for (let n = 0; n < v.length; n++) int(b + 4 * n, num(v[n]));
      else int(b, num(v));
      break;
    }
    case 51: { const s = gl.createShader(a); return s ? put(s) : 0; }
    case 52: if (o(a)) gl.shaderSource(o(a), rt.str(b)); break;
    case 53: if (o(a)) gl.compileShader(o(a)); break;
    case 54: case 61: {
      const it = o(a), sh = op === 54;
      let v = 0;
      if (it && b === 0x8B84) v = ((sh ? gl.getShaderInfoLog(it) : gl.getProgramInfoLog(it)) || "").length + 1;
      else if (it) v = num(sh ? gl.getShaderParameter(it, b) : gl.getProgramParameter(it, b));
      int(c, v);
      break;
    }
    case 55: case 62: {
      const it = o(a);
      const log = it ? ((op === 55 ? gl.getShaderInfoLog(it) : gl.getProgramInfoLog(it)) || "") : "";
      const n = b > 0 && d ? rt.putStr(log, d, b) : 0;
      if (c) int(c, n);
      break;
    }
    case 56: if (o(a)) { gl.deleteShader(o(a)); drop(a); } break;
    case 57: { const p = gl.createProgram(); return p ? put(p) : 0; }
    case 58: if (o(a) && o(b)) gl.attachShader(o(a), o(b)); break;
    case 59: if (o(a)) gl.bindAttribLocation(o(a), b, rt.str(c)); break;
    case 60: if (o(a)) gl.linkProgram(o(a)); break;
    case 63: if (a > 0) { const u = bytes(c, 4 * b); gl.uniform1fv(o(a), new Float32Array(u.buffer, u.byteOffset, b)); } break;
    case 64: gl.blendColor(a, b, c, d); break;
    case 65: gl.flush(); break;
    case 66: {
      // GL_RENDERER: the GPU's own name where the browser says it
      let s;
      if (a === 0x1F01) {
        const info = gl.getExtension("WEBGL_debug_renderer_info");
        s = String((info && gl.getParameter(info.UNMASKED_RENDERER_WEBGL)) || gl.getParameter(gl.RENDERER) || "");
      } else if (a === 0x1F03) s = "GL_OES_element_index_uint GL_OES_depth24";
      else s = String(gl.getParameter(a) || "");
      return b && c > 0 ? rt.putStr(s, b, c) : textEncoder.encode(s).length;
    }
    case 67: return gl.getError();
    }
    return 0;
  }
  // screen readers: the program's tree of controls (`retroui/uirelays/access`)
  // as ARIA elements over the canvas, where each control is -- read in a
  // screen reader's browse mode, pressed by it (a click on one is the
  // control's press); the focus said in a live region as it moves
  accessTree(t, focus) {
    if (!this.aria) {
      const a = this.aria = document.createElement("div");
      a.id = "retro-access";
      a.style.cssText = "position:absolute;left:0;top:0;width:100%;height:100%;overflow:hidden;" +
                        "pointer-events:none;color:transparent;opacity:0.01";
      this.root.appendChild(a);
      const live = this.ariaLive = document.createElement("div");
      live.setAttribute("aria-live", "polite");
      live.style.cssText = "position:absolute;width:1px;height:1px;overflow:hidden;clip:rect(0 0 0 0)";
      this.root.appendChild(live);
      this.ariaEls = new Map();
      a.addEventListener("click", (e) => {
        const el = e.target.closest("[data-rid]");
        if (!el) return;
        e.preventDefault();
        const st = this.sys = this.sys || {};
        (st.accessAsked = st.accessAsked || []).push("press\t" + el.dataset.rid);
        this.schedule();
      });
    }
    const ROLES = ["region", "group", "group", "", "button", "button", "checkbox", "radio", "textbox",
      "textbox", "textbox", "combobox", "listbox", "option", "slider", "spinbutton", "progressbar",
      "scrollbar", "menubar", "menu", "menuitem", "toolbar", "status", "tablist", "tab", "tree",
      "treeitem", "grid", "row", "gridcell", "columnheader", "dialog", "link", "img", "heading",
      "separator", "tooltip", "alert"];
    const k = this.dpr();
    const nodes = t.split("\n").filter((l) => l).map((l) => l.split("\t"));
    const seen = new Set(), els = [];
    for (const f of nodes) {
      const [id, parent, role, states, x, y, w, h, name, value, help, lo, hi, now, pos, count, level, key] = f;
      let el = this.ariaEls.get(id);
      if (!el) {
        el = document.createElement(+role === 32 ? "a" : "div");
        el.dataset.rid = id;
        el.style.position = "absolute";
        this.ariaEls.set(id, el);
      }
      seen.add(id);
      els.push([el, +parent, f]);
      const st = +states, r = ROLES[+role] || "";
      const set = (a, v) => { if (v == null || v === "") el.removeAttribute(a); else if (el.getAttribute(a) !== String(v)) el.setAttribute(a, v); };
      set("role", r);
      set("aria-label", +role === 3 ? "" : name);
      if (+role === 3 || +role === 34) { if (el.textContent !== name) el.textContent = name; }
      set("aria-description", help);
      set("aria-disabled", st & 4 ? "true" : "");
      set("aria-checked", +role === 6 || +role === 7 ? (st & 16 ? "mixed" : st & 8 ? "true" : "false") : "");
      set("aria-pressed", +role === 5 ? (st & 1024 ? "true" : "false") : "");
      set("aria-selected", +role === 13 || +role === 24 || +role === 26 ? (st & 32 ? "true" : "false") : "");
      set("aria-expanded", st & 64 ? (st & 128 ? "true" : "false") : "");
      set("aria-readonly", st & 256 && (+role >= 8 && +role <= 10) ? "true" : "");
      set("aria-multiline", +role === 9 ? "true" : "");
      set("aria-modal", st & 8192 ? "true" : "");
      set("aria-keyshortcuts", key);
      set("aria-level", +level > 0 ? level : "");
      set("aria-posinset", +pos > 0 ? pos : "");
      set("aria-setsize", +count > 0 ? count : "");
      const ranged = +role === 14 || +role === 15 || +role === 16 || +role === 17;
      set("aria-valuemin", ranged ? lo : "");
      set("aria-valuemax", ranged ? hi : "");
      set("aria-valuenow", ranged ? now : "");
      set("aria-valuetext", ranged && value ? value : "");
      if (+role >= 8 && +role <= 11 && !(st & 4096)) set("aria-valuetext", value);
      el.dataset.x = x; el.dataset.y = y;
      el.style.left = "0px"; el.style.top = "0px";
      el.style.width = (w / k) + "px"; el.style.height = (h / k) + "px";
    }
    // (in their parents, each placed where its control is)
    for (const [el, parent, f] of els) {
      let p = parent >= 0 && parent < els.length ? els[parent][0] : this.aria;
      if (p === el || el.contains(p)) p = this.aria;      // (the root: its own parent)
      if (el.parentNode !== p) p.appendChild(el);
      const px = p === this.aria ? 0 : +p.dataset.x, py = p === this.aria ? 0 : +p.dataset.y;
      el.style.left = ((+f[4] - px) / k) + "px";
      el.style.top = ((+f[5] - py) / k) + "px";
    }
    for (const [id, el] of this.ariaEls) if (!seen.has(id)) { el.remove(); this.ariaEls.delete(id); }
    // the focus, said as it moves
    const fo = focus >= 0 && focus < nodes.length ? nodes[focus] : null;
    const fid = fo ? fo[0] : "";
    if (fid !== this.ariaFocus) {
      this.ariaFocus = fid;
      if (fo) {
        const r = ROLES[+fo[2]] || "";
        const val = +fo[3] & 4096 ? "" : fo[9];
        this.accessSay([fo[8], r === "textbox" ? "edit" : r, val].filter((x) => x).join(", "), false);
      }
    }
    for (const f of nodes) if (+f[2] === 37 && !this.ariaSaid?.has(f[0])) {
      (this.ariaSaid = this.ariaSaid || new Set()).add(f[0]);
      this.accessSay(f[8] + (f[9] ? ": " + f[9] : ""), true);
    }
  }
  accessSay(text, now) {
    if (!this.ariaLive) this.accessTree("", -1);
    const live = this.ariaLive;
    live.setAttribute("aria-live", now ? "assertive" : "polite");
    live.textContent = "";
    setTimeout(() => { live.textContent = text; }, 30);
  }
  // (secrets: the values sealed in localStorage with a key made once and
  // kept in IndexedDB as a CryptoKey that cannot be exported; opened
  // before the program starts, so a secret is there when it first asks)
  async secretKey(make) {
    const db = await new Promise((ok, bad) => {
      const r = indexedDB.open("retro-secrets", 1);
      r.onupgradeneeded = () => r.result.createObjectStore("keys");
      r.onsuccess = () => ok(r.result);
      r.onerror = () => bad(r.error);
    });
    const app = this.appName || "app";
    let key = await new Promise((ok, bad) => {
      const r = db.transaction("keys").objectStore("keys").get(app);
      r.onsuccess = () => ok(r.result);
      r.onerror = () => bad(r.error);
    });
    if (!key && make) {
      key = await crypto.subtle.generateKey({ name: "AES-GCM", length: 256 }, false, ["encrypt", "decrypt"]);
      await new Promise((ok, bad) => {
        const t = db.transaction("keys", "readwrite");
        t.objectStore("keys").put(key, app);
        t.oncomplete = () => ok();
        t.onerror = () => bad(t.error);
      });
    }
    db.close();
    return key;
  }
  async openSecrets() {
    const st = this.sys = this.sys || {};
    const sec = st.secrets = { state: "none", values: {}, store: "retro-secrets-" + (this.appName || "app") };
    if (typeof indexedDB === "undefined" || typeof crypto === "undefined" || !crypto.subtle) return;
    let sealed = null;
    try { sealed = localStorage.getItem(sec.store); } catch (e) { return; }
    try {
      if (sealed) {
        sec.key = await this.secretKey(false);
        const b = Uint8Array.from(atob(sealed), (c) => c.charCodeAt(0));
        if (sec.key) {
          const plain = await crypto.subtle.decrypt({ name: "AES-GCM", iv: b.subarray(0, 12) }, sec.key, b.subarray(12));
          sec.values = JSON.parse(textDecoder.decode(plain));
        }
      }
      sec.state = "ok";
    } catch (e) {
      // (sealed with a key that is gone: the site's data cleared) -- none
      sec.values = {};
      sec.state = "ok";
    }
  }
  saveSecrets(sec) {
    const plain = textEncoder.encode(JSON.stringify(sec.values));
    sec.saving = (sec.saving || Promise.resolve()).then(async () => {
      if (!sec.key) sec.key = await this.secretKey(true);
      const iv = crypto.getRandomValues(new Uint8Array(12));
      const c = new Uint8Array(await crypto.subtle.encrypt({ name: "AES-GCM", iv }, sec.key, plain));
      const all = new Uint8Array(12 + c.length);
      all.set(iv);
      all.set(c, 12);
      let bin = "";
      for (let i = 0; i < all.length; i += 32768) bin += String.fromCharCode.apply(null, all.subarray(i, i + 32768));
      try { localStorage.setItem(sec.store, btoa(bin)); } catch (e) {}
    }).catch((e) => console.warn("retro: a secret was not kept", e));
  }
  // text in the page's fonts
  measureCtx() {
    if (!this.mctx) {
      const c = typeof OffscreenCanvas !== "undefined" ? new OffscreenCanvas(16, 16) : document.createElement("canvas");
      this.mctx = c.getContext("2d");
    }
    return this.mctx;
  }
  // A <video>'s picture -- a player's, the camera's -- into the program's memory at `px`, `w` x
  // `h`, in its byte order (B, G, R, A). With WebCodecs the GPU scales it and it is read back
  // off the canvas's way, a frame late: no getImageData stall, no loop over the pixels here
  // (0.96); else drawn and read as before. 0: no new picture yet.
  frameInto(pl, v, px, w, h) {
    const rt = this.rt;
    const plain = (f) => /^(BGR|RGB)[AX]$/.test(f || "");
    if (pl.fast !== false && typeof VideoFrame === "function" && typeof createImageBitmap === "function") {
      if (!pl.busy && pl.frames !== pl.asked) {
        pl.busy = true;
        pl.asked = pl.frames;
        const n = pl.frames;
        createImageBitmap(v, { resizeWidth: w, resizeHeight: h }).then((bm) => {
          const f = new VideoFrame(bm, { timestamp: 0 });
          bm.close();
          const buf = pl.buf && pl.buf.byteLength === w * h * 4 ? pl.buf : new Uint8Array(w * h * 4);
          return f.copyTo(buf).then(() => {
            pl.fmt = f.format;
            f.close();
            Object.assign(pl, { buf, bw: w, bh: h, got: n, busy: false });
            this.schedule();
          }, (e) => { f.close(); throw e; });
        }).catch(() => { pl.fast = false; pl.busy = false; this.schedule(); });
      }
      if (pl.buf && pl.bw === w && pl.bh === h && pl.got !== pl.used && plain(pl.fmt)) {
        new Uint8Array(rt.mem.buffer, px, w * h * 4).set(pl.buf);
        if (pl.fmt[0] === "R") rt.instance.exports.retro_swap_rb(px, w * h);
        pl.used = pl.got;
        pl.seen = pl.frames;
        return w;
      }
      if (!pl.fmt || plain(pl.fmt)) return 0;           // (the first picture on its way)
      pl.fast = false;                                  // (a frame in YUV: the old way)
    }
    if (!pl.canvas || pl.canvas.width !== w || pl.canvas.height !== h) {
      pl.canvas = typeof OffscreenCanvas !== "undefined" ? new OffscreenCanvas(w, h) : document.createElement("canvas");
      pl.canvas.width = w;
      pl.canvas.height = h;
      pl.ctx = pl.canvas.getContext("2d", { willReadFrequently: true });
    }
    pl.ctx.drawImage(v, 0, 0, w, h);
    let d;
    try { d = pl.ctx.getImageData(0, 0, w, h).data; } catch (e) { pl.failed = true; return 0; }
    new Uint8Array(rt.mem.buffer, px, w * h * 4).set(d);
    rt.instance.exports.retro_swap_rb(px, w * h);       // (bytes R, G, B, A -> B, G, R, A)
    pl.seen = pl.frames;
    return w;
  }
  // pages: iframes over the canvas
  webChanged() {
    // (0.99.48: a page did something: the app takes it in its next frame)
    this.webTold = (this.webTold || 0) + 1;
    this.schedule();
  }
  page(key) {
    let p = this.pages.get(key);
    if (!p) {
      const f = document.createElement("iframe");
      f.style.cssText = "position:absolute;border:0;background:#fff;display:none";
      f.setAttribute("referrerpolicy", "strict-origin-when-cross-origin");
      // (a page in the app may run, sign in, fill forms and open windows, but never take the
      // app's own page somewhere else -- no top navigation -- nor lock the pointer, 0.96)
      f.setAttribute("sandbox", "allow-scripts allow-same-origin allow-forms allow-popups " +
                     "allow-popups-to-escape-sandbox allow-modals allow-downloads " +
                     "allow-storage-access-by-user-activation");
      p = { frame: f, url: "", title: "", progress: 0, notes: [], blocked: [], hosts: [], allow: -1 };
      f.addEventListener("load", () => {
        p.progress = 100;
        try {
          const w = f.contentWindow;
          p.title = w.document.title || "";
          p.url = w.location.href;
          // (the app's own pages: retro.post)
          if (!w.retro) w.retro = { post: (m) => { p.notes.push(String(m)); this.webChanged(); } };
          // (0.99.48: what else changes of it told too -- its title, a step in its own history --,
          // not looked for ten times a second)
          const told = () => this.webChanged();
          w.addEventListener("popstate", told);
          w.addEventListener("hashchange", told);
          for (const f of ["pushState", "replaceState"]) {
            const o = w.history[f];
            w.history[f] = function () { const r = o.apply(this, arguments); told(); return r; };
          }
          if (w.document.head) new w.MutationObserver(told).observe(w.document.head, { childList: true, subtree: true, characterData: true });
        } catch (e) { /* another site's: not ours to read */ }
        this.webChanged();
      });
      this.root.appendChild(f);
      this.pages.set(key, p);
    }
    return p;
  }
  imports(rt) {
    const self = this;
    this.rt = rt;
    if (typeof Retro !== "undefined" && Retro.glue) Retro.glue.wake = () => self.schedule();
    if (!this.messages && typeof addEventListener !== "undefined") {
      this.messages = true;
      addEventListener("message", (e) => {
        for (const p of self.pages.values())
          if (p.frame.contentWindow === e.source && e.data && e.data.retro !== undefined) {
            p.notes.push(String(e.data.retro));
            self.webChanged();
          }
      });
    }
    const str = (p) => rt.str(p);
    const text = (p, n) => decodeAt(rt.u8(), p, p + n);
    return {
      rw_window_open: (title, w, h, flags) => self.open(flags),
      rw_window_size: (out) => {
        const dv = new DataView(rt.mem.buffer);
        dv.setInt32(out, self.w, true);
        dv.setInt32(out + 4, self.h, true);
        dv.setInt32(out + 8, self.scale, true);
        // (a touch screen: a finger's drag scrolls, a long press is a right click -- as on a phone)
        dv.setInt32(out + 12, self.touchy() ? 1 : 0, true);
      },
      rw_present: (px, stride, x, y, w, h, fullW, fullH) => {
        if (self.presenter) {
          // (0.99.1: the worker puts it, from the shared memory -- nothing copied here)
          if (fullW === self.cw && fullH === self.ch) self.presenter.postMessage({ p: [px, stride, x, y, w, h, fullW, fullH] });
          return;
        }
        if (fullW !== self.canvas.width || fullH !== self.canvas.height) return;
        self.ensureCanvas();
        if (self.gp) { self.presentGpu(px, stride, x, y, w, h, fullW, fullH); return; }
        if (self.gl) { self.presentGl(px, stride, x, y, w, h, fullW, fullH); return; }
        if (!self.img || self.img.width !== w || self.img.height !== h) self.img = self.ctx2d.createImageData(w, h);
        // (the rect's bytes swapped to R, G, B, A by the program -- retro_rgba, SIMD --: copied
        // as they are, no loop over the pixels here)
        const at = rt.instance.exports.retro_rgba(px, stride, x, y, w, h);
        if (!at) return;
        self.img.data.set(new Uint8Array(rt.mem.buffer, at, w * h * 4));
        self.ctx2d.putImageData(self.img, x, y);
      },
      rw_pads: (bp, ap, most) => {
        // (the game controllers as the standard layout has them -- each one's buttons, bit 31:
        // there is one; its sticks, y down, and triggers: retroui/game's `pad`)
        const pads = typeof navigator !== "undefined" && navigator.getGamepads ? navigator.getGamepads() : [];
        const dv = new DataView(rt.mem.buffer);
        let n = 0;
        for (let i = 0; i < most; i++) {
          const g = pads[i];
          let bits = 0;
          const ax = [0, 0, 0, 0, 0, 0];
          if (g && g.connected) {
            bits = 0x80000000;
            for (let k = 0; k < Math.min(17, g.buttons.length); k++) if (g.buttons[k].pressed) bits |= 1 << k;
            for (let k = 0; k < Math.min(4, g.axes.length); k++) ax[k] = g.axes[k];
            if (g.buttons.length > 7) { ax[4] = g.buttons[6].value; ax[5] = g.buttons[7].value; }
            n = i + 1;
          }
          dv.setUint32(bp + i * 4, bits >>> 0, true);
          for (let k = 0; k < 6; k++) dv.setFloat32(ap + (i * 6 + k) * 4, ax[k], true);
        }
        return n;
      },
      rw_title: (p) => { if (typeof document !== "undefined") document.title = str(p); },
      rw_cursor: (k) => { (self.surface || self.canvas).style.cursor = CURSORS[k] || "default"; },
      rw_event: (out) => {
        const e = self.events.shift();
        if (!e) return 0;
        const dv = new DataView(rt.mem.buffer);
        const vals = [e.kind | 0, e.x | 0, e.y | 0, e.button | 0, e.clicks | 0, e.mods | 0, e.flags | 0];
        for (let i = 0; i < 7; i++) dv.setInt32(out + i * 4, vals[i], true);
        const m = rt.u8();
        m.fill(0, out + 28, out + 52);
        const s = e.key !== undefined ? e.key : (e.text || "");
        self.lastText = s;
        const b = textEncoder.encode(s);
        m.set(b.subarray(0, Math.min(b.length, 23)), out + 28);
        dv.setFloat32(out + 52, e.dx || 0, true);
        dv.setFloat32(out + 56, e.dy || 0, true);
        dv.setFloat32(out + 60, e.pressure || 0, true);
        dv.setFloat64(out + 64, e.t || 0, true);     // (0.99.30: the browser's time of it, ms)
        return 1;
      },
      rw_event_text: (p, cap) => {
        const b = textEncoder.encode(self.lastText);
        if (!p) return b.length;
        rt.u8().set(b.subarray(0, Math.min(b.length, cap)), p);
        return b.length;
      },
      rw_want_text: (code) => self.keysFor(code, false),
      rw_font_want: (p, n) => {
        // (0.99.49: a font file beside the page a letter wants: 1 on its way -- drawn in another until it
        // comes, a frame then --, 0 here, or not to be had: read as any file)
        const url = text(p, n).slice(1), f = rt.fs.nodes.get("/" + url);
        if (!f || !f.later || f.came) return 0;
        if (!f.told) { f.told = true; kitFile(rt, url).then(() => self.schedule()); }
        return 1;
      },
      rw_clip_put: (p, n) => {
        self.clip = text(p, n);
        self.clipHtml = "";
        self.clipFresh = true;
        if (navigator.clipboard && navigator.clipboard.writeText)
          navigator.clipboard.writeText(self.clip).catch(() => {});
      },
      rw_clip_put_png: (p, n) => {
        // (a picture: the browser asks no question for a write the user started)
        if (!navigator.clipboard || !navigator.clipboard.write || typeof ClipboardItem === "undefined")
          return 0;
        const blob = new Blob([rt.u8().slice(p, p + n)], { type: "image/png" });
        navigator.clipboard.write([new ClipboardItem({ "image/png": blob })]).catch(() => {});
        return 1;
      },
      rw_clip_get: (p, cap) => {
        const b = textEncoder.encode(self.clip);
        if (!p) return b.length;
        rt.u8().set(b.subarray(0, Math.min(b.length, cap)), p);
        return b.length;
      },
      rw_font_open: (size, bold, italic, mono) => {
        const css = (italic ? "italic " : "") + (bold ? "bold " : "") + size + "px " +
          (mono ? "ui-monospace, Menlo, Consolas, 'DejaVu Sans Mono', monospace"
                : "system-ui, -apple-system, 'Segoe UI', Roboto, 'Noto Sans', sans-serif");
        const c = self.measureCtx();
        c.font = css;
        const mm = c.measureText("Mgy中");
        const asc = Math.ceil(mm.fontBoundingBoxAscent || size * 0.8);
        const desc = Math.ceil(mm.fontBoundingBoxDescent || size * 0.2);
        self.fonts.push({ css, asc, desc, lh: asc + desc });
        return self.fonts.length - 1;
      },
      rw_font_metrics: (f, out) => {
        const ft = self.fonts[f], dv = new DataView(rt.mem.buffer);
        dv.setInt32(out, ft.asc, true);
        dv.setInt32(out + 4, ft.desc, true);
        dv.setInt32(out + 8, ft.lh, true);
      },
      rw_text_width: (f, p, n) => {
        const c = self.measureCtx();
        c.font = self.fonts[f].css;
        return Math.ceil(c.measureText(text(p, n)).width);
      },
      rw_text_render: (f, p, n, out, cap) => {
        const ft = self.fonts[f], s = text(p, n);
        const c = self.measureCtx();
        c.font = ft.css;
        const w = Math.max(1, Math.ceil(c.measureText(s).width)), h = ft.lh;
        if (w * h > cap) return 0;
        const cv = c.canvas;
        if (cv.width < w || cv.height < h) { cv.width = Math.max(cv.width, w); cv.height = Math.max(cv.height, h); }
        c.font = ft.css;
        c.clearRect(0, 0, w, h);
        c.fillStyle = "#fff";
        c.textBaseline = "alphabetic";
        c.fillText(s, 0, ft.asc);
        const d = c.getImageData(0, 0, w, h).data;
        const m = rt.u8();
        for (let i = 0; i < w * h; i++) m[out + i] = d[i * 4 + 3];
        return w;
      },
      rw_emoji_render: (size, ink, p, n, out, cap) => {
        // (0.99.50: an emoji in the browser's own colors, `size` pixels an em, with room round it:
        // premultiplied pixels, half as high again as its size)
        const s = text(p, n), c = self.measureCtx();
        const css = size + "px system-ui, 'Apple Color Emoji', 'Segoe UI Emoji', 'Noto Color Emoji', sans-serif";
        c.font = css;
        const w = Math.max(1, Math.ceil(c.measureText(s).width)), h = Math.ceil(size * 1.5);
        if (w * h > cap) return 0;
        const cv = c.canvas;
        if (cv.width < w || cv.height < h) { cv.width = Math.max(cv.width, w); cv.height = Math.max(cv.height, h); }
        c.font = css;
        c.clearRect(0, 0, w, h);
        c.fillStyle = "#" + (ink >>> 0).toString(16).padStart(6, "0");
        c.textBaseline = "alphabetic";
        c.fillText(s, 0, Math.round(size * 1.15));
        const d = c.getImageData(0, 0, w, h).data;
        const m = new DataView(rt.mem.buffer);
        for (let i = 0; i < w * h; i++) {
          const a = d[i * 4 + 3], k = a / 255;
          m.setUint32(out + i * 4, ((a << 24) | (Math.round(d[i * 4] * k) << 16) | (Math.round(d[i * 4 + 1] * k) << 8) |
                                    Math.round(d[i * 4 + 2] * k)) >>> 0, true);
        }
        return w;
      },
      rw_open_url: (p) => { const w = window.open(str(p), "_blank", "noopener"); return w || true ? 1 : 0; },
      rw_open_file: (p) => {
        // a file of the app's given to the user: downloaded
        const path = rt.fs.norm(str(p)), n = rt.fs.nodes.get(path);
        if (!n || n.dir || !rt.fs.load(n)) return 0;
        const a = document.createElement("a");
        a.href = URL.createObjectURL(rt.fs.blobOf(n));
        a.download = path.slice(path.lastIndexOf("/") + 1);
        document.body.appendChild(a);
        a.click();
        a.remove();
        setTimeout(() => URL.revokeObjectURL(a.href), 30000);
        return 1;
      },
      rw_text_caret: (x, y, w, h) => {
        if (!self.input) return;            // (no window yet: a test's own driver)
        const k = self.dpr();
        self.input.style.left = (x / k) + "px";
        self.input.style.top = (y / k) + "px";
        self.input.style.height = Math.max(12, h / k) + "px";
      },
      rw_audio_start: (rate, channels) => self.startAudio(rate, channels),
      rw_call: (name, arg, out, cap) => {
        // (the answer kept until it is read whole: a longer one is asked again with room for it)
        const key = str(name) + "\u0000" + str(arg);
        let b = self.lastCall && self.lastCall.key === key ? self.lastCall.bytes : null;
        if (!b) {
          let r;
          try { r = self.call(str(name), str(arg)); } catch (e) { r = undefined; }
          if (r === undefined) return -1;
          b = textEncoder.encode(String(r));
          self.lastCall = { key, bytes: b };
        }
        if (b.length >= cap) return b.length;
        rt.u8().set(b, out);
        rt.u8()[out + b.length] = 0;
        self.lastCall = null;
        return b.length;
      },
      rw_http: (meth, url, headers, body, bodyLen, timeoutMs, follow) => {
        // (it waits: the program asked as everywhere; the site must allow
        // pages of other sites, CORS)
        const x = new XMLHttpRequest();
        const id = (self.nextHttp = (self.nextHttp || 0) + 1);
        const res = { status: 0, headers: "", body: new Uint8Array(0), error: "" };
        try {
          x.open(str(meth), str(url), false);
          x.overrideMimeType("text/plain; charset=x-user-defined");
          for (const line of str(headers).split("\r\n")) {
            const i = line.indexOf(":");
            if (i <= 0) continue;
            try { x.setRequestHeader(line.slice(0, i).trim(), line.slice(i + 1).trim()); } catch (e) {}
          }
          x.send(bodyLen ? rt.u8().slice(body, body + bodyLen) : null);
          res.status = x.status;
          res.headers = x.getAllResponseHeaders();
          const t = x.responseText || "";
          const b = new Uint8Array(t.length);
          for (let i = 0; i < t.length; i++) b[i] = t.charCodeAt(i) & 255;
          res.body = b;
        } catch (e) {
          res.status = 0;
          res.error = String(e && e.message || e);
        }
        (self.http = self.http || new Map()).set(id, res);
        return id;
      },
      rw_http_part: (h, part, buf, cap) => {
        const r = self.http && self.http.get(h);
        if (!r) return 0;
        if (part === 0) return r.status;
        const b = part === 1 ? textEncoder.encode(r.headers) : part === 2 ? r.body : textEncoder.encode(r.error);
        if (!buf) return b.length;
        rt.u8().set(b.subarray(0, Math.min(b.length, cap)), buf);
        return b.length;
      },
      rw_http_free: (h) => { if (self.http) self.http.delete(h); },
      // (0.99.1) an answer as it comes (onChunk) is a thread's: its worker takes the pieces the
      // fetch worker puts in their shared ring (streamFetch); the page's own thread cannot wait
      // for one (rw_stream_ok 0: rw_http instead)
      rw_stream_ok: () => 0,
      rw_stream_open: () => 0,
      rw_stream_take: () => -3,
      rw_stream_part: () => 0,
      rw_stream_free: () => {},
      rw_image_decode: () => 0,       // (0.99.1: a thread's -- the page's own thread cannot wait)
      rw_image_take: () => {},
      // a request that does not wait (map tiles): its state asked each frame
      rw_fetch_start: (url, headers) => {
        const id = (self.nextFetch = (self.nextFetch || 0) + 1);
        const res = { status: 0, headers: "", body: new Uint8Array(0), error: "" };
        (self.fetches = self.fetches || new Map()).set(id, res);
        const h = {};
        for (const line of str(headers).split("\r\n")) {
          const i = line.indexOf(":");
          if (i > 0 && !/^user-agent$/i.test(line.slice(0, i).trim())) h[line.slice(0, i).trim()] = line.slice(i + 1).trim();
        }
        fetch(str(url), { headers: h }).then(async (r) => {
          res.body = new Uint8Array(await r.arrayBuffer());
          res.status = r.status || 200;
          self.schedule();
        }).catch((e) => { res.status = -1; res.error = String(e && e.message || e); self.schedule(); });
        return id;
      },
      rw_fetch_state: (id) => { const r = self.fetches && self.fetches.get(id); return r ? r.status : -1; },
      rw_fetch_part: (id, part, buf, cap) => {
        const r = self.fetches && self.fetches.get(id);
        if (!r) return 0;
        const b = part === 2 ? r.body : textEncoder.encode(part === 1 ? r.headers : r.error);
        if (!buf) return b.length;
        rt.u8().set(b.subarray(0, Math.min(b.length, cap)), buf);
        return b.length;
      },
      rw_fetch_free: (id) => { if (self.fetches) self.fetches.delete(id); },
      rw_page_url: (s, p, cap) => {
        // an address of the page's own site ("data/x.json") made whole
        let href = "";
        try { href = new URL(str(s), document.baseURI).href; } catch (e) { return 0; }
        const b = textEncoder.encode(href);
        if (p && b.length < cap) { rt.u8().set(b, p); rt.u8()[p + b.length] = 0; }
        return b.length;
      },
      rw_video_open: (src, video) => {
        const path = str(src);
        const v = document.createElement("video");
        v.playsInline = true;
        v.preload = "auto";
        v.crossOrigin = "anonymous";
        v.style.cssText = "position:absolute;left:0;top:0;width:1px;height:1px;opacity:0;pointer-events:none";
        let url = path;
        if (!/^(https?|blob|data):/i.test(path)) {
          const n = rt.fs.nodes.get(rt.fs.norm(path));
          if (!n || n.dir) return 0;
          // (a file the app came with: from the page's own site, streamed)
          if (n.url && n.ro) url = n.url;
          else {
            if (!rt.fs.load(n)) return 0;
            const ext = path.slice(path.lastIndexOf(".") + 1).toLowerCase();
            const type = { mp4: "video/mp4", m4v: "video/mp4", webm: "video/webm", ogv: "video/ogg",
                           mp3: "audio/mpeg", m4a: "audio/mp4", ogg: "audio/ogg", wav: "audio/wav",
                           opus: "audio/ogg" }[ext] || "";
            url = URL.createObjectURL(rt.fs.blobOf(n, type));
          }
        }
        const id = (self.nextVideo = (self.nextVideo || 0) + 1);
        const pl = { v, url, frames: 0, seen: 0, failed: false, canvas: null };
        v.addEventListener("error", () => { pl.failed = true; self.schedule(); });
        v.addEventListener("ended", () => self.schedule());
        const tick = () => { pl.frames++; self.schedule(); if (v.requestVideoFrameCallback) v.requestVideoFrameCallback(tick); };
        if (v.requestVideoFrameCallback) v.requestVideoFrameCallback(tick);
        else v.addEventListener("timeupdate", () => { pl.frames++; self.schedule(); });
        v.addEventListener("loadeddata", () => { pl.frames++; self.schedule(); });
        v.src = url;
        self.root.appendChild(v);
        (self.videos = self.videos || new Map()).set(id, pl);
        return id;
      },
      rw_video_close: (id) => {
        const pl = self.videos && self.videos.get(id);
        if (!pl) return;
        pl.v.pause();
        pl.v.removeAttribute("src");
        pl.v.load();
        pl.v.remove();
        if (pl.url.startsWith("blob:")) URL.revokeObjectURL(pl.url);
        self.videos.delete(id);
      },
      rw_video_play: (id, on) => {
        const pl = self.videos && self.videos.get(id);
        if (!pl) return;
        if (on) pl.v.play().catch(() => { pl.v.muted = true; pl.v.play().catch(() => {}); });
        else pl.v.pause();
      },
      rw_video_state: (id, out) => {
        const pl = self.videos && self.videos.get(id), dv = new DataView(rt.mem.buffer);
        const v = pl ? pl.v : null;
        const vals = v ? [(!v.paused && !v.ended) ? 1 : 0, v.ended ? 1 : 0, pl.failed ? 1 : 0,
                          Math.round(v.currentTime * 1000),
                          isFinite(v.duration) ? Math.round(v.duration * 1000) : 0,
                          pl.frames !== pl.seen && v.videoWidth > 0 ? 1 : 0] : [0, 0, 1, 0, 0, 0];
        for (let i = 0; i < 6; i++) dv.setInt32(out + i * 4, vals[i], true);
      },
      rw_video_seek: (id, ms) => {
        const pl = self.videos && self.videos.get(id);
        if (pl) pl.v.currentTime = ms / 1000;
      },
      rw_video_volume: (id, vol) => {
        const pl = self.videos && self.videos.get(id);
        if (pl) pl.v.volume = Math.max(0, Math.min(1, vol));
      },
      rw_video_rate: (id, rate) => {
        const pl = self.videos && self.videos.get(id);
        if (pl) { pl.v.defaultPlaybackRate = rate; pl.v.playbackRate = rate; pl.v.preservesPitch = true; }
      },
      rw_access: (p, n, focus) => { self.accessTree(text(p, n), focus); },
      rw_gl: (op, a, b, c, d, e, f, g, h, i) => self.gl3(op, a, b, c, d, e, f, g, h, i),
      rw_glu: (op, a, b, c, d, e, f, g, h, i) => self.glu(op, a, b, c, d, e, f, g, h, i),
      // (0.99.6) the GPU renderer's WebGPU backend (retroui/webgpu): RetroWg
      rw_wg_start: (off) => (self.wg ? self.wg.start(off) : 0),
      rw_wg_stop: () => { if (self.wg) self.wg.stop(); },
      rw_wg_info: (p, cap) => (self.wg ? rt.putStr(self.wg.name, p, cap) : 0),
      rw_wg_max_texture: () => (self.wg ? self.wg.maxTex : 0),
      rw_wg_software: () => (self.wg && self.wg.software ? 1 : 0),
      rw_wg_ready: () => (self.wg && self.wg.started && !self.wg.lost && self.wg.made ? 1 : 0),
      rw_wg_generation: () => (self.wg ? self.wg.gen : 0),
      rw_wg_calls: () => (self.wg ? self.wg.calls : 0),
      rw_wg_program: (i, vs, vl, fs, fl, bytes) => self.wg.program(i, vs, vl, fs, fl, bytes),
      rw_wg_begin: (w, h, clear) => self.wg.begin(w, h, clear),
      rw_wg_new_texture: (w, h, kind, data) => {
        const t = self.wg.newTex(w, h, kind);
        if (t && data) self.wg.update(t, kind, 0, 0, w, h, data);
        return t;
      },
      rw_wg_update_texture: (t, kind, x, y, w, h, data) => self.wg.update(t, kind, x, y, w, h, data),
      rw_wg_free_texture: (t) => self.wg.freeTex(t),
      rw_wg_target: (t, frame) => {
        const g = self.wg;
        const n = t || g.own;
        if (n !== g.target) g.endPass();
        g.target = n;
        g.targetFrame = frame !== 0;
      },
      rw_wg_clip: (x, y, w, h) => { self.wg.clip = [x, y, w, h]; },
      rw_wg_clear: (color, alpha) => self.wg.clear(color >>> 0, alpha),
      rw_wg_draw: (v, n, b, nb, mask, color, blend) => self.wg.draw(v, n, b, nb, mask, color, blend),
      rw_wg_copy_out: (x, y, w, h, dst) => self.wg.copyOut(x, y, w, h, dst),
      rw_wg_fx: (prog, src, dst, ax, ay, aw, ah, pp, np, blend) => self.wg.fx(prog, src, dst, ax, ay, aw, ah, pp, np, blend),
      rw_wg_read_back: (x, y, w, h, out) => self.wg.readBack(x, y, w, h, out),
      rw_wg_present: () => self.wg.present(),
      rw_camera_frame: (id, px, w, h) => {
        // the camera's newest picture (0: none new), its size asked first
        // (px 0: w -1 the height, else the width)
        const cam = self.sys && self.sys.cams && self.sys.cams.get(id);
        if (!cam || cam.state !== "ok" || !cam.v.videoWidth) return 0;
        const v = cam.v;
        const tw = Math.min(v.videoWidth, 1280);
        const th = Math.max(1, Math.round(v.videoHeight * tw / v.videoWidth));
        if (!px) return w === -1 ? th : tw;
        if (cam.seen === cam.frames) return 0;
        return self.frameInto(cam, v, px, w, h);
      },
      rw_video_frame: (id, px, w, h) => {
        const pl = self.videos && self.videos.get(id);
        if (!pl || !pl.v.videoWidth) return 0;
        const v = pl.v;
        const tw = Math.min(v.videoWidth, 1280);
        const th = Math.max(1, Math.round(v.videoHeight * tw / v.videoWidth));
        if (!px) return w === -1 ? th : tw;
        return self.frameInto(pl, v, px, w, h);
      },
      rw_web_show: (key, url, x, y, w, h, zoom, allow) => {
        const p = self.page(str(key)), f = p.frame, k = self.dpr(), u = str(url);
        if (allow !== p.allow) {
          p.allow = allow;
          const list = [];
          if (allow & 1) list.push("camera");
          if (allow & 2) list.push("microphone");
          if (allow & 4) list.push("geolocation");
          if (allow & 32) list.push("autoplay");     // (0.99.1: webAutoplay)
          list.push("clipboard-write", "fullscreen");
          f.setAttribute("allow", list.join("; "));
        }
        if (u && u !== p.asked) { p.asked = u; p.url = u; p.progress = 10; f.src = u; }
        f.style.left = (x / k) + "px";
        f.style.top = (y / k) + "px";
        f.style.width = (w / k) + "px";
        f.style.height = (h / k) + "px";
        f.style.zoom = zoom > 0 ? String(zoom) : "";
        f.style.display = "block";
      },
      rw_web_cut: (key, holes) => {
        // (0.99.48: the app's menu over the page left open in its frame, the page alive round it; a
        // press there is the app's. In parts of the frame's size: its zoom leaves them as they are)
        const p = self.pages.get(str(key));
        if (!p) return;
        const n = str(holes).split(" ").map(Number), w = Math.max(1, n[0]), h = Math.max(1, n[1]);
        if (n.length < 6) { p.frame.style.clipPath = ""; return; }
        const at = (x, y) => (100 * x / w).toFixed(3) + "% " + (100 * y / h).toFixed(3) + "%";
        const pts = [at(0, 0), at(w, 0), at(w, h), at(0, h), at(0, 0)];
        for (let i = 2; i + 3 < n.length; i += 4) {
          const [x, y, a, b] = n.slice(i, i + 4);
          pts.push(at(x, y), at(x + a, y), at(x + a, y + b), at(x, y + b), at(x, y), at(0, 0));
        }
        p.frame.style.clipPath = "polygon(evenodd, " + pts.join(", ") + ")";
      },
      rw_web_hide: (key) => { const p = self.pages.get(str(key)); if (p) p.frame.style.display = "none"; },
      rw_web_focus: (key) => {
        // (0.99.1: webFocus -- the keyboard to the page)
        const p = self.pages.get(str(key));
        if (p) try { p.frame.focus(); p.frame.contentWindow.focus(); } catch (e) {}
      },
      rw_web_close: (key) => {
        const k = str(key), p = self.pages.get(k);
        if (p) { p.frame.remove(); self.pages.delete(k); }
      },
      rw_web_nav: (key, what) => {
        const p = self.pages.get(str(key));
        if (!p) return;
        try {
          const w = p.frame.contentWindow;
          if (what === 0) w.history.back();
          else if (what === 1) w.history.forward();
          else if (what === 2) { p.progress = 10; w.location.reload(); }
          else if (what === 3) w.stop();
          else if (what === 4) w.print();
        } catch (e) {
          if (what === 2) { p.progress = 10; p.frame.src = p.asked; }
        }
      },
      rw_web_run: (key, js) => {
        const p = self.pages.get(str(key));
        if (!p) return;
        const code = str(js);
        try { p.frame.contentWindow.eval(code); }
        catch (e) { p.frame.contentWindow.postMessage({ retroRun: code }, "*"); }
      },
      rw_web_allow: (key, hosts) => {
        const p = self.page(str(key));
        p.hosts = str(hosts).split("\n").filter(Boolean);
      },
      rw_web_told: () => self.webTold || 0,
      rw_web_state: (key, buf, cap) => {
        const p = self.pages.get(str(key));
        if (!p) return 0;
        let back = 0;
        try { p.title = p.frame.contentWindow.document.title || p.title; p.url = p.frame.contentWindow.location.href; } catch (e) {}
        const parts = [p.url, p.title, String(p.progress), String(back), "0"];
        for (const b of p.blocked) parts.push("\u0002" + b);
        for (const n of p.notes) parts.push(n.replace(/\u0001/g, " "));
        const b = textEncoder.encode(parts.join("\u0001"));
        if (b.length > cap) return b.length;
        rt.u8().set(b, buf);
        p.notes = [];
        p.blocked = [];
        return b.length;
      },
    };
  }
}

// (the page loaded once more for threads: once a visit, so a browser that
// will not isolate it does not reload forever)
function onceIsolated() {
  try {
    if (sessionStorage.getItem("retro-isolated")) return true;
    sessionStorage.setItem("retro-isolated", "1");
    return false;
  } catch (e) { return true; }
}

// ---- starting an app built with `retrokit web` ----------------------------------------------------
// Retro.boot({ wasm: "app.wasm", name: "app", files: ["app/index.html", ...], element })

// ---- WebGPU: the GPU renderer's backend (0.99.6, retroui/webgpu) ---------------------------------
// GpuBackend written straight against WebGPU on the page's thread: the kit's shaders as WGSL made
// ahead (retroui/gpushaders), each draw's numbers in a uniform buffer at a dynamic offset, a pipeline
// for each of the few ways it draws, made the first time. Every upload and copy is recorded in the
// frame's command encoder in order with its draws (nothing written while a draw before it may still
// read it); the frame is drawn into a texture of its own kept from frame to frame -- its rows as
// OpenGL keeps them -- and onto the canvas the right way up. The device is asked for before the app
// starts (`prepare`); the canvas is the backend's only from its first frame shown, so WebGL 2 can
// take it where WebGPU is passed over. What is read back (a test's, the first frame's check) comes
// through an OffscreenCanvas of its own: WebGPU itself hands pixels back only later.

const WG_QUADS = 16384, WG_RING = 4 << 20, WG_UPLOAD = 8 << 20, WG_UNIFORM = 1 << 20;
const WG_ALPHA_WGSL = `
@group(0) @binding(0) var src: texture_2d<f32>;
struct O { off: vec2<i32> }
@group(0) @binding(1) var<uniform> o: O;
@vertex fn vs(@builtin(vertex_index) i: u32) -> @builtin(position) vec4<f32> {
  var p = array<vec2<f32>, 3>(vec2<f32>(-1.0, -1.0), vec2<f32>(3.0, -1.0), vec2<f32>(-1.0, 3.0));
  return vec4<f32>(p[i], 0.0, 1.0);
}
@fragment fn fs(@builtin(position) q: vec4<f32>) -> @location(0) vec4<f32> {
  let a = textureLoad(src, vec2<i32>(q.xy) + o.off, 0).a;
  return vec4<f32>(a, a, a, 1.0);
}`;

class RetroWg {
  constructor(web) {
    this.web = web;
    this.dev = null;
    this.name = "";
    this.software = false;
    this.maxTex = 8192;
    this.gen = 0;
    this.lost = false;
    this.started = false;
  }
  // (before the app starts: the device, asked for once -- 1.5 s at most)
  async prepare() {
    if (typeof navigator === "undefined" || !navigator.gpu) return;
    const askOnce = async () => {
      const ad = await navigator.gpu.requestAdapter({ powerPreference: "high-performance" });
      if (!ad) return null;
      const info = ad.info || (ad.requestAdapterInfo ? await ad.requestAdapterInfo() : {}) || {};
      const name = [info.vendor, info.architecture, info.device, info.description].filter((s) => s).join(" ") || "WebGPU";
      const dev = await ad.requestDevice({ requiredLimits: { maxTextureDimension2D: ad.limits.maxTextureDimension2D } });
      return { dev, name, software: !!(ad.isFallbackAdapter || info.isFallbackAdapter) ||
                                    /swiftshader|llvmpipe|lavapipe|software|basic render/i.test(name) };
    };
    const ask = () => Promise.race([askOnce().catch((e) => { console.warn("retro: no WebGPU", e); return null; }),
                                    new Promise((r) => setTimeout(() => r(null), 1500))]);
    let got = await ask();
    // (0.99.9: asked once more -- a browser that started its GPU process again just after the
    // first ask lost what it gave: "a valid external Instance reference no longer exists")
    if (!got) got = await new Promise((r) => setTimeout(r, 300)).then(ask);
    if (got) this.take(got);
  }
  take(got) {
    this.dev = got.dev;
    this.name = got.name;
    this.software = got.software;
    this.maxTex = got.dev.limits.maxTextureDimension2D;
    got.dev.onuncapturederror = (e) => console.warn("retro: WebGPU said: " + (e.error && e.error.message));
    got.dev.lost.then(() => {
      if (this.dev !== got.dev) return;
      // (the device gone: everything made again with a new one, once it comes)
      this.lost = true;
      this.made = false;
      navigator.gpu.requestAdapter().then((a) => (a ? a.requestDevice() : null)).then((d) => {
        if (!d) return;
        this.take({ dev: d, name: this.name, software: this.software });
        this.lost = false;
        this.gen++;
        if (this.started) this.make();
      }).catch(() => {});
    });
  }
  mem() { return this.web.rt.mem.buffer; }
  bytes(p, n) {
    // (WebGPU takes no view of a shared memory: copied out of one)
    const m = this.mem();
    const shared = typeof SharedArrayBuffer !== "undefined" && m instanceof SharedArrayBuffer;
    return shared ? new Uint8Array(m, p, n).slice() : new Uint8Array(m, p, n);
  }
  make() {
    // (what every frame uses: the layouts, the samplers, the rectangles' indices, the rings)
    const d = this.dev;
    const F = GPUShaderStage.FRAGMENT, V = GPUShaderStage.VERTEX;
    const ents = [];
    for (let i = 0; i < 3; i++) {
      ents.push({ binding: i, visibility: F, texture: { sampleType: "float" } });
      ents.push({ binding: i + 4, visibility: F, sampler: { type: "filtering" } });
    }
    this.bgl0 = d.createBindGroupLayout({ entries: ents });
    this.bgl1 = d.createBindGroupLayout({ entries: [{ binding: 0, visibility: V | F,
                                                       buffer: { type: "uniform", hasDynamicOffset: true } }] });
    this.layout = d.createPipelineLayout({ bindGroupLayouts: [this.bgl0, this.bgl1] });
    this.nearest = d.createSampler({ magFilter: "nearest", minFilter: "nearest" });
    this.linear = d.createSampler({ magFilter: "linear", minFilter: "linear" });
    const ix = new Uint16Array(WG_QUADS * 6);
    for (let q = 0; q < WG_QUADS; q++) {
      const b = q * 4;
      ix.set([b, b + 1, b + 2, b, b + 2, b + 3], q * 6);
    }
    this.index = d.createBuffer({ size: ix.byteLength, usage: GPUBufferUsage.INDEX | GPUBufferUsage.COPY_DST });
    d.queue.writeBuffer(this.index, 0, ix);
    this.ring = d.createBuffer({ size: WG_RING, usage: GPUBufferUsage.VERTEX | GPUBufferUsage.COPY_DST });
    this.upload = d.createBuffer({ size: WG_UPLOAD, usage: GPUBufferUsage.COPY_SRC | GPUBufferUsage.COPY_DST });
    this.uniform = d.createBuffer({ size: WG_UNIFORM, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST });
    this.ubg = d.createBindGroup({ layout: this.bgl1, entries: [{ binding: 0, resource: { buffer: this.uniform, size: 128 } }] });
    this.texs = [];
    this.groups = new Map();
    this.pipes = new Map();
    this.mods = [];
    this.dead = [];
    this.enc = null;
    this.pass = null;
    this.ringAt = this.uploadAt = this.uniAt = 0;
    this.ctx = null;
    this.own = 0;
    this.standIn = this.newTex(1, 1, 0);
    this.target = 0;
    this.made = true;
  }
  start(offscreen) {
    if (!this.dev || this.lost) return 0;
    this.offscreen = !!offscreen;
    if (!this.made) this.make();
    this.started = true;
    this.seeThrough = false;
    this.targetFrame = true;
    this.clip = [0, 0, 0, 0];
    this.calls = 0;
    return 1;
  }
  stop() {
    this.endPass();
    this.submit();
    this.started = false;
    // (the textures let go of; the device kept: WebGL 2 takes the canvas only where WebGPU never did)
    for (const t of this.texs) if (t) t.tex.destroy();
    this.made = false;
  }
  program(i, vs, vlen, fs, flen, bytes) {
    const text = (p, n) => decodeAt(new Uint8Array(this.mem()), p, p + n);
    try {
      this.mods[i] = { vs: this.dev.createShaderModule({ code: text(vs, vlen) }),
                       fs: this.dev.createShaderModule({ code: text(fs, flen) }), bytes };
      return 1;
    } catch (e) { console.warn("retro: WGSL", e); return 0; }
  }
  tex(t) { return t > 0 && t <= this.texs.length ? this.texs[t - 1] : null; }
  newTex(w, h, kind) {
    // (every kind as 8-bit RGBA: a mask's coverage in its alpha, gray and alpha as gray, gray,
    // gray, alpha, 565 made whole -- WebGPU reads no channel in another's place)
    const U = GPUTextureUsage;
    const usage = U.TEXTURE_BINDING | U.COPY_DST | U.COPY_SRC | (kind === 4 || kind === 0 ? U.RENDER_ATTACHMENT : 0);
    let tex;
    try { tex = this.dev.createTexture({ size: [w, h], format: "rgba8unorm", usage }); }
    catch (e) { return 0; }
    const x = { tex, view: tex.createView(), w, h, kind };
    let i = this.texs.indexOf(null);
    if (i < 0) { this.texs.push(x); i = this.texs.length - 1; } else this.texs[i] = x;
    if (usage & U.RENDER_ATTACHMENT) {
      // (a new one holds nothing)
      this.endPass();
      this.ensureEnc();
      this.enc.beginRenderPass({ colorAttachments: [{ view: x.view, loadOp: "clear", clearValue: [0, 0, 0, 0],
                                                     storeOp: "store" }] }).end();
    }
    return i + 1;
  }
  freeTex(t) {
    const x = this.tex(t);
    if (!x || t === this.own || t === this.standIn) return;
    this.dead.push(x.tex);              // (destroyed once the frame that may use it is sent)
    this.texs[t - 1] = null;
    this.groups.clear();
    if (this.target === t) this.target = this.own;
  }
  ensureEnc() { if (!this.enc) this.enc = this.dev.createCommandEncoder(); }
  endPass() {
    if (this.pass) { this.pass.end(); this.pass = null; }
    this.passTarget = 0;
  }
  submit() {
    this.endPass();
    if (this.enc) {
      this.dev.queue.submit([this.enc.finish()]);
      this.enc = null;
    }
    for (const t of this.dead) t.destroy();
    this.dead = [];
    this.ringAt = this.uploadAt = this.uniAt = 0;   // (written again after what was sent: in order)
  }
  room(ringBytes, uploadBytes, uniforms) {
    if (this.ringAt + ringBytes + 16 > WG_RING || this.uploadAt + uploadBytes + 256 > WG_UPLOAD ||
        this.uniAt + uniforms * 256 > WG_UNIFORM) this.submit();
  }
  update(t, kind, x, y, w, h, data) {
    const tx = this.tex(t);
    if (!tx || !data || w <= 0 || h <= 0 || x < 0 || y < 0 || x + w > tx.w || y + h > tx.h) return;
    const bpp = kind === 1 ? 1 : (kind === 2 || kind === 3) ? 2 : 4;
    const src = new Uint8Array(this.mem(), data, w * h * bpp);
    const pitch = Math.ceil(w * 4 / 256) * 256;
    const buf = new Uint8Array(pitch * h);
    for (let j = 0; j < h; j++) {
      const o = j * pitch, s = j * w * bpp;
      if (kind === 1) {
        for (let i = 0; i < w; i++) buf[o + i * 4 + 3] = src[s + i];
      } else if (kind === 3) {
        for (let i = 0; i < w; i++) {
          const g = src[s + i * 2];
          buf[o + i * 4] = buf[o + i * 4 + 1] = buf[o + i * 4 + 2] = g;
          buf[o + i * 4 + 3] = src[s + i * 2 + 1];
        }
      } else if (kind === 2) {
        for (let i = 0; i < w; i++) {
          const v = src[s + i * 2] | (src[s + i * 2 + 1] << 8);
          buf[o + i * 4] = ((v >> 11) & 31) * 255 / 31;
          buf[o + i * 4 + 1] = ((v >> 5) & 63) * 255 / 63;
          buf[o + i * 4 + 2] = (v & 31) * 255 / 31;
          buf[o + i * 4 + 3] = 255;
        }
      } else buf.set(src.subarray(s, s + w * 4), o);
    }
    let from = this.upload, at;
    if (buf.byteLength + 256 > WG_UPLOAD) {
      from = this.dev.createBuffer({ size: buf.byteLength, usage: GPUBufferUsage.COPY_SRC | GPUBufferUsage.COPY_DST });
      this.dev.queue.writeBuffer(from, 0, buf);
      this.dead.push(from);
      at = 0;
    } else {
      this.room(0, buf.byteLength, 0);
      at = this.uploadAt;
      this.dev.queue.writeBuffer(this.upload, at, buf);
      this.uploadAt = Math.ceil((at + buf.byteLength) / 256) * 256;
    }
    this.endPass();
    this.ensureEnc();
    this.enc.copyBufferToTexture({ buffer: from, offset: at, bytesPerRow: pitch, rowsPerImage: h },
                                 { texture: tx.tex, origin: [x, y] }, [w, h]);
  }
  pipe(prog, pk, rgba, screen) {
    const key = prog * 64 + pk * 4 + (rgba ? 1 : 0) + (screen ? 2 : 0);
    let p = this.pipes.get(key);
    if (p) return p;
    const m = this.mods[prog];
    if (!m) return null;
    const buffers = prog === 0
      ? [{ arrayStride: 40, attributes: [{ shaderLocation: 0, offset: 0, format: "float32x2" },
                                         { shaderLocation: 1, offset: 8, format: "float32x2" },
                                         { shaderLocation: 2, offset: 16, format: "unorm8x4" },
                                         { shaderLocation: 3, offset: 20, format: "unorm8x4" },
                                         { shaderLocation: 4, offset: 24, format: "float32x4" }] }]
      : [{ arrayStride: 8, attributes: [{ shaderLocation: 0, offset: 0, format: "float32x2" }] }];
    const f = (s, d) => ({ srcFactor: s, dstFactor: d, operation: "add" });
    const blend = [
      { color: f("src-alpha", "one-minus-src-alpha"), alpha: f("src-alpha", "one-minus-src-alpha") },   // over
      { color: f("src-alpha", "one-minus-src-alpha"), alpha: f("one", "one-minus-src-alpha") },         // over, see-through
      { color: f("constant", "one-minus-src"), alpha: f("constant", "one-minus-src-alpha") },           // text in colour strips
      undefined,                                                                                         // copy
      { color: f("zero", "one-minus-src-alpha"), alpha: f("zero", "one-minus-src-alpha") },             // keep out
      { color: f("one", "one"), alpha: f("one", "one") }][pk];                                           // add
    const C = GPUColorWrite;
    p = this.dev.createRenderPipeline({
      layout: this.layout,
      vertex: { module: m.vs, entryPoint: "main", buffers },
      fragment: { module: m.fs, entryPoint: "main",
                  targets: [{ format: screen ? this.format : "rgba8unorm", blend,
                              writeMask: rgba ? C.ALL : (C.RED | C.GREEN | C.BLUE) }] },
      primitive: { topology: "triangle-list", cullMode: "none" } });
    this.pipes.set(key, p);
    return p;
  }
  group(a, b, c, linear) {
    const key = a + "," + b + "," + c + "," + (linear ? 1 : 0);
    let g = this.groups.get(key);
    if (g) return g;
    const v = (t) => this.tex(t).view;
    g = this.dev.createBindGroup({ layout: this.bgl0, entries: [
      { binding: 0, resource: v(a) }, { binding: 4, resource: this.nearest },
      { binding: 1, resource: v(b) }, { binding: 5, resource: this.nearest },
      { binding: 2, resource: v(c) }, { binding: 6, resource: linear ? this.linear : this.nearest }] });
    this.groups.set(key, g);
    return g;
  }
  sampled(t) { return (!this.tex(t) || t === this.target) ? this.standIn : t; }
  beginPass(clear) {
    const t = this.tex(this.target);
    if (!t) return false;
    if (this.pass && this.passTarget === this.target && !clear) return true;
    this.endPass();
    this.ensureEnc();
    this.pass = this.enc.beginRenderPass({ colorAttachments: [{ view: t.view, loadOp: clear ? "clear" : "load",
                                                               clearValue: clear || [0, 0, 0, 0], storeOp: "store" }] });
    this.passTarget = this.target;
    return true;
  }
  rects(full) {
    const t = this.tex(this.target);
    let [cx, cy, cw, ch] = this.clip;
    let s = [0, 0, t.w, t.h];
    if (!full && cw > 0 && ch > 0) {
      // (in its rows, from the bottom: as OpenGL keeps them)
      const x0 = Math.min(Math.max(cx, 0), t.w), x1 = Math.min(Math.max(cx + cw, x0), t.w);
      const y0 = Math.min(Math.max(t.h - cy - ch, 0), t.h), y1 = Math.min(Math.max(t.h - cy, y0), t.h);
      s = [x0, y0, x1 - x0, y1 - y0];
    }
    this.pass.setViewport(0, 0, t.w, t.h, 0, 1);
    this.pass.setScissorRect(s[0], s[1], s[2], s[3]);
    return s[2] > 0 && s[3] > 0;
  }
  numbers(block) {
    // (a draw's numbers: 256 bytes apart in the uniform ring)
    const at = this.uniAt;
    this.dev.queue.writeBuffer(this.uniform, at, block.buffer, block.byteOffset, Math.min(block.byteLength, 128));
    this.uniAt += 256;
    return at;
  }
  frameRgba() { return !this.targetFrame || this.seeThrough; }
  begin(w, h, clear) {
    if (!this.started || this.lost || !this.made) return 0;
    this.seeThrough = clear !== 0;
    const o = this.tex(this.own);
    if (!o || o.w !== w || o.h !== h) {
      if (o) { this.dead.push(o.tex); this.texs[this.own - 1] = null; this.groups.clear(); }
      this.own = this.newTex(w, h, 4);
      if (!this.own) return 0;
    }
    this.target = this.own;
    this.targetFrame = true;
    this.clip = [0, 0, 0, 0];
    return 1;
  }
  draw(vp, n, bp, nb, mask, color, blend) {
    this.calls = 0;
    if (!this.started || this.lost || n <= 0) return;
    const vbytes = n * 40;                  // (a corner's 40 bytes: Vtx, with its shape's numbers, 0.99.11)
    this.room(vbytes, 0, 1);
    const at = this.ringAt;
    this.dev.queue.writeBuffer(this.ring, at, this.bytes(vp, vbytes));
    this.ringAt = Math.ceil((at + vbytes) / 16) * 16;
    if (!this.beginPass(null)) return;
    const visible = this.rects(false);
    const t = this.tex(this.target);
    const u = this.numbers(new Float32Array([2 / t.w, 2 / t.h]));
    if (!visible) return;
    const pass = this.pass;
    pass.setVertexBuffer(0, this.ring, at, vbytes);
    pass.setIndexBuffer(this.index, "uint16");
    pass.setBindGroup(1, this.ubg, [u]);
    const dv = new DataView(this.mem(), bp, nb * 20);
    const mt = this.sampled(mask), ct = this.sampled(color);
    const rgba = this.frameRgba();
    let now = null;
    for (let i = 0; i < nb; i++) {
      const first = dv.getInt32(i * 20, true), count = dv.getInt32(i * 20 + 4, true);
      if (count <= 0) continue;
      const tex = dv.getUint32(i * 20 + 8, true), lin = dv.getUint8(i * 20 + 12) !== 0, lcd = dv.getUint32(i * 20 + 16, true);
      const pk = blend === 1 ? 3 : blend === 2 ? 4 : blend === 3 ? 5 : lcd ? 2 : this.seeThrough ? 1 : 0;
      const p = this.pipe(0, pk, rgba, false);
      if (!p) continue;
      if (p !== now) { pass.setPipeline(p); now = p; }
      if (pk === 2) pass.setBlendConstant([((lcd >> 16) & 255) / 255, ((lcd >> 8) & 255) / 255, (lcd & 255) / 255, 1]);
      pass.setBindGroup(0, this.group(mt, ct, this.sampled(tex), lin));
      let q = first >> 2;
      const qEnd = (first + count) >> 2;
      while (q < qEnd) {
        const w = Math.floor(q / WG_QUADS);
        const m = Math.min(qEnd, (w + 1) * WG_QUADS) - q;
        pass.drawIndexed(m * 6, 1, (q - w * WG_QUADS) * 6, w * WG_QUADS * 4, 0);
        this.calls++;
        q += m;
      }
    }
  }
  clear(color, alpha) {
    if (!this.started || this.lost) return;
    const t = this.tex(this.target);
    if (!t) return;
    const [cx, cy, cw, ch] = this.clip;
    const whole = cw <= 0 || ch <= 0 || (cx <= 0 && cy <= 0 && cx + cw >= t.w && cy + ch >= t.h);
    if (whole) {
      this.endPass();
      this.beginPass([((color >> 16) & 255) / 255, ((color >> 8) & 255) / 255, (color & 255) / 255, alpha / 255]);
      return;
    }
    // (a part: drawn, its color put in place, its alpha too)
    const v = new ArrayBuffer(4 * 40);
    const f = new Float32Array(v), b = new Uint8Array(v);
    const xs = [cx, cx + cw, cx + cw, cx], ys = [cy, cy, cy + ch, cy + ch];
    for (let i = 0; i < 4; i++) {
      f[i * 10] = xs[i]; f[i * 10 + 1] = ys[i];
      b.set([(color >> 16) & 255, (color >> 8) & 255, color & 255, alpha], i * 40 + 16);
    }
    const keep = this.targetFrame;
    this.targetFrame = false;                              // (all four channels written)
    this.drawOwn(new Uint8Array(v), 4, [0, 4, 0, 0, 0], this.standIn, this.standIn, 1);
    this.targetFrame = keep;
  }
  drawOwn(vbytes, n, batch, mask, color, blend) {
    // (rectangles of the backend's own: through the same path as the app's)
    this.room(vbytes.byteLength, 0, 1);
    const at = this.ringAt;
    this.dev.queue.writeBuffer(this.ring, at, vbytes);
    this.ringAt = Math.ceil((at + vbytes.byteLength) / 16) * 16;
    if (!this.beginPass(null)) return;
    const visible = this.rects(false);
    const t = this.tex(this.target);
    const u = this.numbers(new Float32Array([2 / t.w, 2 / t.h]));
    if (!visible) return;
    const pk = blend === 1 ? 3 : 0;
    const p = this.pipe(0, pk, this.frameRgba(), false);
    if (!p) return;
    const pass = this.pass;
    pass.setPipeline(p);
    pass.setVertexBuffer(0, this.ring, at, vbytes.byteLength);
    pass.setIndexBuffer(this.index, "uint16");
    pass.setBindGroup(1, this.ubg, [u]);
    pass.setBindGroup(0, this.group(this.sampled(mask), this.sampled(color), this.standIn, false));
    pass.drawIndexed(batch[1] / 4 * 6, 1, 0, 0, 0);
  }
  copyOut(x, y, w, h, dst) {
    const s = this.tex(this.target), d = this.tex(dst);
    if (!s || !d || w <= 0 || h <= 0 || dst === this.target) return 0;
    const sx = Math.max(0, x), sy = Math.max(0, s.h - y - h);
    const cw = Math.min(w, s.w - sx, d.w), ch = Math.min(h, s.h - sy, d.h);
    if (cw <= 0 || ch <= 0) return 0;
    this.endPass();
    this.ensureEnc();
    // (both in OpenGL's rows: copied as they lie)
    this.enc.copyTextureToTexture({ texture: s.tex, origin: [sx, sy] }, { texture: d.tex, origin: [0, 0] }, [cw, ch]);
    return 1;
  }
  fx(prog, src, dst, ax, ay, aw, ah, pp, np, blend) {
    if (!this.started || this.lost || !this.mods[prog]) return 0;
    const back = this.target, backFrame = this.targetFrame;
    if (dst) {
      if (!this.tex(dst)) return 0;
      if (dst !== this.target) this.endPass();
      this.target = dst;
      this.targetFrame = false;
    }
    const t = this.tex(this.target);
    if (!t) { this.target = back; this.targetFrame = backFrame; return 0; }
    const tw = t.w, th = t.h;
    if (aw <= 0 || ah <= 0) { ax = 0; ay = 0; aw = tw; ah = th; }
    let q;
    if (prog === 1) {
      const x0 = ax / tw, x1 = (ax + aw) / tw, y0 = (th - ay - ah) / th, y1 = (th - ay) / th;
      q = [x0, y0, x1, y0, x1, y1, x0, y0, x1, y1, x0, y1];
    } else {
      const x0 = ax / tw * 2 - 1, x1 = (ax + aw) / tw * 2 - 1, y0 = 1 - ay / th * 2, y1 = 1 - (ay + ah) / th * 2;
      q = [x0, y1, x1, y1, x0, y0, x0, y0, x1, y1, x1, y0];
    }
    const pk = blend === 1 ? 3 : blend === 2 ? 4 : blend === 3 ? 5 : this.seeThrough ? 1 : 0;
    const p = this.pipe(prog, pk, prog === 1 ? true : this.frameRgba(), false);
    let ok = 0;
    if (p) {
      this.room(48, 0, 1);
      const at = this.ringAt;
      this.dev.queue.writeBuffer(this.ring, at, new Float32Array(q));
      this.ringAt = at + 48;
      const block = new Float32Array(32);
      block.set(new Float32Array(this.mem(), pp, Math.min(np, 32)));
      const st = this.sampled(src);
      if (this.beginPass(null)) {
        const visible = this.rects(dst !== 0);
        const u = this.numbers(block);
        if (visible) {
          const pass = this.pass;
          pass.setPipeline(p);
          pass.setVertexBuffer(0, this.ring, at, 48);
          pass.setBindGroup(1, this.ubg, [u]);
          pass.setBindGroup(0, this.group(st, this.standIn, this.standIn, false));
          pass.draw(6);
        }
        ok = 1;
      }
    }
    if (dst) {
      this.endPass();
      this.target = back;
      this.targetFrame = backFrame;
    }
    return ok;
  }
  readBack(x, y, w, h, out) {
    // (through an OffscreenCanvas of its own: its colours copied in as they lie, then its alpha drawn
    // as gray -- each read whole, as the canvas is shown)
    const t = this.tex(this.target);
    if (!t || w <= 0 || h <= 0) return 0;
    const sy = t.h - y - h;
    if (x < 0 || sy < 0 || x + w > t.w || sy + h > t.h || typeof OffscreenCanvas === "undefined") return 0;
    this.submit();
    try {
      const oc = new OffscreenCanvas(w, h);
      const ctx = oc.getContext("webgpu");
      ctx.configure({ device: this.dev, format: "rgba8unorm", alphaMode: "opaque",
                      usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.COPY_DST });
      const c2 = new OffscreenCanvas(w, h).getContext("2d", { willReadFrequently: true });
      const grab = () => {
        c2.clearRect(0, 0, w, h);
        c2.drawImage(oc.transferToImageBitmap(), 0, 0);
        return c2.getImageData(0, 0, w, h).data;
      };
      let enc = this.dev.createCommandEncoder();
      enc.copyTextureToTexture({ texture: t.tex, origin: [x, sy] }, { texture: ctx.getCurrentTexture() }, [w, h]);
      this.dev.queue.submit([enc.finish()]);
      const rgb = grab();
      if (!this.alphaPipe) {
        const mod = this.dev.createShaderModule({ code: WG_ALPHA_WGSL });
        this.alphaPipe = this.dev.createRenderPipeline({ layout: "auto", vertex: { module: mod, entryPoint: "vs" },
          fragment: { module: mod, entryPoint: "fs", targets: [{ format: "rgba8unorm" }] },
          primitive: { topology: "triangle-list" } });
        this.alphaOff = this.dev.createBuffer({ size: 16, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST });
      }
      this.dev.queue.writeBuffer(this.alphaOff, 0, new Int32Array([x, sy, 0, 0]));
      const g = this.dev.createBindGroup({ layout: this.alphaPipe.getBindGroupLayout(0), entries: [
        { binding: 0, resource: t.view }, { binding: 1, resource: { buffer: this.alphaOff } }] });
      enc = this.dev.createCommandEncoder();
      const pass = enc.beginRenderPass({ colorAttachments: [{ view: ctx.getCurrentTexture().createView(),
                                                              loadOp: "clear", clearValue: [0, 0, 0, 1], storeOp: "store" }] });
      pass.setPipeline(this.alphaPipe);
      pass.setBindGroup(0, g);
      pass.draw(3);
      pass.end();
      this.dev.queue.submit([enc.finish()]);
      const al = grab();
      const o = new DataView(this.mem(), out, w * h * 4);
      for (let j = 0; j < h; j++) {
        const row = (h - 1 - j) * w * 4;             // (its rows from the bottom: the top one first)
        for (let i = 0; i < w; i++) {
          const k = row + i * 4;
          o.setUint32((j * w + i) * 4, ((al[k] << 24) | (rgb[k] << 16) | (rgb[k + 1] << 8) | rgb[k + 2]) >>> 0, true);
        }
      }
      return 1;
    } catch (e) {
      console.warn("retro: WebGPU read back", e);
      return 0;
    }
  }
  present() {
    if (!this.started || this.lost) return 0;
    this.endPass();
    if (!this.offscreen && this.web.canvas) {
      if (!this.ctx) {
        // (the canvas the backend's from now: its first frame shown)
        this.format = navigator.gpu.getPreferredCanvasFormat();
        this.ctx = this.web.canvas.getContext("webgpu");
        if (!this.ctx) return 0;
        this.ctx.configure({ device: this.dev, format: this.format, alphaMode: "opaque" });
        this.web.wgCanvas = true;
      }
      const o = this.tex(this.own);
      const p = this.pipe(1, 3, true, true);
      if (o && p) {
        this.room(48, 0, 1);
        const at = this.ringAt;
        this.dev.queue.writeBuffer(this.ring, at, new Float32Array([0, 0, 1, 0, 1, 1, 0, 0, 1, 1, 0, 1]));
        this.ringAt = at + 48;
        const u = this.numbers(new Float32Array([this.seeThrough ? 1 : 0, 1]));
        this.target = 0;                                     // (the frame read now, not drawn into)
        const g = this.group(this.own, this.standIn, this.standIn, false);
        this.target = this.own;
        this.ensureEnc();
        const pass = this.enc.beginRenderPass({ colorAttachments: [{ view: this.ctx.getCurrentTexture().createView(),
                                                                     loadOp: "clear", clearValue: [0, 0, 0, 1], storeOp: "store" }] });
        pass.setPipeline(p);
        pass.setVertexBuffer(0, this.ring, at, 48);
        pass.setBindGroup(1, this.ubg, [u]);
        pass.setBindGroup(0, g);
        pass.draw(6);
        pass.end();
      }
    }
    this.submit();
    // (a test's: the frame shown, read while it still is -- a WebGPU canvas hands it over only in the
    // task that drew it; tests/web/webgpu.js sets `retroGrab`)
    if (globalThis.retroGrab && this.ctx) globalThis.retroShot = this.web.canvas.toDataURL();
    return 1;
  }
}

// ---- WebGPU: numbers for the app's threads -----------------------------------------------------
// Beside WebGL2 (the window's drawing), a WebGPU device works out products of matrices for a
// thread that asks (`retroui/gpucompute`, the image models' runner): the thread hands its numbers
// over (rw_gpu_matmul) and waits on a word of the shared memory, which the page sets once the GPU
// is done (1) or could not (2). Only threads can wait so: the page's own thread is never asked.

const GEMM_WGSL = `
struct Dims { m: u32, k: u32, n: u32, pad: u32 }
@group(0) @binding(0) var<storage, read> A: array<f32>;
@group(0) @binding(1) var<storage, read> B: array<f32>;
@group(0) @binding(2) var<storage, read_write> C: array<f32>;
@group(0) @binding(3) var<uniform> d: Dims;
var<workgroup> ta: array<array<f32, 16>, 16>;
var<workgroup> tb: array<array<f32, 16>, 16>;
@compute @workgroup_size(16, 16)
fn main(@builtin(global_invocation_id) g: vec3<u32>, @builtin(local_invocation_id) l: vec3<u32>) {
  let row = g.y;
  let col = g.x;
  var acc = 0.0;
  let tiles = (d.k + 15u) / 16u;
  for (var t = 0u; t < tiles; t++) {
    let ka = t * 16u + l.x;
    let kb = t * 16u + l.y;
    var va = 0.0;
    if (row < d.m && ka < d.k) { va = A[row * d.k + ka]; }
    var vb = 0.0;
    if (kb < d.k && col < d.n) { vb = B[kb * d.n + col]; }
    ta[l.y][l.x] = va;
    tb[l.y][l.x] = vb;
    workgroupBarrier();
    for (var q = 0u; q < 16u; q++) { acc += ta[l.y][q] * tb[q][l.x]; }
    workgroupBarrier();
  }
  if (row < d.m && col < d.n) { C[row * d.n + col] = acc; }
}`;

const webgpu = { dev: null, pipe: null, started: false, info: "", fallback: false };

function webgpuStart() {
  if (webgpu.started) return;
  webgpu.started = true;
  (async () => {
    try {
      if (typeof navigator === "undefined" || !navigator.gpu) return;
      const ad = await navigator.gpu.requestAdapter({ powerPreference: "high-performance" });
      if (!ad) return;
      const lim = ad.limits;
      const dev = await ad.requestDevice({ requiredLimits: {
        maxStorageBufferBindingSize: lim.maxStorageBufferBindingSize, maxBufferSize: lim.maxBufferSize } });
      const mod = dev.createShaderModule({ code: GEMM_WGSL });
      webgpu.pipe = await dev.createComputePipelineAsync({ layout: "auto", compute: { module: mod, entryPoint: "main" } });
      const info = ad.info || {};
      webgpu.info = [info.vendor, info.architecture, info.device, info.description].filter((s) => s).join(" ") || "WebGPU";
      webgpu.fallback = !!(ad.isFallbackAdapter || info.isFallbackAdapter);
      webgpu.dev = dev;
      dev.lost.then(() => { webgpu.dev = null; });
    } catch (e) {
      console.warn("retro: no WebGPU", e);
    }
  })();
}

// (0.99.49, the website's 1) The program from its packed copy -- many hosts send a .wasm as it is, 2.9 MB
// for 1.1 --: unpacked and compiled as it comes, and started only once the hash of what was unpacked is
// the build's. null: the plain one is asked for -- no DecompressionStream, no crypto.subtle (a page not
// from https), no such file, another hash.
async function packedProgram(url, sum) {
  if (typeof DecompressionStream !== "function" || typeof WebAssembly.compileStreaming !== "function" ||
      typeof ReadableStream !== "function" || !sum || !(self.crypto && crypto.subtle)) return null;
  try {
    const r = await fetch(url);
    if (!r.ok || !r.body) return null;
    const from = r.body.getReader();
    let head = new Uint8Array(0);
    while (head.length < 2) {
      const { done, value } = await from.read();
      if (done) return null;
      const b = new Uint8Array(head.length + value.length);
      b.set(head);
      b.set(value, head.length);
      head = b;
    }
    const all = new ReadableStream({
      start(c) { c.enqueue(head); },
      async pull(c) { const { done, value } = await from.read(); if (done) c.close(); else c.enqueue(value); },
      cancel(why) { return from.cancel(why); },
    });
    // (a server that said "Content-Encoding: gzip": unpacked by the browser already)
    const packed = head[0] === 0x1F && head[1] === 0x8B;
    const [a, b] = (packed ? all.pipeThrough(new DecompressionStream("gzip")) : all).tee();
    const [module, same] = await Promise.all([
      WebAssembly.compileStreaming(new Response(a, { headers: { "content-type": "application/wasm" } })),
      new Response(b).arrayBuffer().then((d) => crypto.subtle.digest("SHA-256", d)).then((h) =>
        "sha256-" + btoa(String.fromCharCode(...new Uint8Array(h))) === sum),
    ]);
    if (same) return module;
    console.warn("retro: " + url + " is not the build's: the plain program is asked for");
  } catch (e) { console.warn("retro: " + url + " was not used", e); }
  return null;
}

// (one of the kit's fonts, asked for once. 0.99.49, the website's 2: when a letter needs it -- the
// other fonts were all fetched in the quiet after the start, 1.2 MB, one after another)
function kitFile(rt, url) {
  const n = rt.fs.nodes.get("/" + url);
  if (!n || !n.later) return null;
  if (!n.coming) n.coming = (async () => {
    try {
      const r = await fetch(url);
      if (r.ok) {
        const d = new Uint8Array(await r.arrayBuffer());
        if (n.later) { n.data = d; n.size = d.length; n.later = false; }
        if (rt.keep) rt.keep(url);
      }
    } catch (e) { /* (read, or not to be had, when the program reads it) */ }
    n.came = true;
  })();
  return n.coming;
}
// (the faces of the bits in `mask`, in the kit's order)
const KIT_FACES = ["FreeSans", "FreeSansBold", "FreeSansOblique", "FreeSansBoldOblique", "FreeSerif", "FreeSerifBold",
                   "FreeSerifItalic", "FreeSerifBoldItalic", "FreeMono", "FreeMonoBold", "FreeMonoOblique",
                   "FreeMonoBoldOblique"];
function kitFaces(rt, mask) {
  return Promise.all(KIT_FACES.filter((n, i) => mask >> i & 1).map((n) => kitFile(rt, "kit/fonts/" + n + ".ttf.z")));
}

async function boot(opts) {
  const root = typeof opts.element === "string" ? document.querySelector(opts.element)
             : opts.element || document.getElementById("retro") || document.body;
  const rt = new Retro(opts);
  rt.driver = new RetroWeb(root);
  root.retro = rt;               // (for the page's own scripts and tests)
  // the files the app came with: /app (read only)
  // (each [address, size]: up to `preload` bytes (1 MB) loaded before the
  // program starts, a bigger one when it is first read; a video or a sound
  // is played from its address)
  const preload = opts.preload != null ? opts.preload : 1 << 20;
  const want = opts.threads && opts.threads.wasm && !/[?&]threads=0\b/.test(location.search);
  const sw = opts.serviceWorker && "serviceWorker" in navigator && location.protocol !== "file:";
  const alone = typeof SharedArrayBuffer !== "undefined" && self.crossOriginIsolated;
  // (0.99.48: what the start waits for asked for side by side -- the program, compiled as it comes, the
  // app's files, what it saved --, not one after another. Each with the hash the build wrote: a copy
  // changed on the way is refused)
  const program = (url) => {
    const sum = opts.integrity && opts.integrity[url];
    const got = (async () => {
      const m = opts.packed && opts.packed[url] ? await packedProgram(opts.packed[url], sum) : null;
      if (m) return m;
      const r = await fetch(url, sum ? { integrity: sum } : undefined);
      return r.headers.get("content-type") === "application/wasm" ? WebAssembly.compileStreaming(r)
           : WebAssembly.compile(await r.arrayBuffer());
    })();
    got.catch(() => {});           // (told where it is waited for)
    return { url, got };
  };
  let early = null;
  if (typeof WebAssembly === "object" && (!want || alone || !sw) && !(opts.threads && opts.threads.only && !alone))
    early = program(want && alone ? opts.threads.wasm : opts.wasm || "app.wasm");
  rt.fsOpening = rt.fs.open();
  rt.fsOpening.catch(() => {});
  rt.driver.appName = opts.name || "app";        // (first: the secrets are kept by it)
  const secrets = rt.driver.openSecrets().catch(() => {});
  const media = /\.(mp4|m4v|webm|ogv|mov|mp3|m4a|ogg|oga|opus|wav|flac|aac)$/i;
  await Promise.all((opts.files || []).map(async (f) => {
    const [url, size] = Array.isArray(f) ? f : [f, 0];
    const path = "/app/" + url.replace(/^(\.\/)?(app\/)?/, "");
    if (size > preload || media.test(url)) { rt.fs.addLater(path, url, size); return; }
    try {
      const r = await fetch(url);
      if (r.ok) rt.fs.addFile(path, new Uint8Array(await r.arrayBuffer()), true, url);
      else console.warn("retro: " + url + " was not loaded (" + r.status + ")");
    } catch (e) { console.warn("retro: " + url + " was not loaded", e); }
  }));
  // the kit's own files (its fonts): the start does not wait for them (0.99.48: it did, for all
  // twelve) but for the one its first frame draws in -- FreeSans, asked for now beside the program;
  // none for an app with its own font (`kitFaces`). (0.99.49) The others when a letter is first drawn in
  // one (`rw_font_want`), or a PDF reads it
  // (each one that came kept by the service worker for a page opened with no network -- one read before
  // it was there, or before it had the page, did not come through it)
  if (sw) rt.keep = (url) => navigator.serviceWorker.ready.then((w) => { if (w.active) w.active.postMessage({ retroKeep: [url] }); }).catch(() => {});
  for (const [url, size, first] of opts.kit || []) {
    rt.fs.addLater("/" + url, url, size);
    if (first) kitFile(rt, url);
  }
  // threads (a build with them) where the page may share memory with its
  // workers: kept apart from other sites (crossOriginIsolated). A server
  // that does not say so is helped by the service worker, which does: the
  // page is loaded once more through it. Else (or ?threads=0): one thread.
  let threads = null;
  if (want && alone) threads = opts.threads;
  else if (want && sw && !onceIsolated()) {
    try {
      await navigator.serviceWorker.register(opts.serviceWorker);
      await navigator.serviceWorker.ready;
      if (!navigator.serviceWorker.controller)
        await new Promise((ok) => navigator.serviceWorker.addEventListener("controllerchange", ok, { once: true }));
      location.reload();
      return new Promise(() => {});
    } catch (e) { console.warn("retro: no threads (the service worker)", e); }
  }
  if (threads) webgpuStart();      // (WebGPU for the app's threads: made while the page loads)
  if (threads) {
    // (the memory a build with threads shares, made at its largest up front: a phone may not
    // give it -- a browser on 32 bits keeps no gigabyte in one piece -- then half as much, down
    // to 256 MB: threads with less memory, not one thread whose long work holds the page; less
    // than that, the build without threads)
    const [initial, maximum] = threads.memory || [512, 16384];
    let made = null, most = maximum, why = null;
    while (!made) {
      try { made = new WebAssembly.Memory({ initial, maximum: most, shared: true }); }
      catch (e) {
        why = e;
        const half = Math.floor(most / 2);
        if (half < Math.max(initial, 4096)) break;
        most = half;
      }
    }
    if (made) {
      if (most < maximum) console.info("retro: threads with " + (most >> 4) + " MB at most, not " + (maximum >> 4));
      threads = Object.assign({}, threads, { made });
    } else {
      console.warn("retro: no threads (no memory for them)", why);
      if (!threads.only) threads = null;
    }
  }
  if (!threads && opts.threads && opts.threads.only) {
    // (built with threads alone: a page that may not have them says so)
    rt.driver.fail("This app needs threads: a browser that keeps the page apart from other sites " +
                   "(crossOriginIsolated -- a recent Chrome, Edge, Firefox or Safari, the page served " +
                   "over https or from localhost).");
    return rt;
  }
  await secrets;
  if (typeof WebAssembly !== "object") {
    rt.driver.fail("This app needs WebAssembly: a browser of the last few years (Chrome, Edge, " +
                   "Firefox, Safari), with WebAssembly not turned off.");
    return rt;
  }
  const wasmUrl = threads ? threads.wasm : opts.wasm || "app.wasm";
  if (!early || early.url !== wasmUrl) early = program(wasmUrl);
  try {
    await rt.start(await early.got, threads);
  } catch (e) {
    rt.driver.fail(e);
    throw e;
  }
  // (the first frame stands: now what the next visit will want)
  const later = typeof requestIdleCallback === "function" ? (f) => requestIdleCallback(f, { timeout: 4000 }) : (f) => setTimeout(f, 1000);
  later(() => { if (sw && !threads) navigator.serviceWorker.register(opts.serviceWorker).catch(() => {}); });
  return rt;
}

class RetroExit extends Error {
  constructor(code) { super("exit " + code); this.code = code; }
}

function env_cpus() {
  return (typeof navigator !== "undefined" && navigator.hardwareConcurrency) || 2;
}

// ---- threads: Web Workers on the program's memory ------------------------------------------------
// A build with threads (`retrokit web --threads`) runs its threads in Web
// Workers started with the page (the same program, the same shared
// memory, each its own stack and thread-local storage). What a thread
// asks of the page -- its files, its console, the canvas -- is done by the
// page: the thread writes the call in its mailbox and waits; the page does
// it when it is free, or while it spins for a lock (`rl_thread_serve`).
//
// A mailbox (Int32 slots): 0 the call's state (0 none, 1 asked, 2
// answered), 1 which import, 2 how many arguments, 3 the answer's kind (0 a
// number, 1 a BigInt, 2 it failed), 4..19 each argument's kind; 24 the
// worker's state (0 free, 3 being given a thread, 1 go, 2 running), 25..27
// the thread, its stack's top, its TLS. Float64 from byte 128: 0 the
// answer, 1..16 the arguments.

const BOX_BYTES = 512, BOX_VALS = 128;

class RetroThreads {
  constructor(rt, count) {
    this.rt = rt;
    this.count = count;
    this.slots = [];
    this.waiting = [];          // threads asked for while every worker was busy
    this.pending = [];          // (0.99.39) workers made, not yet ready
  }
  start(module, env) {
    this.module = module;
    // (the imports in the module's order: a call names one by its place)
    this.names = WebAssembly.Module.imports(module).filter((i) => i.kind === "function").map((i) => i.name);
    this.fns = this.names.map((n) => env[n]);
    const all = [];
    for (let i = 0; i < this.count; i++) all.push(this.add());
    return Promise.all(all);
  }
  add() {
    return new Promise((ok, bad) => {
      const box = new SharedArrayBuffer(BOX_BYTES);
      const slot = { box, ctl: new Int32Array(box), vals: new Float64Array(box, BOX_VALS) };
      const w = new Worker(scriptUrl, { name: "retro-thread-" + this.slots.length });
      slot.w = w;
      this.pending.push(slot);
      // (0.99.1: the fetch worker, one for every thread, its event loop free while a thread waits
      // on what it fetches -- a thread's own cannot run, and the page's may be the one waiting)
      if (!this.fetcher) {
        this.fetcher = new Worker(scriptUrl, { name: "retro-fetch" });
        this.fetcher.postMessage({ retroFetch: true });
      }
      const ch = new MessageChannel();
      this.fetcher.postMessage({ port: ch.port2 }, [ch.port2]);
      w.onmessage = (e) => {
        const d = e.data;
        if (d === 0) { this.serve(); return; }
        if (d.ready) { this.adopt(slot); ok(); return; }
        if (d.reap) {
          try { this.rt.instance.exports.retro_thread_reap(d.reap); } catch (err) { console.error(err); }
          this.next();
          return;
        }
        if (d.free) { this.next(); return; }
        if (d.exit != null) { this.rt.exited = d.exit; this.end(d.exit); return; }
        if (d.error) {
          this.rt.flushConsole();
          if (this.rt.driver) { this.rt.driver.stopped = true; this.rt.driver.fail("a thread stopped: " + d.error); }
          else console.error("retro: a thread stopped: " + d.error);
        }
      };
      w.onerror = (e) => { console.error("retro: a thread's worker did not start", e.message || e); bad(e); };
      w.postMessage({ retroThread: true, module: this.module, memory: this.rt.memory, box,
                      origin: performance.timeOrigin, fetchPort: ch.port1 }, [ch.port1]);
    });
  }
  spawn(t, top, tls) {
    for (const s of this.slots) {
      if (Atomics.compareExchange(s.ctl, 24, 0, 3) !== 0) continue;
      s.ctl[25] = t; s.ctl[26] = top; s.ctl[27] = tls;
      Atomics.store(s.ctl, 24, 1);
      Atomics.notify(s.ctl, 24);
      return 0;
    }
    // (every worker busy: one more, the thread starts when it is ready --
    // the page's thread must not wait for it before then)
    this.waiting.push([t, top, tls]);
    this.add().catch(() => {});
    return 0;
  }
  adopt(slot) {
    // (a worker ready: told by its message, or -- the page's thread spinning, no message read --
    // by its box, 0.99.39)
    const i = this.pending.indexOf(slot);
    if (i >= 0) this.pending.splice(i, 1);
    if (!this.slots.includes(slot)) this.slots.push(slot);
    this.next();
  }
  next() {
    while (this.waiting.length) {
      const free = this.slots.find((s) => Atomics.load(s.ctl, 24) === 0);
      if (!free) return;
      const [t, top, tls] = this.waiting.shift();
      this.spawn(t, top, tls);
    }
  }
  // the calls the threads are waiting for: done
  serve() {
    // (0.99.39: and, while the page's thread spins, the threads asked for while every worker was
    // busy given the workers that are free or ready -- their messages are not read meanwhile: the
    // page waited for a thread that never started, threadcheck one run in five, CI's web job hung
    // three hours)
    for (const s of this.pending.slice()) if (Atomics.load(s.ctl, 28) === 1) this.adopt(s);
    if (this.waiting.length) this.next();
    for (const s of this.slots) {
      const ctl = s.ctl, vals = s.vals;
      if (Atomics.load(ctl, 0) !== 1) continue;
      const n = ctl[2], args = new Array(n);
      for (let k = 0; k < n; k++) args[k] = ctl[4 + k] === 1 ? BigInt(vals[1 + k]) : vals[1 + k];
      let kind = 0, r = 0;
      try {
        r = this.fns[ctl[1]](...args);
        if (typeof r === "bigint") { kind = 1; r = Number(r); }
        else r = r === undefined ? 0 : +r;
      } catch (e) {
        kind = 2;
        if (!(e instanceof RetroExit)) console.error("retro: " + this.names[ctl[1]] + " for a thread:", e);
      }
      ctl[3] = kind;
      vals[0] = r;
      Atomics.store(ctl, 0, 2);
      Atomics.notify(ctl, 0);
    }
  }
  end(code) {
    this.rt.flushConsole();
    if (this.rt.driver) this.rt.driver.stopped = true;
    this.stop();
    if (this.rt.driver) {
      this.rt.fs.save();
      if (this.rt.opts.onExit) this.rt.opts.onExit(); else this.rt.driver.ended();
    }
  }
  stop() {
    for (const s of this.slots) s.w.terminate();
    if (this.fetcher) { this.fetcher.terminate(); this.fetcher = null; }
    this.slots = [];
  }
}

// (in a thread's worker: this script, run there)
class ThreadExit extends Error {}

// ---- an answer as it comes, for a thread (0.99.1: httpRequest's onChunk) ------------------------
// The fetch worker fetches it and puts its pieces in a ring shared with the thread's worker, which
// waits on it (Atomics) -- never more than the ring ahead of what the thread took, the rest left
// in the network. Int32 slots: 0 its state (0 asked, 1 its head came, 2 its end, 3 it failed),
// 1 bytes written, 2 bytes read (both wrapping), 3 the status, 4 the headers' length, 5 the thread
// let it go, 6 the error's length, 7 a count bumped at each change (what a waiting thread waits on).

const S_HEAD = 64, S_HEADS = 32768, S_ERR = S_HEAD + S_HEADS, S_ERRS = 1024;
const S_RING = S_ERR + S_ERRS, S_SIZE = 1 << 20;

async function streamFetch(m) {
  const ctl = new Int32Array(m.sab, 0, 16), ring = new Uint8Array(m.sab, S_RING, S_SIZE);
  const put = (off, cap, text, at) => {
    const b = textEncoder.encode(text).subarray(0, cap);
    new Uint8Array(m.sab, off, cap).set(b);
    ctl[at] = b.length;
  };
  const changed = () => { Atomics.add(ctl, 7, 1); Atomics.notify(ctl, 7); };
  const tell = (state) => { Atomics.store(ctl, 0, state); changed(); };
  const ac = new AbortController();
  let timer = 0, why = "";
  const arm = () => {
    clearTimeout(timer);
    timer = setTimeout(() => {
      why = "no answer from the server in " + Math.round(m.timeoutMs / 1000) + " s";
      ac.abort();
    }, m.timeoutMs);
  };
  try {
    const hs = new Headers();
    for (const line of m.headers.split("\r\n")) {
      const i = line.indexOf(":");
      if (i <= 0 || /^user-agent$/i.test(line.slice(0, i).trim())) continue;
      try { hs.append(line.slice(0, i).trim(), line.slice(i + 1).trim()); } catch (e) {}
    }
    const init = { method: m.meth, headers: hs, signal: ac.signal, cache: "no-store",
                   redirect: m.follow ? "follow" : "manual" };
    if (m.body) init.body = m.body;
    arm();
    const r = await fetch(m.url, init);
    if (r.type === "opaqueredirect") throw new Error("a redirect the page cannot read");
    let h = "";
    r.headers.forEach((v, k) => { h += k + ": " + v + "\r\n"; });
    put(S_HEAD, S_HEADS, h, 4);
    ctl[3] = r.status;
    tell(1);
    if (r.body) {
      const reader = r.body.getReader();
      for (;;) {
        arm();
        const { value, done } = await reader.read();
        clearTimeout(timer);
        if (done) break;
        let at = 0;
        while (at < value.length) {
          if (Atomics.load(ctl, 5)) { reader.cancel().catch(() => {}); tell(2); return; }
          const w = Atomics.load(ctl, 1), r0 = Atomics.load(ctl, 2);
          const free = S_SIZE - ((w - r0) | 0);
          if (free <= 0) { Atomics.wait(ctl, 2, r0, 500); continue; }
          const p = (w >>> 0) % S_SIZE;
          const k = Math.min(free, value.length - at, S_SIZE - p);
          ring.set(value.subarray(at, at + k), p);
          at += k;
          Atomics.store(ctl, 1, (w + k) | 0);
          changed();
        }
      }
    }
    tell(2);
  } catch (e) {
    clearTimeout(timer);
    if (!Atomics.load(ctl, 5)) put(S_ERR, S_ERRS, why || String(e && e.message || e), 6);
    tell(3);
  }
}

// (0.99.1) a picture the kit does not read itself (AVIF, HEIC where the browser reads it, ...)
// decoded by the browser for a thread, off every thread that draws or runs the program: its size
// first (ctl 0 -> 1), then its pixels into a buffer the thread made that size (-> 2); 3: it could
// not. WebCodecs' ImageDecoder first: its frame's own pixels copied as they are (RGB, BGR, YUV
// 4:2:0 turned RGB here) -- nothing that waits for the page's thread, which may be waiting for
// this one --; createImageBitmap and a canvas where there is none.
const decoded = new Map();
function imageType(b) {
  const at = (i, s) => [...s].every((ch, k) => b[i + k] === ch.charCodeAt(0));
  if (b[0] === 0x89 && at(1, "PNG")) return "image/png";
  if (b[0] === 0xFF && b[1] === 0xD8) return "image/jpeg";
  if (at(0, "GIF8")) return "image/gif";
  if (at(0, "RIFF") && at(8, "WEBP")) return "image/webp";
  if (at(0, "BM")) return "image/bmp";
  if (at(4, "ftypavi")) return "image/avif";
  if (at(4, "ftyphei") || at(4, "ftypmif1")) return "image/heic";
  if (b[0] === 0 && b[1] === 0 && b[2] === 1 && b[3] === 0) return "image/x-icon";
  return "";
}
async function framePixels(f) {
  // (R G B A, the frame's visible part; null: a layout not read here)
  const fmt = f.format, w = f.visibleRect.width, h = f.visibleRect.height;
  if (!/^(RGBA|RGBX|BGRA|BGRX|I420|I420A)$/.test(fmt || "")) return null;
  const src = new Uint8Array(f.allocationSize());
  const lay = await f.copyTo(src);
  const out = new Uint8ClampedArray(w * h * 4);
  if (fmt[0] === "R" || fmt[0] === "B") {
    const bgr = fmt[0] === "B", alpha = fmt[3] === "A";
    for (let y = 0; y < h; y++) {
      let s = lay[0].offset + y * lay[0].stride, o = y * w * 4;
      for (let x = 0; x < w; x++, s += 4, o += 4) {
        out[o] = src[s + (bgr ? 2 : 0)]; out[o + 1] = src[s + 1]; out[o + 2] = src[s + (bgr ? 0 : 2)];
        out[o + 3] = alpha ? src[s + 3] : 255;
      }
    }
    return out;
  }
  // (YUV 4:2:0: its matrix and range as the frame says -- BT.709, else BT.601)
  const cs = f.colorSpace || {}, full = cs.fullRange === true;
  const k709 = cs.matrix === "bt709";
  const kr = k709 ? 1.5748 : 1.402, kgu = k709 ? 0.1873 : 0.344136, kgv = k709 ? 0.4681 : 0.714136,
        kb = k709 ? 1.8556 : 1.772;
  const ys = full ? 1 : 255 / 219, cs2 = full ? 1 : 255 / 224;
  for (let y = 0; y < h; y++) {
    const yr = lay[0].offset + y * lay[0].stride, ur = lay[1].offset + (y >> 1) * lay[1].stride,
          vr = lay[2].offset + (y >> 1) * lay[2].stride, ar = lay[3] ? lay[3].offset + y * lay[3].stride : -1;
    for (let x = 0, o = y * w * 4; x < w; x++, o += 4) {
      const Y = (src[yr + x] - (full ? 0 : 16)) * ys;
      const U = (src[ur + (x >> 1)] - 128) * cs2, V = (src[vr + (x >> 1)] - 128) * cs2;
      out[o] = Y + kr * V; out[o + 1] = Y - kgu * U - kgv * V; out[o + 2] = Y + kb * U;
      out[o + 3] = ar >= 0 ? src[ar + x] : 255;
    }
  }
  return out;
}
async function decodeFor(m) {
  const ctl = new Int32Array(m.ctl);
  try {
    let data = null, w = 0, h = 0;
    const type = imageType(m.bytes);
    if (typeof ImageDecoder === "function" && type && await ImageDecoder.isTypeSupported(type)) {
      try {
        const dec = new ImageDecoder({ data: m.bytes, type });
        const { image } = await dec.decode();
        w = image.visibleRect.width;
        h = image.visibleRect.height;
        data = await framePixels(image);
        image.close();
        dec.close();
      } catch (e) { data = null; }
    }
    if (!data) {
      const bmp = await createImageBitmap(new Blob([m.bytes]));
      const cv = new OffscreenCanvas(bmp.width, bmp.height);
      const cx = cv.getContext("2d", { willReadFrequently: true });
      cx.drawImage(bmp, 0, 0);
      data = cx.getImageData(0, 0, bmp.width, bmp.height).data;
      w = bmp.width;
      h = bmp.height;
      bmp.close();
    }
    decoded.set(m.id, data);
    ctl[1] = w;
    ctl[2] = h;
    Atomics.store(ctl, 0, 1);
  } catch (e) {
    Atomics.store(ctl, 0, 3);
  }
  Atomics.notify(ctl, 0);
}

// (0.99.1) the frame put by a worker of its own (an OffscreenCanvas): the page's WebGL 2 way --
// RetroWeb's startGl and presentGl, run here on the canvas given -- reading the program's shared
// memory where the page's thread says the changed rows are
function presentWorker(d) {
  const canvas = d.canvas;
  const me = { rt: { mem: d.memory }, glLost: false, guUsed: false, lowLat: !!d.lowLat };
  me.gl = RetroWeb.prototype.startGl.call(me, canvas);
  canvas.addEventListener("webglcontextlost", (e) => { e.preventDefault(); me.glLost = true; });
  canvas.addEventListener("webglcontextrestored", () => {
    me.glLost = false;
    me.gl = RetroWeb.prototype.startGl.call(me, canvas);
  });
  self.onmessage = (e) => {
    const m = e.data;
    if (m.size) {
      canvas.width = m.size[0];
      canvas.height = m.size[1];
      me.texW = me.texH = 0;
    } else if (m.p && me.gl) RetroWeb.prototype.presentGl.apply(me, m.p);
  };
}

function fetchWorker() {
  self.onmessage = (e) => {
    if (e.data && e.data.port) e.data.port.onmessage = (x) => {
      const m = x.data;
      if (m.decode) { decodeFor(m); return; }
      if (m.pixels) {
        const data = decoded.get(m.id);
        decoded.delete(m.id);
        const ctl = new Int32Array(m.ctl);
        if (data) new Uint8Array(m.pixels).set(data);
        Atomics.store(ctl, 0, data ? 2 : 3);
        Atomics.notify(ctl, 0);
        return;
      }
      streamFetch(m);
    };
  };
}

function streamCalls(port, u8, str) {
  // (a thread's side: rw_stream_*)
  const streams = new Map();
  let next = 0;
  return {
    rw_stream_ok: () => port ? 1 : 0,
    rw_stream_open: (meth, url, headers, body, bodyLen, timeoutMs, follow) => {
      if (!port) return 0;
      const sab = new SharedArrayBuffer(S_RING + S_SIZE);
      const id = ++next;
      streams.set(id, { sab, ctl: new Int32Array(sab, 0, 16), told: false });
      port.postMessage({ sab, meth: str(meth), url: str(url), headers: str(headers),
                         body: bodyLen ? u8().slice(body, body + bodyLen) : null, timeoutMs, follow });
      return id;
    },
    rw_stream_take: (h, buf, cap) => {
      // (n bytes; 0 its head has come; -1 its end; -2 nothing yet (after a short wait); -3 it failed)
      const s = streams.get(h);
      if (!s) return -3;
      const ctl = s.ctl, seen = Atomics.load(ctl, 7);
      const w = Atomics.load(ctl, 1), r = Atomics.load(ctl, 2), have = (w - r) | 0;
      if (have > 0) {
        const ring = new Uint8Array(s.sab, S_RING, S_SIZE), m = u8();
        let n = 0;
        while (n < cap && n < have) {
          const p = ((r + n) >>> 0) % S_SIZE, k = Math.min(cap - n, have - n, S_SIZE - p);
          m.set(ring.subarray(p, p + k), buf + n);
          n += k;
        }
        Atomics.store(ctl, 2, (r + n) | 0);
        Atomics.notify(ctl, 2);
        s.told = true;
        return n;
      }
      const state = Atomics.load(ctl, 0);
      if (state >= 1 && !s.told) { s.told = true; return 0; }
      if (state === 2) return -1;
      if (state === 3) return -3;
      Atomics.wait(ctl, 7, seen, 100);
      return -2;
    },
    rw_stream_part: (h, part, buf, cap) => {
      const s = streams.get(h);
      if (!s) return 0;
      if (part === 0) return s.ctl[3];
      const b = part === 1 ? new Uint8Array(s.sab, S_HEAD, s.ctl[4]) : new Uint8Array(s.sab, S_ERR, s.ctl[6]);
      if (!buf) return b.length;
      u8().set(b.subarray(0, Math.min(b.length, cap)), buf);
      return b.length;
    },
    rw_stream_free: (h) => {
      const s = streams.get(h);
      if (!s) return;
      Atomics.store(s.ctl, 5, 1);
      Atomics.notify(s.ctl, 2);
      streams.delete(h);
    },
    // (0.99.1) a picture decoded by the browser (decodeFor): its size, then its pixels taken
    rw_image_decode: (p, n, wp, hp) => {
      if (!port || typeof createImageBitmap !== "function" || typeof OffscreenCanvas === "undefined") return 0;
      const ctl = new SharedArrayBuffer(16), c = new Int32Array(ctl), id = ++next;
      port.postMessage({ decode: true, id, ctl, bytes: u8().slice(p, p + n) });
      // (a minute at most: a picture the browser never answers for is not waited for forever)
      for (let t = 0; Atomics.load(c, 0) === 0 && t < 2; t++) Atomics.wait(c, 0, 0, 30000);
      if (Atomics.load(c, 0) !== 1) return 0;
      const w = c[1], h = c[2];
      const pixels = new SharedArrayBuffer(w * h * 4);
      Atomics.store(c, 0, 0);
      port.postMessage({ pixels, id, ctl });
      for (let t = 0; Atomics.load(c, 0) === 0 && t < 2; t++) Atomics.wait(c, 0, 0, 30000);
      if (Atomics.load(c, 0) !== 2) return 0;
      streams.set(id, { pixels });
      const dv = new DataView(u8().buffer);
      dv.setInt32(wp, w, true);
      dv.setInt32(hp, h, true);
      return id;
    },
    rw_image_take: (h, dst) => {
      // (its R G B A made the kit's 0xAARRGGBB, little end first: B G R A)
      const s = streams.get(h);
      if (!s) return;
      streams.delete(h);
      const src = new Uint8Array(s.pixels), m = u8();
      for (let i = 0; i < src.length; i += 4) {
        m[dst + i] = src[i + 2]; m[dst + i + 1] = src[i + 1]; m[dst + i + 2] = src[i]; m[dst + i + 3] = src[i + 3];
      }
    },
  };
}

function threadWorker(d) {
  const memory = d.memory, ctl = new Int32Array(d.box), vals = new Float64Array(d.box, BOX_VALS);
  const u8 = () => new Uint8Array(memory.buffer);
  const str = (p) => { const m = u8(); let e = p; while (m[e]) e++; return decodeAt(m, p, e); };
  const call = (i, args) => {
    for (let k = 0; k < args.length; k++) {
      const a = args[k];
      if (typeof a === "bigint") { ctl[4 + k] = 1; vals[1 + k] = Number(a); }
      else { ctl[4 + k] = 0; vals[1 + k] = a; }
    }
    ctl[1] = i;
    ctl[2] = args.length;
    Atomics.store(ctl, 0, 1);
    postMessage(0);
    while (Atomics.load(ctl, 0) === 1) Atomics.wait(ctl, 0, 1);
    const kind = ctl[3], r = vals[0];
    Atomics.store(ctl, 0, 0);
    if (kind === 2) throw new Error("the page could not do it for this thread");
    return kind === 1 ? BigInt(r) : r;
  };
  // (what a worker does itself; anything else the page does)
  const http = new Map();
  let nextHttp = 0;
  const local = {
    rl_now: (clock) => clock === 0 ? Date.now() : performance.timeOrigin + performance.now() - d.origin,
    rl_random: (p, n) => {
      const b = new Uint8Array(n);
      for (let i = 0; i < n; i += 65536) crypto.getRandomValues(b.subarray(i, Math.min(n, i + 65536)));
      u8().set(b, p);
    },
    rl_cpus: () => navigator.hardwareConcurrency || 1,
    rl_charset: (name) => charsetOk(str(name)) ? 1 : 0,
    rl_decode: (from, p, n, out, cap) => charsetDecode(u8(), str(from), p, n, out, cap),
    rl_thread_exit: () => { throw new ThreadExit(); },
    rl_thread_serve: () => {},
    rl_exit: (code) => { postMessage({ exit: code }); throw new ThreadExit(); },
    rl_abort: (why) => { throw new Error(str(why)); },
    // (a request waits here, in the worker, not in the page: XMLHttpRequest
    // as the page has it)
    rw_http: (meth, url, headers, body, bodyLen, timeoutMs, follow) => {
      const id = ++nextHttp;
      const res = { status: 0, headers: "", body: new Uint8Array(0), error: "" };
      try {
        const x = new XMLHttpRequest();
        x.open(str(meth), str(url), false);
        x.responseType = "arraybuffer";
        for (const line of str(headers).split("\r\n")) {
          const i = line.indexOf(":");
          if (i <= 0 || /^user-agent$/i.test(line.slice(0, i).trim())) continue;
          try { x.setRequestHeader(line.slice(0, i).trim(), line.slice(i + 1).trim()); } catch (e) {}
        }
        x.send(bodyLen ? u8().slice(body, body + bodyLen) : null);
        res.status = x.status;
        res.headers = x.getAllResponseHeaders();
        res.body = new Uint8Array(x.response || new ArrayBuffer(0));
      } catch (e) {
        res.status = 0;
        res.error = String(e && e.message || e);
      }
      http.set(id, res);
      return id;
    },
    rw_http_part: (h, part, buf, cap) => {
      const r = http.get(h);
      if (!r) return 0;
      if (part === 0) return r.status;
      const b = part === 1 ? textEncoder.encode(r.headers) : part === 2 ? r.body : textEncoder.encode(r.error);
      if (!buf) return b.length;
      u8().set(b.subarray(0, Math.min(b.length, cap)), buf);
      return b.length;
    },
    rw_http_free: (h) => { http.delete(h); },
    // (0.99.1: an answer as it comes -- the fetch worker fetches it, this thread takes its pieces)
    ...streamCalls(d.fetchPort, u8, str),
    m_fmod: (x, y) => x % y,
  };
  for (const f of ["sin", "cos", "tan", "asin", "acos", "atan", "sinh", "cosh", "tanh", "asinh",
                   "acosh", "atanh", "exp", "expm1", "log", "log2", "log10", "log1p", "cbrt",
                   "atan2", "pow", "hypot"])
    local["m_" + f] = Math[f];
  const env = { memory };
  const names = WebAssembly.Module.imports(d.module).filter((i) => i.kind === "function").map((i) => i.name);
  names.forEach((n, i) => { env[n] = local[n] || ((...args) => call(i, args)); });
  const ex = new WebAssembly.Instance(d.module, { env }).exports;
  Atomics.store(ctl, 28, 1);               // (ready, for a page that spins: 0.99.39)
  postMessage({ ready: true });
  for (;;) {
    let v;
    while ((v = Atomics.load(ctl, 24)) !== 1) Atomics.wait(ctl, 24, v);
    Atomics.store(ctl, 24, 2);
    const t = ctl[25] >>> 0, top = ctl[26] >>> 0, tls = ctl[27] >>> 0;
    ex.__stack_pointer.value = top;
    ex.__wasm_init_tls(tls);
    try {
      ex.retro_thread_entry(t);
    } catch (e) {
      if (!(e instanceof ThreadExit)) postMessage({ error: String(e && e.stack || e) });
    }
    const h = new Int32Array(memory.buffer);
    Atomics.store(h, (t + 12) >> 2, 2);
    Atomics.notify(h, (t + 12) >> 2);
    const detached = Atomics.exchange(h, (t + 16) >> 2, 2) === 1;
    Atomics.store(ctl, 24, 0);
    postMessage(detached ? { reap: t } : { free: true });
  }
}

if (isWorker && typeof document === "undefined") {
  self.onmessage = (e) => {
    if (e.data && e.data.retroThread) {
      self.onmessage = null;
      try { threadWorker(e.data); }
      catch (err) { postMessage({ error: String(err && err.stack || err) }); }
    } else if (e.data && e.data.retroFetch) fetchWorker();
    else if (e.data && e.data.retroPresent) presentWorker(e.data);
  };
}

Retro.boot = boot;
// Retro packages' glue (retroui/glue): a package's script -- put in the page before the app
// starts -- registers what the app's glueCall calls, posts what its onGlue hears (a frame is
// run for it), and gives the elements its glueView shows over the canvas
Retro.glue = {
  registered: {}, posted: [], views: {}, wake: null,
  register(name, obj) { this.registered[name] = obj; },
  post(channel, event, data) {
    this.posted.push([String(channel), String(event), data == null ? "" : String(data)]);
    if (this.wake) this.wake();
  },
  view(key, el) { this.views[key] = el; },
};
// (0.99.60, retroui/anyapi: anything of the browser's asked by its path -- "navigator.language",
// "screen.width" --, read step by step, never as code: a page that allows no eval has it too.
// "v" and the value as JSON, or "e" and why not)
{
  const at = (path) => {
    const parts = path.split("."), name = parts.pop();
    let o = root;
    for (const p of parts) {
      o = o[p];
      if (o == null) throw new Error("there is no " + p + " in " + path);
    }
    return [o, name];
  };
  // (an object's plain values, a page's own objects' too: theirs are getters JSON does not see)
  const plain = (v, deep) => {
    if (v == null || typeof v === "string" || typeof v === "boolean") return v == null ? null : v;
    if (typeof v === "number") return Number.isFinite(v) ? v : null;
    if (typeof v === "bigint") return String(v);
    if (typeof v !== "object" || v === root || deep > 6) return undefined;
    if (typeof v.toJSON === "function") { try { return JSON.parse(JSON.stringify(v)); } catch (e) { return undefined; } }
    if (typeof v.length === "number" && (Array.isArray(v) || ArrayBuffer.isView(v) || typeof v.item === "function"))
      return Array.from(v).slice(0, 10000).map((x) => { const p = plain(x, deep + 1); return p === undefined ? null : p; });
    const own = (x) => { const p = Object.getPrototypeOf(x); return p === Object.prototype || p === null; }, simple = own(v), o = {};
    for (const k in v) {
      let x;
      try { x = v[k]; } catch (e) { continue; }
      // (an object of the browser's inside another of its: a page, a window... left out)
      if (typeof x === "object" && x !== null && !simple && !Array.isArray(x) && !own(x)) continue;
      const p = plain(x, deep + 1);
      if (p !== undefined) o[k] = p;
    }
    return o;
  };
  const told = (v) => { const p = plain(v, 0); return "v" + JSON.stringify(p === undefined ? null : p); };
  const why = (e) => "e" + String(e && e.message || e);
  const tried = (f) => { try { return f(); } catch (e) { return why(e); } };
  const call = (path, args) => {
    const [o, name] = at(path);
    if (typeof o[name] !== "function") throw new Error(path + " is not a function here");
    return o[name](...JSON.parse(args));
  };
  Retro.glue.register("retro.js", {
    get: (path) => tried(() => { const [o, name] = at(path); return told(o[name]); }),
    set: (path, v) => tried(() => { const [o, name] = at(path); o[name] = JSON.parse(v); return "vnull"; }),
    call: (path, args) => tried(() => {
      const r = call(path, args);
      if (r && typeof r.then === "function") { r.then(null, () => {}); return "vnull"; }
      return told(r);
    }),
    ask: (path, args, id) => {
      const say = (s) => Retro.glue.post("retro.js", "a" + id, s);
      try { Promise.resolve(call(path, args)).then((r) => say(told(r)), (e) => say(why(e))); }
      catch (e) { say(why(e)); }
      return "";
    },
    listen: (path, event, id) => tried(() => {
      const [o, name] = at(path);
      o[name].addEventListener(event, (e) => Retro.glue.post("retro.js", "h" + id, told(e)));
      return "vnull";
    }),
  });
}
root.Retro = Retro;
root.RetroFS = RetroFS;
root.RetroWeb = RetroWeb;
root.RetroExit = RetroExit;
root.RetroThreads = RetroThreads;
if (typeof module !== "undefined") module.exports = { Retro, RetroFS, RetroWeb, RetroExit };

})(typeof globalThis !== "undefined" ? globalThis : this);
