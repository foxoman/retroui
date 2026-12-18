#!/usr/bin/env python3
"""The GPU's shaders, each written once (0.99.5): src/retroui/shaders/*.vert, *.frag in GLSL 4.50
(Vulkan's), made ahead into every backend's language -- SPIR-V for Vulkan, GLSL ES 1.00 and 3.00
for OpenGL (ES), WebGL and OpenGL 2.1, MSL for Metal, HLSL for Direct3D, WGSL for WebGPU -- with
what each backend needs to know of them (the numbers each takes and where, its textures, its
inputs), into src/retroui/gpushaders.nim. Those in shaders/vulkan/ (0.99.12) are Vulkan's alone, made
into SPIR-V only (`gpuVulkanShaderList`).

    python3 tools/shaders.py            make gpushaders.nim (glslangValidator, spirv-val,
                                        spirv-cross, naga on the PATH or in ~/.cargo/bin)
    python3 tools/shaders.py --check    a shader changed and gpushaders.nim not made again: fails
                                        (no tools needed: each source's hash is in the file)
    python3 tools/shaders.py --dxbc     (0.99.37) the kit's HLSL compiled to DXBC once, into
                                        src/retroui/d3dbuilt.nim (Windows' own compiler there,
                                        Wine's elsewhere -- wine and x86_64-w64-mingw32-gcc): a
                                        Windows app's first start compiles nothing. Again after
                                        a shader changed (--check says so)
    python3 tools/shaders.py --effect glow.frag [-o glowfx.nim]
                                        (0.99.34) an app's own effect made into every backend's
                                        language: a Nim module, glowfx.nim, with `glowEffect`
                                        (`retroui/effects`)

An app's effect is a GLSL 4.50 fragment shader's body, the kit's head and main put round it: its
numbers a block `layout(push_constant) uniform P { vec2 uSize; ... } p;` -- `uSize` the effect's
size in pixels and `uTime` its seconds the kit's, the rest the app's, floats and vectors of 2 to 4,
128 bytes at most -- and `vec4 effect(vec2 uv, vec2 px)`: a pixel's colour (straight alpha) at
`uv` (0..1 from the top left) and `px` (its pixels from there); `picture(uv)` reads the picture given.

One source, so the languages cannot drift: a vertex shader is compiled twice -- as it is for
OpenGL and Vulkan, whose clip space and fragment rows both start at memory row 0, and with
RETRO_FLIP_Y for Metal, Direct3D and WebGPU, whose clip space runs the other way -- and every
API then has the same numbers: a pixel's place, a texture's rows. A shader's textures and their
samplers are separate (texture2D, sampler: WGSL wants them so); OpenGL's languages have them
joined again under the texture's name, the numbers each takes as uniforms of their own names.

Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
"""
import glob, json, os, re, shutil, struct, subprocess, sys, tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "src", "retroui", "shaders")
OUT = os.path.join(ROOT, "src", "retroui", "gpushaders.nim")
DXBC = os.path.join(ROOT, "src", "retroui", "d3dbuilt.nim")
TYPES = {"float": 1, "vec2": 2, "vec3": 3, "vec4": 4}


def wgsl_level(src):
    """(WebGPU samples with implicit derivatives only in uniform control flow: every texture read at
    its one level instead -- the kit's textures have no others, 0.99.6)"""
    out, i, key = [], 0, "textureSample("
    while True:
        j = src.find(key, i)
        if j < 0:
            out.append(src[i:])
            return "".join(out)
        k, depth = j + len(key), 1
        while depth:
            depth += {"(": 1, ")": -1}.get(src[k], 0)
            k += 1
        out.append(src[i:j] + "textureSampleLevel(" + src[j + len(key):k - 1] + ", 0.0)")
        i = k


