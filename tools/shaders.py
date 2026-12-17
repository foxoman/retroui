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


def check():
    text = open(OUT).read() if os.path.exists(OUT) else ""
    bad = []
    for path in sources():
        h = fnv(open(path, "rb").read())
        if ("ShaderInfo(name: %s, hash: 0x%016x'u64" % (json.dumps(rel(path)), h)) not in text:
            bad.append(rel(path))
    made = set(re.findall(r'ShaderInfo\(name: "([^"]+)"', text))
    gone = sorted(made - {rel(p) for p in sources()})
    if bad or gone:
        sys.exit("shaders: src/retroui/gpushaders.nim is not made from the shaders as they are " +
                 "(changed: %s; gone: %s) -- python3 tools/shaders.py" % (", ".join(bad) or "none",
                                                                          ", ".join(gone) or "none"))
    print("shaders: %d, gpushaders.nim made from them as they are" % len(made))


if __name__ == "__main__":
    check() if "--check" in sys.argv else make()
