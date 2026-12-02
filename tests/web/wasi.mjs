// Runs a WASI program (retrokit web --wasi) under Node's node:wasi, as Wasmtime would: the
// arguments "one two", WASITEST=yes, the current folder given as "." -- its exit code ours.
//   node tests/web/wasi.mjs build/wasi/app.wasm
import { WASI } from "node:wasi";
import { readFile } from "node:fs/promises";
const wasi = new WASI({ version: "preview1", args: ["app", "one", "two"], env: { WASITEST: "yes" },
                        preopens: { ".": "." }, returnOnExit: true });
const mod = await WebAssembly.compile(await readFile(process.argv[2]));
const inst = await WebAssembly.instantiate(mod, wasi.getImportObject());
process.exitCode = wasi.start(inst);
