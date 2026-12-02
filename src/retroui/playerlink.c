/* The Retro Player's links (retroui/player): every function its program imports given an
   answer -- the Player's own (rl_*, rw_*, a package's glue), else 0, as a page without that
   feature gives -- so a program built for the page runs with what the Player has. */
#include "vendor/wasm3/wasm3.h"
#include "vendor/wasm3/m3_env.h"

typedef M3RawCall (*PlayerFind)(const char *module, const char *field);

static m3ApiRawFunction(player_none) {
  if (m3_GetRetCount(_ctx->function) > 0) _sp[0] = 0;
  m3ApiSuccess();
}

int player_link_all(IM3Module m, PlayerFind find) {
  int linked = 0;
  for (uint32_t i = 0; i < m->numFunctions; i++) {
    IM3Function f = &m->functions[i];
    if (!f->import.fieldUtf8 || !f->import.moduleUtf8) continue;
    M3RawCall fn = find(f->import.moduleUtf8, f->import.fieldUtf8);
    if (m3_LinkRawFunction(m, f->import.moduleUtf8, f->import.fieldUtf8, NULL, fn ? fn : player_none) == m3Err_none)
      linked++;
  }
  return linked;
}

/* (the result of a call that returns one value, 0 for none: wasm3's way, varargs, kept in C) */
int player_call_i32(IM3Function f, M3Result *err) {
  int32_t r = 0;
  *err = m3_CallV(f);
  if (!*err && m3_GetRetCount(f) > 0) m3_GetResultsV(f, &r);
  return r;
}
