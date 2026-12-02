/* The math the page's Math gives a web build, in C, for the builds with no browser
   underneath: the Retro Player's and WASI's (RL_CMATH). Range reduction, then series short
   enough to stay within a few units in the last place; powers and logarithms of whole
   numbers exact. Included by math.c before its wrappers, as js_<name>. */

static double cm_ldexp(double x, int e) { return __builtin_ldexp(x, e); }

static const double CM_LN2_HI = 6.93147180369123816490e-01, CM_LN2_LO = 1.90821492927058770002e-10;
static const double CM_PIO2_1 = 1.57079632673412561417e+00, CM_PIO2_1T = 6.07710050650619224932e-11;
static const double CM_PI = 3.14159265358979311600e+00, CM_PIO2 = 1.57079632679489655800e+00;

static int cm_nan(double x) { return x != x; }
static int cm_inf(double x) { return __builtin_isinf(x); }

static double js_exp(double x) {
  if (cm_nan(x)) return x;
  if (x > 709.782712893384) return __builtin_inf();
  if (x < -745.1332191019411) return 0;
  double k = __builtin_rint(x * 1.4426950408889634);
  double r = (x - k * CM_LN2_HI) - k * CM_LN2_LO;            /* |r| <= 0.35 */
  double s = 1, t = 1;
  for (int i = 1; i <= 14; i++) { t *= r / i; s += t; }
  /* (in two steps: 2^k may be out of range where the result is not) */
  return cm_ldexp(cm_ldexp(s, (int)k / 2), (int)k - (int)k / 2);
}

static double js_log(double x) {
  if (cm_nan(x) || x < 0) return __builtin_nan("");
  if (x == 0) return -__builtin_inf();
  if (cm_inf(x)) return x;
  int e;
  double m = __builtin_frexp(x, &e);                         /* [0.5, 1) */
  if (m < 0.70710678118654752) { m *= 2; e--; }
  double f = (m - 1) / (m + 1), f2 = f * f, s = 0, p = f;    /* |f| <= 0.172 */
  for (int i = 1; i <= 27; i += 2) { s += p / i; p *= f2; }
  return 2 * s + e * CM_LN2_LO + e * CM_LN2_HI;
}

static double js_log1p(double x) {
  if (x < -1) return __builtin_nan("");
  if (__builtin_fabs(x) < 1e-4) {
    double s = 0, p = x;
    for (int i = 1; i <= 6; i++) { s += (i & 1 ? p : -p) / i; p *= x; }
    return s;
  }
  double u = 1 + x;
  if (u == 1) return x;
  return js_log(u) - ((u - 1) - x) / u;                      /* (the rounding of 1 + x, taken back) */
}

static double js_expm1(double x) {
  if (__builtin_fabs(x) < 0.5) {
    double s = 0, t = 1;
    for (int i = 1; i <= 18; i++) { t *= x / i; s += t; }
    return s;
  }
  return js_exp(x) - 1;
}

static int cm_whole(double y) { return y == __builtin_trunc(y) && __builtin_fabs(y) < 9007199254740992.0; }

static double js_pow(double x, double y) {
  if (y == 0 || x == 1) return 1;
  if (cm_nan(x) || cm_nan(y)) return __builtin_nan("");
  if (cm_whole(y) && __builtin_fabs(y) <= 1024) {
    /* (whole powers by squaring: exact where the result fits, as 10^15 must be) */
    double b = y < 0 ? 1 / x : x, r = 1;
    for (long long n = (long long)__builtin_fabs(y); n; n >>= 1) { if (n & 1) r *= b; b *= b; }
    return r;
  }
  if (x < 0) {
    if (!cm_whole(y)) return __builtin_nan("");
    double r = js_pow(-x, y);
    return __builtin_fmod(y, 2) != 0 ? -r : r;
  }
  if (x == 0) return y > 0 ? 0 : __builtin_inf();
  if (cm_inf(x)) return y > 0 ? __builtin_inf() : 0;
  if (cm_inf(y)) return (x > 1) == (y > 0) ? __builtin_inf() : 0;
  return js_exp(y * js_log(x));
}

