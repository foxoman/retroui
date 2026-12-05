#version 300 es
precision highp float;
#define varying in
#define texture2D texture
out highp vec4 retroFragColor;
#define gl_FragColor retroFragColor
#define K_LAYER 1
#define K_COVER_LAYER 2
#define K_ADJ 3
#define K_POPISO 4
#define K_COVER_POP 5
#define K_COVPOP 6
#define K_LERP 7
#define K_COVSCALE 8
#define K_COPY 9
#define M_NORMAL 0
#define M_HUE 12
#define M_SAT 13
#define M_COLOR 14
#define M_LUM 15
#define M_DARKER 18
#define M_LIGHTER 21
#define KIND 1
#define MODE 4
#define QUICK 1
#define SEPM 1
#define NONSEPM 0
#define HAS_MASK 0
#define CLIP 0
#define BASE_MASK 0
#define LUT3 0
#define FLAGS 0
#define BIF 0
#define BIF_CH 0
#define NEAR_HALF 0.0003
varying vec2 vPix;
uniform vec2 uAccSize;
uniform vec2 uTileOrg;
uniform vec2 uTileInv;
uniform float uOp;
uniform float uFast;
uniform float uMaskLo;
uniform float uBaseMaskLo;
uniform float uBaseLut;
uniform sampler2D uAcc;
uniform sampler2D uSrc;
uniform sampler2D uMask;
uniform sampler2D uBase;
uniform sampler2D uBaseMask;
uniform sampler2D uCov;
uniform sampler2D uSep;
uniform sampler2D uLut;
vec2 P;
bool gTie;
float gAmp;

vec4 px4(vec4 t) { return floor(t.bgra * 255.0 + 0.5); }
vec4 accAt(sampler2D t) { return px4(texture2D(t, (P + 0.5) / uAccSize)); }
vec4 tileAt(sampler2D t) { return px4(texture2D(t, (P + uTileOrg + 0.5) * uTileInv)); }
float idiv(float n, float d) {
  float q = floor(n / d);
  float r = n - q * d;
  return q + step(d, r) - (1.0 - step(0.0, r));
}
vec3 idiv3(vec3 n, float d) {
  vec3 q = floor(n / d);
  vec3 r = n - q * d;
  return q + step(vec3(d), r) - (vec3(1.0) - step(vec3(0.0), r));
}
float d255(float n) { return idiv(n, 255.0); }

#if HAS_MASK
float maskVal() {
  float v = tileAt(uMask).r;
  return uMaskLo + d255(v * (255.0 - uMaskLo));
}
#endif

#if CLIP == 1
float clipAmt(float a) {
  vec4 b = tileAt(uBase);
  float ba = b.a;
  if (uBaseLut > 0.5) ba = d255(b.r * ba);
#if BASE_MASK
  float bv = tileAt(uBaseMask).r;
  ba = d255(ba * (uBaseMaskLo + d255(bv * (255.0 - uBaseMaskLo))));
#endif
  return d255(a * ba);
}
#elif CLIP == 2
float clipAmt(float a) { return d255(a * accAt(uCov).r); }
#else
float clipAmt(float a) { return a; }
#endif

