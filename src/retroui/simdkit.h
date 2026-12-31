/* The kit's own hot loops, several pixels at a time: the screen's drawing (fills, a glyph's
   coverage mixed in, pictures copied and scaled and mixed), JPEG's inverse DCT and colors,
   PNG's row filters, pictures made smaller. With GCC's and Clang's own vectors: SSE2 on
   x86-64 (AVX2 where it pays, picked at run time), NEON on ARM, SIMD128 in a web page, lane by
   lane where there is none. Each gives the very values its plain loop gives (`retroui/simdkit`).

   Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net */
#ifndef RUK_SIMDKIT_H
#define RUK_SIMDKIT_H
#include <stdint.h>
#include <string.h>
#include <stdlib.h>
#include <math.h>

typedef uint32_t ruk_u4 __attribute__((vector_size(16)));
typedef int32_t ruk_i4 __attribute__((vector_size(16)));
typedef uint16_t ruk_u8h __attribute__((vector_size(16)));
typedef uint8_t ruk_b16 __attribute__((vector_size(16)));
typedef int16_t ruk_s8 __attribute__((vector_size(16)));
typedef float ruk_fl4 __attribute__((vector_size(16)));
typedef uint8_t ruk_b8 __attribute__((vector_size(8)));
#if defined(__SSE2__)
#include <emmintrin.h>
#endif

static inline ruk_u4 ruk_load4(const uint32_t* p) { ruk_u4 v; memcpy(&v, p, 16); return v; }
static inline void ruk_store4(uint32_t* p, ruk_u4 v) { memcpy(p, &v, 16); }
static inline ruk_i4 ruk_loadi4(const int32_t* p) { ruk_i4 v; memcpy(&v, p, 16); return v; }
static inline void ruk_storei4(int32_t* p, ruk_i4 v) { memcpy(p, &v, 16); }

/* ---- fills ------------------------------------------------------------------------------- */

static inline void ruk_fill32(uint32_t* d, intptr_t n, uint32_t c) {
  /* n pixels of color c */
  ruk_u4 v = {c, c, c, c};
  intptr_t i = 0;
  for (; i + 16 <= n; i += 16) {
    ruk_store4(d + i, v); ruk_store4(d + i + 4, v); ruk_store4(d + i + 8, v); ruk_store4(d + i + 12, v);
  }
  for (; i + 4 <= n; i += 4) ruk_store4(d + i, v);
  for (; i < n; i++) d[i] = c;
}

/* ---- mixing a color in by a coverage --------------------------------------------------- */

/* the screen's blend: c over q by a (0..255), red and blue in one multiply, alpha and green in
   another (c whole where it covers: its alpha byte not read), rounded like v div 255 (gfx.nim's
   `blend`): the frame's alpha kept, premultiplied on a clear one */
static inline uint32_t ruk_blend1(uint32_t q, uint32_t c, uint32_t a) {
  uint32_t na = 255u - a;
  uint32_t rb = (c & 0xFF00FFu) * a + (q & 0xFF00FFu) * na + 0x800080u;
  rb = ((rb + ((rb >> 8) & 0xFF00FFu)) >> 8) & 0xFF00FFu;
  uint32_t ag = (((c >> 8) & 0xFFu) | 0xFF0000u) * a + ((q >> 8) & 0xFF00FFu) * na + 0x800080u;
  ag = ((ag + ((ag >> 8) & 0xFF00FFu)) >> 8) & 0xFF00FFu;
  return rb | (ag << 8);
}

static inline ruk_u4 ruk_blend4(ruk_u4 q, ruk_u4 c, ruk_u4 a) {
  const ruk_u4 mrb = {0xFF00FFu, 0xFF00FFu, 0xFF00FFu, 0xFF00FFu};
  const ruk_u4 mg = {0xFFu, 0xFFu, 0xFFu, 0xFFu};
  const ruk_u4 ma = {0xFF0000u, 0xFF0000u, 0xFF0000u, 0xFF0000u};
  ruk_u4 na = 255u - a;
  ruk_u4 rb = (c & mrb) * a + (q & mrb) * na + 0x800080u;
  rb = ((rb + ((rb >> 8) & mrb)) >> 8) & mrb;
  ruk_u4 ag = (((c >> 8) & mg) | ma) * a + ((q >> 8) & mrb) * na + 0x800080u;
  ag = ((ag + ((ag >> 8) & mrb)) >> 8) & mrb;
  return rb | (ag << 8);
}

/* a glyph's row: each pixel of fp mixed with col by its coverage m[i] (0 left alone, 255 col),
   through lut when there is one (small text's). Four pixels at a time in 16-bit lanes, a lane
   for each channel: c a + q (255 - a) + 128 fits in one (65,153 at most), and SSE2 multiplies
   eight of those at once where it has no multiply of 32-bit lanes at all -- the 32-bit way,
   red and blue in one lane, is the last below for a compiler without vector conversions. The
   very values of ruk_blend1 (the alpha byte 0 where mixed, as there). */
static inline void ruk_blend_mask(uint32_t* fp, const uint8_t* m, intptr_t n, uint32_t col, const uint8_t* lut) {
  intptr_t i = 0;
  col |= 0xFF000000u;                  /* (whole where it covers: the frame's alpha kept) */
  ruk_u4 cv = {col, col, col, col};
#if defined(__SSE2__)
  const __m128i z = _mm_setzero_si128();
  const __m128i cw = _mm_set1_epi32((int)col);
  const __m128i c16 = _mm_unpacklo_epi8(cw, z);                       /* B G R A, twice */
  const __m128i k255 = _mm_set1_epi16(255), k128 = _mm_set1_epi16(128);
  for (; i + 4 <= n; i += 4) {
    uint32_t w;
    memcpy(&w, m + i, 4);
    if (w == 0) continue;
    uint32_t r0 = m[i], r1 = m[i + 1], r2 = m[i + 2], r3 = m[i + 3];
    uint32_t a0 = r0, a1 = r1, a2 = r2, a3 = r3;
    if (lut) { a0 = lut[r0]; a1 = lut[r1]; a2 = lut[r2]; a3 = lut[r3]; }
    else if (w == 0xFFFFFFFFu) { _mm_storeu_si128((__m128i*)(fp + i), cw); continue; }
    __m128i q = _mm_loadu_si128((const __m128i*)(fp + i));
    __m128i ql = _mm_unpacklo_epi8(q, z), qh = _mm_unpackhi_epi8(q, z);
    __m128i av = _mm_set_epi32((int)a3, (int)a2, (int)a1, (int)a0);
    __m128i a16 = _mm_packs_epi32(av, av);                             /* a0 a1 a2 a3 a0 a1 a2 a3 */
    __m128i al = _mm_unpacklo_epi16(a16, a16);                         /* a0 a0 a1 a1 a2 a2 a3 a3 */
    __m128i ah = _mm_unpackhi_epi32(al, al);                           /* a2 x4, a3 x4 */
    al = _mm_unpacklo_epi32(al, al);                                   /* a0 x4, a1 x4 */
    __m128i xl = _mm_add_epi16(_mm_add_epi16(_mm_mullo_epi16(c16, al),
                                             _mm_mullo_epi16(ql, _mm_sub_epi16(k255, al))), k128);
    __m128i xh = _mm_add_epi16(_mm_add_epi16(_mm_mullo_epi16(c16, ah),
                                             _mm_mullo_epi16(qh, _mm_sub_epi16(k255, ah))), k128);
    xl = _mm_srli_epi16(_mm_add_epi16(xl, _mm_srli_epi16(xl, 8)), 8);
    xh = _mm_srli_epi16(_mm_add_epi16(xh, _mm_srli_epi16(xh, 8)), 8);
    __m128i r = _mm_packus_epi16(xl, xh);
    /* (where there is no coverage the pixel stays -- the table not asked; where it is full,
       the color itself) */
    __m128i raw = _mm_set_epi32((int)r3, (int)r2, (int)r1, (int)r0);
    __m128i none = _mm_cmpeq_epi32(raw, z);
    __m128i full = _mm_andnot_si128(none, _mm_cmpgt_epi32(av, _mm_set1_epi32(254)));
    r = _mm_or_si128(_mm_andnot_si128(_mm_or_si128(none, full), r),
                     _mm_or_si128(_mm_and_si128(none, q), _mm_and_si128(full, cw)));
    _mm_storeu_si128((__m128i*)(fp + i), r);
  }
#elif defined(__clang__) || (defined(__GNUC__) && __GNUC__ >= 9)
  ruk_b8 cb;
  memcpy(&cb, &cv, 8);
  const ruk_u8h c16 = __builtin_convertvector(cb, ruk_u8h);
  const ruk_u8h k255 = {255, 255, 255, 255, 255, 255, 255, 255};
  const ruk_u8h k128 = {128, 128, 128, 128, 128, 128, 128, 128};
  for (; i + 4 <= n; i += 4) {
    uint32_t w;
    memcpy(&w, m + i, 4);
    if (w == 0) continue;
    uint32_t r0 = m[i], r1 = m[i + 1], r2 = m[i + 2], r3 = m[i + 3];
    uint32_t a0 = r0, a1 = r1, a2 = r2, a3 = r3;
    if (lut) { a0 = lut[r0]; a1 = lut[r1]; a2 = lut[r2]; a3 = lut[r3]; }
    else if (w == 0xFFFFFFFFu) { ruk_store4(fp + i, cv); continue; }
    ruk_u4 q = ruk_load4(fp + i);
    ruk_b8 qlo, qhi;
    memcpy(&qlo, &q, 8);
    memcpy(&qhi, (const char*)&q + 8, 8);
    ruk_u8h ql = __builtin_convertvector(qlo, ruk_u8h), qh = __builtin_convertvector(qhi, ruk_u8h);
    ruk_u8h al = {a0, a0, a0, a0, a1, a1, a1, a1}, ah = {a2, a2, a2, a2, a3, a3, a3, a3};
    ruk_u8h xl = c16 * al + ql * (k255 - al) + k128;
    ruk_u8h xh = c16 * ah + qh * (k255 - ah) + k128;
    xl = (xl + (xl >> 8)) >> 8;
    xh = (xh + (xh >> 8)) >> 8;
    ruk_b8 rl = __builtin_convertvector(xl, ruk_b8), rh = __builtin_convertvector(xh, ruk_b8);
    ruk_u4 r;
    memcpy(&r, &rl, 8);
    memcpy((char*)&r + 8, &rh, 8);
    ruk_u4 a = {a0, a1, a2, a3};
    ruk_u4 raw = {r0, r1, r2, r3};
    ruk_u4 zero = (ruk_u4)(raw == 0);
    ruk_u4 full = (ruk_u4)(a >= 255) & ~zero;
    r = (r & ~zero & ~full) | (q & zero) | (cv & full);
    ruk_store4(fp + i, r);
  }
#else
  for (; i + 4 <= n; i += 4) {
    uint32_t r0 = m[i], r1 = m[i + 1], r2 = m[i + 2], r3 = m[i + 3];
    if ((r0 | r1 | r2 | r3) == 0) continue;
    uint32_t a0 = r0, a1 = r1, a2 = r2, a3 = r3;
    if (lut) { a0 = lut[r0]; a1 = lut[r1]; a2 = lut[r2]; a3 = lut[r3]; }
    if (r0 && r1 && r2 && r3 && a0 >= 255 && a1 >= 255 && a2 >= 255 && a3 >= 255) {
      ruk_store4(fp + i, cv);
      continue;
    }
    ruk_u4 a = {a0, a1, a2, a3};
    ruk_u4 raw = {r0, r1, r2, r3};
    ruk_u4 q = ruk_load4(fp + i);
    ruk_u4 r = ruk_blend4(q, cv, a);
    /* (where there is no coverage the pixel stays -- the table not asked; where it is full,
       the color itself) */
    ruk_u4 zero = (ruk_u4)(raw == 0);
    ruk_u4 full = (ruk_u4)(a >= 255) & ~zero;
    r = (r & ~zero & ~full) | (q & zero) | (cv & full);
    ruk_store4(fp + i, r);
  }
#endif
  for (; i < n; i++) {
    uint32_t a = m[i];
    if (a == 0) continue;
    if (lut) a = lut[a];
    fp[i] = a >= 255 ? col : ruk_blend1(fp[i], col, a);
  }
}

/* n pixels of fp mixed with col by one coverage a (1..254: a see-through color's span -- a card
   of the Glass look, a shadow): ruk_blend_mask's values with every m[i] a, without reading a
   mask */
static inline void ruk_blend_const(uint32_t* fp, intptr_t n, uint32_t col, uint32_t a) {
  if (a == 0 || n <= 0) return;
  col |= 0xFF000000u;
  if (a >= 255) { ruk_fill32(fp, n, col); return; }
  intptr_t i = 0;
#if defined(__SSE2__)
  const __m128i z = _mm_setzero_si128();
  const __m128i c16 = _mm_unpacklo_epi8(_mm_set1_epi32((int)col), z);
  const __m128i na = _mm_set1_epi16((short)(255 - a));
  const __m128i ca = _mm_add_epi16(_mm_mullo_epi16(c16, _mm_set1_epi16((short)a)), _mm_set1_epi16(128));
  for (; i + 4 <= n; i += 4) {
    __m128i q = _mm_loadu_si128((const __m128i*)(fp + i));
    __m128i xl = _mm_add_epi16(ca, _mm_mullo_epi16(_mm_unpacklo_epi8(q, z), na));
    __m128i xh = _mm_add_epi16(ca, _mm_mullo_epi16(_mm_unpackhi_epi8(q, z), na));
    xl = _mm_srli_epi16(_mm_add_epi16(xl, _mm_srli_epi16(xl, 8)), 8);
    xh = _mm_srli_epi16(_mm_add_epi16(xh, _mm_srli_epi16(xh, 8)), 8);
    _mm_storeu_si128((__m128i*)(fp + i), _mm_packus_epi16(xl, xh));
  }
#else
  const ruk_u4 cv = {col, col, col, col};
  const ruk_u4 av = {a, a, a, a};
  for (; i + 4 <= n; i += 4) ruk_store4(fp + i, ruk_blend4(ruk_load4(fp + i), cv, av));
#endif
  for (; i < n; i++) fp[i] = ruk_blend1(fp[i], col, a);
}