def fnv(data):
    h = 0xcbf29ce484222325
    for b in data:
        h = ((h ^ b) * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF
    return h


def tool(name):
    p = shutil.which(name) or os.path.expanduser("~/.cargo/bin/" + name)
    if not os.path.exists(p):
        sys.exit("shaders: %s is needed (see the top of tools/shaders.py)" % name)
    return p


def run(args, what):
    r = subprocess.run(args, capture_output=True, text=True)
    if r.returncode != 0:
        sys.exit("shaders: %s failed:\n%s%s" % (what, r.stdout, r.stderr))
    return r.stdout


def sources():
    # (0.99.12: shaders/vulkan/ -- Vulkan's alone, made into SPIR-V only: a video's YUV read through
    # a sampler's conversion, which only Vulkan has)
    return sorted(glob.glob(os.path.join(SRC, "*.vert")) + glob.glob(os.path.join(SRC, "*.frag"))) + \
        sorted(glob.glob(os.path.join(SRC, "vulkan", "*.vert")) + glob.glob(os.path.join(SRC, "vulkan", "*.frag")))


def rel(path):
    # main.frag, vulkan/video.frag
    return os.path.relpath(path, SRC).replace(os.sep, "/")


def ident(path):
    # main.frag -> mainFrag
    base, ext = os.path.splitext(os.path.basename(path))
    return base + ext[1:].capitalize()


def gl_body(text, reflect):
    """SPIRV-Cross's GLSL made the kit's: its version line left out (the backend puts its own);
    the numbers a shader takes, a struct of uniforms there, uniforms of their own names; each
    texture joined with its sampler under the texture's name."""
    lines = text.split("\n")
    if lines and lines[0].startswith("#version"):
        lines = lines[1:]
    text = "\n".join(lines)
    structs = {}
    for m in re.finditer(r"struct (\w+)\n\{\n(.*?)\n\};\n", text, re.S):
        structs[m.group(1)] = [l.strip() for l in m.group(2).split("\n") if l.strip()]
    for m in list(re.finditer(r"uniform (\w+) (\w+);\n", text)):
        typ, inst = m.group(1), m.group(2)
        if typ not in structs:
            continue
        decls = "".join("uniform %s\n" % d for d in structs[typ])
        text = text.replace(m.group(0), decls)
        text = re.sub(r"struct %s\n\{\n.*?\n\};\n\n?" % typ, "", text, flags=re.S)
        text = re.sub(r"\b%s\.(\w+)" % inst, r"\1", text)
    for img in reflect.get("separate_images", []):
        for smp in reflect.get("separate_samplers", []):
            text = text.replace("SPIRV_Cross_Combined%s%s" % (img["name"], smp["name"]), img["name"])
    return text.strip() + "\n"


def params(reflect):
    """The numbers a shader takes (its push constants): name, floats, byte offset."""
    out, size = [], 0
    types = reflect.get("types", {})
    for pc in reflect.get("push_constants", []):
        for m in types[pc["type"]]["members"]:
            n = TYPES[m["type"]] * int(m.get("array", [1])[0])
            out.append((m["name"], n, m["offset"]))
            size = max(size, m["offset"] + 4 * n)
    return out, size


def nimstr(s):
    return '"""' + s.replace('"""', '\\"\\"\\"') + '"""' if '"""' not in s and not s.endswith('"') \
        else json.dumps(s)


def make():
    glslang, val, cross, naga = tool("glslangValidator"), tool("spirv-val"), tool("spirv-cross"), tool("naga")
    out = ["## The GPU's shaders, each written once in src/retroui/shaders, in every backend's language",
           "## (0.99.5): MADE BY tools/shaders.py -- DO NOT EDIT: run it again instead.",
           "##",
           "## Each shader `x` is `xInfo` (what every backend needs to know of it) and one constant a",
           "## language -- `xGl`, `xSpirv`, `xMsl`, `xHlsl`, `xWgsl` --: a program keeps only its backends'.",
           "",
           "type",
           "  ShaderParam* = tuple[name: string; floats, offset: int]",
           "    ## (a number a shader takes: its name, how many floats, where in its block)",
           "  ShaderInfo* = object",
           "    name*: string                ## its file: \"main.frag\"",
           "    hash*: uint64                ## (its source's FNV-1a: `tools/shaders.py --check`)",
           "    frag*: bool",
           "    params*: seq[ShaderParam]    ## the numbers it takes, in order (a block of push constants)",
           "    paramBytes*: int",
           "    textures*: seq[(string, int)]  ## its textures and their bindings (a sampler at binding + 4)",
           "    inputs*: seq[(string, int)]    ## a vertex shader's inputs and their locations",
           "    ubo*: int                    ## a block of uniforms of its own: its bytes (binding 8), else 0",
           "  GlShader* = object",
           "    info*: ShaderInfo",
           "    es100*, es300*: string       ## OpenGL ES 2 and 3, WebGL, OpenGL 2.1: no #version line",
           "",
           "const"]
    names, vknames = [], []
    with tempfile.TemporaryDirectory() as tmp:
        for path in sources():
            name = rel(path)
            stage = "vert" if name.endswith(".vert") else "frag"
            src = open(path, "rb").read()
            spv = os.path.join(tmp, name.replace("/", "_") + ".spv")
            flip = os.path.join(tmp, name.replace("/", "_") + ".flip.spv")
            run([glslang, "-V", "--target-env", "vulkan1.1", "-o", spv, path], "glslang " + name)
            run([val, "--target-env", "vulkan1.1", spv], "spirv-val " + name)
            if name.startswith("vulkan/"):
                # (Vulkan's alone: its SPIR-V and what the backend needs to know of it)
                reflect = json.loads(run([cross, spv, "--reflect"], "reflect " + name))
                words = struct.unpack("<%dI" % (os.path.getsize(spv) // 4), open(spv, "rb").read())
                ps, pbytes = params(reflect)
                texs = [(i["name"], i["binding"]) for i in reflect.get("textures", [])]
                ident_ = ident(path)
                vknames.append(ident_)
                out.append("  %sInfo* = ShaderInfo(name: %s, hash: 0x%016x'u64, frag: %s, params: @[%s], "
                           "paramBytes: %d, textures: @[%s], inputs: @[], ubo: 0)" % (
                               ident_, json.dumps(name), fnv(src), "true" if stage == "frag" else "false",
                               ", ".join("(%s, %d, %d)" % (json.dumps(n), f, o) for n, f, o in ps), pbytes,
                               ", ".join("(%s, %d)" % (json.dumps(n), b) for n, b in texs)))
                out.append("  %sSpirv* = [" % ident_)
                for i in range(0, len(words), 8):
                    out.append("    " + ", ".join("0x%08x'u32" % w for w in words[i:i + 8]) + ",")
                out.append("  ]")
                continue
            if stage == "vert":
                run([glslang, "-V", "--target-env", "vulkan1.1", "-DRETRO_FLIP_Y", "-o", flip, path],
                    "glslang (turned) " + name)
            else:
                flip = spv
            # (0.99.12: Vulkan's own SPIR-V with RETRO_VULKAN -- a fragment shader that reads where
            # its pixel is told the height of an upright target, a window's image drawn straight;
            # the other languages are made from the SPIR-V without it)
            vkspv = os.path.join(tmp, name.replace("/", "_") + ".vk.spv")
            run([glslang, "-V", "--target-env", "vulkan1.1", "-DRETRO_VULKAN", "-o", vkspv, path],
                "glslang (Vulkan's) " + name)
            run([val, "--target-env", "vulkan1.1", vkspv], "spirv-val (Vulkan's) " + name)
            reflect = json.loads(run([cross, spv, "--reflect"], "reflect " + name))
            # (0.99.33: a source that asks it has OpenGL ES 2's own SPIR-V, RETRO_GLES2 defined -- a
            # tap without its level, which ES 2 has not in a fragment shader)
            es2spv = spv
            if b"RETRO_GLES2" in src:
                es2spv = os.path.join(tmp, name.replace("/", "_") + ".es2.spv")
                run([glslang, "-V", "--target-env", "vulkan1.1", "-DRETRO_GLES2", "-o", es2spv, path],
                    "glslang (OpenGL ES 2's) " + name)
            es100 = gl_body(run([cross, es2spv, "--es", "--version", "100", "--glsl-emit-ubo-as-plain-uniforms"],
                                "GLSL ES 1.00 " + name), reflect)
            es300 = gl_body(run([cross, spv, "--es", "--version", "300", "--glsl-emit-ubo-as-plain-uniforms"],
                                "GLSL ES 3.00 " + name), reflect)
            # (each OpenGL language checked as the GL backend compiles it: its head put first)
            for head, body, what in (("#version 100\n", es100, "GLSL ES 1.00"),
                                     ("#version 300 es\n", es300, "GLSL ES 3.00"),
                                     ("#version 110\n#define highp\n#define mediump\n#define lowp\n",
                                      "\n".join(l for l in es100.split("\n") if not l.startswith("precision ")),
                                      "GLSL 1.10")):
                t = os.path.join(tmp, "check." + stage)
                open(t, "w").write(head + body)
                run([glslang, t], "%s %s" % (what, name))
            msl = run([cross, flip, "--msl", "--msl-version", "20000", "--msl-decoration-binding"], "MSL " + name)
            hlsl = run([cross, flip, "--hlsl", "--shader-model", "50"], "HLSL " + name)
            wgsl_path = os.path.join(tmp, name + ".wgsl")
            # (naga turns Vulkan's clip space into WebGPU's itself: the SPIR-V as Vulkan draws it, 0.99.6)
            run([naga, spv, wgsl_path], "WGSL " + name)
            # (WebGPU has no push constants: the block a uniform buffer of group 1, at a dynamic
            # offset -- the same numbers at the same places, 0.99.6)
            wgsl = wgsl_level(open(wgsl_path).read().replace("var<immediate> p: P;",
                                                             "@group(1) @binding(0)\nvar<uniform> p: P;"))
            words = struct.unpack("<%dI" % (os.path.getsize(vkspv) // 4), open(vkspv, "rb").read())
            ps, pbytes = params(reflect)
            texs = [(i["name"], i["binding"]) for i in reflect.get("separate_images", [])]
            ins = [(i["name"], i["location"]) for i in reflect.get("inputs", [])] if stage == "vert" else []
            ubo = 0
            for u in reflect.get("ubos", []):
                ubo = max(ubo, u.get("block_size", 0))
            ident_ = ident(path)
            names.append(ident_)
            info = "ShaderInfo(name: %s, hash: 0x%016x'u64, frag: %s, params: @[%s], paramBytes: %d, " \
                   "textures: @[%s], inputs: @[%s], ubo: %d)" % (
                json.dumps(name), fnv(src), "true" if stage == "frag" else "false",
                ", ".join("(%s, %d, %d)" % (json.dumps(n), f, o) for n, f, o in ps), pbytes,
                ", ".join("(%s, %d)" % (json.dumps(n), b) for n, b in texs),
                ", ".join("(%s, %d)" % (json.dumps(n), l) for n, l in ins), ubo)
            out.append("  %sInfo* = %s" % (ident_, info))
            out.append("  %sGl* = GlShader(info: %sInfo," % (ident_, ident_))
            out.append("    es100: %s," % json.dumps(es100))
            out.append("    es300: %s)" % json.dumps(es300))
            out.append("  %sMsl* = %s" % (ident_, json.dumps(msl)))
            out.append("  %sHlsl* = %s" % (ident_, json.dumps(hlsl)))
            out.append("  %sWgsl* = %s" % (ident_, json.dumps(wgsl)))
            out.append("  %sSpirv* = [" % ident_)
            for i in range(0, len(words), 8):
                out.append("    " + ", ".join("0x%08x'u32" % w for w in words[i:i + 8]) + ",")
            out.append("  ]")
    out.append("")
    out.append("  gpuShaderList* = [%s]" % ", ".join(n + "Info" for n in names))
    out.append("    ## (every one: `tools/shaders.py --check`, the tests)")
    out.append("  gpuVulkanShaderList* = [%s]" % ", ".join(n + "Info" for n in vknames))
    out.append("    ## (0.99.12: Vulkan's alone -- `shaders/vulkan/`, SPIR-V only)")
    open(OUT, "w").write("\n".join(out) + "\n")
    print("shaders: %d made into %s" % (len(names) + len(vknames), os.path.relpath(OUT, ROOT)))


EFFECT_HEAD = """#version 450
layout(set = 0, binding = 0) uniform texture2D uSrc;
layout(set = 0, binding = 4) uniform sampler uSrcS;
layout(location = 0) out vec4 fragColor;
// (the picture given, its colours straight: kept as the bitmaps are, B, G, R, A)
vec4 picture(vec2 uv) { return texture(sampler2D(uSrc, uSrcS), uv).bgra; }
#line 1
"""
EFFECT_MAIN = """
// (drawn into a texture of its own, its row 0 the top: written as the bitmaps are)
void main() { fragColor = effect(gl_FragCoord.xy / p.uSize, gl_FragCoord.xy).bgra; }
"""


def effect(path, out):
    """(0.99.34) An app's effect: its body with the kit's head and main, in every backend's language,
    into a Nim module of one `GpuEffect`."""
    glslang, val, cross, naga = tool("glslangValidator"), tool("spirv-val"), tool("spirv-cross"), tool("naga")
    body = open(path).read()
    if not re.search(r"uniform\s+P\s*\{[^}]*\bvec2\s+uSize\b[^}]*\}\s*p\s*;", body):
        sys.exit("shaders: %s: its numbers a block `layout(push_constant) uniform P { vec2 uSize; ... } p;`" % path)
    if not re.search(r"\bvec4\s+effect\s*\(\s*vec2\s+\w+\s*,\s*vec2\s+\w+\s*\)", body):
        sys.exit("shaders: %s: no `vec4 effect(vec2 uv, vec2 px)`" % path)
    base = re.sub(r"\W", "_", os.path.splitext(os.path.basename(path))[0])
    name = base + "Effect"
    with tempfile.TemporaryDirectory() as tmp:
        src = os.path.join(tmp, "effect.frag")
        open(src, "w").write(EFFECT_HEAD + body + EFFECT_MAIN)
        spv = os.path.join(tmp, "effect.spv")
        run([glslang, "-V", "--target-env", "vulkan1.1", "-o", spv, src], "glslang " + path)
        run([val, "--target-env", "vulkan1.1", spv], "spirv-val " + path)
        reflect = json.loads(run([cross, spv, "--reflect"], "reflect " + path))
        ps, pbytes = params(reflect)
        if pbytes > 128:
            sys.exit("shaders: %s: its numbers take %d bytes, 128 at most" % (path, pbytes))
        es100 = gl_body(run([cross, spv, "--es", "--version", "100", "--glsl-emit-ubo-as-plain-uniforms"],
                            "GLSL ES 1.00 " + path), reflect)
        es300 = gl_body(run([cross, spv, "--es", "--version", "300", "--glsl-emit-ubo-as-plain-uniforms"],
                            "GLSL ES 3.00 " + path), reflect)
        for head, text, what in (("#version 100\n", es100, "GLSL ES 1.00"), ("#version 300 es\n", es300, "GLSL ES 3.00")):
            t = os.path.join(tmp, "check.frag")
            open(t, "w").write(head + text)
            run([glslang, t], "%s %s" % (what, path))
        msl = run([cross, spv, "--msl", "--msl-version", "20000", "--msl-decoration-binding"], "MSL " + path)
        hlsl = run([cross, spv, "--hlsl", "--shader-model", "50"], "HLSL " + path)
        wgsl_path = os.path.join(tmp, "effect.wgsl")
        run([naga, spv, wgsl_path], "WGSL " + path)
        wgsl = wgsl_level(open(wgsl_path).read().replace("var<immediate> p: P;",
                                                         "@group(1) @binding(0)\nvar<uniform> p: P;"))
        words = struct.unpack("<%dI" % (os.path.getsize(spv) // 4), open(spv, "rb").read())
    texs = [(i["name"], i["binding"]) for i in reflect.get("separate_images", [])]
    info = "ShaderInfo(name: %s, hash: 0x%016x'u64, frag: true, params: @[%s], paramBytes: %d, " \
           "textures: @[%s], inputs: @[], ubo: 0)" % (
        json.dumps(os.path.basename(path)), fnv(body.encode()),
        ", ".join("(%s, %d, %d)" % (json.dumps(n), f, o) for n, f, o in ps), pbytes,
        ", ".join("(%s, %d)" % (json.dumps(n), b) for n, b in texs))
    lines = ["## %s: an effect of the app's own, MADE BY tools/shaders.py --effect %s -- DO NOT EDIT:" %
             (name, os.path.basename(path)),
             "## run it again instead.", "", "import retroui/effects", "", "const",
             "  %sSpirv = [" % name]
    for i in range(0, len(words), 8):
        lines.append("    " + ", ".join("0x%08x'u32" % w for w in words[i:i + 8]) + ",")
    lines += ["  ]", "",
              "let %s* = newEffect(%s," % (name, info),
              "  es100 = %s," % json.dumps(es100),
              "  es300 = %s," % json.dumps(es300),
              "  spirv = %sSpirv," % name,
              "  msl = %s," % json.dumps(msl),
              "  hlsl = %s," % json.dumps(hlsl),
              "  wgsl = %s)" % json.dumps(wgsl),
              "  ## (its numbers: %s)" % (", ".join("%s %d" % (n, f) for n, f, o in ps) or "none")]
    open(out, "w").write("\n".join(lines) + "\n")
    print("shaders: %s made into %s" % (name, out))


def dxbc():
    """(0.99.37) tools/dxbc.nim built for Windows and run -- under Wine where this is not Windows --:
    src/retroui/d3dbuilt.nim, the kit's shaders as DXBC."""
    with tempfile.TemporaryDirectory() as tmp:
        exe = os.path.join(tmp, "dxbc.exe")
        cmd = ["nim", "c", "--hints:off", "-d:release", "-o:" + exe]
        if os.name != "nt":
            cmd += ["--os:windows", "--cpu:amd64", "--gcc.exe:x86_64-w64-mingw32-gcc",
                    "--gcc.linkerexe:x86_64-w64-mingw32-gcc"]
        run(cmd + [os.path.join(ROOT, "tools", "dxbc.nim")], "building tools/dxbc.nim")
        env = dict(os.environ, WINEDEBUG="-all")
        r = subprocess.run(([] if os.name == "nt" else [tool("wine")]) + [exe, DXBC], capture_output=True,
                           text=True, env=env)
        if r.returncode != 0 or not r.stdout.startswith("dxbc:"):
            sys.exit("shaders: tools/dxbc.nim failed:\n%s%s" % (r.stdout, r.stderr))
        print(r.stdout.strip())


def dxbc_stale():
    """(0.99.37) the shaders d3dbuilt.nim was made of that changed since (their sources' hashes)"""
    text = open(DXBC).read() if os.path.exists(DXBC) else ""
    stale = []
    found = re.findall(r'\(name: "([^"]+)", hash: 0x([0-9a-f]+)\'u64', text)
    if text and not found:
        return ["(nothing in d3dbuilt.nim)"]
    for name, h in found:
        path = os.path.join(SRC, name)
        if not os.path.exists(path) or fnv(open(path, "rb").read()) != int(h, 16):
            stale.append(name)
    return stale if text else ["(no d3dbuilt.nim)"]


def check():
    text = open(OUT).read() if os.path.exists(OUT) else ""
    bad = []
    for path in sources():
        h = fnv(open(path, "rb").read())
        if ("ShaderInfo(name: %s, hash: 0x%016x'u64" % (json.dumps(rel(path)), h)) not in text:
            bad.append(rel(path))
    made = set(re.findall(r'ShaderInfo\(name: "([^"]+)"', text))
    gone = sorted(made - {rel(p) for p in sources()})
    # (0.99.34: the kit's own example effects, each beside the module made of it; 0.99.35: the
    # lessons' too)
    for path in sorted(glob.glob(os.path.join(ROOT, "examples", "effects", "*.frag")) +
                       glob.glob(os.path.join(ROOT, "tutorials", "*", "*.frag"))):
        made_ = os.path.splitext(path)[0] + "fx.nim"
        h = fnv(open(path).read().encode())
        if not os.path.exists(made_) or ("hash: 0x%016x'u64" % h) not in open(made_).read():
            bad.append(os.path.relpath(path, ROOT) + " (python3 tools/shaders.py --effect " +
                       os.path.relpath(path, ROOT) + ")")
    if bad or gone:
        sys.exit("shaders: src/retroui/gpushaders.nim is not made from the shaders as they are " +
                 "(changed: %s; gone: %s) -- python3 tools/shaders.py" % (", ".join(bad) or "none",
                                                                          ", ".join(gone) or "none"))
    stale = dxbc_stale()
    if stale:
        sys.exit("shaders: src/retroui/d3dbuilt.nim is not made from the shaders as they are (%s) -- "
                 "python3 tools/shaders.py --dxbc (Wine or Windows)" % ", ".join(stale))
    print("shaders: %d, gpushaders.nim made from them as they are; d3dbuilt.nim too" % len(made))


if __name__ == "__main__":
    if "--effect" in sys.argv:
        i = sys.argv.index("--effect")
        if i + 1 >= len(sys.argv):
            sys.exit("shaders: --effect file.frag [-o file.nim]")
        path = sys.argv[i + 1]
        out = sys.argv[sys.argv.index("-o") + 1] if "-o" in sys.argv else \
            os.path.splitext(path)[0] + "fx.nim"   # (not glow_effect: Nim reads it as glowEffect)
        effect(path, out)
    elif "--check" in sys.argv:
        check()
    elif "--dxbc" in sys.argv:
        dxbc()
    else:
        make()
        if dxbc_stale():
            print("shaders: src/retroui/d3dbuilt.nim made of shaders since changed -- "
                  "python3 tools/shaders.py --dxbc (a Windows app compiles those on the device meanwhile)")