static double js_log2(double x) {
  int e;
  double m = x > 0 && !cm_inf(x) ? __builtin_frexp(x, &e) : 0;
  if (m == 0.5) return e - 1;                                /* (a power of two: exact) */
  return js_log(x) * 1.44269504088896338700e+00;
}

static double js_log10(double x) {
  double r = js_log(x) * 4.34294481903251816668e-01;
  double k = __builtin_rint(r);
  if (k >= 0 && k <= 22 && __builtin_fabs(r - k) < 1e-9 && js_pow(10, k) == x) return k;
  return r;
}

static double js_cbrt(double x) {
  if (x == 0 || cm_nan(x) || cm_inf(x)) return x;
  double a = __builtin_fabs(x), y = js_exp(js_log(a) / 3);
  y -= (y * y * y - a) / (3 * y * y);                        /* (one Newton step) */
  double k = __builtin_rint(y);
  if (k * k * k == a) y = k;
  return x < 0 ? -y : y;
}

static double js_hypot(double x, double y) {
  double a = __builtin_fabs(x), b = __builtin_fabs(y);
  if (cm_inf(a) || cm_inf(b)) return __builtin_inf();
  if (cm_nan(a) || cm_nan(b)) return __builtin_nan("");
  if (a < b) { double t = a; a = b; b = t; }
  if (a == 0) return 0;
  double r = b / a;
  return a * __builtin_sqrt(1 + r * r);
}

static double js_fmod(double x, double y) {
  if (y == 0 || cm_nan(x) || cm_nan(y) || cm_inf(x)) return __builtin_nan("");
  if (cm_inf(y)) return x;
  double ax = __builtin_fabs(x), ay = __builtin_fabs(y), r = ax;
  if (ax < ay) return x;
  int ex, ey;
  __builtin_frexp(ax, &ex);
  __builtin_frexp(ay, &ey);
  /* (each subtraction exact: t <= r < 2t) */
  for (int e = ex - ey; e >= 0; e--) {
    double t = cm_ldexp(ay, e);
    if (r >= t) r -= t;
  }
  return x < 0 ? -r : r;
}

/* sine and cosine: x = k pi/2 + r, |r| <= pi/4. shortcut: a two-part reduction, exact while
   k pi/2 is under about 10^6; beyond it the result drifts -- a UI never asks it; fdlibm's
   reduction if one ever does */
static double cm_sin(double r) {
  double r2 = r * r, s = r, t = r;
  for (int i = 2; i <= 22; i += 2) { t *= -r2 / (i * (i + 1)); s += t; }
  return s;
}
static double cm_cos(double r) {
  double r2 = r * r, s = 1, t = 1;
  for (int i = 1; i <= 21; i += 2) { t *= -r2 / (i * (i + 1)); s += t; }
  return s;
}
static double cm_reduce(double x, int *q) {
  double k = __builtin_rint(x * 6.36619772367581382433e-01);
  *q = (int)((long long)k & 3);
  return (x - k * CM_PIO2_1) - k * CM_PIO2_1T;
}
static double js_sin(double x) {
  if (cm_nan(x) || cm_inf(x)) return __builtin_nan("");
  int q;
  double r = cm_reduce(x, &q);
  switch (q) { case 0: return cm_sin(r); case 1: return cm_cos(r); case 2: return -cm_sin(r); default: return -cm_cos(r); }
}
static double js_cos(double x) {
  if (cm_nan(x) || cm_inf(x)) return __builtin_nan("");
  int q;
  double r = cm_reduce(x, &q);
  switch (q) { case 0: return cm_cos(r); case 1: return -cm_sin(r); case 2: return -cm_cos(r); default: return cm_sin(r); }
}
static double js_tan(double x) {
  if (cm_nan(x) || cm_inf(x)) return __builtin_nan("");
  int q;
  double r = cm_reduce(x, &q);
  return q & 1 ? -cm_cos(r) / cm_sin(r) : cm_sin(r) / cm_cos(r);
}