/* a row of a picture drawn k times as wide (k = 2, 3, 4: each pixel repeated), its alpha byte
   made whole -- an opaque picture at the screen's scale */
static inline void ruk_widen_row(uint32_t* dst, const uint32_t* src, intptr_t n, int k) {
  intptr_t i = 0;
  if (k == 2) {
    for (; i + 4 <= n; i += 4) {
      ruk_u4 p = ruk_load4(src + i) | 0xFF000000u;
#if defined(__clang__) || (defined(__GNUC__) && __GNUC__ >= 12)
      ruk_u4 lo = __builtin_shufflevector(p, p, 0, 0, 1, 1);
      ruk_u4 hi = __builtin_shufflevector(p, p, 2, 2, 3, 3);
#else
      const ruk_i4 il = {0, 0, 1, 1}, ih = {2, 2, 3, 3};
      ruk_u4 lo = __builtin_shuffle(p, (ruk_u4)il), hi = __builtin_shuffle(p, (ruk_u4)ih);
#endif
      ruk_store4(dst + 2 * i, lo);
      ruk_store4(dst + 2 * i + 4, hi);
    }
  }
  for (; i < n; i++) {
    uint32_t p = src[i] | 0xFF000000u;
    for (int j = 0; j < k; j++) dst[i * k + j] = p;
  }
}

/* ---- AVX2 -------------------------------------------------------------------------------- */

/* (0.99.29: a flag asked by several threads at once -- the work's -- read and set atomically) */
#if defined(__GNUC__) || defined(__clang__)
#define RUK_GET(x) __atomic_load_n(&(x), __ATOMIC_RELAXED)
#define RUK_SET(x, v) __atomic_store_n(&(x), (v), __ATOMIC_RELAXED)
#else
#define RUK_GET(x) (x)
#define RUK_SET(x, v) ((x) = (v))
#endif
static int ruk_avx2_state = -1;
#if (defined(__x86_64__) || defined(__i386__)) && (defined(__GNUC__) || defined(__clang__))
#include <cpuid.h>
static inline int ruk_has_avx2(void) {
  int s = RUK_GET(ruk_avx2_state);
  if (s >= 0) return s;
  unsigned a, b, c, d;
  s = 0;
  if (__get_cpuid(1, &a, &b, &c, &d) && (c & (1u << 27)) && (c & (1u << 28))) {
    unsigned lo, hi;
    __asm__ volatile("xgetbv" : "=a"(lo), "=d"(hi) : "c"(0));
    if ((lo & 6u) == 6u && __get_cpuid_max(0, 0) >= 7) {
      __cpuid_count(7, 0, a, b, c, d);
      s = (b & (1u << 5)) ? 1 : 0;
    }
  }
  RUK_SET(ruk_avx2_state, s);
  return s;
}
#else
static inline int ruk_has_avx2(void) { return 0; }
#endif

static inline void ruk_force_avx2(int on) {
  /* (off: none; else as the processor has it, asked again) */
  if (on == 0) { RUK_SET(ruk_avx2_state, 0); return; }
  RUK_SET(ruk_avx2_state, -1);
  (void)ruk_has_avx2();
}

/* a picture's row over the screen's: each source pixel's alpha mixes it in (255: copied;
   0: left alone). The very values of ruk_blend1, in 16-bit lanes -- c a + q (255 - a) + 128 fits
   in one, and SSE2 multiplies eight of those at once where it has no multiply of 32-bit lanes
   (the 32-bit way, below, for the others: NEON and SIMD128 have one) --, eight pixels at a
   time with AVX2: a sprite's, a picture's with soft edges (0.97) */
#if defined(__SSE2__)
#define RUK_OVER16(LOAD, STORE, UNLO, UNHI, SHLO, SHHI, MUL, ADD, SUB, SRL, PACK, OR, ALL, CMP32, SET32, SET16, ZERO, SRL32, MASK, V, W) \
  const V z = ZERO();                                                                         \
  const V k255 = SET16(255), k128 = SET16(128), am = SET32((int)0xFF000000u), k255d = SET32(255); \
  for (; i + W <= n; i += W) {                                                                \
    V p = LOAD((const V*)(sp + i));                                                           \
    V a32 = SRL32(p, 24);                                                                     \
    if (MASK(CMP32(a32, k255d)) == ALL) { STORE((V*)(fp + i), p); continue; }                 \
    if (MASK(CMP32(a32, z)) == ALL) continue;                                                 \
    V q = LOAD((const V*)(fp + i));                                                           \
    V c = OR(p, am);                                                                          \
    V pl = UNLO(p, z), ph = UNHI(p, z);                                                       \
    V al = SHHI(SHLO(pl, 0xFF), 0xFF), ah = SHHI(SHLO(ph, 0xFF), 0xFF);                       \
    V xl = ADD(ADD(MUL(UNLO(c, z), al), MUL(UNLO(q, z), SUB(k255, al))), k128);               \
    V xh = ADD(ADD(MUL(UNHI(c, z), ah), MUL(UNHI(q, z), SUB(k255, ah))), k128);               \
    xl = SRL(ADD(xl, SRL(xl, 8)), 8);                                                         \
    xh = SRL(ADD(xh, SRL(xh, 8)), 8);                                                         \
    STORE((V*)(fp + i), PACK(xl, xh));                                                        \
  }
#endif

#if (defined(__x86_64__) || defined(__i386__)) && (defined(__GNUC__) || defined(__clang__))
#include <immintrin.h>
__attribute__((target("avx2"))) static intptr_t ruk_over_row2(uint32_t* fp, const uint32_t* sp, intptr_t n) {
  intptr_t i = 0;
  RUK_OVER16(_mm256_loadu_si256, _mm256_storeu_si256, _mm256_unpacklo_epi8, _mm256_unpackhi_epi8,
             _mm256_shufflelo_epi16, _mm256_shufflehi_epi16, _mm256_mullo_epi16, _mm256_add_epi16,
             _mm256_sub_epi16, _mm256_srli_epi16, _mm256_packus_epi16, _mm256_or_si256, -1,
             _mm256_cmpeq_epi32, _mm256_set1_epi32, _mm256_set1_epi16, _mm256_setzero_si256,
             _mm256_srli_epi32, _mm256_movemask_epi8, __m256i, 8)
  return i;
}
#endif

static inline void ruk_over_row(uint32_t* fp, const uint32_t* sp, intptr_t n) {
  intptr_t i = 0;
#if (defined(__x86_64__) || defined(__i386__)) && (defined(__GNUC__) || defined(__clang__))
  if (n >= 8 && ruk_has_avx2()) i = ruk_over_row2(fp, sp, n);
#endif
#if defined(__SSE2__)
  RUK_OVER16(_mm_loadu_si128, _mm_storeu_si128, _mm_unpacklo_epi8, _mm_unpackhi_epi8,
             _mm_shufflelo_epi16, _mm_shufflehi_epi16, _mm_mullo_epi16, _mm_add_epi16,
             _mm_sub_epi16, _mm_srli_epi16, _mm_packus_epi16, _mm_or_si128, 0xFFFF,
             _mm_cmpeq_epi32, _mm_set1_epi32, _mm_set1_epi16, _mm_setzero_si128,
             _mm_srli_epi32, _mm_movemask_epi8, __m128i, 4)
#else
  for (; i + 4 <= n; i += 4) {
    ruk_u4 p = ruk_load4(sp + i);
    ruk_u4 a = p >> 24;
    ruk_u4 full = (ruk_u4)(a == 255u);
    ruk_u4 none = (ruk_u4)(a == 0u);
    if (((full[0] & full[1]) & (full[2] & full[3])) != 0) { ruk_store4(fp + i, p); continue; }
    if (((none[0] & none[1]) & (none[2] & none[3])) != 0) continue;
    ruk_u4 q = ruk_load4(fp + i);
    ruk_u4 r = ruk_blend4(q, p, a);
    r = (r & ~full & ~none) | (p & full) | (q & none);
    ruk_store4(fp + i, r);
  }
#endif
  for (; i < n; i++) {
    uint32_t p = sp[i];
    uint32_t a = p >> 24;
    if (a == 255) fp[i] = p;
    else if (a != 0) fp[i] = ruk_blend1(fp[i], p, a);
  }
}

/* ---- Canvas 2D's premultiplied pixels (0.98) ------------------------------------------------ */

/* a premultiplied pixel made straight again: each color times 255 / its alpha, as canvas2d's
   unpremul does it -- four at a time where they are all opaque or all clear (the common case:
   a canvas's insides and its empty parts), the rest one by one, the very same values */
/* 255 x 65536 over a, rounded up: c 255 / a, rounded down, is c times this over 65536 for every
   c and a of a byte (each pair tried) -- a multiply where a divide was */
static const uint32_t ruk_unpremul_k[256] = {
  0u, 16711680u, 8355840u, 5570560u, 4177920u, 3342336u, 2785280u, 2387383u,
  2088960u, 1856854u, 1671168u, 1519244u, 1392640u, 1285514u, 1193692u, 1114112u,
  1044480u, 983040u, 928427u, 879563u, 835584u, 795795u, 759622u, 726595u,
  696320u, 668468u, 642757u, 618952u, 596846u, 576265u, 557056u, 539087u,
  522240u, 506415u, 491520u, 477477u, 464214u, 451668u, 439782u, 428505u,
  417792u, 407602u, 397898u, 388644u, 379811u, 371371u, 363298u, 355568u,
  348160u, 341055u, 334234u, 327680u, 321379u, 315315u, 309476u, 303849u,
  298423u, 293188u, 288133u, 283249u, 278528u, 273962u, 269544u, 265265u,
  261120u, 257103u, 253208u, 249429u, 245760u, 242199u, 238739u, 235376u,
  232107u, 228928u, 225834u, 222823u, 219891u, 217035u, 214253u, 211541u,
  208896u, 206318u, 203801u, 201346u, 198949u, 196608u, 194322u, 192089u,
  189906u, 187772u, 185686u, 183645u, 181649u, 179696u, 177784u, 175913u,
  174080u, 172286u, 170528u, 168805u, 167117u, 165463u, 163840u, 162250u,
  160690u, 159159u, 157658u, 156184u, 154738u, 153319u, 151925u, 150556u,
  149212u, 147891u, 146594u, 145319u, 144067u, 142835u, 141625u, 140435u,
  139264u, 138114u, 136981u, 135868u, 134772u, 133694u, 132633u, 131589u,
  130560u, 129548u, 128552u, 127571u, 126604u, 125652u, 124715u, 123791u,
  122880u, 121984u, 121100u, 120228u, 119370u, 118523u, 117688u, 116865u,
  116054u, 115253u, 114464u, 113685u, 112917u, 112159u, 111412u, 110674u,
  109946u, 109227u, 108518u, 107818u, 107127u, 106444u, 105771u, 105105u,
  104448u, 103800u, 103159u, 102526u, 101901u, 101283u, 100673u, 100070u,
  99475u, 98886u, 98304u, 97730u, 97161u, 96600u, 96045u, 95496u,
  94953u, 94417u, 93886u, 93362u, 92843u, 92330u, 91823u, 91321u,
  90825u, 90334u, 89848u, 89368u, 88892u, 88422u, 87957u, 87496u,
  87040u, 86590u, 86143u, 85701u, 85264u, 84831u, 84403u, 83979u,
  83559u, 83143u, 82732u, 82324u, 81920u, 81521u, 81125u, 80733u,
  80345u, 79961u, 79580u, 79203u, 78829u, 78459u, 78092u, 77729u,
  77369u, 77013u, 76660u, 76310u, 75963u, 75619u, 75278u, 74941u,
  74606u, 74275u, 73946u, 73620u, 73297u, 72977u, 72660u, 72345u,
  72034u, 71724u, 71418u, 71114u, 70813u, 70514u, 70218u, 69924u,
  69632u, 69344u, 69057u, 68773u, 68491u, 68211u, 67934u, 67659u,
  67386u, 67116u, 66847u, 66581u, 66317u, 66055u, 65795u, 65536u
};
static inline uint32_t ruk_unpremul1(uint32_t c) {
  uint32_t a = c >> 24;
  if (a == 255) return c;
  if (a == 0) return 0;
  uint32_t k = ruk_unpremul_k[a];
  uint32_t r = (((c >> 16) & 255) * k) >> 16, g = (((c >> 8) & 255) * k) >> 16, b = ((c & 255) * k) >> 16;
  if (r > 255) r = 255;
  if (g > 255) g = 255;
  if (b > 255) b = 255;
  return (a << 24) | (r << 16) | (g << 8) | b;
}
static inline void ruk_unpremul_row(uint32_t* d, const uint32_t* s, intptr_t n) {
  intptr_t i = 0;
#if defined(__SSE2__)
  /* four at a time: all opaque, copied; all clear, zero; else one by one */
  const __m128i z = _mm_setzero_si128(), am = _mm_set1_epi32((int)0xFF000000u);
  for (; i + 4 <= n; i += 4) {
    __m128i p = _mm_loadu_si128((const __m128i*)(s + i));
    __m128i a = _mm_and_si128(p, am);
    if (_mm_movemask_epi8(_mm_cmpeq_epi32(a, am)) == 0xFFFF) { _mm_storeu_si128((__m128i*)(d + i), p); continue; }
    if (_mm_movemask_epi8(_mm_cmpeq_epi32(a, z)) == 0xFFFF) { _mm_storeu_si128((__m128i*)(d + i), z); continue; }
    for (int k = 0; k < 4; k++) d[i + k] = ruk_unpremul1(s[i + k]);
  }
#else
  for (; i + 4 <= n; i += 4) {
    ruk_u4 p = ruk_load4(s + i);
    ruk_u4 a = p >> 24;
    ruk_u4 full = (ruk_u4)(a == 255u), none = (ruk_u4)(a == 0u);
    if (((full[0] & full[1]) & (full[2] & full[3])) != 0) { ruk_store4(d + i, p); continue; }
    if (((none[0] & none[1]) & (none[2] & none[3])) != 0) {
      const ruk_u4 zz = {0, 0, 0, 0};
      ruk_store4(d + i, zz);
      continue;
    }
    for (int k = 0; k < 4; k++) d[i + k] = ruk_unpremul1(s[i + k]);
  }
#endif
  for (; i < n; i++) d[i] = ruk_unpremul1(s[i]);
}

