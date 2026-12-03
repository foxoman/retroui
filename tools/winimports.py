#!/usr/bin/env python3
"""What a Windows program asks of Windows, read from the program itself:
its import table (DLL:function), what it carries after its end, and the
calls virus scanners hold against a program (0.96.1, BUILDING.md:
"Windows: an antivirus says the program is a virus").

    python3 tools/winimports.py build/win/RetroAtelier.exe          # the table
    python3 tools/winimports.py --check build/win/RetroAtelier.exe  # 1 when it looks like malware

--check fails when the program calls Windows mostly by looking functions up
by name (few functions in its import table: a loader's shape), names a
thread-taking or key-logging function anywhere in it, or carries data after
its end. Python 3 alone, any system.

Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
"""
import struct
import sys

HELD_AGAINST = [b"SuspendThread", b"GetThreadContext", b"SetThreadContext",
                b"ReadProcessMemory", b"WriteProcessMemory", b"CreateRemoteThread",
                b"VirtualAllocEx", b"GetAsyncKeyState", b"SetWindowsHookExA",
                b"SetWindowsHookExW"]


def imports(data):
    """[(dll, function)] of a PE32+ or PE32 program, and where its last section ends."""
    pe = struct.unpack_from("<I", data, 0x3C)[0]
    if data[pe:pe + 4] != b"PE\0\0":
        raise ValueError("not a Windows program")
    nsec = struct.unpack_from("<H", data, pe + 6)[0]
    optsize = struct.unpack_from("<H", data, pe + 20)[0]
    opt = pe + 24
    magic = struct.unpack_from("<H", data, opt)[0]
    plus = magic == 0x20B
    dirs = opt + (112 if plus else 96)
    imp_rva = struct.unpack_from("<I", data, dirs + 8)[0]
    cert_at, cert_size = struct.unpack_from("<II", data, dirs + 32)   # (a signature: its own end)
    secs = []
    end = 0
    for i in range(nsec):
        s = opt + optsize + 40 * i
        vsize, va, rawsize, raw = struct.unpack_from("<IIII", data, s + 8)
        secs.append((va, max(vsize, rawsize), raw))
        end = max(end, raw + rawsize)
    if cert_at:
        end = max(end, cert_at + cert_size)
    symptr, nsyms = struct.unpack_from("<II", data, pe + 12)
    if symptr:       # (a program not stripped: its COFF symbols, then their names, are its end)
        names = symptr + 18 * nsyms
        end = max(end, names + struct.unpack_from("<I", data, names)[0])

    def off(rva):
        for va, size, raw in secs:
            if va <= rva < va + size:
                return raw + rva - va
        raise ValueError("an address outside the program: %x" % rva)

    def cstr(at):
        return data[at:data.index(b"\0", at)].decode("latin-1")

    found = []
    if imp_rva:
        d = off(imp_rva)
        while True:
            look, _, _, name, first = struct.unpack_from("<IIIII", data, d)
            if name == 0:
                break
            dll = cstr(off(name))
            t = off(look or first)
            size = 8 if plus else 4
            while True:
                v = struct.unpack_from("<Q" if plus else "<I", data, t)[0]
                if v == 0:
                    break
                if v >> (63 if plus else 31):
                    found.append((dll, "#%d" % (v & 0xFFFF)))
                else:
                    found.append((dll, cstr(off(v & 0x7FFFFFFF) + 2)))
                t += size
            d += 20
    return found, end


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    check = "--check" in sys.argv
    if len(args) != 1:
        sys.exit(__doc__)
    data = open(args[0], "rb").read()
    found, end = imports(data)
    if not check:
        for dll, fn in found:
            print(dll + ":" + fn)
        print("%d functions from %d DLLs; %d bytes after its end" %
              (len(found), len({d.lower() for d, _ in found}), len(data) - end))
        return
    bad = []
    dlls = {d.lower() for d, _ in found}
    if len(found) < 60 or not {"user32.dll", "gdi32.dll"} <= dlls:
        bad.append("Windows looked up by name: %d functions in its import table (%s)" %
                   (len(found), ", ".join(sorted(dlls))))
    for name in HELD_AGAINST:
        if name + b"\0" in data:
            bad.append("it names " + name.decode())
    if len(data) - end > 0:
        bad.append("%d bytes after its end" % (len(data) - end))
    for b in bad:
        print("winimports: " + args[0] + ": " + b)
    if not bad:
        print("winimports: %s: %d functions from %d DLLs in its import table, nothing held against it" %
              (args[0], len(found), len(dlls)))
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
