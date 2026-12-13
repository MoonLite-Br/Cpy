/* evalx.c - eval/exec/compile helpers, locals/globals/vars, delattr, __import__ */
#include "cpy.h"
/* -Wclobbered is a false positive for every setjmp in this file (audited): each local read after a longjmp is either
 * volatile or was assigned before the setjmp and never changed afterwards (C11 7.13.2.1). */
#pragma GCC diagnostic ignored "-Wclobbered"

#define ARGS Value *a, int n, Kw *kw
#define UNUSED (void)a; (void)n; (void)kw

static Env *cur_env(void) { return g_frame && g_frame->env ? g_frame->env : g_globals; }

/* obtain source text (owned Value) from a str or a compiled "code" instance */
static Value src_of(Value v, const char *fn) {
  if (v.t == T_STR) return inc(v);
  if (v.t == T_INST) { Value s; if (try_get_attr(v, INTERN("co_source"), &s)) { if (s.t == T_STR) return s; decref(s); } }
  throw_error("TypeError", "%s() arg 1 must be a string, bytes or code object", fn);
}

static Value locals_dict(Env *env) {
  Dict *d = dict_new(); Value dv = V_obj(d, T_DICT);
  if (env->fd) {
    FuncDef *fd = env->fd;
    for (int i = 0; i < fd->nlocals && i < env->nslots; i++)
      if (env->slots[i].t != T_UNDEF) dict_set_str(d, fd->locals[i], env->slots[i]);
    if (env->vars) for (int i = 0; i < env->vars->n; i++) if (env->vars->e[i].key.t != T_UNDEF) dict_set(d, env->vars->e[i].key, env->vars->e[i].val);
  } else if (env->vars) {
    for (int i = 0; i < env->vars->n; i++) if (env->vars->e[i].key.t != T_UNDEF) dict_set(d, env->vars->e[i].key, env->vars->e[i].val);
  }
  return dv;
}

static Env *env_over(Dict *d) {
  Env *e = env_new_dict(NULL, NULL);
  odec(e->vars); e->vars = d; oinc(d);
  return e;
}

static char *trim_expr(const char *s) {
  while (*s == ' ' || *s == '\t' || *s == '\n' || *s == '\r') s++;
  size_t l = strlen(s);
  while (l && (s[l-1] == ' ' || s[l-1] == '\t' || s[l-1] == '\n' || s[l-1] == '\r')) l--;
  char *r = xmalloc(l + 64);
  memcpy(r, "__cpy_eval__ = (", 16); memcpy(r + 16, s, l); memcpy(r + 16 + l, "\n)\n", 4);
  return r;
}