static double js_atan(double x) {
  if (cm_nan(x)) return x;
  double a = __builtin_fabs(x);
  int inv = a > 1;
  if (inv) a = 1 / a;
  /* (halved until small: atan(a) = 2 atan(a / (1 + sqrt(1 + a^2)))) */
  int k = 0;
  while (a > 0.1) { a = a / (1 + __builtin_sqrt(1 + a * a)); k++; }
  double a2 = a * a, s = 0, p = a;
  for (int i = 1; i <= 29; i += 2) { s += (i & 2 ? -p : p) / i; p *= a2; }
  s = cm_ldexp(s, k);
  if (inv) s = CM_PIO2 - s;
  return x < 0 ? -s : s;
}

static double js_atan2(double y, double x) {
  if (cm_nan(x) || cm_nan(y)) return __builtin_nan("");
  if (x == 0 && y == 0) return __builtin_signbit(x) ? (__builtin_signbit(y) ? -CM_PI : CM_PI) : y;
  if (cm_inf(x) && cm_inf(y)) {
    double r = x > 0 ? CM_PI / 4 : 3 * CM_PI / 4;
    return y < 0 ? -r : r;
  }
  if (x == 0 || cm_inf(y)) return y < 0 ? -CM_PIO2 : CM_PIO2;
  if (cm_inf(x)) return x > 0 ? (__builtin_signbit(y) ? -0.0 : 0.0) : (__builtin_signbit(y) ? -CM_PI : CM_PI);
  double r = js_atan(__builtin_fabs(y / x));
  if (x < 0) r = CM_PI - r;
  return __builtin_signbit(y) ? -r : r;
}

static double js_asin(double x) {
  if (__builtin_fabs(x) > 1) return __builtin_nan("");
  return js_atan2(x, __builtin_sqrt((1 - x) * (1 + x)));
}
static double js_acos(double x) {
  if (__builtin_fabs(x) > 1) return __builtin_nan("");
  return js_atan2(__builtin_sqrt((1 - x) * (1 + x)), x);
}

static double js_sinh(double x) {
  double a = __builtin_fabs(x), r;
  if (a > 709) r = js_exp(a - CM_LN2_HI - CM_LN2_LO);
  else { double e = js_expm1(a); r = (e + e / (e + 1)) / 2; }
  return x < 0 ? -r : r;
}
static double js_cosh(double x) {
  double a = __builtin_fabs(x);
  if (a > 709) return js_exp(a - CM_LN2_HI - CM_LN2_LO);
  double e = js_exp(a);
  return (e + 1 / e) / 2;
}
static double js_tanh(double x) {
  double a = __builtin_fabs(x), r;
  if (a > 22) r = 1;
  else { double e = js_expm1(2 * a); r = e / (e + 2); }
  return x < 0 ? -r : r;
}
static double js_asinh(double x) {
  double a = __builtin_fabs(x), r;
  if (a > 1e8) r = js_log(a) + CM_LN2_HI + CM_LN2_LO;
  else r = js_log1p(a + a * a / (1 + __builtin_sqrt(1 + a * a)));
  return x < 0 ? -r : r;
}
static double js_acosh(double x) {
  if (x < 1) return __builtin_nan("");
  if (x > 1e8) return js_log(x) + CM_LN2_HI + CM_LN2_LO;
  return js_log1p((x - 1) + __builtin_sqrt((x - 1) * (x + 1)));
}
static double js_atanh(double x) {
  double a = __builtin_fabs(x);
  if (a > 1) return __builtin_nan("");
  double r = 0.5 * js_log1p(2 * a / (1 - a));
  return x < 0 ? -r : r;
}
