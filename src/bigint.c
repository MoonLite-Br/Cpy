/* bigint.c - arbitrary-precision integers (T_BIGINT).
 *
 * Representation: sign + little-endian 32-bit magnitude limbs.  Invariant:
 * a T_BIGINT value NEVER fits in int64_t -- every result is normalised back to
 * an immediate T_INT when it does.  That makes int-vs-bigint comparison and
 * equality trivial (a bigint is always strictly outside the int64 range) and
 * means ordinary small-integer code never pays for any of this: the bigint
 * path is only entered on int64 overflow or when an operand is already big.
 *
 * Algorithms: schoolbook + Karatsuba multiplication, Knuth algorithm D for
 * division, binary exponentiation, two's-complement emulation for the
 * bitwise operators, floor semantics for // % >> exactly like CPython.
 */
#include "cpy.h"
#include <limits.h>

#define BIG_MAX_LIMBS (1 << 26)   /* 256 MB magnitude: beyond this -> MemoryError */
#define KARATSUBA_MIN 40

typedef struct { const uint32_t *d; int n; int sign; uint32_t tmp[2]; } Mag;

/* ----------------------------------------------------------- plumbing */
static void mag_of(Value v, Mag *m) {
  if (v.t == T_BIGINT) { BigInt *b = (BigInt *)v.o; m->d = b->d; m->n = b->n; m->sign = b->sign; return; }
  int64_t x = v.i;
  uint64_t u = x < 0 ? (uint64_t)0 - (uint64_t)x : (uint64_t)x;
  m->sign = x < 0 ? -1 : 1;
  m->tmp[0] = (uint32_t)u; m->tmp[1] = (uint32_t)(u >> 32);
  m->n = u == 0 ? 0 : (m->tmp[1] ? 2 : 1);
  m->d = m->tmp;
}

static BigInt *balloc(int64_t n) {
  if (n < 0 || n > BIG_MAX_LIMBS) throw_error("MemoryError", "integer too large");
  BigInt *b = xmalloc(sizeof(BigInt) + (size_t)(n ? n : 1) * 4);
  b->h.rc = 1; b->h.type = T_BIGINT; b->sign = 1; b->n = (int)n;
  return b;
}

/* trim leading zero limbs; demote to T_INT when the value fits in int64 */
static Value finish(BigInt *b, int sign) {
  int n = b->n;
  while (n > 0 && b->d[n - 1] == 0) n--;
  b->n = n;
  if (n <= 2) {
    uint64_t u = n == 0 ? 0 : n == 1 ? b->d[0] : (((uint64_t)b->d[1] << 32) | b->d[0]);
    if (sign > 0 ? u <= (uint64_t)INT64_MAX : u <= (uint64_t)INT64_MAX + 1) {
      int64_t v = sign > 0 ? (int64_t)u : (int64_t)((uint64_t)0 - u);
      free(b); return V_int(v);
    }
  }
  b->sign = sign;
  return V_obj(b, T_BIGINT);
}

static int trim_n(const uint32_t *d, int n) { while (n > 0 && d[n - 1] == 0) n--; return n; }

static Value from_mag(const uint32_t *d, int n, int sign) {
  n = trim_n(d, n);
  BigInt *r = balloc(n);
  if (n) memcpy(r->d, d, (size_t)n * 4);
  return finish(r, sign);
}

Value big_from_u64(uint64_t u, int neg) {
  BigInt *r = balloc(2); r->d[0] = (uint32_t)u; r->d[1] = (uint32_t)(u >> 32);
  return finish(r, neg ? -1 : 1);
}

