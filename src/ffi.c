#define _GNU_SOURCE
/* ffi.c - `_ffi`: call C functions from shared libraries (dlopen/dlsym) without libffi.
 *
 * Trick: on x86-64 SysV and AArch64 AAPCS the integer and floating-point argument registers
 * are assigned independently, so one universal prototype  f(i0..i5, d0..d7)  reaches any
 * non-variadic function taking up to 6 integer/pointer args and 8 float/double args.
 * float (32-bit) values travel in the low 32 bits of a double register.  Not supported:
 * stack-passed args, structs by value, variadic functions, callbacks. */
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <errno.h>
#include <dlfcn.h>
#include <stdint.h>
#include "cpy.h"

#define ARGS Value *a, int n, Kw *kw
#define UNUSED (void)a; (void)n; (void)kw

static const char *S(Value v, const char *what) {
  if (v.t != T_STR) throw_error("TypeError", "%s: expected str, not %s", what, type_name(v));
  return ((Str *)v.o)->s;
}
static int64_t I(Value v, const char *what) {
  if (v.t == T_INT || v.t == T_BOOL) return v.i;
  if (v.t == T_NONE) return 0;
  if (v.t == T_FLOAT) throw_error("TypeError", "%s: expected int, got float", what);
  throw_error("TypeError", "%s: expected int, not %s", what, type_name(v));
  return 0;
}
static unsigned char *l1_raw(Value v, int *len) {
  Str *s = (Str *)v.o; unsigned char *raw = xmalloc(s->len + 1); int m = 0;
  for (int i = 0; i < s->len;) {
    unsigned char c = (unsigned char)s->s[i];
    if (c < 0x80) { raw[m++] = c; i++; }
    else if ((c & 0xE0) == 0xC0 && i + 1 < s->len) { raw[m++] = (unsigned char)(((c & 0x1F) << 6) | (s->s[i + 1] & 0x3F)); i += 2; }
    else { raw[m++] = c; i++; }
  }
  raw[m] = 0; *len = m; return raw;
}
static Value raw_l1(const unsigned char *p, int len) {
  Buf b; buf_init(&b);
  for (int i = 0; i < len; i++) utf8_put(&b, p[i]);
  if (!b.p) buf_add(&b, "", 0);
  Value r = V_strn(b.p, b.len); free(b.p); return r;
}

static Value f_dlopen(ARGS) {
  UNUSED; chk("dlopen", n, 1, 2);
  const char *p = a[0].t == T_NONE ? NULL : S(a[0], "dlopen");
  void *h = dlopen(p, RTLD_NOW | (n > 1 && val_truthy(a[1]) ? RTLD_GLOBAL : RTLD_LOCAL));
  if (!h) { const char *e = dlerror(); throw_error("OSError", "%s", e ? e : "dlopen failed"); }
  return V_int((int64_t)(intptr_t)h);
}
static Value f_dlsym(ARGS) {
  UNUSED; chk("dlsym", n, 2, 2);
  dlerror();
  void *s = dlsym((void *)(intptr_t)I(a[0], "dlsym"), S(a[1], "dlsym"));
  return V_int((int64_t)(intptr_t)s);
}
static Value f_dlclose(ARGS) { UNUSED; chk("dlclose", n, 1, 1); return V_int(dlclose((void *)(intptr_t)I(a[0], "dlclose"))); }

typedef int64_t (*FnI)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, double, double, double, double, double, double, double, double);
typedef double (*FnD)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, double, double, double, double, double, double, double, double);
typedef float (*FnF)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, double, double, double, double, double, double, double, double);