/* a premultiplied color over a run of premultiplied pixels: each channel of the pixel times
   255 - its alpha (c k + 128, plus that over 256, over 256), the color added -- canvas2d's
   `over` with one source, in 16-bit lanes */
static inline void ruk_over_const_pm(uint32_t* d, intptr_t n, uint32_t s) {
  uint32_t k = 255u - (s >> 24);
  intptr_t i = 0;
  if (k == 0) { for (; i < n; i++) d[i] = s; return; }
#if defined(__SSE2__)
  const __m128i z = _mm_setzero_si128();
  const __m128i kk = _mm_set1_epi16((short)k), k128 = _mm_set1_epi16(128);
  const __m128i sv = _mm_set1_epi32((int)s);
  for (; i + 4 <= n; i += 4) {
    __m128i q = _mm_loadu_si128((const __m128i*)(d + i));
    __m128i ql = _mm_add_epi16(_mm_mullo_epi16(_mm_unpacklo_epi8(q, z), kk), k128);
    __m128i qh = _mm_add_epi16(_mm_mullo_epi16(_mm_unpackhi_epi8(q, z), kk), k128);
    ql = _mm_srli_epi16(_mm_add_epi16(ql, _mm_srli_epi16(ql, 8)), 8);
    qh = _mm_srli_epi16(_mm_add_epi16(qh, _mm_srli_epi16(qh, 8)), 8);
    _mm_storeu_si128((__m128i*)(d + i), _mm_add_epi32(_mm_packus_epi16(ql, qh), sv));
  }
#endif
  for (; i < n; i++) {
    uint32_t c = d[i];
    uint32_t rb = (c & 0x00FF00FFu) * k + 0x00800080u;
    uint32_t ag = ((c >> 8) & 0x00FF00FFu) * k + 0x00800080u;
    d[i] = s + ((((rb + ((rb >> 8) & 0x00FF00FFu)) >> 8) & 0x00FF00FFu) |
                ((ag + ((ag >> 8) & 0x00FF00FFu)) & 0xFF00FF00u));
  }
}

/* ---- WebP (VP8): the loop filter (0.98) ------------------------------------------------------ */

/* webp.nim's loop filter across one edge at n places (8 or 16): the eight pixels across the edge
   at each place (p3 .. q3) gathered side by side, eight places to a vector of 16-bit lanes, every
   filter worked out for all of them and the one each place takes picked by masks -- the very
   values of the plain loop. mode 0: the simple filter; 1: an edge inside a macroblock (filter4);
   2: a macroblock's edge (filter6). */
typedef uint8_t ruk_b8u __attribute__((vector_size(8), aligned(1)));   /* (eight bytes anywhere) */
#if defined(__clang__) || (defined(__GNUC__) && __GNUC__ >= 12)
#define RUK_SH16(a, b, ...) __builtin_shufflevector(a, b, __VA_ARGS__)
#else
#define RUK_SH16(a, b, ...) __builtin_shuffle(a, b, (ruk_s8){__VA_ARGS__})
#endif
static inline ruk_s8 ruk_sel16(ruk_s8 m, ruk_s8 a, ruk_s8 b) { return (a & m) | (b & ~m); }
static inline ruk_s8 ruk_abs16(ruk_s8 x) { ruk_s8 m = x >> 15; return (x ^ m) - m; }
static inline ruk_s8 ruk_clip16(ruk_s8 x, int16_t lo, int16_t hi) {
  ruk_s8 l = (ruk_s8){0, 0, 0, 0, 0, 0, 0, 0} + lo, h = (ruk_s8){0, 0, 0, 0, 0, 0, 0, 0} + hi;
  x = ruk_sel16(x < l, l, x);
  return ruk_sel16(x > h, h, x);
}
static inline ruk_s8 ruk_ld8(const uint8_t* q) { return __builtin_convertvector(*(const ruk_b8u*)q, ruk_s8); }
static inline void ruk_st8(uint8_t* q, ruk_s8 v) { *(ruk_b8u*)q = __builtin_convertvector(v, ruk_b8); }
/* eight rows of eight made eight columns */
static inline void ruk_tr8(ruk_s8 r[8]) {
  ruk_s8 t0 = RUK_SH16(r[0], r[1], 0, 8, 1, 9, 2, 10, 3, 11), t1 = RUK_SH16(r[0], r[1], 4, 12, 5, 13, 6, 14, 7, 15);
  ruk_s8 t2 = RUK_SH16(r[2], r[3], 0, 8, 1, 9, 2, 10, 3, 11), t3 = RUK_SH16(r[2], r[3], 4, 12, 5, 13, 6, 14, 7, 15);
  ruk_s8 t4 = RUK_SH16(r[4], r[5], 0, 8, 1, 9, 2, 10, 3, 11), t5 = RUK_SH16(r[4], r[5], 4, 12, 5, 13, 6, 14, 7, 15);
  ruk_s8 t6 = RUK_SH16(r[6], r[7], 0, 8, 1, 9, 2, 10, 3, 11), t7 = RUK_SH16(r[6], r[7], 4, 12, 5, 13, 6, 14, 7, 15);
  ruk_s8 u0 = RUK_SH16(t0, t2, 0, 1, 8, 9, 2, 3, 10, 11), u1 = RUK_SH16(t0, t2, 4, 5, 12, 13, 6, 7, 14, 15);
  ruk_s8 u2 = RUK_SH16(t1, t3, 0, 1, 8, 9, 2, 3, 10, 11), u3 = RUK_SH16(t1, t3, 4, 5, 12, 13, 6, 7, 14, 15);
  ruk_s8 u4 = RUK_SH16(t4, t6, 0, 1, 8, 9, 2, 3, 10, 11), u5 = RUK_SH16(t4, t6, 4, 5, 12, 13, 6, 7, 14, 15);
  ruk_s8 u6 = RUK_SH16(t5, t7, 0, 1, 8, 9, 2, 3, 10, 11), u7 = RUK_SH16(t5, t7, 4, 5, 12, 13, 6, 7, 14, 15);
  r[0] = RUK_SH16(u0, u4, 0, 1, 2, 3, 8, 9, 10, 11); r[1] = RUK_SH16(u0, u4, 4, 5, 6, 7, 12, 13, 14, 15);
  r[2] = RUK_SH16(u1, u5, 0, 1, 2, 3, 8, 9, 10, 11); r[3] = RUK_SH16(u1, u5, 4, 5, 6, 7, 12, 13, 14, 15);
  r[4] = RUK_SH16(u2, u6, 0, 1, 2, 3, 8, 9, 10, 11); r[5] = RUK_SH16(u2, u6, 4, 5, 6, 7, 12, 13, 14, 15);
  r[6] = RUK_SH16(u3, u7, 0, 1, 2, 3, 8, 9, 10, 11); r[7] = RUK_SH16(u3, u7, 4, 5, 6, 7, 12, 13, 14, 15);
}
/* the filters on eight places: v[0 .. 7] the pixels p3 .. q3 across the edge, a lane a place */
static inline __attribute__((always_inline)) void ruk_vp8_eight(ruk_s8 v[8], int16_t t2, int16_t it,
                                                                 int16_t ht, int mode) {
  ruk_s8 P3 = v[0], P2 = v[1], P1 = v[2], P0 = v[3], Q0 = v[4], Q1 = v[5], Q2 = v[6], Q3 = v[7];
  ruk_s8 m = (ruk_abs16(P0 - Q0) * 4 + ruk_abs16(P1 - Q1)) <= t2;
  ruk_s8 hv = m | ~m;
  if (mode != 0) {
    m &= (ruk_abs16(P3 - P2) <= it) & (ruk_abs16(P2 - P1) <= it) & (ruk_abs16(P1 - P0) <= it) &
         (ruk_abs16(Q3 - Q2) <= it) & (ruk_abs16(Q2 - Q1) <= it) & (ruk_abs16(Q1 - Q0) <= it);
    hv = (ruk_abs16(P1 - P0) > ht) | (ruk_abs16(Q1 - Q0) > ht);
  }
  /* filter2 where the edge is sharp (all of the simple filter's) */
  ruk_s8 a = (Q0 - P0) * 3 + ruk_clip16(P1 - Q1, -128, 127);
  ruk_s8 a1 = ruk_clip16((a + 4) >> 3, -16, 15), a2 = ruk_clip16((a + 3) >> 3, -16, 15);
  ruk_s8 m2 = m & hv, mo = m & ~hv;
  ruk_s8 nP2 = P2, nP1 = P1, nP0 = ruk_sel16(m2, P0 + a2, P0), nQ0 = ruk_sel16(m2, Q0 - a1, Q0), nQ1 = Q1, nQ2 = Q2;
  if (mode == 1) {
    a = (Q0 - P0) * 3;
    a1 = ruk_clip16((a + 4) >> 3, -16, 15);
    a2 = ruk_clip16((a + 3) >> 3, -16, 15);
    ruk_s8 a3 = (a1 + 1) >> 1;
    nP1 = ruk_sel16(mo, P1 + a3, nP1); nP0 = ruk_sel16(mo, P0 + a2, nP0);
    nQ0 = ruk_sel16(mo, Q0 - a1, nQ0); nQ1 = ruk_sel16(mo, Q1 - a3, nQ1);
  } else if (mode == 2) {
    a = ruk_clip16((Q0 - P0) * 3 + ruk_clip16(P1 - Q1, -128, 127), -128, 127);
    a1 = (a * 27 + 63) >> 7;
    a2 = (a * 18 + 63) >> 7;
    ruk_s8 a3 = (a * 9 + 63) >> 7;
    nP2 = ruk_sel16(mo, P2 + a3, nP2); nP1 = ruk_sel16(mo, P1 + a2, nP1); nP0 = ruk_sel16(mo, P0 + a1, nP0);
    nQ0 = ruk_sel16(mo, Q0 - a1, nQ0); nQ1 = ruk_sel16(mo, Q1 - a2, nQ1); nQ2 = ruk_sel16(mo, Q2 - a3, nQ2);
  }
  v[1] = ruk_clip16(nP2, 0, 255); v[2] = ruk_clip16(nP1, 0, 255); v[3] = ruk_clip16(nP0, 0, 255);
  v[4] = ruk_clip16(nQ0, 0, 255); v[5] = ruk_clip16(nQ1, 0, 255); v[6] = ruk_clip16(nQ2, 0, 255);
}
static inline __attribute__((always_inline)) void ruk_vp8_do(uint8_t* p, intptr_t i, intptr_t s, intptr_t along,
                                                             int n, int thresh, int ithresh, int hevT, int mode) {
  const int16_t t2 = (int16_t)(2 * thresh + 1), it = (int16_t)ithresh, ht = (int16_t)hevT;
  for (int h = 0; h < n; h += 8) {
    ruk_s8 v[8];
    if (along == 1) {
      /* an edge between rows: each pixel across it a row's eight bytes */
      uint8_t* q = p + i + h;
      for (int j = 0; j < 8; j++) v[j] = ruk_ld8(q + (j - 4) * s);
      ruk_vp8_eight(v, t2, it, ht, mode);
      for (int j = 1; j < 7; j++) ruk_st8(q + (j - 4) * s, v[j]);
    } else {
      /* an edge between columns (s = 1): each place's eight bytes in a row, turned to columns
         and back */
      uint8_t* q = p + i + h * along - 4;
      for (int k = 0; k < 8; k++) v[k] = ruk_ld8(q + k * along);
      ruk_tr8(v);
      ruk_vp8_eight(v, t2, it, ht, mode);
      ruk_tr8(v);
      for (int k = 0; k < 8; k++) ruk_st8(q + k * along, v[k]);
    }
  }
}
/* (the simple filter reads only p1 .. q1, but its edges always have four pixels on each side
   in webp.nim: an edge 4, 8, 12 or 16 pixels in from a macroblock's corner) */
static inline void ruk_vp8_filter(uint8_t* p, intptr_t i, intptr_t s, intptr_t along, int n,
                                  int thresh, int ithresh, int hevT, int mode) {
  if (s != 1 && along != 1) return;
  switch (mode) {
    case 0: ruk_vp8_do(p, i, s, along, n, thresh, ithresh, hevT, 0); break;
    case 1: ruk_vp8_do(p, i, s, along, n, thresh, ithresh, hevT, 1); break;
    default: ruk_vp8_do(p, i, s, along, n, thresh, ithresh, hevT, 2); break;
  }
}

typedef uint8_t ruk_b4u __attribute__((vector_size(4), aligned(1)));   /* (four bytes anywhere) */
/* a row of YUV made ARGB, opaque: webp.nim's yuvToArgb (libwebp's 14-bit fixed point), four
   pixels at a time in 32-bit lanes -- y, u and v each a byte a pixel */