/* --------------------------------------------------- magnitude kernels */
static int mag_cmp(const uint32_t *a, int na, const uint32_t *b, int nb) {
  if (na != nb) return na < nb ? -1 : 1;
  for (int i = na - 1; i >= 0; i--) if (a[i] != b[i]) return a[i] < b[i] ? -1 : 1;
  return 0;
}
/* r = a + b, na >= nb, r has na+1 limbs */
static void mag_add(const uint32_t *a, int na, const uint32_t *b, int nb, uint32_t *r) {
  uint64_t c = 0; int i;
  for (i = 0; i < nb; i++) { c += (uint64_t)a[i] + b[i]; r[i] = (uint32_t)c; c >>= 32; }
  for (; i < na; i++) { c += a[i]; r[i] = (uint32_t)c; c >>= 32; }
  r[na] = (uint32_t)c;
}
/* r = a - b, requires a >= b (as magnitudes), na >= nb, r has na limbs */
static void mag_sub(const uint32_t *a, int na, const uint32_t *b, int nb, uint32_t *r) {
  int64_t borrow = 0; int i;
  for (i = 0; i < nb; i++) { int64_t t = (int64_t)a[i] - b[i] - borrow; borrow = t < 0; r[i] = (uint32_t)(t + (borrow ? (1LL << 32) : 0)); }
  for (; i < na; i++) { int64_t t = (int64_t)a[i] - borrow; borrow = t < 0; r[i] = (uint32_t)(t + (borrow ? (1LL << 32) : 0)); }
}
/* x[0..nx) += y[0..ny), carry propagates inside x (caller guarantees it fits) */
static void add_in_place(uint32_t *x, int nx, const uint32_t *y, int ny) {
  uint64_t c = 0; int i;
  for (i = 0; i < ny; i++) { c += (uint64_t)x[i] + y[i]; x[i] = (uint32_t)c; c >>= 32; }
  for (; c && i < nx; i++) { c += x[i]; x[i] = (uint32_t)c; c >>= 32; }
}
/* x[0..nx) -= y[0..ny), requires x >= y */
static void sub_in_place(uint32_t *x, int nx, const uint32_t *y, int ny) {
  int64_t borrow = 0; int i;
  for (i = 0; i < ny; i++) { int64_t t = (int64_t)x[i] - y[i] - borrow; borrow = t < 0; x[i] = (uint32_t)(t + (borrow ? (1LL << 32) : 0)); }
  for (; borrow && i < nx; i++) { int64_t t = (int64_t)x[i] - borrow; borrow = t < 0; x[i] = (uint32_t)(t + (borrow ? (1LL << 32) : 0)); }
}

static void mul_school(const uint32_t *a, int na, const uint32_t *b, int nb, uint32_t *r) {
  memset(r, 0, (size_t)(na + nb) * 4);
  for (int i = 0; i < na; i++) {
    uint64_t ai = a[i], c = 0;
    if (!ai) continue;
    for (int j = 0; j < nb; j++) { c += ai * b[j] + r[i + j]; r[i + j] = (uint32_t)c; c >>= 32; }
    r[i + nb] = (uint32_t)c;
  }
}

/* r (na+nb limbs, fully written) = a * b ; requires na >= nb >= 1 */
static void mul_rec(const uint32_t *a, int na, const uint32_t *b, int nb, uint32_t *r) {
  if (nb < KARATSUBA_MIN) { mul_school(a, na, b, nb, r); return; }
  if (na >= 2 * nb) {                       /* unbalanced: slice a into nb-sized pieces */
    memset(r, 0, (size_t)(na + nb) * 4);
    uint32_t *t = xmalloc((size_t)(2 * nb) * 4);
    for (int off = 0; off < na; off += nb) {
      int len = na - off < nb ? na - off : nb;
      if (len >= nb) mul_rec(a + off, len, b, nb, t); else mul_rec(b, nb, a + off, len, t);
      add_in_place(r + off, na + nb - off, t, len + nb);
    }
    free(t); return;
  }
  int m = na / 2;                           /* nb > m here */
  const uint32_t *a0 = a, *a1 = a + m, *b0 = b, *b1 = b + m;
  int na1 = na - m, nb1 = nb - m;
  mul_rec(a0, m, b0, m, r);                 /* z0 -> r[0 .. 2m) */
  mul_rec(a1, na1, b1, nb1, r + 2 * m);     /* z2 -> r[2m .. na+nb) */
  int la = na1 + 1, lb = (nb1 >= m ? nb1 : m) + 1;
  uint32_t *sa = xmalloc((size_t)la * 4), *sb = xmalloc((size_t)lb * 4), *z1 = xmalloc((size_t)(la + lb) * 4);
  mag_add(a1, na1, a0, m, sa);              /* na1 >= m */
  if (nb1 >= m) mag_add(b1, nb1, b0, m, sb); else mag_add(b0, m, b1, nb1, sb);
  mul_rec(sa, la, sb, lb, z1);              /* la >= lb */
  sub_in_place(z1, la + lb, r, 2 * m);
  sub_in_place(z1, la + lb, r + 2 * m, na + nb - 2 * m);
  add_in_place(r + m, na + nb - m, z1, trim_n(z1, la + lb));
  free(sa); free(sb); free(z1);
}