enum { K_VOID, K_I8, K_U8, K_I16, K_U16, K_I32, K_U32, K_I64, K_U64, K_F32, K_F64, K_PTR, K_STR, K_BYTES, K_BOOL };
static int kind_of(Value v) {
  const char *s = S(v, "type");
  static const struct { const char *n; int k; } T[] = {
    {"void", K_VOID}, {"i8", K_I8}, {"u8", K_U8}, {"i16", K_I16}, {"u16", K_U16}, {"i32", K_I32}, {"u32", K_U32},
    {"i64", K_I64}, {"u64", K_U64}, {"f32", K_F32}, {"f64", K_F64}, {"ptr", K_PTR}, {"str", K_STR}, {"bytes", K_BYTES}, {"bool", K_BOOL},
    {"int", K_I32}, {"uint", K_U32}, {"long", K_I64}, {"ulong", K_U64}, {"size_t", K_U64}, {"char", K_I8}, {"short", K_I16},
    {"float", K_F32}, {"double", K_F64}, {NULL, 0} };
  for (int i = 0; T[i].n; i++) if (!strcmp(T[i].n, s)) return T[i].k;
  throw_error("ValueError", "unknown ffi type '%s'", s);
  return 0;
}

/* call(addr, restype, [argtypes], [args]) */
int g_ffi_active = 0;
static Value f_call(ARGS) {
  UNUSED; chk("call", n, 4, 4);
  void *fp = (void *)(intptr_t)I(a[0], "call");
  if (!fp) throw_error("ValueError", "call: null function pointer");
  int rk = kind_of(a[1]);
  if ((a[2].t != T_LIST && a[2].t != T_TUPLE) || (a[3].t != T_LIST && a[3].t != T_TUPLE)) throw_error("TypeError", "call: argtypes and args must be sequences");
  List *ts = (List *)a[2].o, *as = (List *)a[3].o;
  if (ts->len != as->len) throw_error("TypeError", "call: %d argument types but %d arguments", ts->len, as->len);
  int64_t iv[6] = {0}; double dv[8] = {0}; int ni = 0, nd = 0;
  void *tmp[16]; int ntmp = 0;
  for (int i = 0; i < ts->len; i++) {
    int k = kind_of(ts->items[i]); Value v = as->items[i];
    if (k == K_F64 || k == K_F32) {
      double d;
      if (v.t == T_FLOAT) d = v.d; else if (v.t == T_INT || v.t == T_BOOL) d = (double)v.i;
      else { for (int j = 0; j < ntmp; j++) free(tmp[j]); throw_error("TypeError", "arg %d: expected float, not %s", i, type_name(v)); d = 0; }
      if (nd >= 8) { for (int j = 0; j < ntmp; j++) free(tmp[j]); throw_error("ValueError", "too many float arguments (max 8)"); }
      if (k == K_F32) { float f = (float)d; uint64_t u = 0; memcpy(&u, &f, 4); memcpy(&dv[nd], &u, 8); }
      else dv[nd] = d;
      nd++;
    } else {
      int64_t x = 0;
      if (ni >= 6) { for (int j = 0; j < ntmp; j++) free(tmp[j]); throw_error("ValueError", "too many integer/pointer arguments (max 6)"); }
      if (k == K_STR) {
        if (v.t == T_NONE) x = 0;
        else if (v.t == T_STR) x = (int64_t)(intptr_t)((Str *)v.o)->s;
        else { for (int j = 0; j < ntmp; j++) free(tmp[j]); throw_error("TypeError", "arg %d: expected str, not %s", i, type_name(v)); }
      } else if (k == K_BYTES) {
        if (v.t != T_STR) { for (int j = 0; j < ntmp; j++) free(tmp[j]); throw_error("TypeError", "arg %d: bytes args are passed as latin-1 str", i); }
        int len; unsigned char *raw = l1_raw(v, &len);
        if (ntmp < 16) tmp[ntmp++] = raw;
        x = (int64_t)(intptr_t)raw;
      } else if (v.t == T_STR || v.t == T_FLOAT || v.t == T_BIGINT) {
        for (int j = 0; j < ntmp; j++) free(tmp[j]);
        throw_error("TypeError", "arg %d: expected int, not %s", i, type_name(v));
      } else x = I(v, "arg");
      iv[ni++] = x;
    }
  }
  errno = 0; g_ffi_active = 1;
  int64_t r = 0; double rd = 0;
  if (rk == K_F64) rd = ((FnD)fp)(iv[0], iv[1], iv[2], iv[3], iv[4], iv[5], dv[0], dv[1], dv[2], dv[3], dv[4], dv[5], dv[6], dv[7]);
  else if (rk == K_F32) rd = (double)((FnF)fp)(iv[0], iv[1], iv[2], iv[3], iv[4], iv[5], dv[0], dv[1], dv[2], dv[3], dv[4], dv[5], dv[6], dv[7]);
  else r = ((FnI)fp)(iv[0], iv[1], iv[2], iv[3], iv[4], iv[5], dv[0], dv[1], dv[2], dv[3], dv[4], dv[5], dv[6], dv[7]);
  g_ffi_active = 0;
  for (int j = 0; j < ntmp; j++) free(tmp[j]);
  switch (rk) {
  case K_VOID: return V_none();
  case K_I8: return V_int((int8_t)r);
  case K_U8: return V_int((uint8_t)r);
  case K_I16: return V_int((int16_t)r);
  case K_U16: return V_int((uint16_t)r);
  case K_I32: return V_int((int32_t)r);
  case K_U32: return V_int((uint32_t)r);
  case K_BOOL: return V_bool((uint8_t)r != 0);
  case K_F32: case K_F64: return V_float(rd);
  case K_STR: { if (!r) return V_none(); const char *s = (const char *)(intptr_t)r; return raw_l1((const unsigned char *)s, (int)strlen(s)); }
  default: return V_int(r);
  }
}