static inline void ruk_yuv_row(uint32_t* d, const uint8_t* y, const uint8_t* u, const uint8_t* v, intptr_t n) {
  intptr_t i = 0;
#if defined(__SSE2__)
  /* eight at a time in 16-bit lanes: each byte 256 times over, so the high half of its product
     is the product over 256; the sums kept inside 16 bits (blue's added saturating: past 16383
     it is 255 all the same), over 64 and packed to bytes 0 .. 255 -- the very clip */
  const __m128i zz = _mm_setzero_si128(), ff = _mm_set1_epi8((char)0xFF);
  for (; i + 8 <= n; i += 8) {
    __m128i Y = _mm_unpacklo_epi8(zz, _mm_loadl_epi64((const __m128i*)(y + i)));
    __m128i U = _mm_unpacklo_epi8(zz, _mm_loadl_epi64((const __m128i*)(u + i)));
    __m128i V = _mm_unpacklo_epi8(zz, _mm_loadl_epi64((const __m128i*)(v + i)));
    __m128i yy = _mm_mulhi_epu16(Y, _mm_set1_epi16(19077));
    __m128i r = _mm_adds_epi16(_mm_sub_epi16(yy, _mm_set1_epi16(14234)), _mm_mulhi_epu16(V, _mm_set1_epi16(26149)));
    __m128i g = _mm_sub_epi16(_mm_sub_epi16(_mm_add_epi16(yy, _mm_set1_epi16(8708)),
                                            _mm_mulhi_epu16(U, _mm_set1_epi16(6419))),
                              _mm_mulhi_epu16(V, _mm_set1_epi16(13320)));
    __m128i b = _mm_adds_epi16(_mm_sub_epi16(_mm_mulhi_epu16(U, _mm_set1_epi16((short)33050)), _mm_set1_epi16(17685)), yy);
    __m128i r8 = _mm_packus_epi16(_mm_srai_epi16(r, 6), zz);
    __m128i g8 = _mm_packus_epi16(_mm_srai_epi16(g, 6), zz);
    __m128i b8 = _mm_packus_epi16(_mm_srai_epi16(b, 6), zz);
    __m128i bg = _mm_unpacklo_epi8(b8, g8), ra = _mm_unpacklo_epi8(r8, ff);
    _mm_storeu_si128((__m128i*)(d + i), _mm_unpacklo_epi16(bg, ra));
    _mm_storeu_si128((__m128i*)(d + i + 4), _mm_unpackhi_epi16(bg, ra));
  }
#else
  const ruk_i4 z = {0, 0, 0, 0};
  const ruk_i4 top = z + 16383;
  for (; i + 4 <= n; i += 4) {
    ruk_i4 Y = __builtin_convertvector(*(const ruk_b4u*)(y + i), ruk_i4);
    ruk_i4 U = __builtin_convertvector(*(const ruk_b4u*)(u + i), ruk_i4);
    ruk_i4 V = __builtin_convertvector(*(const ruk_b4u*)(v + i), ruk_i4);
    ruk_i4 yy = (Y * 19077) >> 8;
    ruk_i4 r = yy + ((V * 26149) >> 8) - 14234;
    ruk_i4 g = yy - ((U * 6419) >> 8) - ((V * 13320) >> 8) + 8708;
    ruk_i4 b = yy + ((U * 33050) >> 8) - 17685;
    r = (r & ~(r >> 31)); r = ((r & (r <= top)) | (top & (r > top))) >> 6;
    g = (g & ~(g >> 31)); g = ((g & (g <= top)) | (top & (g > top))) >> 6;
    b = (b & ~(b >> 31)); b = ((b & (b <= top)) | (top & (b > top))) >> 6;
    ruk_u4 o = (ruk_u4)((r << 16) | (g << 8) | b) | 0xFF000000u;
    ruk_store4(d + i, o);
  }
#endif
  for (; i < n; i++) {
    int yy = (y[i] * 19077) >> 8;
    int r = yy + ((v[i] * 26149) >> 8) - 14234;
    int g = yy - ((u[i] * 6419) >> 8) - ((v[i] * 13320) >> 8) + 8708;
    int b = yy + ((u[i] * 33050) >> 8) - 17685;
    r = r < 0 ? 0 : r > 16383 ? 255 : r >> 6;
    g = g < 0 ? 0 : g > 16383 ? 255 : g >> 6;
    b = b < 0 ? 0 : b > 16383 ? 255 : b >> 6;
    d[i] = 0xFF000000u | ((uint32_t)r << 16) | ((uint32_t)g << 8) | (uint32_t)b;
  }
}

/* WebP lossless's color transform undone on n pixels sharing one tile's multipliers (m: green to
   red, green to blue, red to blue, signed bytes): webp.nim's uncross, four pixels at a time --
   each product a signed byte times a signed byte, inside 16 bits, over 32 */
static inline void ruk_uncross_row(uint32_t* px, intptr_t n, uint32_t m) {
  intptr_t i = 0;
  const int g2r = (int8_t)(m & 255), g2b = (int8_t)((m >> 8) & 255), r2b = (int8_t)((m >> 16) & 255);
#if defined(__SSE2__)
  const __m128i kgr = _mm_set1_epi32(g2r & 0xFFFF), kgb = _mm_set1_epi32(g2b & 0xFFFF);
  const __m128i krb = _mm_set1_epi32(r2b & 0xFFFF), ff = _mm_set1_epi32(255);
  const __m128i keep = _mm_set1_epi32((int)0xFF00FF00u);
  for (; i + 4 <= n; i += 4) {
    __m128i p = _mm_loadu_si128((const __m128i*)(px + i));
    __m128i g = _mm_srai_epi32(_mm_slli_epi32(p, 16), 24);                 /* (green, signed) */
    __m128i r = _mm_and_si128(_mm_srli_epi32(p, 16), ff);
    __m128i b = _mm_and_si128(p, ff);
    r = _mm_and_si128(_mm_add_epi32(r, _mm_srai_epi16(_mm_mullo_epi16(g, kgr), 5)), ff);
    __m128i rs = _mm_srai_epi32(_mm_slli_epi32(r, 24), 24);                /* (the new red, signed) */
    b = _mm_add_epi32(b, _mm_srai_epi16(_mm_mullo_epi16(g, kgb), 5));
    b = _mm_and_si128(_mm_add_epi32(b, _mm_srai_epi16(_mm_mullo_epi16(rs, krb), 5)), ff);
    __m128i o = _mm_or_si128(_mm_and_si128(p, keep), _mm_or_si128(_mm_slli_epi32(r, 16), b));
    _mm_storeu_si128((__m128i*)(px + i), o);
  }
#else
  for (; i + 4 <= n; i += 4) {
    ruk_u4 p = ruk_load4(px + i);
    ruk_i4 g = ((ruk_i4)(p << 16)) >> 24;
    ruk_i4 r = (ruk_i4)((p >> 16) & 255u), b = (ruk_i4)(p & 255u);
    r = (r + ((g * g2r) >> 5)) & 255;
    ruk_i4 rs = (r << 24) >> 24;
    b = (b + ((g * g2b) >> 5) + ((rs * r2b) >> 5)) & 255;
    ruk_store4(px + i, (p & 0xFF00FF00u) | ((ruk_u4)r << 16) | (ruk_u4)b);
  }
#endif
  for (; i < n; i++) {
    uint32_t argb = px[i];
    int g = (int8_t)((argb >> 8) & 255);
    int r = (int)((argb >> 16) & 255), b = (int)(argb & 255);
    r = (r + ((g2r * g) >> 5)) & 255;
    b = (b + ((g2b * g) >> 5)) & 255;
    b = (b + ((r2b * (int8_t)r) >> 5)) & 255;
    px[i] = (argb & 0xFF00FF00u) | ((uint32_t)r << 16) | (uint32_t)b;
  }
}

/* WebP lossless's three predictions that weigh each byte (webp.nim's selectPred,
   clampAddSubFull, clampAddSubHalf), one pixel's four bytes at once */
static inline uint32_t ruk_select_pred(uint32_t t, uint32_t l, uint32_t tl) {
#if defined(__SSE2__)
  /* the sum of the bytes' distances, in one instruction each */
  __m128i T = _mm_cvtsi32_si128((int)t), L = _mm_cvtsi32_si128((int)l), C = _mm_cvtsi32_si128((int)tl);
  int s = _mm_cvtsi128_si32(_mm_sad_epu8(L, C)) - _mm_cvtsi128_si32(_mm_sad_epu8(T, C));
#else
  int s = 0;
  for (int sh = 0; sh < 32; sh += 8) {
    int a = (t >> sh) & 255, b = (l >> sh) & 255, c = (tl >> sh) & 255;
    s += abs(b - c) - abs(a - c);
  }
#endif
  return s <= 0 ? t : l;
}
static inline uint32_t ruk_clamp_full(uint32_t a, uint32_t b, uint32_t c) {
#if defined(__SSE2__)
  const __m128i z = _mm_setzero_si128();
  __m128i A = _mm_unpacklo_epi8(_mm_cvtsi32_si128((int)a), z), B = _mm_unpacklo_epi8(_mm_cvtsi32_si128((int)b), z);
  __m128i C = _mm_unpacklo_epi8(_mm_cvtsi32_si128((int)c), z);
  __m128i r = _mm_sub_epi16(_mm_add_epi16(A, B), C);
  return (uint32_t)_mm_cvtsi128_si32(_mm_packus_epi16(r, r));
#else
  uint32_t o = 0;
  for (int sh = 0; sh < 32; sh += 8) {
    int v = (int)((a >> sh) & 255) + (int)((b >> sh) & 255) - (int)((c >> sh) & 255);
    o |= (uint32_t)(v < 0 ? 0 : v > 255 ? 255 : v) << sh;
  }
  return o;
#endif
}
static inline uint32_t ruk_clamp_half(uint32_t a, uint32_t b, uint32_t c) {
  uint32_t ave = (((a ^ b) & 0xFEFEFEFEu) >> 1) + (a & b);
#if defined(__SSE2__)
  /* x + (x - y) / 2, the half rounded toward zero as Nim's div is */
  const __m128i z = _mm_setzero_si128();
  __m128i X = _mm_unpacklo_epi8(_mm_cvtsi32_si128((int)ave), z), Y = _mm_unpacklo_epi8(_mm_cvtsi32_si128((int)c), z);
  __m128i d = _mm_sub_epi16(X, Y);
  __m128i h = _mm_srai_epi16(_mm_add_epi16(d, _mm_srli_epi16(d, 15)), 1);
  __m128i r = _mm_add_epi16(X, h);
  return (uint32_t)_mm_cvtsi128_si32(_mm_packus_epi16(r, r));
#else
  uint32_t o = 0;
  for (int sh = 0; sh < 32; sh += 8) {
    int x = (int)((ave >> sh) & 255), y = (int)((c >> sh) & 255);
    int v = x + (x - y) / 2;
    o |= (uint32_t)(v < 0 ? 0 : v > 255 ? 255 : v) << sh;
  }
  return o;
#endif
}

/* ---- JPEG: the inverse DCT ------------------------------------------------------------------ */

/* jpeg.nim's IDCT (stb_image's, after the IJG's jidctint: 12-bit fixed point, columns then rows)
   with the eight columns, then the eight rows, side by side in 32-bit lanes. It gives the bytes
   of the 64-bit loop -- and is not used for a block whose numbers could pass 32 bits (a broken
   file's): every value inside is at most 13715 times the sum of the sizes of the numbers it is
   made from (worked out from the formula), so the sums of a column's coefficients and of a row
   of the first pass are held under what keeps that inside; 0 then, and jpeg.nim does it in 64. */
typedef int32_t ruk_i8 __attribute__((vector_size(32)));

#define RUK_IDCT_LIM1 156579 /* (2^31 - 1 - 512) / 13715 */
#define RUK_IDCT_LIM2 155351 /* (2^31 - 1 - 65536 - 128 * 2^17) / 13715 */

#define RUK_IDCT1D(s0, s1, s2, s3, s4, s5, s6, s7)                                         \
  ruk_i8 t0, t1, t2, t3, x0, x1, x2, x3;                                                    \
  {                                                                                         \
    ruk_i8 p2 = s2, p3 = s6;                                                                \
    ruk_i8 p1 = (p2 + p3) * 2217;                                                           \
    t2 = p1 + p3 * -7567;                                                                   \
    t3 = p1 + p2 * 3135;                                                                    \
    p2 = s0; p3 = s4;                                                                       \
    t0 = (p2 + p3) * 4096;                                                                  \
    t1 = (p2 - p3) * 4096;                                                                  \
    x0 = t0 + t3; x3 = t0 - t3; x1 = t1 + t2; x2 = t1 - t2;                                 \
    t0 = s7; t1 = s5; t2 = s3; t3 = s1;                                                     \
    p3 = t0 + t2;                                                                           \
    ruk_i8 p4 = t1 + t3;                                                                    \
    p1 = t0 + t3;                                                                           \
    p2 = t1 + t2;                                                                           \
    ruk_i8 p5 = (p3 + p4) * 4816;                                                           \
    t0 = t0 * 1223; t1 = t1 * 8410; t2 = t2 * 12586; t3 = t3 * 6149;                        \
    p1 = p5 + p1 * -3685;                                                                   \
    p2 = p5 + p2 * -10497;                                                                  \
    p3 = p3 * -8034;                                                                        \
    p4 = p4 * -1597;                                                                        \
    t3 += p1 + p4; t2 += p2 + p3; t1 += p2 + p4; t0 += p1 + p3;                             \
  }

/* (as macros: an eight-lane vector passed to a function is a different thing with AVX and
   without, which GCC notes) */
#define ruk_abs8(e) ({ ruk_i8 v_ = (e), s_ = v_ >> 31; (v_ ^ s_) - s_; })
#define ruk_max8(e) ({ ruk_i8 v_ = (e); int32_t m_ = v_[0];                                 \
                       for (int i_ = 1; i_ < 8; i_++) m_ = v_[i_] > m_ ? v_[i_] : m_; m_; })
#define ruk_byte8(e) ({ ruk_i8 v_ = (e); v_ &= ~(v_ >> 31); ruk_i8 b_ = (ruk_i8)(v_ > 255);  \
                        (v_ & ~b_) | (255 & b_); })