/* Knuth algorithm D.  u has m limbs, v has n >= 2 limbs (top limb != 0), m >= n.
 * q gets m-n+1 limbs, r gets n limbs. */
static void divmnu(uint32_t *q, uint32_t *r, const uint32_t *u, int m, const uint32_t *v, int n) {
  const uint64_t B = 1ULL << 32;
  int s = __builtin_clz(v[n - 1]);
  uint32_t *vn = xmalloc((size_t)n * 4), *un = xmalloc((size_t)(m + 1) * 4);
  for (int i = n - 1; i > 0; i--) vn[i] = (uint32_t)((v[i] << s) | (s ? (uint64_t)v[i - 1] >> (32 - s) : 0));
  vn[0] = v[0] << s;
  un[m] = s ? (uint32_t)((uint64_t)u[m - 1] >> (32 - s)) : 0;
  for (int i = m - 1; i > 0; i--) un[i] = (uint32_t)((u[i] << s) | (s ? (uint64_t)u[i - 1] >> (32 - s) : 0));
  un[0] = u[0] << s;
  for (int j = m - n; j >= 0; j--) {
    uint64_t num = (uint64_t)un[j + n] * B + un[j + n - 1];
    uint64_t qhat = num / vn[n - 1], rhat = num - qhat * vn[n - 1];
    while (qhat >= B || qhat * vn[n - 2] > B * rhat + un[j + n - 2]) {
      qhat--; rhat += vn[n - 1];
      if (rhat >= B) break;
    }
    int64_t k = 0, t;
    for (int i = 0; i < n; i++) {
      uint64_t p = qhat * vn[i];
      t = (int64_t)un[i + j] - k - (int64_t)(p & 0xFFFFFFFFu);
      un[i + j] = (uint32_t)t;
      k = (int64_t)(p >> 32) - (t >> 32);
    }
    t = (int64_t)un[j + n] - k; un[j + n] = (uint32_t)t;
    q[j] = (uint32_t)qhat;
    if (t < 0) {
      q[j]--; uint64_t c = 0;
      for (int i = 0; i < n; i++) { c += (uint64_t)un[i + j] + vn[i]; un[i + j] = (uint32_t)c; c >>= 32; }
      un[j + n] += (uint32_t)c;
    }
  }
  for (int i = 0; i < n; i++) r[i] = (uint32_t)((un[i] >> s) | (s ? (uint64_t)un[i + 1] << (32 - s) : 0));
  free(vn); free(un);
}

/* magnitude division: q (na-nb+1 limbs or 1), r (nb limbs or 1).  b != 0. Returns via out params. */
static void mag_divmod(const uint32_t *a, int na, const uint32_t *b, int nb, uint32_t **qo, int *nq, uint32_t **ro, int *nr) {
  if (mag_cmp(a, na, b, nb) < 0) {
    uint32_t *q = xcalloc(1, 4), *r = xmalloc((size_t)(na ? na : 1) * 4);
    if (na) memcpy(r, a, (size_t)na * 4);
    *qo = q; *nq = 0; *ro = r; *nr = na; return;
  }
  if (nb == 1) {
    uint32_t *q = xmalloc((size_t)na * 4); uint64_t rem = 0, d = b[0];
    for (int i = na - 1; i >= 0; i--) { uint64_t cur = (rem << 32) | a[i]; q[i] = (uint32_t)(cur / d); rem = cur % d; }
    uint32_t *r = xmalloc(4); r[0] = (uint32_t)rem;
    *qo = q; *nq = na; *ro = r; *nr = rem ? 1 : 0; return;
  }
  uint32_t *q = xmalloc((size_t)(na - nb + 1) * 4), *r = xmalloc((size_t)nb * 4);
  divmnu(q, r, a, na, b, nb);
  *qo = q; *nq = na - nb + 1; *ro = r; *nr = nb;
}

