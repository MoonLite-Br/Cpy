/* gc.c - cycle collector (trial deletion, in the style of CPython's gc).
 *
 * Reference counting still frees everything that is not in a cycle.  Containers that
 * can take part in a cycle (list, tuple, dict, set, instance, function, bound method and
 * the Env a closure captures) register themselves in gc_all[].  A collection:
 *   1. gc_ref[i] = rc of object i
 *   2. for every tracked object, subtract 1 from each tracked object it references
 *      -> what is left is the number of references coming from OUTSIDE the tracked set
 *   3. objects with gc_ref > 0 are roots; everything reachable from them is alive
 *   4. the rest is garbage: pin it, clear its contents (breaking the cycles), unpin.
 * Only references that are really counted are traversed, so a missed edge only makes an
 * object look externally referenced (a leak), never freed too early.
 */
#include "cpy.h"

static Obj **gc_all;
static int gc_n, gc_cap;
int gc_pending = 0;
int gc_enabled = 1;
static int gc_since = 0;
static int gc_thresh = 50000;
static int gc_stress = -1;
static long gc_total_collected = 0;
static int gc_running = 0;

#define MAXIDX 0xFFFFFF

static inline int idx_of(const Obj *o) { return o->gcb[0] | (o->gcb[1] << 8) | (o->gcb[2] << 16); }
static inline void set_idx(Obj *o, int i) { o->gcb[0] = i & 255; o->gcb[1] = (i >> 8) & 255; o->gcb[2] = (i >> 16) & 255; }

void gc_track(void *p) {
  Obj *o = p;
  if (gc_is_tracked(o) || gc_n >= MAXIDX - 1) return;
  if (gc_n >= gc_cap) {
    if (!gc_cap) { const char *se = getenv("CPY_GC_STRESS"); gc_stress = se ? atoi(se) : 0; if (gc_stress > 0) gc_thresh = gc_stress; }
    gc_cap = gc_cap ? gc_cap * 2 : 4096;
    gc_all = realloc(gc_all, (size_t)gc_cap * sizeof(Obj *));
    if (!gc_all) oom_fail();
  }
  gc_all[gc_n] = o; set_idx(o, ++gc_n);
  if (++gc_since >= gc_thresh && gc_enabled) gc_pending = 1;
}

void gc_untrack(Obj *o) {
  int i = idx_of(o) - 1;
  if (i < 0 || i >= gc_n) return;
  Obj *last = gc_all[gc_n - 1];
  gc_all[i] = last; set_idx(last, i + 1);
  gc_n--;
  set_idx(o, 0);
}

int gc_tracked_count(void) { return gc_n; }
void gc_set_threshold(int n) { gc_thresh = n < 1 ? 1 : n; }
int gc_get_threshold(void) { return gc_thresh; }

/* ---- traversal -------------------------------------------------------------- */
typedef void (*EdgeFn)(Obj *c, void *ctx);

static inline void edge_v(Value v, EdgeFn f, void *ctx) { if (IS_OBJ(v) && gc_is_tracked(v.o)) f(v.o, ctx); }
static inline void edge_o(void *p, EdgeFn f, void *ctx) { if (p && gc_is_tracked((Obj *)p)) f((Obj *)p, ctx); }

static void traverse(Obj *o, EdgeFn f, void *ctx) {
  switch (o->type) {
  case T_LIST: case T_TUPLE: { List *l = (List *)o; for (int i = 0; i < l->len; i++) edge_v(l->items[i], f, ctx); break; }
  case T_DICT: case T_SET: {
    Dict *d = (Dict *)o;
    for (int i = 0; i < d->n; i++) if (d->e[i].key.t != T_UNDEF) { edge_v(d->e[i].key, f, ctx); edge_v(d->e[i].val, f, ctx); }
    edge_v(d->factory, f, ctx);
    break;
  }
  case T_INST: edge_o(((Inst *)o)->attrs, f, ctx); break;
  case T_FUNC: {
    Func *fn = (Func *)o;
    edge_o(fn->closure, f, ctx);
    if (fn->defaults) for (int i = 0; i < fn->def->nparams; i++) edge_v(fn->defaults[i], f, ctx);
    edge_o(fn->attrs, f, ctx);
    break;
  }
  case T_BOUND: edge_v(((Bound *)o)->self, f, ctx); edge_v(((Bound *)o)->func, f, ctx); break;
  case T_ENV: {
    Env *e = (Env *)o;
    for (int i = 0; i < e->nslots; i++) edge_v(e->slots[i], f, ctx);
    edge_o(e->vars, f, ctx);
    if (!e->no_parent_ref) edge_o(e->parent, f, ctx);
    break;
  }
  default: break;
  }
}

static int *g_ref;
static unsigned char *g_mark;
static int *g_stack; static int g_sp;