#define RUK_IDCT_BODY                                                                       \
  ruk_i8 r[8];                                                                              \
  for (int k = 0; k < 8; k++) memcpy(&r[k], blk + 8 * k, 32);                               \
  ruk_i8 l1 = ruk_abs8(r[0]);                                                               \
  for (int k = 1; k < 8; k++) l1 += ruk_abs8(r[k]);                                         \
  if (ruk_max8(l1) > RUK_IDCT_LIM1) return 0;                                               \
  int32_t v[64], vt[64];                                                                    \
  {                                                                                         \
    RUK_IDCT1D(r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7])                              \
    x0 += 512; x1 += 512; x2 += 512; x3 += 512;                                             \
    ruk_i8 o;                                                                               \
    o = (x0 + t3) >> 10; memcpy(v + 0, &o, 32);                                             \
    o = (x0 - t3) >> 10; memcpy(v + 56, &o, 32);                                            \
    o = (x1 + t2) >> 10; memcpy(v + 8, &o, 32);                                             \
    o = (x1 - t2) >> 10; memcpy(v + 48, &o, 32);                                            \
    o = (x2 + t1) >> 10; memcpy(v + 16, &o, 32);                                            \
    o = (x2 - t1) >> 10; memcpy(v + 40, &o, 32);                                            \
    o = (x3 + t0) >> 10; memcpy(v + 24, &o, 32);                                            \
    o = (x3 - t0) >> 10; memcpy(v + 32, &o, 32);                                            \
  }                                                                                         \
  for (int y = 0; y < 8; y++)                                                               \
    for (int x = 0; x < 8; x++) vt[x * 8 + y] = v[y * 8 + x];                               \
  ruk_i8 c[8];                                                                              \
  for (int k = 0; k < 8; k++) memcpy(&c[k], vt + 8 * k, 32);                                \
  l1 = ruk_abs8(c[0]);                                                                      \
  for (int k = 1; k < 8; k++) l1 += ruk_abs8(c[k]);                                         \
  if (ruk_max8(l1) > RUK_IDCT_LIM2) return 0;                                               \
  {                                                                                         \
    RUK_IDCT1D(c[0], c[1], c[2], c[3], c[4], c[5], c[6], c[7])                              \
    const int32_t bias = 65536 + (128 << 17);                                               \
    x0 += bias; x1 += bias; x2 += bias; x3 += bias;                                         \
    ruk_i8 o;                                                                               \
    o = ruk_byte8((x0 + t3) >> 17); memcpy(vt + 0, &o, 32);                                 \
    o = ruk_byte8((x0 - t3) >> 17); memcpy(vt + 56, &o, 32);                                \
    o = ruk_byte8((x1 + t2) >> 17); memcpy(vt + 8, &o, 32);                                 \
    o = ruk_byte8((x1 - t2) >> 17); memcpy(vt + 48, &o, 32);                                \
    o = ruk_byte8((x2 + t1) >> 17); memcpy(vt + 16, &o, 32);                                \
    o = ruk_byte8((x2 - t1) >> 17); memcpy(vt + 40, &o, 32);                                \
    o = ruk_byte8((x3 + t0) >> 17); memcpy(vt + 24, &o, 32);                                \
    o = ruk_byte8((x3 - t0) >> 17); memcpy(vt + 32, &o, 32);                                \
  }                                                                                         \
  for (int y = 0; y < 8; y++) {                                                             \
    uint8_t* d = out + y * stride;                                                          \
    for (int x = 0; x < 8; x++) d[x] = (uint8_t)vt[x * 8 + y];                              \
  }                                                                                         \
  return 1;

static inline int ruk_idct1(const int32_t* blk, uint8_t* out, intptr_t stride) { RUK_IDCT_BODY }
#if (defined(__x86_64__) || defined(__i386__)) && (defined(__GNUC__) || defined(__clang__))
__attribute__((target("avx2"))) static int ruk_idct2(const int32_t* blk, uint8_t* out, intptr_t stride) {
  RUK_IDCT_BODY
}
#endif
static inline int ruk_idct(const int32_t* blk, uint8_t* out, intptr_t stride) {
  /* a block's dequantized coefficients (natural order) -> its 8x8 bytes, `stride` apart; 0 when
     it is left to the 64-bit loop */
  int32_t any = 0;
  for (int i = 1; i < 64; i++) any |= blk[i];
  if (any == 0) {
    /* (only its average, as smooth parts are: one value, what the loop gives -- the columns
       4 * dc, each row's x 16384 * dc, (16384 * dc + 65536 + 128 * 2^17) >> 17) */
    int32_t b = ((blk[0] + 4) >> 3) + 128;
    uint8_t v = (uint8_t)(b < 0 ? 0 : b > 255 ? 255 : b);
    for (int y = 0; y < 8; y++) memset(out + y * stride, v, 8);
    return 1;
  }
#if (defined(__x86_64__) || defined(__i386__)) && (defined(__GNUC__) || defined(__clang__))
  /* (SSE2 has no 32-bit lane multiply: there the plain loop is as quick) */
  if (ruk_has_avx2()) return ruk_idct2(blk, out, stride);
  return 0;
#else
  return ruk_idct1(blk, out, stride);
#endif
}

/* ---- JPEG: colors ----------------------------------------------------------------------------- */

/* a row of YCbCr bytes -> opaque RGB pixels, as jpeg.nim's colorRow: in 16-bit fixed point,
   rounded, clamped */
#define RUK_YCC_BODY                                                                        \
  intptr_t i = 0;                                                                           \
  for (; i + 8 <= n; i += 8) {                                                              \
    ruk_i8 yy = {y[i], y[i + 1], y[i + 2], y[i + 3], y[i + 4], y[i + 5], y[i + 6], y[i + 7]}; \
    ruk_i8 cb = {cbp[i], cbp[i + 1], cbp[i + 2], cbp[i + 3], cbp[i + 4], cbp[i + 5], cbp[i + 6], cbp[i + 7]}; \
    ruk_i8 cr = {crp[i], crp[i + 1], crp[i + 2], crp[i + 3], crp[i + 4], crp[i + 5], crp[i + 6], crp[i + 7]}; \
    yy = (yy << 16) + 32768;                                                                \
    cb -= 128; cr -= 128;                                                                   \
    ruk_i8 r = ruk_byte8((yy + 91881 * cr) >> 16);                                          \
    ruk_i8 g = ruk_byte8((yy - 22554 * cb - 46802 * cr) >> 16);                             \
    ruk_i8 b = ruk_byte8((yy + 116130 * cb) >> 16);                                         \
    ruk_i8 p = (r << 16) | (g << 8) | b | (ruk_i8){-16777216, -16777216, -16777216, -16777216, \
                                                   -16777216, -16777216, -16777216, -16777216}; \
    memcpy(o + i, &p, 32);                                                                  \
  }                                                                                         \
  for (; i < n; i++) {                                                                      \
    int32_t yy = ((int32_t)y[i] << 16) + 32768, cb = cbp[i] - 128, cr = crp[i] - 128;       \
    int32_t r = (yy + 91881 * cr) >> 16, g = (yy - 22554 * cb - 46802 * cr) >> 16,         \
            b = (yy + 116130 * cb) >> 16;                                                   \
    r = r < 0 ? 0 : r > 255 ? 255 : r;                                                      \
    g = g < 0 ? 0 : g > 255 ? 255 : g;                                                      \
    b = b < 0 ? 0 : b > 255 ? 255 : b;                                                      \
    o[i] = 0xFF000000u | ((uint32_t)r << 16) | ((uint32_t)g << 8) | (uint32_t)b;            \
  }

static inline void ruk_ycc1(uint32_t* o, const uint8_t* y, const uint8_t* cbp, const uint8_t* crp, intptr_t n) {
  RUK_YCC_BODY
}
#if (defined(__x86_64__) || defined(__i386__)) && (defined(__GNUC__) || defined(__clang__))
__attribute__((target("avx2"))) static void ruk_ycc2(uint32_t* o, const uint8_t* y, const uint8_t* cbp,
                                                     const uint8_t* crp, intptr_t n) {
  RUK_YCC_BODY
}
#endif
static inline void ruk_ycc(uint32_t* o, const uint8_t* y, const uint8_t* cbp, const uint8_t* crp, intptr_t n) {
#if (defined(__x86_64__) || defined(__i386__)) && (defined(__GNUC__) || defined(__clang__))
  if (ruk_has_avx2()) { ruk_ycc2(o, y, cbp, crp, n); return; }
#endif
  ruk_ycc1(o, y, cbp, crp, n);
}

/* ---- JPEG: a color plane made full size ------------------------------------------------------ */

/* the "fancy" upsampling of libjpeg for a plane at half the width: t[i] = 3 * near[i] + far[i]
   (half the height too; 4 * near[i] when not), out[0] = (t[0] + 2) >> 2, then for i in 1 ..< vw
   out[2i - 1] = (3 t[i-1] + t[i] + 8) >> 4 and out[2i] = (3 t[i] + t[i-1] + 8) >> 4, and
   out[2 vw - 1] = (t[vw - 1] + 2) >> 2 -- those below w; eight pairs at a time in 16-bit lanes */
static inline ruk_u8h ruk_widen8(const uint8_t* p) {
#if defined(__clang__) || (defined(__GNUC__) && __GNUC__ >= 9)
  ruk_b8 b;
  memcpy(&b, p, 8);
  return __builtin_convertvector(b, ruk_u8h);
#else
  ruk_u8h v = {p[0], p[1], p[2], p[3], p[4], p[5], p[6], p[7]};
  return v;
#endif
}

static inline void ruk_fancy2(uint8_t* out, const uint8_t* nr, const uint8_t* fr, intptr_t vw, intptr_t w, int vs) {
#define RUK_T(i) (vs == 2 ? 3 * (int)nr[i] + (int)fr[i] : 4 * (int)nr[i])
  if (w <= 0 || vw <= 0) return;
  int t1 = RUK_T(0);
  out[0] = (uint8_t)((t1 + 2) >> 2);
  intptr_t i = 1;
#if defined(__BYTE_ORDER__) && __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__
  /* (a 16-bit lane's low byte first: A | B << 8 is the pair in order) */
  for (; i + 8 <= vw && 2 * (i + 7) < w; i += 8) {
    ruk_u8h n0 = ruk_widen8(nr + i - 1), n1 = ruk_widen8(nr + i);
    ruk_u8h a0, a1;
    if (vs == 2) {
      a0 = 3 * n0 + ruk_widen8(fr + i - 1);
      a1 = 3 * n1 + ruk_widen8(fr + i);
    } else {
      a0 = 4 * n0;
      a1 = 4 * n1;
    }
    ruk_u8h lo = (3 * a0 + a1 + 8) >> 4;
    ruk_u8h hi = (3 * a1 + a0 + 8) >> 4;
    ruk_u8h pr = lo | (hi << 8);
    memcpy(out + 2 * i - 1, &pr, 16);
  }
  if (i > 1) t1 = RUK_T(i - 1);
#endif
  for (; i < vw; i++) {
    int t0 = t1;
    t1 = RUK_T(i);
    if (2 * i - 1 < w) out[2 * i - 1] = (uint8_t)((3 * t0 + t1 + 8) >> 4);
    if (2 * i < w) out[2 * i] = (uint8_t)((3 * t1 + t0 + 8) >> 4);
  }
  if (2 * vw - 1 < w) out[2 * vw - 1] = (uint8_t)((t1 + 2) >> 2);
#undef RUK_T
}

/* ---- PNG: the row filters ------------------------------------------------------------------- */

/* the five filters of a row (None, Sub, Up, Average, Paeth) of n bytes, `ch` a pixel, with the
   row above: x the byte, a the one a pixel to its left, b above, c above-left (0 off the edge) */
#define RUK_PAETH_S(a, b, c)                                                                \
  ({ int pa_ = abs((b) - (c)), pb_ = abs((a) - (c)), pc_ = abs((a) + (b) - 2 * (c));        \
     (pa_ <= pb_ && pa_ <= pc_) ? (a) : (pb_ <= pc_ ? (b) : (c)); })

static inline int ruk_png_one(int kind, int x, int a, int b, int c) {
  switch (kind) {
    case 0: return x;
    case 1: return x - a;
    case 2: return x - b;
    case 3: return x - ((a + b) >> 1);
    default: return x - RUK_PAETH_S(a, b, c);
  }
}

#define RUK_ABS16(v) ({ ruk_s8 v_ = (v), s_ = v_ >> 15; (v_ ^ s_) - s_; })
#define RUK_PAETH_V(a, b, c)                                                                \
  ({ ruk_s8 pa_ = RUK_ABS16((b) - (c)), pb_ = RUK_ABS16((a) - (c)),                         \
            pc_ = RUK_ABS16((a) + (b) - 2 * (c));                                           \
     ruk_s8 m1_ = (ruk_s8)(pa_ <= pb_) & (ruk_s8)(pa_ <= pc_), m2_ = (ruk_s8)(pb_ <= pc_);  \
     ((a) & m1_) | (~m1_ & (((b) & m2_) | ((c) & ~m2_))); })
/* (the size of a filtered byte as PNG encoders weigh it: f taken as signed) */
#define RUK_MAG16(f) ({ ruk_s8 d_ = (f) & 255, t_ = 256 - d_, k_ = (ruk_s8)(d_ < t_); (d_ & k_) | (t_ & ~k_); })