/* ------------------------------------------------- signed operations */
static Value add_sub(Mag *a, Mag *b, int sub) {
  int sb = sub ? -b->sign : b->sign;
  if (a->sign == sb || a->n == 0 || b->n == 0) {
    if (b->n == 0) return from_mag(a->d, a->n, a->sign);
    if (a->n == 0) return from_mag(b->d, b->n, sb);
    Mag *hi = a, *lo = b;
    if (a->n < b->n) { hi = b; lo = a; }
    BigInt *r = balloc((int64_t)hi->n + 1);
    mag_add(hi->d, hi->n, lo->d, lo->n, r->d);
    return finish(r, a->sign);
  }
  int c = mag_cmp(a->d, a->n, b->d, b->n);
  if (c == 0) return V_int(0);
  if (c > 0) { BigInt *r = balloc(a->n); mag_sub(a->d, a->n, b->d, b->n, r->d); return finish(r, a->sign); }
  BigInt *r = balloc(b->n); mag_sub(b->d, b->n, a->d, a->n, r->d); return finish(r, sb);
}

static Value mul_v(Mag *a, Mag *b) {
  if (a->n == 0 || b->n == 0) return V_int(0);
  Mag *hi = a, *lo = b;
  if (a->n < b->n) { hi = b; lo = a; }
  BigInt *r = balloc((int64_t)a->n + b->n);
  mul_rec(hi->d, hi->n, lo->d, lo->n, r->d);
  return finish(r, a->sign * b->sign);
}

/* floor division + modulo (CPython semantics).  want: 1 = quotient, 2 = remainder */
static Value divmod_v(Mag *a, Mag *b, int want) {
  if (b->n == 0) throw_error("ZeroDivisionError", "integer division or modulo by zero");
  uint32_t *q, *r; int nq, nr;
  mag_divmod(a->d, a->n, b->d, b->n, &q, &nq, &r, &nr);
  nr = trim_n(r, nr); nq = trim_n(q, nq);
  Value res;
  int same = a->sign == b->sign;
  if (want == 1) {
    if (same || nr == 0) res = from_mag(q, nq, same ? 1 : -1);
    else {                                   /* -(q + 1) */
      BigInt *t = balloc((int64_t)nq + 1);
      uint64_t c = 1; int i;
      for (i = 0; i < nq; i++) { c += q[i]; t->d[i] = (uint32_t)c; c >>= 32; }
      t->d[nq] = (uint32_t)c;
      res = finish(t, -1);
    }
  } else {
    if (same || nr == 0) res = from_mag(r, nr, b->sign);
    else {                                   /* sign(b) * (|b| - r) */
      BigInt *t = balloc(b->n); mag_sub(b->d, b->n, r, nr, t->d);
      res = finish(t, b->sign);
    }
  }
  free(q); free(r);
  return res;
}

/* ------------------------------------------------------------ bit ops */
static void twos(const Mag *m, uint32_t *out, int L) {
  for (int i = 0; i < L; i++) out[i] = i < m->n ? m->d[i] : 0;
  if (m->sign < 0 && m->n) {
    uint64_t c = 1;
    for (int i = 0; i < L; i++) { c += (uint32_t)~out[i]; out[i] = (uint32_t)c; c >>= 32; }
  }
}
static Value bitop(int op, Mag *a, Mag *b) {
  int L = (a->n > b->n ? a->n : b->n) + 1;
  uint32_t *x = xmalloc((size_t)L * 4), *y = xmalloc((size_t)L * 4);
  twos(a, x, L); twos(b, y, L);
  for (int i = 0; i < L; i++) x[i] = op == OP_BAND ? (x[i] & y[i]) : op == OP_BOR ? (x[i] | y[i]) : (x[i] ^ y[i]);
  int neg = (x[L - 1] >> 31) & 1;
  if (neg) { uint64_t c = 1; for (int i = 0; i < L; i++) { c += (uint32_t)~x[i]; x[i] = (uint32_t)c; c >>= 32; } }
  Value r = from_mag(x, L, neg ? -1 : 1);
  free(x); free(y);
  return r;
}