/* run src in the namespace described by (globals, locals); returns eval result when is_eval */
static Value run_in(Value srcv, Value gv, Value lv, int is_eval) {
  Str *ss = (Str *)srcv.o;
  char *text = is_eval ? trim_expr(ss->s) : xstrdup(ss->s);
  if (!is_eval) { /* make sure the program ends with a newline */
    size_t l = strlen(text); text = xrealloc(text, l + 2); text[l] = '\n'; text[l+1] = 0;
  }
  Value result = V_none();
  Env *env = NULL; Dict *work = NULL; Dict *writeback = NULL; Dict *gd = NULL;
  int owns_env = 0;
  if (gv.t == T_NONE && lv.t == T_NONE) {
    Env *ce = cur_env();
    if (!ce->fd) { env = ce; work = ce->vars; }
    else { Value m = locals_dict(ce); Dict *md = (Dict *)m.o;
      Dict *gl = ce->globals->vars;
      for (int i = 0; i < gl->n; i++) if (gl->e[i].key.t != T_UNDEF && !dict_find(md, gl->e[i].key)) dict_set(md, gl->e[i].key, gl->e[i].val);
      work = md; env = env_over(md); owns_env = 1; decref(m); }
  } else {
    if (gv.t != T_DICT) throw_error("TypeError", "globals must be a dict");
    gd = (Dict *)gv.o;
    if (lv.t == T_NONE || lv.o == gv.o) { work = gd; env = env_over(gd); owns_env = 1; }
    else {
      if (lv.t != T_DICT) throw_error("TypeError", "locals must be a mapping");
      Dict *ld = (Dict *)lv.o; writeback = ld;
      Value m = V_obj(dict_new(), T_DICT); Dict *md = (Dict *)m.o;
      for (int i = 0; i < gd->n; i++) if (gd->e[i].key.t != T_UNDEF) dict_set(md, gd->e[i].key, gd->e[i].val);
      for (int i = 0; i < ld->n; i++) if (ld->e[i].key.t != T_UNDEF) dict_set(md, ld->e[i].key, ld->e[i].val);
      work = md; env = env_over(md); owns_env = 1; decref(m);
    }
  }
  oinc(work);
  Handler h; h.prev = g_handler; h.frame = g_frame; h.depth = g_depth; h.exc = V_none();
  g_handler = &h;
  if (setjmp(h.jb) == 0) {
    run_module_source(text, "<string>", env);
    g_handler = h.prev;
  } else {
    g_handler = h.prev; g_frame = h.frame; g_depth = h.depth;
    free(text); odec(work); if (owns_env) odec(env);
    throw_value(h.exc);
  }
  free(text);
  if (is_eval) {
    Value *r = dict_find_cstr(work, "__cpy_eval__");
    if (r) { result = inc(*r); dict_del(work, V_obj(INTERN("__cpy_eval__"), T_STR)); }
  }
  if (writeback) {
    for (int i = 0; i < work->n; i++) if (work->e[i].key.t != T_UNDEF) {
      Value *g = gd ? dict_find(gd, work->e[i].key) : NULL;
      if (!g || g->t != work->e[i].val.t || g->i != work->e[i].val.i) dict_set(writeback, work->e[i].key, work->e[i].val);
    }
  }
  odec(work); if (owns_env) odec(env);
  return result;
}

