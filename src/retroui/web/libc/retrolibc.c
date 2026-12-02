/* Retro's C library for WebAssembly, in one piece (compiled once per
   build; the linker keeps what is used). See include/_rl.h. */
#include "alloc.c"
#include "string.c"
#include "strconv.c"
#include "printf.c"
#include "stdio.c"
#include "math.c"
#include "sys.c"
#include "more.c"
#ifdef RL_WASI
#include "wasi.c"
#endif