static Value shl_v(Mag *a, int64_t y) {
  if (a->n == 0) return V_int(0);
  if (y > (int64_t)BIG_MAX_LIMBS * 32) throw_error("MemoryError", "integer too large");
  int ls = (int)(y / 32), bs = (int)(y % 32);
  BigInt *r = balloc((int64_t)a->n + ls + 1);
  memset(r->d, 0, (size_t)(a->n + ls + 1) * 4);
  for (int i = 0; i < a->n; i++) {
    uint64_t v = (uint64_t)a->d[i] << bs;
    r->d[i + ls] |= (uint32_t)v;
    r->d[i + ls + 1] |= (uint32_t)(v >> 32);
  }
  return finish(r, a->sign);
}
/* magnitude >> y (truncating), as a fresh BigInt-or-int with the given sign */
static Value shr_mag(const uint32_t *d, int n, int64_t y, int sign) {
  int64_t ls = y / 32; int bs = (int)(y % 32);
  if (ls >= n) return V_int(0);
  int rn = n - (int)ls;
  BigInt *r = balloc(rn);
  for (int i = 0; i < rn; i++) {
    uint64_t lo = d[i + ls], hi = (i + ls + 1 < n) ? d[i + ls + 1] : 0;
    r->d[i] = (uint32_t)(((hi << 32) | lo) >> bs);
  }
  return finish(r, sign);
}
static Value shr_v(Mag *a, int64_t y) {
  if (a->n == 0) return V_int(0);
  if (a->sign > 0) return shr_mag(a->d, a->n, y, 1);
  /* floor: -( ((|a| - 1) >> y) + 1 ) */
  uint32_t *t = xmalloc((size_t)a->n * 4);
  uint64_t borrow = 1;
  for (int i = 0; i < a->n; i++) { int64_t v = (int64_t)a->d[i] - (int64_t)borrow; borrow = v < 0; t[i] = (uint32_t)(v + (borrow ? (1LL << 32) : 0)); }
  Value s = shr_mag(t, trim_n(t, a->n), y, 1);
  free(t);
  Value one = V_int(1), r = big_binop(OP_ADD, s, one);
  decref(s);
  Mag m; mag_of(r, &m);
  Value out = from_mag(m.d, m.n, -1);
  decref(r);
  return out;
}

/* ------------------------------------------------------------- pow */
static int64_t bit_length_mag(const Mag *m) {
  if (m->n == 0) return 0;
  return (int64_t)(m->n - 1) * 32 + (32 - __builtin_clz(m->d[m->n - 1]));
}
static Value mulvv(Value a, Value b) {      /* a*b; consumes nothing */
  Mag x, y; mag_of(a, &x); mag_of(b, &y);
  return mul_v(&x, &y);
}
static Value pow_v(Value a, Value b) {
  if (b.t == T_BIGINT) {
    Mag m; mag_of(a, &m);
    if (m.n == 0 || (m.n == 1 && m.d[0] == 1)) {
      if (m.n == 0) return V_int(0);
      if (m.sign > 0) return V_int(1);
      return V_int(((BigInt *)b.o)->d[0] & 1 ? -1 : 1);
    }
    throw_error("MemoryError", "exponent too large");
  }
  int64_t e = b.i;
  Mag am; mag_of(a, &am);
  if (e > 0 && am.n && bit_length_mag(&am) > 1 && (bit_length_mag(&am) - 1) > (int64_t)BIG_MAX_LIMBS * 32 / e)
    throw_error("MemoryError", "integer too large");
  Value result = V_int(1), base = inc(a);
  while (e > 0) {
    if (e & 1) { Value t = mulvv(result, base); decref(result); result = t; }
    e >>= 1;
    if (e) { Value t = mulvv(base, base); decref(base); base = t; }
  }
  decref(base);
  return result;
}

/* ---------------------------------------------------------- doubles */
/* value = ret * 2^(*ex)  with ret an (exactly rounded-able) 64-bit integer as double */
static double mag_top(const Mag *m, int64_t *ex) {
  int64_t bits = bit_length_mag(m);
  if (bits <= 64) {
    uint64_t u = m->n == 0 ? 0 : m->n == 1 ? m->d[0] : (((uint64_t)m->d[1] << 32) | m->d[0]);
    *ex = 0; return (double)u;
  }
  int64_t sh = bits - 64;
  uint64_t top = 0; int sticky = 0;
  for (int64_t i = 0; i < 64; i++) {
    int64_t bit = sh + i;
    if ((m->d[bit / 32] >> (bit % 32)) & 1) top |= 1ULL << i;
  }
  for (int64_t i = 0; i < sh / 32 && !sticky; i++) if (m->d[i]) sticky = 1;
  if (!sticky && sh % 32 && (m->d[sh / 32] & ((1u << (sh % 32)) - 1))) sticky = 1;
  if (sticky) top |= 1;
  *ex = sh; return (double)top;
}
double big_to_double(Value v) {
  if (v.t != T_BIGINT) return (double)v.i;
  Mag m; mag_of(v, &m);
  int64_t ex; double t = mag_top(&m, &ex);
  if (ex > 2000) throw_error("OverflowError", "int too large to convert to float");
  double r = ldexp(t, (int)ex);
  if (isinf(r)) throw_error("OverflowError", "int too large to convert to float");
  return m.sign < 0 ? -r : r;
}
/* correctly rounded a / b (like CPython): scale the numerator so the integer
 * quotient carries >= 65 significant bits, fold the remainder into a sticky
 * bit, convert once. */