#if SEPM
float sep1(float cb, float cs) {
  return floor(texture2D(uSep, vec2((cs + 0.5) / 256.0, (cb + 0.5) / 256.0)).a * 255.0 + 0.5);
}
vec3 mixMode(vec3 b, vec3 s) { return vec3(sep1(b.r, s.r), sep1(b.g, s.g), sep1(b.b, s.b)); }
#elif NONSEPM
// (in 0..255, as the CPU's in 0..1; the lightness of whole numbers exact)
float lumK(vec3 c) { return dot(c, vec3(30.0, 59.0, 11.0)) * 0.01; }
vec3 clipColor(vec3 c) {
  float l = lumK(c);
  float n = min(c.r, min(c.g, c.b));
  float x = max(c.r, max(c.g, c.b));
  // (how much the rounding before is made bigger here: kept for NEAR_HALF)
  if (n < 0.0) {
    gAmp = max(gAmp, (x - n) / (l - n));
    c = vec3(l) + (c - vec3(l)) * l / (l - n);
  }
  if (x > 255.0) {
    gAmp = max(gAmp, 2.0);
    c = vec3(l) + (c - vec3(l)) * (255.0 - l) / (x - l);
  }
  return c;
}
vec3 setLum(vec3 c, float l) { return clipColor(c + vec3(l - lumK(c))); }
float satF(vec3 c) { return max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b)); }
vec3 setSat(vec3 c, float s) {
  float mx = max(c.r, max(c.g, c.b));
  float mn = min(c.r, min(c.g, c.b));
  if (mx > mn) return (c - vec3(mn)) * s / (mx - mn);
  return vec3(0.0);
}
vec3 mixMode(vec3 b, vec3 s) {
#if MODE == M_DARKER || MODE == M_LIGHTER
  float ks = dot(s, vec3(30.0, 59.0, 11.0));
  float kb = dot(b, vec3(30.0, 59.0, 11.0));
  // (as light: which the CPU takes is its rounding's -- done again there)
  if (ks == kb && any(notEqual(s, b))) gTie = true;
#if MODE == M_DARKER
  return ks < kb ? s : b;
#else
  return ks > kb ? s : b;
#endif
#else
  vec3 r;
#if MODE == M_HUE
  r = setLum(setSat(s, satF(b)), lumK(b));
#elif MODE == M_SAT
  r = setLum(setSat(b, satF(s)), lumK(b));
#elif MODE == M_COLOR
  r = setLum(s, lumK(b));
#else
  r = setLum(b, lumK(s));
#endif
  // (a value this close to a half: the CPU's 64-bit rounding may go the
  // other way -- done again there)
  if (any(lessThan(abs(fract(r) - vec3(0.5)), vec3(NEAR_HALF * (1.0 + gAmp))))) gTie = true;
  return clamp(floor(r + vec3(0.5)), 0.0, 255.0);
#endif
}
#endif

vec4 blendPx(vec4 d, vec4 s, float alpha) {
  float sa = d255(s.a * alpha);
  if (sa <= 0.0) return d;
  float da = d.a;
#if MODE == M_NORMAL
  if (sa >= 255.0) return vec4(s.rgb, 255.0);
#else
  if (sa >= 255.0 && da == 0.0) return vec4(s.rgb, 255.0);
#endif
  if (da == 0.0) return vec4(s.rgb, sa);
#if MODE == M_NORMAL
  vec3 c = s.rgb;
#else
  vec3 c = idiv3(s.rgb * (255.0 - da) + mixMode(d.rgb, s.rgb) * da, 255.0);
#endif
  float wd = d255(da * (255.0 - sa));
  float oa = sa + wd;
  return vec4(clamp(idiv3(c * sa + d.rgb * wd, oa), 0.0, 255.0), oa);
}

vec4 overOpaque(vec4 d, vec4 s, float ea) {
#if SEPM
  vec3 sc = mixMode(d.rgb, s.rgb);
#else
  vec3 sc = s.rgb;
#endif
  return vec4(idiv3(sc * ea + d.rgb * (255.0 - ea), 255.0), 255.0);
}

vec4 lerpPx(vec4 a, vec4 b, float t) {
  if (t >= 255.0) return b;
  if (t <= 0.0) return a;
  float aa = a.a * (255.0 - t);
  float ba = b.a * t;
  float al = aa + ba;
  if (al == 0.0) return vec4(0.0);
  vec3 c = idiv3(a.rgb * aa + b.rgb * ba + floor(al * 0.5), al);
  return vec4(c, idiv(al + 127.0, 255.0));
}

