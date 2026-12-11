/* native.c - `_native`: byte-oriented primitives (hashes, HMAC, PBKDF2, zlib,
 * CRC, urandom) backing hashlib/hmac/zlib/binascii written in cpy.
 * All data crosses the boundary as "latin-1 strs" (one code point per byte).
 * Hashing needs OpenSSL (CPY_HAVE_OPENSSL), zlib needs CPY_HAVE_ZLIB. */
#include <stdio.h>
#include <string.h>
#include "cpy.h"
#ifdef CPY_HAVE_OPENSSL
#include <openssl/evp.h>
#include <openssl/hmac.h>
#include <openssl/rand.h>
#endif
#ifdef CPY_HAVE_ZLIB
#include <zlib.h>
#endif

#define ARGS Value *a, int n, Kw *kw
#define UNUSED (void)a; (void)n; (void)kw

/* str (latin-1 code points) -> raw bytes (malloc'd), length in *len */
static unsigned char *l1_raw(Value v, int *len, const char *what) {
  if (v.t != T_STR) throw_error("TypeError", "%s must be a latin-1 str", what);
  Str *s = (Str *)v.o;
  unsigned char *raw = xmalloc(s->len + 1); int m = 0;
  for (int i = 0; i < s->len;) {
    unsigned char c = (unsigned char)s->s[i];
    if (c < 0x80) { raw[m++] = c; i++; }
    else if ((c & 0xE0) == 0xC0 && i + 1 < s->len) { raw[m++] = (unsigned char)(((c & 0x1F) << 6) | (s->s[i + 1] & 0x3F)); i += 2; }
    else { free(raw); throw_error("ValueError", "%s is not byte data", what); }
  }
  *len = m; return raw;
}
static Value raw_l1(const unsigned char *p, int len) {
  Buf b; buf_init(&b);
  for (int i = 0; i < len; i++) utf8_put(&b, p[i]);
  if (!b.p) buf_add(&b, "", 0);
  Value r = V_strn(b.p, b.len); free(b.p); return r;
}
static const char *cstr_arg(Value v, const char *what) {
  if (v.t != T_STR) throw_error("TypeError", "%s must be str", what);
  return ((Str *)v.o)->s;
}