static double true_div(Value a, Value b) {
  Mag x, y; mag_of(a, &x); mag_of(b, &y);
  if (y.n == 0) throw_error("ZeroDivisionError", "division by zero");
  int neg = (x.sign * y.sign) < 0;
  if (x.n == 0) return neg ? -0.0 : 0.0;
  int64_t ba = bit_length_mag(&x), bb = bit_length_mag(&y);
  if (ba <= 53 && bb <= 53) { double r = mag_top(&x, &(int64_t){0}) / mag_top(&y, &(int64_t){0}); return neg ? -r : r; }
  int64_t shift = 66 - (ba - bb);
  Value na = big_abs(a), nb = big_abs(b), sh = V_int(shift < 0 ? -shift : shift);
  Value A = inc(na), B = inc(nb);
  if (shift > 0) { decref(A); A = big_binop(OP_SHL, na, sh); } else if (shift < 0) { decref(B); B = big_binop(OP_SHL, nb, sh); }
  Mag ma, mb; mag_of(A, &ma); mag_of(B, &mb);
  Value q = divmod_v(&ma, &mb, 1), r = divmod_v(&ma, &mb, 2);
  int sticky = !(r.t != T_BIGINT && r.i == 0);
  Mag mq; mag_of(q, &mq);
  int64_t ex; double top;
  if (sticky) {                                  /* q has >= 65 bits: fold sticky into its lowest bit */
    uint32_t *t = xmalloc((size_t)(mq.n + 1) * 4); memcpy(t, mq.d, (size_t)mq.n * 4);
    t[0] |= 1; Mag m2 = mq; m2.d = t; top = mag_top(&m2, &ex); free(t);
  } else top = mag_top(&mq, &ex);
  decref(q); decref(r); decref(A); decref(B);
  decref(na); decref(nb);
  int64_t e = ex - shift;
  if (e > 5000) throw_error("OverflowError", "integer division result too large for a float");
  if (e < -5000) return neg ? -0.0 : 0.0;
  double res = ldexp(top, (int)e);
  if (isinf(res)) throw_error("OverflowError", "integer division result too large for a float");
  return neg ? -res : res;
}
Value big_from_double(double d) {
  if (isnan(d)) throw_error("ValueError", "cannot convert float NaN to integer");
  if (isinf(d)) throw_error("OverflowError", "cannot convert float infinity to integer");
  d = trunc(d);
  if (fabs(d) < 9.2e18) return V_int((int64_t)d);
  int neg = d < 0; int e;
  double m = frexp(fabs(d), &e);                  /* m in [0.5,1) */
  uint64_t M = (uint64_t)ldexp(m, 53);
  Value base = big_from_u64(M, 0), sh = V_int(e - 53);
  Value r = big_binop(OP_SHL, base, sh);
  decref(base);
  if (neg) { Value n = big_neg(r); decref(r); return n; }
  return r;
}