#if KIND == K_ADJ
#if LUT3
vec3 lutAt(float i, float j, float k) {
  return floor(texture2D(uLut, vec2((j * 33.0 + k + 0.5) / 1089.0, (i + 0.5) / 33.0)).bgr * 255.0 + 0.5);
}
vec3 lutApply(vec3 p) {
  vec3 q = p * 32.0;
  vec3 qi = idiv3(q, 255.0);
  vec3 f = q - qi * 255.0;
  vec3 q1 = min(qi + vec3(1.0), vec3(32.0));
  vec3 v000 = lutAt(qi.r, qi.g, qi.b);
  vec3 v001 = lutAt(qi.r, qi.g, q1.b);
  vec3 v010 = lutAt(qi.r, q1.g, qi.b);
  vec3 v011 = lutAt(qi.r, q1.g, q1.b);
  vec3 v100 = lutAt(q1.r, qi.g, qi.b);
  vec3 v101 = lutAt(q1.r, qi.g, q1.b);
  vec3 v110 = lutAt(q1.r, q1.g, qi.b);
  vec3 v111 = lutAt(q1.r, q1.g, q1.b);
  vec3 c00 = v000 * (255.0 - f.b) + v001 * f.b;
  vec3 c01 = v010 * (255.0 - f.b) + v011 * f.b;
  vec3 c10 = v100 * (255.0 - f.b) + v101 * f.b;
  vec3 c11 = v110 * (255.0 - f.b) + v111 * f.b;
  vec3 c0 = c00 * (255.0 - f.g) + c01 * f.g;
  vec3 c1 = c10 * (255.0 - f.g) + c11 * f.g;
  // (c0 (255 - rf) + c1 rf + 8290687) div 16581375: past 2^24, so guessed,
  // then the remainder worked out in pieces of 4096 and the guess put right
  float rf = f.r;
  vec3 dd = c1 - c0;
  vec3 est = floor((255.0 * c0 + rf * dd + 8290687.0) / 16581375.0);
  vec3 c0h = floor(c0 * 0.000244140625);
  vec3 c0l = c0 - c0h * 4096.0;
  vec3 dh = floor(dd * 0.000244140625);
  vec3 dl = dd - dh * 4096.0;
  vec3 hi = 255.0 * c0h + rf * dh + vec3(2024.0) - est * 4048.0;
  vec3 lo = 255.0 * c0l + rf * dl + vec3(383.0) - est * 767.0;
  vec3 cy = floor(lo * 0.000244140625);
  hi += cy;
  lo -= cy * 4096.0;
  vec3 neg = vec3(1.0) - step(vec3(0.0), hi);
  vec3 over = step(vec3(4049.0), hi) +
              step(vec3(4048.0), hi) * (vec3(1.0) - step(vec3(4049.0), hi)) * step(vec3(767.0), lo);
  return est - neg + over;
}
#else
vec3 lutApply(vec3 p) {
  float r = floor(texture2D(uLut, vec2((p.r + 0.5) / 256.0, 0.5)).b * 255.0 + 0.5);
  float g = floor(texture2D(uLut, vec2((p.g + 0.5) / 256.0, 0.5)).g * 255.0 + 0.5);
  float b = floor(texture2D(uLut, vec2((p.b + 0.5) / 256.0, 0.5)).r * 255.0 + 0.5);
  return vec3(r, g, b);
}
#endif
#endif

#if BIF
/* Blend If: the channel it goes by, and how much each value lets the layer show (the CPU's
 * rangeAmt as a table: row 0 the layer's, row 1 what is under it) */
float chanOf(vec4 p) {
#if BIF_CH == 1
  return p.r;
#elif BIF_CH == 2
  return p.g;
#elif BIF_CH == 3
  return p.b;
#else
  return floor((p.r * 77.0 + p.g * 151.0 + p.b * 28.0) / 256.0);
#endif
}
float bifAmt(float v, float row) {
  return floor(texture2D(uLut, vec2((v + 0.5) / 256.0, (row + 0.5) / 2.0)).a * 255.0 + 0.5);
}
#endif

