#!/usr/bin/env python3
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
"""The C that Nim makes for a Mac and an iPhone, compiled here, on any computer: zig carries
macOS's C headers, so a struct with a field too few, a type that does not fit, a call of
nothing stops here and not on GitHub's Macs (0.99.48's NEEvent: no app built on one).

    pip install ziglang==0.15.2
    python3 tools/maccheck.py                      # the usual programs, macOS and iOS
    python3 tools/maccheck.py --os:macosx app.nim  # one system, a program of yours

Only what is Nim's: the kit's own .m files need Apple's frameworks (tools/corder.py reads
those for a call above its declaration). Exit code 1 when a file does not compile.
"""
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor

root = pathlib.Path(__file__).resolve().parent.parent
PROGRAMS = ["examples/gallery.nim", "examples/navigator.nim", "src/retrokit.nim",
            "tests/test_widgets.nim", "tests/test_soundstream.nim",
            "tests/test_livevideo.nim"]

# Apple's headers that zig does not carry: what the kit and Nim's library call of each, as Apple declares it.
HEADERS = {
    "sys/syscall.h": "#include <unistd.h>\n#define SYS_thread_selfid 372\n",
    "sys/xattr.h": """#include <sys/types.h>
#define XATTR_NOFOLLOW 1
ssize_t getxattr(const char *path, const char *name, void *value, size_t size, uint32_t position, int options);
int setxattr(const char *path, const char *name, const void *value, size_t size, uint32_t position, int options);
int removexattr(const char *path, const char *name, int options);
ssize_t listxattr(const char *path, char *names, size_t size, int options);
""",
    "Security/SecRandom.h": """#include <stddef.h>
typedef const struct __SecRandom *SecRandomRef;
extern const SecRandomRef kSecRandomDefault;
int SecRandomCopyBytes(SecRandomRef rnd, size_t count, void *bytes);
""",
    "CoreFoundation/CoreFoundation.h": """#pragma once
#include <stdint.h>
typedef const void *CFTypeRef;
typedef signed long CFIndex;
typedef unsigned long CFTypeID;
typedef unsigned char Boolean;
typedef const struct __CFString *CFStringRef;
typedef const struct __CFAllocator *CFAllocatorRef;
typedef const struct __CFURL *CFURLRef;
typedef CFTypeRef CFPropertyListRef;
typedef uint32_t CFStringEncoding;
typedef struct { CFIndex location; CFIndex length; } CFRange;
extern const CFStringRef kCFPreferencesAnyApplication, kCFPreferencesCurrentApplication;
void CFRelease(CFTypeRef cf);
CFPropertyListRef CFPreferencesCopyAppValue(CFStringRef key, CFStringRef applicationID);
Boolean CFPreferencesAppSynchronize(CFStringRef applicationID);
CFStringRef CFStringCreateWithBytes(CFAllocatorRef alloc, const uint8_t *bytes, CFIndex numBytes,
                                    CFStringEncoding encoding, Boolean isExternalRepresentation);
Boolean CFStringGetCString(CFStringRef theString, char *buffer, CFIndex bufferSize, CFStringEncoding encoding);
Boolean CFURLGetFileSystemRepresentation(CFURLRef url, Boolean resolveAgainstBase, uint8_t *buffer,
                                         CFIndex maxBufLen);
""",
    "CoreText/CoreText.h": """#pragma once
#include <CoreFoundation/CoreFoundation.h>
typedef double CGFloat;
typedef const struct __CTFont *CTFontRef;
typedef const struct __CTFontDescriptor *CTFontDescriptorRef;
typedef uint32_t CTFontUIFontType;
extern const CFStringRef kCTFontURLAttribute;
CTFontRef CTFontCreateUIFontForLanguage(CTFontUIFontType uiType, CGFloat size, CFStringRef language);
CTFontRef CTFontCreateForString(CTFontRef currentFont, CFStringRef string, CFRange range);
CTFontRef CTFontCreateWithName(CFStringRef name, CGFloat size, const void *matrix);
CFTypeRef CTFontCopyAttribute(CTFontRef font, CFStringRef attribute);
CFStringRef CTFontCopyFamilyName(CTFontRef font);
""",
}


def zig():
    """zig's program and the word before its arguments"""
    z = os.environ.get("RETRO_ZIG") or shutil.which("zig")
    if z: return [z]
    try:
        import ziglang  # noqa: F401
    except ImportError:
        sys.exit("maccheck: no zig: pip install ziglang==0.15.2 (or RETRO_ZIG=its program)")
    return [sys.executable, "-m", "ziglang"]


def compile_one(cmd, f):
    r = subprocess.run(cmd + ["-c", "-o", str(f) + ".o", str(f)], capture_output=True, text=True)
    return f.name, r.returncode, "\n".join([l for l in r.stderr.splitlines() if "error:" in l][:4])


systems = [a.split(":", 1)[1] for a in sys.argv[1:] if a.startswith("--os:")] or ["macosx", "ios"]
programs = [a for a in sys.argv[1:] if not a.startswith("--")] or PROGRAMS
nimlib = subprocess.run(["nim", "--verbosity:0", "--eval:import std/compilesettings; echo querySetting(libPath)"],
                        capture_output=True, text=True).stdout.strip()
bad = made = 0
stand = tempfile.TemporaryDirectory(prefix="macheaders")
for name, text in HEADERS.items():
    f = pathlib.Path(stand.name, name)
    f.parent.mkdir(parents=True, exist_ok=True)
    f.write_text(text)
seen = set()        # (a module's C is often the same in two programs: compiled once)
for system in systems:
    for prog in programs:
        if system == "ios" and prog.startswith("src/"): continue      # (a tool runs on a computer)
        with tempfile.TemporaryDirectory(prefix="maccheck") as tmp:
            r = subprocess.run(["nim", "c", "--compileOnly", "--hints:off", "--warnings:off", "--os:" + system,
                                "--cpu:arm64", "-d:release", "--path:src", "--path:tests", "--nimcache:" + tmp,
                                "-o:" + os.path.join(tmp, "out"), prog], cwd=root, capture_output=True, text=True)
            if r.returncode != 0:
                bad += 1
                print(f"{system} {prog}: nim stopped: " + "\n".join(
                    [l for l in (r.stdout + r.stderr).splitlines() if "Error" in l][:3]))
                continue
            files = []
            for f in sorted(pathlib.Path(tmp).glob("*.c")):
                h = hash((system, f.name, f.read_bytes()))
                if h not in seen: files.append(f)
                seen.add(h)
            cmd = zig() + ["cc", "-target", "aarch64-macos", "-w", "-O0", "-fno-strict-aliasing",
                           "-idirafter", stand.name, "-I" + nimlib, "-I" + str(root / "src")]
            with ThreadPoolExecutor(os.cpu_count() or 2) as pool:
                for name, code, err in pool.map(lambda f: compile_one(cmd, f), files):
                    if code != 0:
                        bad += 1
                        print(f"{system} {prog}: {name}\n{err}")
            made += len(files)
            print(f"{system} {prog}: {len(files)} files compiled")
print(f"maccheck: {made} files, {bad} wrong")
sys.exit(1 if bad else 0)