/* sums[k]: the sum of the sizes of the row's bytes filtered with filter k, all five at once */
static inline void ruk_png_sums(const uint8_t* cp, const uint8_t* up, intptr_t n, int ch, int64_t* sums) {
  for (int k = 0; k < 5; k++) sums[k] = 0;
  intptr_t i = 0;
  for (; i < n && i < ch; i++)
    for (int k = 0; k < 5; k++) {
      int f = ruk_png_one(k, cp[i], 0, up[i], 0) & 255;
      sums[k] += f < 128 ? f : 256 - f;
    }
  ruk_s8 acc[5] = {{0}, {0}, {0}, {0}, {0}};
  int pend = 0;
  for (; i + 8 <= n; i += 8) {
    ruk_s8 x = (ruk_s8)ruk_widen8(cp + i), a = (ruk_s8)ruk_widen8(cp + i - ch);
    ruk_s8 b = (ruk_s8)ruk_widen8(up + i), c = (ruk_s8)ruk_widen8(up + i - ch);
    acc[0] += RUK_MAG16(x);
    acc[1] += RUK_MAG16(x - a);
    acc[2] += RUK_MAG16(x - b);
    acc[3] += RUK_MAG16(x - ((a + b) >> 1));
    acc[4] += RUK_MAG16(x - RUK_PAETH_V(a, b, c));
    /* (a lane holds 128 at most a step: emptied before it could pass 16 bits) */
    if (++pend == 255) {
      for (int k = 0; k < 5; k++) {
        for (int j = 0; j < 8; j++) sums[k] += (uint16_t)acc[k][j];
        acc[k] = (ruk_s8){0};
      }
      pend = 0;
    }
  }
  for (int k = 0; k < 5; k++)
    for (int j = 0; j < 8; j++) sums[k] += (uint16_t)acc[k][j];
  for (; i < n; i++)
    for (int k = 0; k < 5; k++) {
      int f = ruk_png_one(k, cp[i], cp[i - ch], up[i], up[i - ch]) & 255;
      sums[k] += f < 128 ? f : 256 - f;
    }
}

/* the row filtered with filter `kind` into out */
static inline void ruk_png_filter(uint8_t* out, const uint8_t* cp, const uint8_t* up, intptr_t n, int ch, int kind) {
  intptr_t i = 0;
  if (kind == 0) { memcpy(out, cp, (size_t)n); return; }
  for (; i < n && i < ch; i++) out[i] = (uint8_t)ruk_png_one(kind, cp[i], 0, up[i], 0);
  for (; i + 8 <= n; i += 8) {
    ruk_s8 x = (ruk_s8)ruk_widen8(cp + i), a = (ruk_s8)ruk_widen8(cp + i - ch);
    ruk_s8 b = (ruk_s8)ruk_widen8(up + i), c = (ruk_s8)ruk_widen8(up + i - ch);
    ruk_s8 f;
    switch (kind) {
      case 1: f = x - a; break;
      case 2: f = x - b; break;
      case 3: f = x - ((a + b) >> 1); break;
      default: f = x - RUK_PAETH_V(a, b, c); break;
    }
    for (int j = 0; j < 8; j++) out[i + j] = (uint8_t)f[j];
  }
  for (; i < n; i++) out[i] = (uint8_t)ruk_png_one(kind, cp[i], cp[i - ch], up[i], up[i - ch]);
}

/* ---- zlib: the Adler-32 check ---------------------------------------------------------------- */

/* the check after n more bytes: 16 at a time, each lane holding its column's sum and the sum of
   those sums -- s2 then gets 16 m s1 + 16 (the sums of sums) + (16 - j) times column j's sum;
   the modulo every 5552 bytes, as zlib takes it */
typedef uint32_t ruk_u16w __attribute__((vector_size(64)));
static inline uint32_t ruk_adler32(uint32_t adler, const uint8_t* p, intptr_t n) {
  uint64_t s1 = adler & 0xFFFFu, s2 = adler >> 16;
  while (n > 0) {
    intptr_t blk = n < 5552 ? n : 5552;
    intptr_t m = blk / 16;
    n -= blk;
    if (m > 0) {
      ruk_u16w v1 = {0}, vp = {0};
      for (intptr_t k = 0; k < m; k++, p += 16) {
#if defined(__clang__) || (defined(__GNUC__) && __GNUC__ >= 9)
        ruk_b16 b;
        memcpy(&b, p, 16);
        ruk_u16w w = __builtin_convertvector(b, ruk_u16w);
#else
        ruk_u16w w = {p[0], p[1], p[2], p[3], p[4], p[5], p[6], p[7],
                      p[8], p[9], p[10], p[11], p[12], p[13], p[14], p[15]};
#endif
        vp += v1;
        v1 += w;
      }
      uint64_t sp = 0, sw = 0, sc = 0;
      for (int j = 0; j < 16; j++) {
        sp += vp[j];
        sc += v1[j];
        sw += (uint64_t)(16 - j) * v1[j];
      }
      s2 += 16u * (uint64_t)m * s1 + 16u * sp + sw;
      s1 += sc;
    }
    for (intptr_t i = 16 * m; i < blk; i++) {
      s1 += *p++;
      s2 += s1;
    }
    s1 %= 65521u;
    s2 %= 65521u;
  }
  return (uint32_t)((s2 << 16) | s1);
}

/* ---- camera and video frames ------------------------------------------------------------------ */

#define RUK_CLIP8(v) ({ ruk_i8 c_ = (v); c_ &= ~(c_ >> 31); ruk_i8 b_ = (ruk_i8)(c_ > 255); (c_ & ~b_) | (255 & b_); })

/* a webcam's YUYV (4:2:2) row -> opaque RGB: BT.601, limited range, as capture.nim's loop; `pairs`
   pairs of pixels (four bytes each) */
static inline void ruk_yuyv_row(uint32_t* o, const uint8_t* s, intptr_t pairs) {
  intptr_t k = 0;
  for (; k + 4 <= pairs; k += 4, s += 16, o += 8) {
    ruk_i8 yy = {s[0], s[2], s[4], s[6], s[8], s[10], s[12], s[14]};
    ruk_i8 u = {s[1], s[1], s[5], s[5], s[9], s[9], s[13], s[13]};
    ruk_i8 v = {s[3], s[3], s[7], s[7], s[11], s[11], s[15], s[15]};
    yy = (yy - 16) * 298;
    u -= 128;
    v -= 128;
    ruk_i8 r = RUK_CLIP8((yy + 409 * v + 128) >> 8);
    ruk_i8 g = RUK_CLIP8((yy + (-100 * u - 208 * v + 128)) >> 8);
    ruk_i8 b = RUK_CLIP8((yy + 516 * u + 128) >> 8);
    ruk_i8 p = (r << 16) | (g << 8) | b | (ruk_i8){-16777216, -16777216, -16777216, -16777216,
                                                   -16777216, -16777216, -16777216, -16777216};
    memcpy(o, &p, 32);
  }
  for (; k < pairs; k++, s += 4, o += 2) {
    int y0 = (s[0] - 16) * 298, u = s[1] - 128, y1 = (s[2] - 16) * 298, v = s[3] - 128;
    int r = 409 * v + 128, g = -100 * u - 208 * v + 128, b = 516 * u + 128;
#define RUK_C(x) ((uint32_t)((x) < 0 ? 0 : (x) > 255 ? 255 : (x)))
    o[0] = 0xFF000000u | RUK_C((y0 + r) >> 8) << 16 | RUK_C((y0 + g) >> 8) << 8 | RUK_C((y0 + b) >> 8);
    o[1] = 0xFF000000u | RUK_C((y1 + r) >> 8) << 16 | RUK_C((y1 + g) >> 8) << 8 | RUK_C((y1 + b) >> 8);
#undef RUK_C
  }
}

/* a row of pixels -> a video's luma bytes, limited range: (cr R + cg G + cb B + 32768) >> 16 + 16
   clamped to 16 .. 235, as media.nim's loop */
static inline void ruk_luma_row(uint8_t* o, const uint32_t* px, intptr_t n, int32_t cr, int32_t cg, int32_t cb) {
  intptr_t i = 0;
  for (; i + 8 <= n; i += 8) {
    ruk_i8 p;
    memcpy(&p, px + i, 32);
    ruk_i8 r = (p >> 16) & 255, g = (p >> 8) & 255, b = p & 255;
    ruk_i8 y = ((cr * r + cg * g + cb * b + 32768) >> 16) + 16;
    ruk_i8 lo = (ruk_i8)(y < 16), hi = (ruk_i8)(y > 235);
    y = (y & ~lo & ~hi) | (16 & lo) | (235 & hi);
    for (int j = 0; j < 8; j++) o[i + j] = (uint8_t)y[j];
  }
  for (; i < n; i++) {
    uint32_t p = px[i];
    int32_t y = ((cr * (int32_t)((p >> 16) & 255) + cg * (int32_t)((p >> 8) & 255) + cb * (int32_t)(p & 255) +
                  32768) >> 16) + 16;
    o[i] = (uint8_t)(y < 16 ? 16 : y > 235 ? 235 : y);
  }
}

/* (0.99.1) a row pair -> a video's chroma bytes (4:2:0): each 2 x 2 block's sums of red, green
   and blue, (c R + c G + c B + 131072) >> 18 + 128 clamped to 16 .. 240, as media.nim's loop --
   four blocks at a time */
static inline void ruk_chroma_row(uint8_t* u, uint8_t* v, const uint32_t* r0, const uint32_t* r1, intptr_t n,
                                  int32_t ur, int32_t ug, int32_t ub, int32_t vr, int32_t vg, int32_t vb) {
  intptr_t i = 0;
  for (; i + 4 <= n; i += 4) {
    ruk_i4 r = {0}, g = {0}, b = {0};
    for (int k = 0; k < 4; k++) {
      uint32_t a0 = r0[2 * (i + k)], a1 = r0[2 * (i + k) + 1], b0 = r1[2 * (i + k)], b1 = r1[2 * (i + k) + 1];
      r[k] = (int32_t)(((a0 >> 16) & 255) + ((a1 >> 16) & 255) + ((b0 >> 16) & 255) + ((b1 >> 16) & 255));
      g[k] = (int32_t)(((a0 >> 8) & 255) + ((a1 >> 8) & 255) + ((b0 >> 8) & 255) + ((b1 >> 8) & 255));
      b[k] = (int32_t)((a0 & 255) + (a1 & 255) + (b0 & 255) + (b1 & 255));
    }
    ruk_i4 cu = ((ur * r + ug * g + ub * b + 131072) >> 18) + 128;
    ruk_i4 cv = ((vr * r + vg * g + vb * b + 131072) >> 18) + 128;
    for (int k = 0; k < 4; k++) {
      u[i + k] = (uint8_t)(cu[k] < 16 ? 16 : cu[k] > 240 ? 240 : cu[k]);
      v[i + k] = (uint8_t)(cv[k] < 16 ? 16 : cv[k] > 240 ? 240 : cv[k]);
    }
  }
  for (; i < n; i++) {
    uint32_t a0 = r0[2 * i], a1 = r0[2 * i + 1], b0 = r1[2 * i], b1 = r1[2 * i + 1];
    int32_t r = (int32_t)(((a0 >> 16) & 255) + ((a1 >> 16) & 255) + ((b0 >> 16) & 255) + ((b1 >> 16) & 255));
    int32_t g = (int32_t)(((a0 >> 8) & 255) + ((a1 >> 8) & 255) + ((b0 >> 8) & 255) + ((b1 >> 8) & 255));
    int32_t b = (int32_t)((a0 & 255) + (a1 & 255) + (b0 & 255) + (b1 & 255));
    int32_t cu = ((ur * r + ug * g + ub * b + 131072) >> 18) + 128;
    int32_t cv = ((vr * r + vg * g + vb * b + 131072) >> 18) + 128;
    u[i] = (uint8_t)(cu < 16 ? 16 : cu > 240 ? 240 : cu);
    v[i] = (uint8_t)(cv < 16 ? 16 : cv > 240 ? 240 : cv);
  }
}

/* (0.99.1) outlines' areas -> how much of each pixel they cover, 0..255: the running sum is kept
   in order (the same floats as the plain loop), what is made of it four at a time */
static inline void ruk_coverage(uint8_t* o, const float* a, intptr_t n) {
  typedef float ruk_f4 __attribute__((vector_size(16)));
  float acc = 0;
  intptr_t i = 0;
  for (; i + 4 <= n; i += 4) {
    ruk_f4 s;
    acc += a[i]; s[0] = acc;
    acc += a[i + 1]; s[1] = acc;
    acc += a[i + 2]; s[2] = acc;
    acc += a[i + 3]; s[3] = acc;
    ruk_u4 bits;
    memcpy(&bits, &s, 16);
    bits &= 0x7FFFFFFFu;                       /* (abs) */
    memcpy(&s, &bits, 16);
    ruk_u4 less = (ruk_u4)(s < 1.0f);          /* (the smaller of it and 1) */
    bits = (bits & less) | (0x3F800000u & ~less);
    memcpy(&s, &bits, 16);
    s = s * 255.0f + 0.5f;
    ruk_i4 q = __builtin_convertvector(s, ruk_i4);
    o[i] = (uint8_t)q[0]; o[i + 1] = (uint8_t)q[1]; o[i + 2] = (uint8_t)q[2]; o[i + 3] = (uint8_t)q[3];
  }
  for (; i < n; i++) {
    acc += a[i];
    float v = acc < 0 ? -acc : acc;
    if (!(v < 1.0f)) v = 1.0f;
    o[i] = (uint8_t)(int32_t)(v * 255.0f + 0.5f);
  }
}

/* (0.99.1) the mixer: `n` samples of a sound at its own rate added into the sums, times `g`
   (`mono`: each one to both sides); and the sums as 16-bit samples -- softly past three quarters
   of full scale (`tanhf`), four at a time where none is */
static inline void ruk_mix_add(float* acc, const int16_t* s, intptr_t frames, float g, int mono) {
  if (mono) {
    for (intptr_t f = 0; f < frames; f++) {
      float a = (float)s[f] * g;
      acc[2 * f] += a;
      acc[2 * f + 1] += a;
    }
  } else {
    intptr_t i = 0, n = frames * 2;
    typedef float ruk_f4 __attribute__((vector_size(16)));
    for (; i + 4 <= n; i += 4) {
      ruk_f4 x = {(float)s[i], (float)s[i + 1], (float)s[i + 2], (float)s[i + 3]}, d;
      memcpy(&d, acc + i, 16);
      d += x * g;
      memcpy(acc + i, &d, 16);
    }
    for (; i < n; i++) acc[i] += (float)s[i] * g;
  }
}