#ifdef CPY_HAVE_OPENSSL
static const EVP_MD *get_md(const char *name) {
  char nm[64]; size_t k = 0;
  for (; name[k] && k < 63; k++) nm[k] = (name[k] == '_') ? '-' : name[k];
  nm[k] = 0;
  if (!strcmp(nm, "blake2b")) strcpy(nm, "blake2b512");
  else if (!strcmp(nm, "blake2s")) strcpy(nm, "blake2s256");
  const EVP_MD *md = EVP_get_digestbyname(nm);
  if (!md) md = EVP_MD_fetch(NULL, nm, NULL);
  if (!md) throw_error("ValueError", "unsupported hash type %s", name);
  return md;
}
static Value nat_digest(ARGS) {
  UNUSED; chk("digest", n, 2, 3);
  const EVP_MD *md = get_md(cstr_arg(a[0], "name"));
  int len; unsigned char *d = l1_raw(a[1], &len, "data");
  unsigned char out[EVP_MAX_MD_SIZE]; unsigned olen = 0;
  EVP_MD_CTX *c = EVP_MD_CTX_new();
  int ok = EVP_DigestInit_ex(c, md, NULL) && EVP_DigestUpdate(c, d, len);
  if (ok) {
    if (EVP_MD_flags(md) & EVP_MD_FLAG_XOF) {
      int want = n >= 3 && a[2].t == T_INT ? (int)a[2].i : 32;
      unsigned char *big = xmalloc(want + 1);
      ok = EVP_DigestFinalXOF(c, big, want); olen = want;
      EVP_MD_CTX_free(c); free(d);
      Value r = raw_l1(big, want); free(big); (void)ok; return r;
    }
    ok = EVP_DigestFinal_ex(c, out, &olen);
  }
  EVP_MD_CTX_free(c); free(d);
  if (!ok) throw_error("ValueError", "digest failed");
  return raw_l1(out, (int)olen);
}
static Value nat_digest_info(ARGS) { /* (name) -> (digest_size, block_size) */
  UNUSED; chk("digest_info", n, 1, 1);
  const EVP_MD *md = get_md(cstr_arg(a[0], "name"));
  Value t[2] = {V_int(EVP_MD_size(md)), V_int(EVP_MD_block_size(md))};
  return V_tuple(t, 2);
}
static Value nat_hmac(ARGS) {
  UNUSED; chk("hmac", n, 3, 3);
  const EVP_MD *md = get_md(cstr_arg(a[0], "name"));
  int kl, dl; unsigned char *k = l1_raw(a[1], &kl, "key"), *d = l1_raw(a[2], &dl, "msg");
  unsigned char out[EVP_MAX_MD_SIZE]; unsigned ol = 0;
  unsigned char *r = HMAC(md, k, kl, d, dl, out, &ol);
  free(k); free(d);
  if (!r) throw_error("ValueError", "hmac failed");
  return raw_l1(out, (int)ol);
}
static Value nat_pbkdf2(ARGS) {
  UNUSED; chk("pbkdf2", n, 5, 5);
  const EVP_MD *md = get_md(cstr_arg(a[0], "name"));
  int pl, sl; unsigned char *pw = l1_raw(a[1], &pl, "password"), *salt = l1_raw(a[2], &sl, "salt");
  int iters = (int)a[3].i, dk = (int)a[4].i;
  if (iters < 1) { free(pw); free(salt); throw_error("ValueError", "iteration value must be greater than 0."); }
  unsigned char *out = xmalloc(dk + 1);
  int ok = PKCS5_PBKDF2_HMAC((const char *)pw, pl, salt, sl, iters, md, dk, out);
  free(pw); free(salt);
  Value r = raw_l1(out, dk); free(out);
  if (!ok) throw_error("ValueError", "pbkdf2 failed");
  return r;
}
static Value nat_urandom(ARGS) {
  UNUSED; chk("urandom", n, 1, 1);
  int k = (int)a[0].i; if (k < 0) throw_error("ValueError", "negative argument not allowed");
  unsigned char *b = xmalloc(k + 1);
  if (RAND_bytes(b, k) != 1) { free(b); throw_error("OSError", "urandom failed"); }
  Value r = raw_l1(b, k); free(b); return r;
}
#endif

#ifdef CPY_HAVE_ZLIB
static Value nat_crc32(ARGS) {
  UNUSED; chk("crc32", n, 1, 2);
  int l; unsigned char *d = l1_raw(a[0], &l, "data");
  uLong c = n >= 2 ? (uLong)(a[1].i & 0xffffffffu) : crc32(0L, Z_NULL, 0);
  c = crc32(c, d, l); free(d); return V_int((int64_t)c);
}
static Value nat_adler32(ARGS) {
  UNUSED; chk("adler32", n, 1, 2);
  int l; unsigned char *d = l1_raw(a[0], &l, "data");
  uLong c = n >= 2 ? (uLong)(a[1].i & 0xffffffffu) : adler32(0L, Z_NULL, 0);
  c = adler32(c, d, l); free(d); return V_int((int64_t)c);
}
static Value nat_zcompress(ARGS) { /* (data, level, wbits) */
  UNUSED; chk("zcompress", n, 1, 3);
  int l; unsigned char *d = l1_raw(a[0], &l, "data");
  int level = n >= 2 ? (int)a[1].i : -1, wbits = n >= 3 ? (int)a[2].i : 15;
  z_stream z; memset(&z, 0, sizeof z);
  if (deflateInit2(&z, level, Z_DEFLATED, wbits, 8, Z_DEFAULT_STRATEGY) != Z_OK) { free(d); throw_error("ValueError", "Bad compression level"); }
  uLong cap = deflateBound(&z, l) + 64; unsigned char *o = xmalloc(cap);
  z.next_in = d; z.avail_in = l; z.next_out = o; z.avail_out = cap;
  int rc = deflate(&z, Z_FINISH); uLong got = z.total_out; deflateEnd(&z); free(d);
  if (rc != Z_STREAM_END) { free(o); throw_error("ValueError", "Error while compressing data"); }
  Value r = raw_l1(o, (int)got); free(o); return r;
}
static Value nat_zdecompress(ARGS) { /* (data, wbits) */
  UNUSED; chk("zdecompress", n, 1, 2);
  int l; unsigned char *d = l1_raw(a[0], &l, "data");
  int wbits = n >= 2 ? (int)a[1].i : 15;
  z_stream z; memset(&z, 0, sizeof z);
  if (inflateInit2(&z, wbits) != Z_OK) { free(d); throw_error("ValueError", "bad wbits"); }
  size_t cap = (size_t)l * 4 + 256, used = 0; unsigned char *o = xmalloc(cap);
  z.next_in = d; z.avail_in = l; int rc;
  for (;;) {
    if (used == cap) { cap *= 2; o = xrealloc(o, cap); }
    z.next_out = o + used; z.avail_out = (uInt)(cap - used);
    rc = inflate(&z, Z_NO_FLUSH); used = cap - z.avail_out;
    if (rc == Z_STREAM_END) break;
    if (rc == Z_OK || (rc == Z_BUF_ERROR && z.avail_out == 0)) continue;
    break;
  }
  inflateEnd(&z); free(d);
  if (rc != Z_STREAM_END) {
    free(o);
    if (rc == Z_BUF_ERROR || rc == Z_OK) throw_error("ValueError", "Error -5 while decompressing data: incomplete or truncated stream");
    throw_error("ValueError", "Error %d while decompressing data: %s", rc, z.msg ? z.msg : "invalid data");
  }
  Value r = raw_l1(o, (int)used); free(o); return r;
}
#endif