/* ------------------------------------------------------- public API */
int big_cmp(Value a, Value b) {
  if (a.t != T_BIGINT && b.t != T_BIGINT) return a.i < b.i ? -1 : a.i > b.i ? 1 : 0;
  if (a.t != T_BIGINT) return -((BigInt *)b.o)->sign;
  if (b.t != T_BIGINT) return ((BigInt *)a.o)->sign;
  BigInt *x = (BigInt *)a.o, *y = (BigInt *)b.o;
  if (x->sign != y->sign) return x->sign < y->sign ? -1 : 1;
  int c = mag_cmp(x->d, x->n, y->d, y->n);
  return x->sign > 0 ? c : -c;
}
int big_eq_float(Value big, double d) {
  if (!isfinite(d) || d != trunc(d)) return 0;
  Value t = big_from_double(d);
  int eq = t.t == T_BIGINT && big_cmp(big, t) == 0;
  decref(t);
  return eq;
}
uint32_t big_hash(Value v) {
  BigInt *b = (BigInt *)v.o;
  uint64_t h = b->sign < 0 ? 0x9e3779b97f4a7c15ULL : 0x2545F4914F6CDD1DULL;
  for (int i = 0; i < b->n; i++) { h ^= b->d[i]; h *= 0x100000001b3ULL; h ^= h >> 29; }
  uint32_t r = (uint32_t)(h ^ (h >> 32));
  return r ? r : 1;
}
Value big_neg(Value a) {
  Mag m; mag_of(a, &m);
  return from_mag(m.d, m.n, -m.sign);
}
Value big_abs(Value a) {
  Mag m; mag_of(a, &m);
  return from_mag(m.d, m.n, 1);
}
Value big_inv(Value a) {                          /* ~a == -a - 1 */
  Value n = big_neg(a), one = V_int(1);
  Value r = big_binop(OP_SUB, n, one);
  decref(n);
  return r;
}
int64_t big_bit_length(Value v) {
  if (v.t != T_BIGINT) { uint64_t u = v.i < 0 ? (uint64_t)0 - (uint64_t)v.i : (uint64_t)v.i; return u ? 64 - __builtin_clzll(u) : 0; }
  Mag m; mag_of(v, &m); return bit_length_mag(&m);
}
int big_sign(Value v) { if (v.t == T_BIGINT) return ((BigInt *)v.o)->sign; return v.i < 0 ? -1 : v.i > 0 ? 1 : 0; }

Value big_binop(int op, Value a, Value b) {
  Mag x, y; mag_of(a, &x); mag_of(b, &y);
  switch (op) {
  case OP_ADD: return add_sub(&x, &y, 0);
  case OP_SUB: return add_sub(&x, &y, 1);
  case OP_MUL: return mul_v(&x, &y);
  case OP_DIV: return V_float(true_div(a, b));
  case OP_FDIV: return divmod_v(&x, &y, 1);
  case OP_MOD: return divmod_v(&x, &y, 2);
  case OP_POW:
    if (b.t != T_BIGINT && b.i < 0) {
      if (x.n == 0) throw_error("ZeroDivisionError", "0 cannot be raised to a negative power");
      return V_float(pow(big_to_double(a), (double)b.i));
    }
    if (b.t == T_BIGINT && y.sign < 0) {
      if (x.n == 0) throw_error("ZeroDivisionError", "0 cannot be raised to a negative power");
      return V_float(pow(big_to_double(a), big_to_double(b)));
    }
    return pow_v(a, b);
  case OP_BAND: case OP_BOR: case OP_BXOR: return bitop(op, &x, &y);
  case OP_SHL:
    if (y.sign < 0 && y.n) throw_error("ValueError", "negative shift count");
    if (b.t == T_BIGINT) { if (x.n == 0) return V_int(0); throw_error("MemoryError", "shift count too large"); }
    return shl_v(&x, b.i);
  case OP_SHR:
    if (y.sign < 0 && y.n) throw_error("ValueError", "negative shift count");
    if (b.t == T_BIGINT) return V_int(x.sign < 0 ? -1 : 0);
    return shr_v(&x, b.i);
  }
  throw_error("TypeError", "unsupported operand type(s) for integers");
}

/* floor-div and mod together: returns (q, r) via out params (both owned) */
void big_divmod(Value a, Value b, Value *q, Value *r) {
  Mag x, y; mag_of(a, &x); mag_of(b, &y);
  *q = divmod_v(&x, &y, 1); *r = divmod_v(&x, &y, 2);
}

/* a ** b % m with all-int operands (m != 0), b >= 0 */
Value big_powmod(Value a, Value b, Value m) {
  if (big_sign(m) == 0) throw_error("ValueError", "pow() 3rd argument cannot be 0");
  if (big_sign(b) < 0) throw_error("ValueError", "pow() 2nd argument cannot be negative when 3rd argument specified");
  Value result = V_int(1), base; { Value t = big_binop(OP_MOD, a, m); base = t; }
  Mag e; mag_of(b, &e);
  int64_t bits = bit_length_mag(&e);
  for (int64_t i = 0; i < bits; i++) {
    if ((e.d[i / 32] >> (i % 32)) & 1) { Value t = big_binop(OP_MUL, result, base); decref(result); result = big_binop(OP_MOD, t, m); decref(t); }
    if (i + 1 < bits) { Value t = big_binop(OP_MUL, base, base); decref(base); base = big_binop(OP_MOD, t, m); decref(t); }
  }
  decref(base);
  Value one = V_int(1);
  if (big_cmp(m, one) == 0 || (m.t != T_BIGINT && m.i == -1)) { decref(result); return V_int(0); }
  Value fin = big_binop(OP_MOD, result, m); decref(result);
  return fin;
}