static inline void ruk_mix_out(int16_t* dst, const float* acc, intptr_t n) {
  typedef float ruk_f4 __attribute__((vector_size(16)));
  intptr_t i = 0;
  for (; i + 4 <= n; i += 4) {
    ruk_f4 x;
    memcpy(&x, acc + i, 16);
    if (x[0] > 0.75f || x[1] > 0.75f || x[2] > 0.75f || x[3] > 0.75f ||
        x[0] < -0.75f || x[1] < -0.75f || x[2] < -0.75f || x[3] < -0.75f) break;
    x = x * 32767.0f;
    ruk_i4 q = __builtin_convertvector(x, ruk_i4);
    dst[i] = (int16_t)q[0]; dst[i + 1] = (int16_t)q[1]; dst[i + 2] = (int16_t)q[2]; dst[i + 3] = (int16_t)q[3];
  }
  for (; i < n; i++) {
    float x = acc[i];
    if (x > 0.75f) x = 0.75f + 0.25f * tanhf((x - 0.75f) * 4);
    else if (x < -0.75f) x = -0.75f - 0.25f * tanhf((-x - 0.75f) * 4);
    float y = x * 32767.0f;
    if (y < -32768.0f) y = -32768.0f;
    if (y > 32767.0f) y = 32767.0f;
    dst[i] = (int16_t)(int32_t)y;
  }
}

/* (0.99.1) the software 3D view's triangles: a row's pixels inside one -- each pixel's edge
   functions the row's start plus its place times their steps, as view3d's loop works them out
   --, their depth tested and written, four at a time. `t`: w0 w1 w2 at the row's start, their
   steps, 1 / area, the corners' 1 / depth and shades; `rgb` the color, `flat` its pixel when not
   `smooth` */
static inline void ruk_tri_row(uint32_t* px, float* zb, intptr_t n, const float* t, uint32_t flat, int smooth,
                               uint32_t rgb) {
  typedef float ruk_f4 __attribute__((vector_size(16)));
  const float w0 = t[0], w1 = t[1], w2 = t[2];
  const float e0 = t[3], e1 = t[4], e2 = t[5], inv = t[6];
  const float az = t[7], bz = t[8], cz = t[9], as = t[10], bs = t[11], cs = t[12];
  const float cr = (float)((rgb >> 16) & 255), cg = (float)((rgb >> 8) & 255), cb = (float)(rgb & 255);
  const ruk_u4 top = {0x3F99999Au, 0x3F99999Au, 0x3F99999Au, 0x3F99999Au};   /* (1.2f) */
  /* (where the row can be inside it at all: each edge's own bound, worked out, two pixels more
     each way -- the test below decides each pixel itself) */
  float lo = 0.0f, hi = (float)n;
  const float ws[3] = {w0, w1, w2}, es[3] = {e0, e1, e2};
  for (int k = 0; k < 3; k++) {
    if (es[k] > 0.0f) { float b = -ws[k] / es[k]; if (b > lo) lo = b; }
    else if (es[k] < 0.0f) { float b = -ws[k] / es[k]; if (b < hi) hi = b; }
    else if (ws[k] < 0.0f) return;
  }
  if (!(lo <= hi + 4.0f)) return;               /* (none of it, or not a number) */
  intptr_t x = lo > 2.0f ? (intptr_t)lo - 2 : 0;
  if (hi + 3.0f < (float)n) n = (intptr_t)hi + 3;
  if (x >= n) return;
  ruk_f4 f = {(float)x, (float)(x + 1), (float)(x + 2), (float)(x + 3)};   /* (whole numbers: exact) */
  for (; x + 4 <= n; x += 4, f += 4.0f) {
    ruk_f4 v0 = w0 + f * e0, v1 = w1 + f * e1, v2 = w2 + f * e2;
    ruk_i4 in = (v0 >= 0.0f) & (v1 >= 0.0f) & (v2 >= 0.0f);
    if (!(in[0] | in[1] | in[2] | in[3])) continue;
    ruk_f4 l0 = v0 * inv, l1 = v1 * inv;
    ruk_f4 l2 = 1.0f - l0 - l1;
    ruk_f4 iz = l0 * az + l1 * bz + l2 * cz;
    ruk_f4 z;
    memcpy(&z, zb + x, 16);
    ruk_u4 pm = (ruk_u4)(in & (iz > z));
    if (!(pm[0] | pm[1] | pm[2] | pm[3])) continue;
    ruk_u4 zi, ii;
    memcpy(&zi, &z, 16);
    memcpy(&ii, &iz, 16);
    zi = (ii & pm) | (zi & ~pm);
    memcpy(zb + x, &zi, 16);
    ruk_u4 c;
    if (smooth) {
      ruk_f4 q = l0 * as + l1 * bs + l2 * cs;
      ruk_u4 lo = (ruk_u4)(q < 0.0f), hi = (ruk_u4)(q > 1.2f), qb;
      memcpy(&qb, &q, 16);
      qb = (qb & ~lo & ~hi) | (top & hi);
      memcpy(&q, &qb, 16);
      ruk_i4 r = __builtin_convertvector(q * cr, ruk_i4), g = __builtin_convertvector(q * cg, ruk_i4),
             b = __builtin_convertvector(q * cb, ruk_i4);
      ruk_i4 rm = r < 255, gm = g < 255, bm = b < 255;
      r = (r & rm) | (255 & ~rm);
      g = (g & gm) | (255 & ~gm);
      b = (b & bm) | (255 & ~bm);
      c = 0xFF000000u | ((ruk_u4)r << 16) | ((ruk_u4)g << 8) | (ruk_u4)b;
    } else c = (ruk_u4){flat, flat, flat, flat};
    ruk_u4 p;
    memcpy(&p, px + x, 16);
    p = (c & pm) | (p & ~pm);
    memcpy(px + x, &p, 16);
  }
  for (; x < n; x++) {
    float fx = (float)x;
    float a0 = w0 + fx * e0, a1 = w1 + fx * e1, a2 = w2 + fx * e2;
    if (a0 >= 0 && a1 >= 0 && a2 >= 0) {
      float l0 = a0 * inv, l1 = a1 * inv;
      float l2 = 1.0f - l0 - l1;
      float iz = l0 * az + l1 * bz + l2 * cz;
      if (iz > zb[x]) {
        zb[x] = iz;
        if (smooth) {
          float q = l0 * as + l1 * bs + l2 * cs;
          q = q < 0 ? 0 : q > 1.2f ? 1.2f : q;
          int32_t r = (int32_t)(cr * q), g = (int32_t)(cg * q), b = (int32_t)(cb * q);
          px[x] = 0xFF000000u | ((uint32_t)(r < 255 ? r : 255) << 16) | ((uint32_t)(g < 255 ? g : 255) << 8) |
                  (uint32_t)(b < 255 ? b : 255);
        } else px[x] = flat;
      }
    }
  }
}

/* ---- a picture read through a column table ------------------------------------------------ */

/* dst[i] = src[xs[i]] for i from 0 while xs[i] >= 0 and that pixel is opaque; how many were done
   (the caller does the one it stopped at its own way) -- a zoomed view's row */
#define RUK_GATHER_BODY                                                             \
  intptr_t i = 0;                                                                   \
  for (; i + 4 <= n; i += 4) {                                                      \
    int32_t a0 = xs[i], a1 = xs[i + 1], a2 = xs[i + 2], a3 = xs[i + 3];             \
    if ((a0 | a1 | a2 | a3) < 0) break;                                             \
    uint32_t p0 = src[a0], p1 = src[a1], p2 = src[a2], p3 = src[a3];                \
    if ((p0 & p1 & p2 & p3) < 0xFF000000u) break;                                   \
    dst[i] = p0; dst[i + 1] = p1; dst[i + 2] = p2; dst[i + 3] = p3;                 \
  }                                                                                 \
  for (; i < n; i++) {                                                              \
    int32_t a = xs[i];                                                              \
    if (a < 0) break;                                                               \
    uint32_t p = src[a];                                                            \
    if (p < 0xFF000000u) break;                                                     \
    dst[i] = p;                                                                     \
  }                                                                                 \
  return i;

static inline intptr_t ruk_gather_opaque1(uint32_t* dst, const uint32_t* src, const int32_t* xs, intptr_t n) {
  RUK_GATHER_BODY
}
#if (defined(__x86_64__) || defined(__i386__)) && (defined(__GNUC__) || defined(__clang__))
__attribute__((target("avx2"))) static intptr_t ruk_gather_opaque2(uint32_t* dst, const uint32_t* src,
                                                                  const int32_t* xs, intptr_t n) {
  RUK_GATHER_BODY
}
#endif
static inline intptr_t ruk_gather_opaque(uint32_t* dst, const uint32_t* src, const int32_t* xs, intptr_t n) {
#if (defined(__x86_64__) || defined(__i386__)) && (defined(__GNUC__) || defined(__clang__))
  if (ruk_has_avx2()) return ruk_gather_opaque2(dst, src, xs, n);
#endif
  return ruk_gather_opaque1(dst, src, xs, n);
}

/* ---- where a layer has something --------------------------------------------------------- */

/* The first pixel from p (of n) whose alpha is not 0, four at a time; n when none. */
static inline intptr_t ruk_first_alpha(const uint32_t* p, intptr_t n) {
  intptr_t i = 0;
  const ruk_u4 am = {0xFF000000u, 0xFF000000u, 0xFF000000u, 0xFF000000u};
  for (; i + 16 <= n; i += 16) {
    ruk_u4 v = (ruk_load4(p + i) | ruk_load4(p + i + 4) | ruk_load4(p + i + 8) | ruk_load4(p + i + 12)) & am;
    uint64_t t[2];
    memcpy(t, &v, 16);
    if (t[0] | t[1]) break;
  }
  for (; i < n; i++) if (p[i] >> 24) return i;
  return n;
}

/* The last pixel before p + n (of n) whose alpha is not 0, four at a time; -1 when none. */
static inline intptr_t ruk_last_alpha(const uint32_t* p, intptr_t n) {
  intptr_t i = n;
  const ruk_u4 am = {0xFF000000u, 0xFF000000u, 0xFF000000u, 0xFF000000u};
  for (; i - 16 >= 0; i -= 16) {
    const uint32_t* q = p + i - 16;
    ruk_u4 v = (ruk_load4(q) | ruk_load4(q + 4) | ruk_load4(q + 8) | ruk_load4(q + 12)) & am;
    uint64_t t[2];
    memcpy(t, &v, 16);
    if (t[0] | t[1]) break;
  }
  for (i = i - 1; i >= 0; i--) if (p[i] >> 24) return i;
  return -1;
}


/* A row between two rows of a smaller picture (0.97: glass's blur made big again): each pixel
   the four round it weighed -- xs3: for each, the left and right column and the weight of the
   right (0..256) -- the two rows by ty (0..256). Four pixels a step: their weighing in vectors,
   the 16-bit channel pairs of each as `ruk_mixpx1` takes them. */
static inline uint32_t ruk_mixpx1(uint32_t a, uint32_t b, uint32_t t) {
  uint32_t u = 256u - t;
  uint32_t rb = ((a & 0xFF00FFu) * u + (b & 0xFF00FFu) * t) >> 8;
  uint32_t ag = (((a >> 8) & 0xFF00FFu) * u + ((b >> 8) & 0xFF00FFu) * t) >> 8;
  return (rb & 0xFF00FFu) | ((ag & 0xFF00FFu) << 8);
}
static inline ruk_u4 ruk_mixpx4(ruk_u4 a, ruk_u4 b, ruk_u4 t) {
  ruk_u4 u = 256u - t;
  ruk_u4 rb = ((a & 0xFF00FFu) * u + (b & 0xFF00FFu) * t) >> 8;
  ruk_u4 ag = (((a >> 8) & 0xFF00FFu) * u + ((b >> 8) & 0xFF00FFu) * t) >> 8;
  return (rb & 0xFF00FFu) | ((ag & 0xFF00FFu) << 8);
}
static inline void ruk_bilerp_row(uint32_t* o, const uint32_t* r0, const uint32_t* r1,
                                  const int32_t* xs3, intptr_t n, uint32_t ty) {
  intptr_t i = 0;
  ruk_u4 tyv = {ty, ty, ty, ty};
  for (; i + 4 <= n; i += 4) {
    const int32_t* x = xs3 + 3 * i;
    ruk_u4 a0 = {r0[x[0]], r0[x[3]], r0[x[6]], r0[x[9]]};
    ruk_u4 a1 = {r0[x[1]], r0[x[4]], r0[x[7]], r0[x[10]]};
    ruk_u4 b0 = {r1[x[0]], r1[x[3]], r1[x[6]], r1[x[9]]};
    ruk_u4 b1 = {r1[x[1]], r1[x[4]], r1[x[7]], r1[x[10]]};
    ruk_u4 tx = {(uint32_t)x[2], (uint32_t)x[5], (uint32_t)x[8], (uint32_t)x[11]};
    ruk_store4(o + i, ruk_mixpx4(ruk_mixpx4(a0, a1, tx), ruk_mixpx4(b0, b1, tx), tyv));
  }
  for (; i < n; i++) {
    const int32_t* x = xs3 + 3 * i;
    o[i] = ruk_mixpx1(ruk_mixpx1(r0[x[0]], r0[x[1]], (uint32_t)x[2]),
                      ruk_mixpx1(r1[x[0]], r1[x[1]], (uint32_t)x[2]), ty);
  }
}

/* (0.99.60) gfx.nim's `mixFour`: between four pixels of a picture, each color by its alpha too where they are not
   equally clear -- the black of a clear pixel was a dark line round what is turned or drawn at another size. The four
   parts are of 256, so every number here is below 2^24: whole in a float, and a float's division rounds down to
   the same color as the whole numbers' (four at a time below, one here: the same pixel either way). */