#if KIND == K_LAYER || KIND == K_COVER_LAYER
float layerAmt() {
  float a = uOp;
#if HAS_MASK
  a = d255(a * maskVal());
  if (a <= 0.0) return 0.0;
#endif
  return clipAmt(a);
}
#endif

vec4 compute() {
#if KIND == K_LAYER
  vec4 d0 = accAt(uAcc);
  vec4 s = tileAt(uSrc);
  if (s.a == 0.0) return d0;
  if (uFast > 0.5 && s.a == 255.0) return s;
  float a = layerAmt();
#if BIF
  if (a > 0.0) a = d255(d255(a * bifAmt(chanOf(s), 0.0)) * bifAmt(chanOf(d0), 1.0));
#endif
  if (a <= 0.0) return d0;
#if QUICK
  if (d0.a == 255.0) {
    float ea = d255(a * s.a);
    return ea > 0.0 ? overOpaque(d0, s, ea) : d0;
  }
#endif
  return blendPx(d0, s, a);
#elif KIND == K_COVER_LAYER
  float cv = accAt(uAcc).r;
  vec4 s = tileAt(uSrc);
  float amt = 0.0;
  if (s.a > 0.0) {
    if (uFast > 0.5 && s.a == 255.0) amt = 255.0;
    else {
      float a = layerAmt();
      if (a > 0.0) amt = d255(a * s.a);
    }
  }
  return vec4(cv + d255(amt * (255.0 - cv)));
#elif KIND == K_ADJ
  vec4 under = accAt(uAcc);
  if (under.a == 0.0) return under;
  vec4 mk = tileAt(uSrc);
  float amt = clipAmt(d255(d255(mk.r * mk.a) * uOp));
#if HAS_MASK
  amt = d255(amt * maskVal());
#endif
  if (amt <= 0.0) return under;
  vec3 v = lutApply(under.rgb);
#if MODE == M_NORMAL
  if (amt >= 255.0) return vec4(v, under.a);
  vec3 dv = (v - under.rgb) * amt + vec3(127.0);
  return vec4(under.rgb + sign(dv) * idiv3(abs(dv), 255.0), under.a);
#elif QUICK
  return vec4(overOpaque(vec4(under.rgb, 255.0), vec4(v, 255.0), min(amt, 255.0)).rgb, under.a);
#else
  return vec4(blendPx(vec4(under.rgb, 255.0), vec4(v, 255.0), amt).rgb, under.a);
#endif
#elif KIND == K_POPISO || KIND == K_COVER_POP || KIND == K_COVPOP
  vec4 s = accAt(uSrc);
  float a = uOp;
#if HAS_MASK
  a = d255(a * maskVal());
#endif
  float ea = d255(a * s.a);
#if KIND == K_COVPOP
  return vec4(ea);
#elif KIND == K_COVER_POP
  float cv = accAt(uAcc).r;
  return vec4(cv + d255(ea * (255.0 - cv)));
#else
  vec4 o0 = accAt(uAcc);
  if (ea <= 0.0) return o0;
#if QUICK
  if (o0.a == 255.0) return overOpaque(o0, s, ea);
#endif
  return blendPx(o0, s, a);
#endif
#elif KIND == K_LERP || KIND == K_COVSCALE
  float t = uOp;
#if HAS_MASK
  t = d255(t * maskVal());
#endif
#if KIND == K_LERP
  return lerpPx(accAt(uSrc), accAt(uAcc), t);
#else
  return vec4(d255(accAt(uAcc).r * t));
#endif
#else
  return tileAt(uSrc);
#endif
}

void main() {
  P = floor(vPix);
  gTie = false;
  gAmp = 0.0;
  vec4 r = compute();
#if FLAGS
  if (!gTie) discard;
  gl_FragColor = vec4(1.0);
#else
  gl_FragColor = (r.bgra + 0.25) / 255.0;
#endif
}