static void sub_edge(Obj *c, void *ctx) { (void)ctx; g_ref[idx_of(c) - 1]--; }
static void mark_edge(Obj *c, void *ctx) {
  (void)ctx;
  int i = idx_of(c) - 1;
  if (!g_mark[i]) { g_mark[i] = 1; g_stack[g_sp++] = i; }
}

static void clear_obj(Obj *o) {
  switch (o->type) {
  case T_LIST: case T_TUPLE: {
    List *l = (List *)o; Value *it = l->items; int n = l->len;
    l->items = NULL; l->len = 0; l->cap = 0;
    for (int i = 0; i < n; i++) decref(it[i]);
    free(it); break;
  }
  case T_DICT: case T_SET: {
    Dict *d = (Dict *)o; DEntry *e = d->e; int n = d->n; int *idx = d->idx; Value fac = d->factory;
    d->e = NULL; d->n = d->cap = d->live = 0; d->idx = NULL; d->icap = 0; d->factory = V_none();
    for (int i = 0; i < n; i++) if (e[i].key.t != T_UNDEF) { decref(e[i].key); decref(e[i].val); }
    decref(fac); free(e); free(idx); break;
  }
  case T_INST: { Inst *in = (Inst *)o; Dict *a = in->attrs; in->attrs = NULL; odec(a); break; }
  case T_FUNC: {
    Func *f = (Func *)o; Env *c = f->closure; Dict *a = f->attrs; f->closure = NULL; f->attrs = NULL;
    if (f->defaults) for (int i = 0; i < f->def->nparams; i++) { Value d = f->defaults[i]; f->defaults[i] = V_none(); decref(d); }
    odec(a); odec(c); break;
  }
  case T_BOUND: { Bound *b = (Bound *)o; Value s = b->self, fn = b->func; b->self = V_none(); b->func = V_none(); decref(s); decref(fn); break; }
  case T_ENV: {
    Env *e = (Env *)o;
    for (int i = 0; i < e->nslots; i++) { Value v = e->slots[i]; e->slots[i] = V_undef(); decref(v); }
    Dict *vars = e->vars; e->vars = NULL; odec(vars);
    if (!e->no_parent_ref) { Env *p = e->parent; e->parent = NULL; odec(p); }
    break;
  }
  default: break;
  }
}

int gc_collect(void) {
  if (gc_running) return 0;
  gc_running = 1; gc_pending = 0; gc_since = 0;
  int n = gc_n, freed = 0;
  if (n == 0) { gc_running = 0; return 0; }
  g_ref = malloc((size_t)n * sizeof(int));
  g_mark = calloc((size_t)n, 1);
  g_stack = malloc((size_t)n * sizeof(int));
  Obj **garbage = NULL;
  if (!g_ref || !g_mark || !g_stack) goto done;
  for (int i = 0; i < n; i++) g_ref[i] = gc_all[i]->rc;
  for (int i = 0; i < n; i++) traverse(gc_all[i], sub_edge, NULL);
  for (int i = 0; i < n; i++) if (g_ref[i] < 0) goto done;     /* accounting bug: refuse to free anything */
  g_sp = 0;
  for (int i = 0; i < n; i++) if (g_ref[i] > 0 && !g_mark[i]) { g_mark[i] = 1; g_stack[g_sp++] = i; }
  while (g_sp > 0) { int i = g_stack[--g_sp]; traverse(gc_all[i], mark_edge, NULL); }
  int ng = 0;
  for (int i = 0; i < n; i++) if (!g_mark[i]) ng++;
  if (ng == 0) goto done;
  garbage = malloc((size_t)ng * sizeof(Obj *));
  if (!garbage) goto done;
  int k = 0;
  for (int i = 0; i < n; i++) if (!g_mark[i]) { garbage[k++] = gc_all[i]; gc_all[i]->rc++; }
  free(g_ref); free(g_mark); free(g_stack); g_ref = NULL; g_mark = NULL; g_stack = NULL;
  for (int i = 0; i < ng; i++) clear_obj(garbage[i]);
  for (int i = 0; i < ng; i++) { Obj *o = garbage[i]; if (--o->rc == 0) free_obj(o); }
  free(garbage); garbage = NULL;
  freed = ng;
  gc_total_collected += ng;
done:
  free(g_ref); free(g_mark); free(g_stack); free(garbage);
  g_ref = NULL; g_mark = NULL; g_stack = NULL;
  /* adaptive threshold: grow with the live set so big programs don't collect constantly */
  { int t = gc_n * 2; gc_thresh = gc_stress > 0 ? gc_stress : (t > 50000 ? t : 50000); }
  gc_running = 0;
  return freed;
}

long gc_total(void) { return gc_total_collected; }