static Value f_malloc(ARGS) { UNUSED; chk("malloc", n, 1, 1); int64_t sz = I(a[0], "malloc"); if (sz < 0) throw_error("ValueError", "negative size"); void *p = calloc(1, sz ? (size_t)sz : 1); if (!p) throw_error("MemoryError", "malloc failed"); return V_int((int64_t)(intptr_t)p); }
static Value f_free(ARGS) { UNUSED; chk("free", n, 1, 1); free((void *)(intptr_t)I(a[0], "free")); return V_none(); }
static Value f_peek(ARGS) {
  UNUSED; chk("peek", n, 2, 2); unsigned char *p = (unsigned char *)(intptr_t)I(a[0], "peek"); int64_t len = I(a[1], "peek");
  if (!p) throw_error("ValueError", "peek: null pointer");
  if (len < 0) throw_error("ValueError", "negative length");
  return raw_l1(p, (int)len);
}
static Value f_poke(ARGS) {
  UNUSED; chk("poke", n, 2, 2); unsigned char *p = (unsigned char *)(intptr_t)I(a[0], "poke");
  if (!p) throw_error("ValueError", "poke: null pointer");
  int len; unsigned char *raw = l1_raw(a[1], &len); memcpy(p, raw, len); free(raw); return V_int(len);
}
static Value f_cstring(ARGS) {
  UNUSED; chk("cstring", n, 1, 2); const unsigned char *p = (const unsigned char *)(intptr_t)I(a[0], "cstring");
  if (!p) return V_none();
  size_t len = n > 1 && a[1].t == T_INT && a[1].i >= 0 ? (size_t)a[1].i : strlen((const char *)p);
  return raw_l1(p, (int)len);
}
static Value f_errno(ARGS) { UNUSED; (void)n; return V_int(errno); }
static Value f_ptrsize(ARGS) { UNUSED; (void)n; return V_int(sizeof(void *)); }

static void regf(Module *m, const char *name, BuiltinFn fn) { Value b = new_builtin(name, fn); dict_set_cstr(m->attrs, name, b); decref(b); }
Value ffi_module(void) {
  Module *m = xmalloc(sizeof(Module));
  m->h.rc = 1; m->h.type = T_MODULE; m->name = INTERN("_ffi"); oinc(m->name); m->attrs = dict_new();
  regf(m, "dlopen", f_dlopen); regf(m, "dlsym", f_dlsym); regf(m, "dlclose", f_dlclose); regf(m, "call", f_call);
  regf(m, "malloc", f_malloc); regf(m, "free", f_free); regf(m, "peek", f_peek); regf(m, "poke", f_poke);
  regf(m, "cstring", f_cstring); regf(m, "errno", f_errno); regf(m, "ptrsize", f_ptrsize);
  return V_obj(m, T_MODULE);
}