static Value nat_fpack(ARGS) { /* (size, big, x) -> l1 */
  UNUSED; chk("fpack", n, 3, 3);
  int size = (int)a[0].i, big = val_truthy(a[1]);
  double x = a[2].t == T_FLOAT ? a[2].d : (double)a[2].i;
  unsigned char b[8];
  if (size == 4) { float f = (float)x; memcpy(b, &f, 4); if (x == x && !(x - x != x - x) && ((double)f != x) && (x > 3.4028235677973366e38 || x < -3.4028235677973366e38)) throw_error("OverflowError", "float too large to pack with f format"); }
  else { memcpy(b, &x, 8); }
  unsigned char o[8];
  for (int i = 0; i < size; i++) o[i] = big ? b[size - 1 - i] : b[i];
  return raw_l1(o, size);
}
static Value nat_funpack(ARGS) { /* (size, big, data) -> float */
  UNUSED; chk("funpack", n, 3, 3);
  int size = (int)a[0].i, big = val_truthy(a[1]), l; unsigned char *d = l1_raw(a[2], &l, "data");
  unsigned char b[8];
  for (int i = 0; i < size; i++) b[i] = big ? d[size - 1 - i] : d[i];
  free(d);
  if (size == 4) { float f; memcpy(&f, b, 4); return V_float((double)f); }
  double x; memcpy(&x, b, 8); return V_float(x);
}
static void regf(Module *m, const char *name, BuiltinFn fn) { Value b = new_builtin(name, fn); dict_set_cstr(m->attrs, name, b); decref(b); }

Value native_module(void) {
  Module *m = xmalloc(sizeof(Module));
  m->h.rc = 1; m->h.type = T_MODULE; m->name = INTERN("_native"); oinc(m->name); m->attrs = dict_new();
  Value mv = V_obj(m, T_MODULE);
  Value t, f;
  regf(m, "fpack", nat_fpack); regf(m, "funpack", nat_funpack);
#ifdef CPY_HAVE_OPENSSL
  regf(m, "digest", nat_digest); regf(m, "digest_info", nat_digest_info); regf(m, "hmac", nat_hmac);
  regf(m, "pbkdf2", nat_pbkdf2); regf(m, "urandom", nat_urandom);
  t = V_bool(1);
#else
  t = V_bool(0);
#endif
  dict_set_cstr(m->attrs, "have_openssl", t); decref(t);
#ifdef CPY_HAVE_ZLIB
  regf(m, "crc32", nat_crc32); regf(m, "adler32", nat_adler32);
  regf(m, "zcompress", nat_zcompress); regf(m, "zdecompress", nat_zdecompress);
  f = V_bool(1);
#else
  f = V_bool(0);
#endif
  dict_set_cstr(m->attrs, "have_zlib", f); decref(f);
  return mv;
}
