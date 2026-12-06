#!/usr/bin/env python3
"""The GPU renderer's shaders for its Vulkan way (0.99.2): each shader source the renderer gave
Vulkan's OpenGL ES (`src/retroui/vkgl.nim`), as it wrote them into tools/vulkan/gl
(RETRO_VKGL_DUMP=tools/vulkan/gl -- tests/test_vkgl.nim does), compiled by glslangValidator to
SPIR-V and written with what the renderer needs of each -- its uniforms' places in its block,
its samplers' bindings, its inputs' locations -- into src/retroui/vkglspv.nim.

    python3 tools/vulkan/build_glspv.py        (from the repository's root; glslangValidator)

A source is found again at run time by its FNV-1a hash: the file's name. GLSL ES 3.00 is
compiled as 3.10 (Vulkan's least), its loose uniforms gathered into a block -- the vertex
shader's at binding 0, the fragment shader's at 1, the samplers from 2 --, each varying at
the location its name has among all of them, so the two halves of a program meet.

Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net
"""
import glob, os, re, struct, subprocess, sys, tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "tools", "vulkan", "gl")
OUT = os.path.join(ROOT, "src", "retroui", "vkglspv.nim")
VARYING = re.compile(r'^(\s*)((?:flat\s+)?(?:varying|in|out)\s+(?:(?:highp|mediump|lowp)\s+)?\w+\s+(\w+)\s*(?:\[[^\]]*\])?\s*;)', re.M)
# (0.99.5: the renderer's own shaders, made by tools/shaders.py, are GLSL ES 3.00 with `in` and `out`;
# a vertex shader's inputs get places here too, read back as its inputs)


def fnv(data):
    h = 0xcbf29ce484222325
    for b in data:
        h = ((h ^ b) * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF
    return h


def inputs_of(words):
    """{name: location} of the Input variables of a SPIR-V module."""
    names, locs, inputs = {}, {}, set()
    i = 5
    while i < len(words):
        op, n = words[i] & 0xFFFF, words[i] >> 16
        if n == 0:
            break
        if op == 5:                                  # OpName
            raw = struct.pack("<%dI" % (n - 2), *words[i + 2:i + n])
            names[words[i + 1]] = raw.split(b"\0")[0].decode()
        elif op == 71 and words[i + 2] == 30:         # OpDecorate ... Location
            locs[words[i + 1]] = words[i + 3]
        elif op == 59 and words[i + 3] == 1:          # OpVariable ... Input
            inputs.add(words[i + 2])
        i += n
    return {names[v]: locs[v] for v in inputs if v in names and v in locs}


def main():
    files = sorted(glob.glob(os.path.join(SRC, "*.vert")) + glob.glob(os.path.join(SRC, "*.frag")))
    varyings = set()
    texts = {}
    for f in files:
        t = open(f, "rb").read()
        texts[f] = t
        if b"#version 300 es" in t:
            varyings.update(m.group(3) for m in VARYING.finditer(t.decode()))
    where = {name: i for i, name in enumerate(sorted(varyings))}
    entries = []
    with tempfile.TemporaryDirectory() as tmp:
        for f in files:
            raw = texts[f]
            if b"#version 300 es" not in raw:
                continue                              # (GLSL ES 1.00: not Vulkan's)
            frag = f.endswith(".frag")
            src = raw.decode().replace("#version 300 es", "#version 310 es", 1)
            src = VARYING.sub(lambda m: "%slayout(location = %d) %s" % (m.group(1), where[m.group(3)], m.group(2)), src)
            stage = "frag" if frag else "vert"
            path = os.path.join(tmp, "s." + stage)
            open(path, "w").write(src)
            common = ["glslangValidator", "-V", "-R", "--aml", "--amb", "--sdub", "uDefault", "0",
                      "1" if frag else "0", "--shift-sampler-binding", "2", "--shift-texture-binding", "2"]
            spv = os.path.join(tmp, "s.spv")
            r = subprocess.run(common + ["-o", spv, path], capture_output=True, text=True)
            if r.returncode != 0:
                sys.exit("%s: %s" % (os.path.basename(f), r.stdout + r.stderr))
            q = subprocess.run(common + ["-q", path], capture_output=True, text=True, cwd=tmp).stdout
            words = list(struct.unpack("<%dI" % (os.path.getsize(spv) // 4), open(spv, "rb").read()))
            uniforms, block, part = [], 0, ""
            for line in q.splitlines():
                if line.endswith("reflection:"):
                    part = line
                    continue
                m = re.match(r'^(\w+): offset (-?\d+), type (\w+), size (\d+), index (-?\d+), binding (-?\d+)'
                             r'(?:.*arrayStride (\d+))?', line)
                if not m:
                    continue
                name, off, typ, size, binding = m.group(1), int(m.group(2)), m.group(3), int(m.group(4)), int(m.group(6))
                stride = int(m.group(7) or 0)
                if part.startswith("Uniform reflection"):
                    sampler = typ in ("8b5e",)
                    uniforms.append((name, off, stride, size, binding, sampler))
                elif part.startswith("Uniform block reflection") and name == "uDefault":
                    block = size
            ins = inputs_of(words)
            entries.append((fnv(raw), frag, words, block, uniforms, ins, os.path.basename(f)))
    out = ["## The GPU renderer's shaders as SPIR-V, for its Vulkan way (0.99.2): made by",
           "## tools/vulkan/build_glspv.py from tools/vulkan/gl -- do not change it by hand.",
           "",
           "type",
           "  GlslUniform* = tuple[name: string; offset, stride, size, binding: int; sampler: bool]",
           "  GlslSpv* = object",
           "    hash*: uint64",
           "    frag*: bool",
           "    words*: seq[uint32]",
           "    blockSize*: int",
           "    uniforms*: seq[GlslUniform]",
           "    inputs*: seq[(string, int)]",
           "",
           "const glslShaders*: seq[GlslSpv] = @["]
    for h, frag, words, block, uniforms, ins, name in entries:
        out.append("  # (%s)" % name)
        out.append("  GlslSpv(hash: 0x%016x'u64, frag: %s, blockSize: %d," % (h, "true" if frag else "false", block))
        us = ", ".join('("%s", %d, %d, %d, %d, %s)' % (n, o, s, z, b, "true" if sm else "false")
                       for n, o, s, z, b, sm in uniforms)
        out.append("    uniforms: @[%s]," % us if us else "    uniforms: @[],")
        ins_s = ", ".join('("%s", %d)' % (n, l) for n, l in sorted(ins.items()))
        out.append("    inputs: @[%s]," % ins_s if ins_s else "    inputs: @[],")
        out.append("    words: @[")
        for i in range(0, len(words), 8):
            out.append("      " + ", ".join("0x%08x'u32" % w for w in words[i:i + 8]) + ",")
        out.append("    ]),")
    out.append("]")
    open(OUT, "w").write("\n".join(out) + "\n")
    print("build_glspv: %d shaders into %s" % (len(entries), os.path.relpath(OUT, ROOT)))


if __name__ == "__main__":
    main()