static inline uint32_t ruk_mixfour1(uint32_t q00, uint32_t q10, uint32_t q01, uint32_t q11, uint32_t tx, uint32_t ty,
                                    int32_t opaque) {
  if (opaque || (((q00 ^ q10) | (q00 ^ q01) | (q00 ^ q11)) >> 24) == 0)
    return ruk_mixpx1(ruk_mixpx1(q00, q10, tx), ruk_mixpx1(q01, q11, tx), ty);
  uint32_t w11 = (tx * ty + 128u) >> 8, w10 = tx - w11, w01 = ty - w11, w00 = 256u - tx - ty + w11;
  w00 *= q00 >> 24; w10 *= q10 >> 24; w01 *= q01 >> 24; w11 *= q11 >> 24;
  uint32_t sum = w00 + w10 + w01 + w11;
  if (sum == 0) return 0;
#define RUK_CH(sh) ((((((q00 >> sh) & 255u) * w00 + ((q10 >> sh) & 255u) * w10 + ((q01 >> sh) & 255u) * w01 + \
                       ((q11 >> sh) & 255u) * w11 + sum / 2u) / sum)) << sh)
  return RUK_CH(16) | RUK_CH(8) | RUK_CH(0);
#undef RUK_CH
}

/* (no bit of the four set) */
static inline int ruk_none4(ruk_u4 v) {
  typedef uint64_t ruk_d2 __attribute__((vector_size(16)));
  ruk_d2 d = (ruk_d2)v;
  return (d[0] | d[1]) == 0;
}

static inline ruk_u4 ruk_mixfour4(ruk_u4 q00, ruk_u4 q10, ruk_u4 q01, ruk_u4 q11, ruk_u4 tx, ruk_u4 ty,
                                  int32_t opaque) {
  ruk_u4 col = ruk_mixpx4(ruk_mixpx4(q00, q10, tx), ruk_mixpx4(q01, q11, tx), ty);
  if (opaque) return col;
  ruk_u4 apart = ((q00 ^ q10) | (q00 ^ q01) | (q00 ^ q11)) >> 24;
  if (ruk_none4(apart)) return col;
  /* (16-bit products: no part times an alpha is above 256 * 255) */
#define RUK_MUL16(a, b) ((ruk_u4)((ruk_u8h)(a) * (ruk_u8h)(b)))
#define RUK_F4(v) __builtin_convertvector((ruk_i4)(v), ruk_fl4)
  ruk_u4 w11 = (RUK_MUL16(tx, ty) + 128u) >> 8, w10 = tx - w11, w01 = ty - w11, w00 = 256u - tx - ty + w11;
  w00 = RUK_MUL16(w00, q00 >> 24); w10 = RUK_MUL16(w10, q10 >> 24);
  w01 = RUK_MUL16(w01, q01 >> 24); w11 = RUK_MUL16(w11, q11 >> 24);
  ruk_u4 sum = w00 + w10 + w01 + w11, none = (ruk_u4)(sum == 0u);
  ruk_fl4 f00 = RUK_F4(w00), f10 = RUK_F4(w10), f01 = RUK_F4(w01), f11 = RUK_F4(w11);
  ruk_fl4 half = RUK_F4(sum >> 1), whole = RUK_F4(sum | (none & 1u));
#define RUK_CH(sh) ((ruk_u4)__builtin_convertvector((RUK_F4((q00 >> sh) & 255u) * f00 + RUK_F4((q10 >> sh) & 255u) * f10 + \
                     RUK_F4((q01 >> sh) & 255u) * f01 + RUK_F4((q11 >> sh) & 255u) * f11 + half) / whole, ruk_i4) << sh)
  ruk_u4 by = (RUK_CH(16) | RUK_CH(8) | RUK_CH(0)) & ~none, same = (ruk_u4)(apart == 0u);
#undef RUK_CH
#undef RUK_F4
#undef RUK_MUL16
  return (col & same) | (by & ~same);
}

/* (0.99.24) A turned picture's row where it is whole -- no edge of it in these pixels --, smooth:
   each of `n` pixels from `d` from the picture's four pixels round (uq, vq) (16.16 fixed point,
   the part's own: `sx`, `sy`, `sw` x `sh` of `bp`, `bw` a row), stepped by (duq, dvq) each pixel;
   its alpha by `al` (255: whole); `opaque`: the picture's alpha bytes not read. Four at a time;
   the very values of gfx.nim's loop in `rasterTurned` (its plain one, untinted). The caller keeps
   uq + n duq in an int's range. */
static inline void ruk_turned_row(uint32_t* d, intptr_t n, const uint32_t* bp, intptr_t bw,
                                  int32_t sx, int32_t sy, int32_t sw, int32_t sh,
                                  int32_t uq, int32_t vq, int32_t duq, int32_t dvq,
                                  int32_t opaque, uint32_t al) {
  intptr_t i = 0;
  const ruk_i4 lo = {0, 0, 0, 0};
  const ruk_i4 hiU = {sw - 1, sw - 1, sw - 1, sw - 1};
  const ruk_i4 hiV = {sh - 1, sh - 1, sh - 1, sh - 1};
  const ruk_i4 st = {0, 1, 2, 3};
  for (; i + 4 <= n; i += 4) {
    ruk_i4 U = uq + (int32_t)i * duq + st * duq;
    ruk_i4 V = vq + (int32_t)i * dvq + st * dvq;
#define RUK_SELI4(m, a, b) (((m) & (a)) | (~(m) & (b)))
    ruk_i4 iu = U >> 16, jv = V >> 16;
    ruk_i4 iu1 = iu + 1, jv1 = jv + 1;      /* (0.99.60: each brought in by itself) */
    iu = RUK_SELI4(iu < lo, lo, iu); iu = RUK_SELI4(iu > hiU, hiU, iu);
    jv = RUK_SELI4(jv < lo, lo, jv); jv = RUK_SELI4(jv > hiV, hiV, jv);
    iu1 = RUK_SELI4(iu1 < lo, lo, iu1); iu1 = RUK_SELI4(iu1 > hiU, hiU, iu1);
    jv1 = RUK_SELI4(jv1 < lo, lo, jv1); jv1 = RUK_SELI4(jv1 > hiV, hiV, jv1);
#undef RUK_SELI4
    ruk_u4 tx = (ruk_u4)((U >> 8) & 255), ty = (ruk_u4)((V >> 8) & 255);
    ruk_u4 q00, q10, q01, q11;
    for (int k = 0; k < 4; k++) {
      const uint32_t* r0 = bp + (intptr_t)(sy + jv[k]) * bw + sx;
      const uint32_t* r1 = bp + (intptr_t)(sy + jv1[k]) * bw + sx;
      q00[k] = r0[iu[k]]; q10[k] = r0[iu1[k]];
      q01[k] = r1[iu[k]]; q11[k] = r1[iu1[k]];
    }
    ruk_u4 a;
    if (opaque) a = (ruk_u4){255u, 255u, 255u, 255u};
    else {
      if (ruk_none4((q00 | q10 | q01 | q11) >> 24)) continue;      /* (nothing of the picture here) */
      ruk_u4 a0 = (q00 >> 24) * (256u - tx) + (q10 >> 24) * tx;
      ruk_u4 a1 = (q01 >> 24) * (256u - tx) + (q11 >> 24) * tx;
      a = (a0 * (256u - ty) + a1 * ty) >> 16;
    }
    ruk_u4 col = ruk_mixfour4(q00, q10, q01, q11, tx, ty, opaque);
    if (opaque && al >= 255u) { ruk_store4(d + i, col | 0xFF000000u); continue; }      /* (a photo: nothing under it asked) */
    if (al < 255u) { ruk_u4 x = a * al; a = (x + 1u + (x >> 8)) >> 8; }   /* (x div 255: x <= 65025) */
    ruk_u4 p = ruk_load4(d + i);
    ruk_u4 whole = (ruk_u4)(a >= 255u);
    ruk_u4 none = (ruk_u4)(a == 0u);
    ruk_u4 mixed = ruk_blend4(p, col, a);
    ruk_u4 o = (whole & (col | 0xFF000000u)) | (~whole & mixed);
    ruk_store4(d + i, (none & p) | (~none & o));
  }
  for (; i < n; i++) {
    int32_t U = uq + (int32_t)i * duq, V = vq + (int32_t)i * dvq;
    int32_t iu = U >> 16, jv = V >> 16, iu1 = iu + 1, jv1 = jv + 1;
    iu = iu < 0 ? 0 : iu > sw - 1 ? sw - 1 : iu;
    jv = jv < 0 ? 0 : jv > sh - 1 ? sh - 1 : jv;
    iu1 = iu1 < 0 ? 0 : iu1 > sw - 1 ? sw - 1 : iu1;
    jv1 = jv1 < 0 ? 0 : jv1 > sh - 1 ? sh - 1 : jv1;
    uint32_t tx = (uint32_t)((U >> 8) & 255), ty = (uint32_t)((V >> 8) & 255);
    const uint32_t* r0 = bp + (intptr_t)(sy + jv) * bw + sx;
    const uint32_t* r1 = bp + (intptr_t)(sy + jv1) * bw + sx;
    uint32_t q00 = r0[iu], q10 = r0[iu1], q01 = r1[iu], q11 = r1[iu1];
    uint32_t a;
    if (opaque) a = 255u;
    else {
      if (((q00 | q10 | q01 | q11) >> 24) == 0) continue;
      uint32_t a0 = (q00 >> 24) * (256u - tx) + (q10 >> 24) * tx;
      uint32_t a1 = (q01 >> 24) * (256u - tx) + (q11 >> 24) * tx;
      a = (a0 * (256u - ty) + a1 * ty) >> 16;
    }
    uint32_t col = ruk_mixfour1(q00, q10, q01, q11, tx, ty, opaque);
    if (al < 255u) a = a * al / 255u;
    if (a > 0) d[i] = a >= 255u ? (col | 0xFF000000u) : ruk_blend1(d[i], col, a);
  }
}

/* (0.99.24) A picture's row at another size, upright, smooth, where no edge of it is: each of `n`
   pixels from `d` between rows `r0` and `r1` of the picture (weighed by `ty`, 0..256) and its
   columns in `cols` (gfx.nim's TurnedCol: its edge's distance, the two columns, the right one's
   weight) -- by its alpha and `al` (255: whole); `opaque`: the alpha bytes not read. Four at a
   time; the very values of `rasterTurned`'s loop. */
typedef struct { float ex; int32_t i0, i1; uint32_t tx; } ruk_tcol;
static inline void ruk_upright_row(uint32_t* d, intptr_t n, const uint32_t* r0, const uint32_t* r1,
                                   const ruk_tcol* cols, uint32_t ty, int32_t opaque, uint32_t al) {
  intptr_t i = 0;
  ruk_u4 tyv = {ty, ty, ty, ty};
  for (; i + 4 <= n; i += 4) {
    const ruk_tcol* c = cols + i;
    ruk_u4 q00 = {r0[c[0].i0], r0[c[1].i0], r0[c[2].i0], r0[c[3].i0]};
    ruk_u4 q10 = {r0[c[0].i1], r0[c[1].i1], r0[c[2].i1], r0[c[3].i1]};
    ruk_u4 q01 = {r1[c[0].i0], r1[c[1].i0], r1[c[2].i0], r1[c[3].i0]};
    ruk_u4 q11 = {r1[c[0].i1], r1[c[1].i1], r1[c[2].i1], r1[c[3].i1]};
    ruk_u4 tx = {c[0].tx, c[1].tx, c[2].tx, c[3].tx};
    ruk_u4 a;
    if (opaque) a = (ruk_u4){255u, 255u, 255u, 255u};
    else {
      if (ruk_none4((q00 | q10 | q01 | q11) >> 24)) continue;      /* (nothing of the picture here) */
      ruk_u4 a0 = (q00 >> 24) * (256u - tx) + (q10 >> 24) * tx;
      ruk_u4 a1 = (q01 >> 24) * (256u - tx) + (q11 >> 24) * tx;
      a = (a0 * (256u - tyv) + a1 * tyv) >> 16;
    }
    ruk_u4 col = ruk_mixfour4(q00, q10, q01, q11, tx, tyv, opaque);
    if (opaque && al >= 255u) { ruk_store4(d + i, col | 0xFF000000u); continue; }      /* (a photo: nothing under it asked) */
    if (al < 255u) { ruk_u4 x = a * al; a = (x + 1u + (x >> 8)) >> 8; }   /* (x div 255: x <= 65025) */
    ruk_u4 p = ruk_load4(d + i);
    ruk_u4 whole = (ruk_u4)(a >= 255u);
    ruk_u4 none = (ruk_u4)(a == 0u);
    ruk_u4 mixed = ruk_blend4(p, col, a);
    ruk_u4 o = (whole & (col | 0xFF000000u)) | (~whole & mixed);
    ruk_store4(d + i, (none & p) | (~none & o));
  }
  for (; i < n; i++) {
    const ruk_tcol* c = cols + i;
    uint32_t q00 = r0[c->i0], q10 = r0[c->i1], q01 = r1[c->i0], q11 = r1[c->i1], tx = c->tx;
    uint32_t a;
    if (opaque) a = 255u;
    else {
      if (((q00 | q10 | q01 | q11) >> 24) == 0) continue;
      uint32_t a0 = (q00 >> 24) * (256u - tx) + (q10 >> 24) * tx;
      uint32_t a1 = (q01 >> 24) * (256u - tx) + (q11 >> 24) * tx;
      a = (a0 * (256u - ty) + a1 * ty) >> 16;
    }
    uint32_t col = ruk_mixfour1(q00, q10, q01, q11, tx, ty, opaque);
    if (al < 255u) a = a * al / 255u;
    if (a > 0) d[i] = a >= 255u ? (col | 0xFF000000u) : ruk_blend1(d[i], col, a);
  }
}

#endif
