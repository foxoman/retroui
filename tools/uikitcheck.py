#!/usr/bin/env python3
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
"""The iOS driver read by clang on any computer, with no SDK of Apple's: the names it calls are declared in
tools/uikit/UIKit.h (0.99.56: the window's scene and an iPhone that folds were written here, where no Mac is).

    python3 tools/uikitcheck.py            # needs clang

A call this file does not declare is an error: look it up in Apple's documentation, then add it to the header. It
says the driver is written right, not that iOS does what is meant: systems.yml's iOS jobs try that. Exit code 1 when
something is wrong; 0, and it says so, without clang.
"""
import pathlib
import shutil
import subprocess
import sys
import tempfile

root = pathlib.Path(__file__).resolve().parent.parent
driver = root / "src/retroui/uirelays/drivers/uikit_backend.m"
GL = """#pragma once
#include "%s"
typedef unsigned int GLuint, GLenum; typedef int GLsizei, GLint;
enum { GL_FRAMEBUFFER = 0x8D40, GL_RENDERBUFFER = 0x8D41, GL_COLOR_ATTACHMENT0 = 0x8CE0, GL_FRAMEBUFFER_COMPLETE = 0x8CD5 };
void glBindRenderbuffer(GLenum t, GLuint r); void glBindFramebuffer(GLenum t, GLuint f);
void glFramebufferRenderbuffer(GLenum t, GLenum a, GLenum r, GLuint b); GLenum glCheckFramebufferStatus(GLenum t);
void glGenFramebuffers(GLsizei n, GLuint *f); void glGenRenderbuffers(GLsizei n, GLuint *r);
void glDeleteFramebuffers(GLsizei n, const GLuint *f); void glDeleteRenderbuffers(GLsizei n, const GLuint *r);
enum { kEAGLRenderingAPIOpenGLES2 = 2, kEAGLRenderingAPIOpenGLES3 = 3 };
extern NSString *const kEAGLDrawablePropertyRetainedBacking, *const kEAGLDrawablePropertyColorFormat, *const kEAGLColorFormatRGBA8;
@interface CAEAGLLayer : CALayer
@property (copy) NSDictionary *drawableProperties;
@end
@interface EAGLContext : NSObject
+ (EAGLContext *)currentContext;
+ (BOOL)setCurrentContext:(EAGLContext *)c;
- (instancetype)initWithAPI:(NSUInteger)a;
- (BOOL)renderbufferStorage:(NSUInteger)t fromDrawable:(id)l;
- (BOOL)presentRenderbuffer:(NSUInteger)t;
@end
"""


def main():
    clang = shutil.which("clang")
    if not clang:
        print("uikitcheck: no clang here, not checked")
        return 0
    with tempfile.TemporaryDirectory() as tmp:
        tmp = pathlib.Path(tmp)
        header = root / "tools/uikit/UIKit.h"
        for name in ["UIKit/UIKit.h", "QuartzCore/QuartzCore.h", "CoreText/CoreText.h"]:
            (tmp / name).parent.mkdir(parents=True, exist_ok=True)
            (tmp / name).write_text('#include "%s"\n' % header)
        (tmp / "OpenGLES/ES2").mkdir(parents=True)
        (tmp / "OpenGLES/EAGL.h").write_text(GL % header)
        for name in ["gl.h", "glext.h"]:
            (tmp / "OpenGLES/ES2" / name).write_text("")
        r = subprocess.run([clang, "-x", "objective-c", "-fsyntax-only", "-fobjc-arc", "-fblocks", "-fobjc-runtime=ios-14.0",
                            "-D_GNU_SOURCE", "-Wall", "-Wno-unknown-pragmas", "-Wno-unused-function", "-Wno-protocol",
                            "-Wno-objc-protocol-property-synthesis", "-Wno-incomplete-implementation",
                            "-Wno-objc-missing-super-calls", "-Wno-unguarded-availability", "-Wno-nullability-completeness",
                            "-isystem", str(tmp), str(driver)], capture_output=True, text=True)
    sys.stderr.write(r.stderr)
    if r.returncode or "warning:" in r.stderr:
        print("uikitcheck: the iOS driver is not right")
        return 1
    print("uikitcheck: the iOS driver reads right")
    return 0


if __name__ == "__main__":
    sys.exit(main())