static Value bi_eval(ARGS) {
  (void)kw; chk("eval", n, 1, 3);
  Value s = src_of(a[0], "eval");
  Value r = run_in(s, n > 1 ? a[1] : V_none(), n > 2 ? a[2] : V_none(), 1);
  decref(s); return r;
}
static Value bi_exec(ARGS) {
  (void)kw; chk("exec", n, 1, 3);
  Value s = src_of(a[0], "exec");
  Value r = run_in(s, n > 1 ? a[1] : V_none(), n > 2 ? a[2] : V_none(), 0);
  decref(s); decref(r); return V_none();
}
static Value bi_syntax_check(ARGS) {
  UNUSED; chk("_syntax_check", n, 2, 2);
  Str *s = need_str(a[0], "source"); Str *mode = need_str(a[1], "mode");
  char *text;
  if (!strcmp(mode->s, "eval")) text = trim_expr(s->s);
  else { size_t l = s->len; text = xmalloc(l + 2); memcpy(text, s->s, l); text[l] = '\n'; text[l+1] = 0; }
  Handler h; h.prev = g_handler; h.frame = g_frame; h.depth = g_depth; h.exc = V_none();
  g_handler = &h;
  if (setjmp(h.jb) == 0) { int cnt; parse_program(text, "<string>", &cnt); g_handler = h.prev; }
  else { g_handler = h.prev; g_frame = h.frame; g_depth = h.depth; free(text); throw_value(h.exc); }
  free(text);
  return V_none();
}
static Value bi_locals(ARGS) { UNUSED; chk("locals", n, 0, 0); return locals_dict(cur_env()); }
static Value bi_globals_live(ARGS) {
  UNUSED; chk("globals", n, 0, 0);
  Dict *d = cur_env()->globals->vars; oinc(d); return V_obj(d, T_DICT);
}
static Value bi_vars(ARGS) {
  UNUSED; chk("vars", n, 0, 1);
  if (n == 0) return locals_dict(cur_env());
  Value r;
  if (a[0].t == T_INST || a[0].t == T_CLASS || a[0].t == T_MODULE) {
    if (try_get_attr(a[0], INTERN("__dict__"), &r)) return r;
  }
  throw_error("TypeError", "vars() argument must have __dict__ attribute");
}
static Value bi_delattr(ARGS) {
  UNUSED; chk("delattr", n, 2, 2);
  Str *nm = need_str(a[1], "attribute name");
  Dict *d = a[0].t == T_INST ? ((Inst *)a[0].o)->attrs : a[0].t == T_CLASS ? ((Class *)a[0].o)->attrs : a[0].t == T_MODULE ? ((Module *)a[0].o)->attrs : NULL;
  if (!d || !dict_del(d, V_obj(nm, T_STR))) throw_error("AttributeError", "%s", nm->s);
  return V_none();
}
static Value bi_import(ARGS) {
  UNUSED; chk("__import__", n, 1, 5);
  Str *nm = need_str(a[0], "name");
  int fl = n > 3 && val_truthy(a[3]);
  Value m = import_module(intern(nm->s, nm->len));
  if (!fl) {
    const char *dot = strchr(nm->s, '.');
    if (dot) { Value top = import_module(intern(nm->s, (int)(dot - nm->s))); decref(m); return top; }
  }
  return m;
}
Dict *builtin_methods_dict(Value v);
static Value bi_regbuiltin(ARGS) {
  UNUSED; chk("_regbuiltin", n, 2, 2);
  dict_set_str(g_builtins, need_str(a[0], "name"), a[1]);
  return V_none();
}
static void add_keys(List *l, Dict *d) {
  if (!d) return;
  for (int i = 0; i < d->n; i++) if (d->e[i].key.t == T_STR) list_append(l, d->e[i].key);
}
static Value bi_dir(ARGS) {
  UNUSED; chk("dir", n, 0, 1);
  List *l = list_new(16); Value lv = V_obj(l, T_LIST);
  if (n == 0) {
    Value ld = locals_dict(cur_env()); add_keys(l, (Dict *)ld.o); decref(ld);
  } else {
    Value o = a[0];
    if (o.t == T_INST) {
      Inst *in = (Inst *)o.o; add_keys(l, in->attrs);
      for (int i = 0; i < in->cls->nmro; i++) add_keys(l, in->cls->mro[i]->attrs);
    } else if (o.t == T_CLASS) {
      Class *c = (Class *)o.o; for (int i = 0; i < c->nmro; i++) add_keys(l, c->mro[i]->attrs);
    } else if (o.t == T_MODULE) add_keys(l, ((Module *)o.o)->attrs);
    else add_keys(l, builtin_methods_dict(o));
  }
  /* de-duplicate via a dict, then sort */
  Dict *seen = dict_new(); Value sv = V_obj(seen, T_DICT);
  List *u = list_new(l->len); Value uv = V_obj(u, T_LIST);
  for (int i = 0; i < l->len; i++) if (!dict_find(seen, l->items[i])) { dict_set(seen, l->items[i], V_bool(1)); list_append(u, l->items[i]); }
  decref(sv); decref(lv);
  Value r = sorted_list(uv, V_none(), 0); decref(uv);
  return r;
}
/* bytes support: a "latin-1 str" holds one byte per code point (0..255) */
static Value bi_str_to_l1(ARGS) {
  UNUSED; chk("_str_to_l1", n, 1, 1);
  Str *s = need_str(a[0], "s"); Buf b; buf_init(&b);
  for (int i = 0; i < s->len; i++) utf8_put(&b, (unsigned char)s->s[i]);
  if (!b.p) buf_add(&b, "", 0);
  Value r = V_strn(b.p, b.len); free(b.p); return r;
}
static int utf8_valid(const unsigned char *p, int len) {
  int i = 0;
  while (i < len) {
    unsigned c = p[i];
    if (c < 0x80) { i++; continue; }
    int k; unsigned lo = 0x80, hi = 0xBF;
    if (c >= 0xC2 && c <= 0xDF) k = 1;
    else if (c >= 0xE0 && c <= 0xEF) { k = 2; if (c == 0xE0) lo = 0xA0; if (c == 0xED) hi = 0x9F; }
    else if (c >= 0xF0 && c <= 0xF4) { k = 3; if (c == 0xF0) lo = 0x90; if (c == 0xF4) hi = 0x8F; }
    else return 0;
    if (i + k >= len + 0 && i + k > len - 1 + 0) { if (i + k > len - 1 + 0 && i + k >= len) return 0; }
    if (p[i + 1] < lo || p[i + 1] > hi) return 0;
    for (int j = 2; j <= k; j++) if (p[i + j] < 0x80 || p[i + j] > 0xBF) return 0;
    i += k + 1;
  }
  return 1;
}
static Value bi_l1_to_str(ARGS) {
  UNUSED; chk("_l1_to_str", n, 1, 1);
  Str *s = need_str(a[0], "s");
  unsigned char *raw = xmalloc(s->len + 1); int m = 0;
  for (int i = 0; i < s->len; ) {
    unsigned char c = (unsigned char)s->s[i];
    if (c < 0x80) { raw[m++] = c; i++; }
    else if ((c & 0xE0) == 0xC0 && i + 1 < s->len) { raw[m++] = (unsigned char)(((c & 0x1F) << 6) | (s->s[i + 1] & 0x3F)); i += 2; }
    else { free(raw); return V_none(); }
  }
  if (!utf8_valid(raw, m)) { free(raw); return V_none(); }
  raw[m] = 0;
  Value r = V_strn((char *)raw, m); free(raw); return r;
}
/* latin-1 str -> str holding the raw bytes verbatim (for sockets); no UTF-8 validation */
static Value bi_gc_collect(ARGS) { UNUSED; (void)a; (void)n; return V_int(gc_collect()); }
static Value bi_gc_count(ARGS) { UNUSED; (void)a; (void)n; return V_int(gc_tracked_count()); }
static Value bi_gc_thresh(ARGS) {
  UNUSED; chk("_gc_threshold", n, 0, 1);
  int old = gc_get_threshold();
  if (n == 1 && a[0].t == T_INT) gc_set_threshold((int)a[0].i);
  return V_int(old);
}
static Value bi_gc_enable(ARGS) { UNUSED; chk("_gc_enable", n, 1, 1); gc_enabled = val_truthy(a[0]); if (!gc_enabled) gc_pending = 0; return V_none(); }
static Value bi_l1_to_raw(ARGS) {
  UNUSED; chk("_l1_to_raw", n, 1, 1);
  Str *s = need_str(a[0], "s");
  unsigned char *raw = xmalloc(s->len + 1); int m = 0;
  for (int i = 0; i < s->len; ) {
    unsigned char c = (unsigned char)s->s[i];
    if (c < 0x80) { raw[m++] = c; i++; }
    else if ((c & 0xE0) == 0xC0 && i + 1 < s->len) { raw[m++] = (unsigned char)(((c & 0x1F) << 6) | (s->s[i + 1] & 0x3F)); i += 2; }
    else { raw[m++] = c; i++; }
  }
  raw[m] = 0;
  Value r = V_strn((char *)raw, m); free(raw); return r;
}
void evalx_init(void) {
  reg_builtin("_l1_to_raw", bi_l1_to_raw);
  reg_builtin("_gc_collect", bi_gc_collect); reg_builtin("_gc_count", bi_gc_count);
  reg_builtin("_gc_threshold", bi_gc_thresh); reg_builtin("_gc_enable", bi_gc_enable);
  reg_builtin("_str_to_l1", bi_str_to_l1); reg_builtin("_l1_to_str", bi_l1_to_str);
  reg_builtin("dir", bi_dir); reg_builtin("_regbuiltin", bi_regbuiltin);
  reg_builtin("eval", bi_eval); reg_builtin("exec", bi_exec); reg_builtin("_syntax_check", bi_syntax_check);
  reg_builtin("locals", bi_locals); reg_builtin("globals", bi_globals_live); reg_builtin("vars", bi_vars);
  reg_builtin("delattr", bi_delattr); reg_builtin("__import__", bi_import);
}