/* ---------------------------------------------------- text conversion */
void big_to_buf(Buf *out, Value v, int base, int upper) {
  Mag m; mag_of(v, &m);
  if (m.sign < 0 && m.n) buf_addc(out, '-');
  if (m.n == 0) { buf_addc(out, '0'); return; }
  const char *dig = upper ? "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ" : "0123456789abcdefghijklmnopqrstuvwxyz";
  if (base == 2 || base == 8 || base == 16) {
    int bits = base == 2 ? 1 : base == 8 ? 3 : 4;
    int64_t total = bit_length_mag(&m);
    int64_t ndig = (total + bits - 1) / bits;
    for (int64_t i = ndig - 1; i >= 0; i--) {
      int val = 0;
      for (int k = bits - 1; k >= 0; k--) {
        int64_t bit = i * bits + k;
        val = (val << 1) | (bit < total ? (int)((m.d[bit / 32] >> (bit % 32)) & 1) : 0);
      }
      buf_addc(out, dig[val]);
    }
    return;
  }
  /* generic: repeated division by base^k fitting in 32 bits */
  uint32_t chunk = (uint32_t)base; int k = 1;
  while ((uint64_t)chunk * base <= 0xFFFFFFFFu) { chunk *= (uint32_t)base; k++; }
  uint32_t *t = xmalloc((size_t)m.n * 4); memcpy(t, m.d, (size_t)m.n * 4);
  int n = m.n;
  size_t cap = (size_t)m.n * 32 / (k ? k : 1) + 8;     /* generous upper bound on chunk count */
  uint32_t *chunks = xmalloc(cap * 4); size_t nc = 0;
  while (n > 0) {
    uint64_t rem = 0;
    for (int i = n - 1; i >= 0; i--) { uint64_t cur = (rem << 32) | t[i]; t[i] = (uint32_t)(cur / chunk); rem = cur % chunk; }
    chunks[nc++] = (uint32_t)rem;
    n = trim_n(t, n);
  }
  char tmp[40];
  for (size_t ci = nc; ci-- > 0;) {
    uint32_t c = chunks[ci]; int w = 0;
    while (c) { tmp[w++] = dig[c % base]; c /= base; }
    if (ci != nc - 1) while (w < k) tmp[w++] = '0';
    while (w) buf_addc(out, tmp[--w]);
  }
  free(t); free(chunks);
}
void big_repr(Buf *b, Value v) { big_to_buf(b, v, 10, 0); }

/* parse digits (already validated sign-less text) in `base`; returns V_undef on a bad digit */
Value big_from_str(const char *s, int len, int base) {
  int neg = 0, i = 0;
  while (i < len && isspace((unsigned char)s[i])) i++;
  if (i < len && (s[i] == '+' || s[i] == '-')) { neg = s[i] == '-'; i++; }
  if (i >= len) return V_undef();
  int bits = base <= 2 ? 1 : base <= 4 ? 2 : base <= 8 ? 3 : base <= 16 ? 4 : base <= 32 ? 5 : 6;
  int64_t cap = ((int64_t)(len - i) * bits) / 32 + 3;
  uint32_t *acc = xcalloc((size_t)cap, 4); int n = 0;
  for (int j = i; j < len; j++) {
    unsigned char c = (unsigned char)s[j]; int dv;
    if (c >= '0' && c <= '9') dv = c - '0';
    else if (c >= 'a' && c <= 'z') dv = c - 'a' + 10;
    else if (c >= 'A' && c <= 'Z') dv = c - 'A' + 10;
    else { free(acc); return V_undef(); }
    if (dv >= base) { free(acc); return V_undef(); }
    uint64_t carry = (uint64_t)dv;
    for (int k = 0; k < n; k++) { carry += (uint64_t)acc[k] * (uint64_t)base; acc[k] = (uint32_t)carry; carry >>= 32; }
    if (carry) acc[n++] = (uint32_t)carry;
  }
  Value r = from_mag(acc, n, neg ? -1 : 1);
  free(acc);
  return r;
}
