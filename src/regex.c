/* regex.c - `_re`: a backtracking regex engine with Python `re` semantics.
 * Patterns/subjects are decoded to code points. API (used by lib/re.cpi):
 *   compile(pattern, flags) -> (id, ngroups, [(name, idx)...], flags)
 *   exec(id, s, pos, endpos, mode)  mode 0 search / 1 match / 2 fullmatch -> None | [s0,e0,s1,e1,...]
 *   execall(id, s, pos, endpos)     -> [[...], ...] successive non-overlapping matches
 * Parse errors raise ValueError("RE\x01<pos>\x01<msg>"). */
#include <stdio.h>
#include <string.h>
#include <stdint.h>
#include <pthread.h>
#include "cpy.h"

#define ARGS Value *a, int n, Kw *kw
#define UNUSED (void)a; (void)n; (void)kw
enum { F_I = 2, F_L = 4, F_M = 8, F_S = 16, F_U = 32, F_X = 64, F_A = 256 };
enum { RN_CHAR, RN_ANY, RN_SET, RN_SEQ, RN_ALT, RN_REP, RN_GROUP, RN_NC, RN_BREF, RN_BOL, RN_EOL, RN_WB, RN_NWB, RN_BOS, RN_EOS, RN_LOOK, RN_ATOM, RN_COND, RN_EMPTY };

typedef struct RRange { int lo, hi; } RRange;
typedef struct RNode {
  int t, c, fl;              /* c: char / group idx / min ; fl: flags in effect (icase/dotall/multiline/ascii) */
  int min, max, greedy, poss;
  int neg, behind, width;    /* LOOK / SET negate */
  RRange *rg; int nrg;        /* SET ranges; category items encoded as lo=-1,hi=cat */
  struct RNode **kid; int nkid;
} RNode;
typedef struct Prog { RNode *root; int ngroups; char **gname; int nnames; int *gidx; int flags; } Prog;

static Prog **progs; static int nprogs, capprogs;
typedef struct Pstate { const int *p; int n, i; int flags; int ngroups; char **names; int *nidx; int nnames; int err; } Pstate;

static void perr(Pstate *ps, int pos, const char *msg) { throw_error("ValueError", "RE\x01%d\x01%s", pos, msg); (void)ps; }
static RNode *nn(int t) { RNode *x = xmalloc(sizeof(RNode)); memset(x, 0, sizeof *x); x->t = t; x->max = -1; x->greedy = 1; return x; }
static void kid_add(RNode *p, RNode *k) { p->kid = xrealloc(p->kid, sizeof(RNode *) * (p->nkid + 1)); p->kid[p->nkid++] = k; }
static void rg_add(RNode *s, int lo, int hi) { s->rg = xrealloc(s->rg, sizeof(RRange) * (s->nrg + 1)); s->rg[s->nrg].lo = lo; s->rg[s->nrg].hi = hi; s->nrg++; }

static int lower_cp(int c) {
  if (c < 0x80) return (c >= 'A' && c <= 'Z') ? c + 32 : c;
  if (c >= 0xC0 && c <= 0xDE && c != 0xD7) return c + 0x20;
  if (c == 0x178) return 0xFF;
  if (((c >= 0x100 && c <= 0x137) || (c >= 0x14A && c <= 0x177)) && !(c & 1) && c != 0x130) return c + 1;
  if (((c >= 0x139 && c <= 0x148) || (c >= 0x179 && c <= 0x17E)) && (c & 1)) return c + 1;
  if (c >= 0x1EA0 && c <= 0x1EF9 && !(c & 1)) return c + 1;
  if (c >= 0x391 && c <= 0x3A9 && c != 0x3A2) return c + 0x20;
  if (c >= 0x410 && c <= 0x42F) return c + 0x20;
  if (c >= 0x400 && c <= 0x40F) return c + 0x50;
  return c;
}
static int upper_cp(int c) {
  if (c < 0x80) return (c >= 'a' && c <= 'z') ? c - 32 : c;
  if (c >= 0xE0 && c <= 0xFE && c != 0xF7) return c - 0x20;
  if (c == 0xFF) return 0x178;
  if (((c >= 0x100 && c <= 0x137) || (c >= 0x14A && c <= 0x177)) && (c & 1) && c != 0x131) return c - 1;
  if (((c >= 0x139 && c <= 0x148) || (c >= 0x179 && c <= 0x17E)) && !(c & 1)) return c - 1;
  if (c >= 0x1EA0 && c <= 0x1EF9 && (c & 1)) return c - 1;
  if (c >= 0x3B1 && c <= 0x3C9 && c != 0x3C2) return c - 0x20;
  if (c >= 0x430 && c <= 0x44F) return c - 0x20;
  if (c >= 0x450 && c <= 0x45F) return c - 0x50;
  return c;
}
static int is_digit(int c, int ascii) { return (c >= '0' && c <= '9') || (!ascii && ((c >= 0x660 && c <= 0x669) || (c >= 0x6F0 && c <= 0x6F9) || (c >= 0x966 && c <= 0x96F) || (c >= 0xFF10 && c <= 0xFF19))); }
static int is_space(int c, int ascii) {
  if (c == ' ' || (c >= 9 && c <= 13) || (c >= 0x1c && c <= 0x1f)) return 1;
  if (ascii) return 0;
  return c == 0x85 || c == 0xA0 || c == 0x1680 || (c >= 0x2000 && c <= 0x200a) || c == 0x2028 || c == 0x2029 || c == 0x202f || c == 0x205f || c == 0x3000;
}
static int is_word(int c, int ascii) {
  if (c < 0x80) return (c >= '0' && c <= '9') || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_';
  if (ascii) return 0;
  if (c == 0xAA || c == 0xB5 || c == 0xBA || c == 0xB2 || c == 0xB3 || c == 0xB9) return 1;
  if (c < 0xC0) return 0;
  if (c == 0xD7 || c == 0xF7) return 0;
  if (c >= 0x2000 && c <= 0x2BFF) return 0;
  if (c >= 0x3000 && c <= 0x303F) return 0;
  if (c >= 0xFF00 && c <= 0xFF0F) return 0;
  if (c >= 0x1F000 && c <= 0x1FFFF) return 0;
  return 1;
}
/* categories: 'd','D','w','W','s','S' */
static int in_cat(int cat, int c, int ascii) {
  switch (cat) {
  case 'd': return is_digit(c, ascii); case 'D': return !is_digit(c, ascii);
  case 'w': return is_word(c, ascii); case 'W': return !is_word(c, ascii);
  case 's': return is_space(c, ascii); case 'S': return !is_space(c, ascii);
  }
  return 0;
}

/* ---------------- parser ---------------- */
static RNode *parse_alt(Pstate *ps, int depth);
#define PEEK (ps->i < ps->n ? ps->p[ps->i] : -1)
static int hexval(int c) { if (c >= '0' && c <= '9') return c - '0'; if (c >= 'a' && c <= 'f') return c - 'a' + 10; if (c >= 'A' && c <= 'F') return c - 'A' + 10; return -1; }
static int read_hex(Pstate *ps, int cnt, int start) {
  int v = 0;
  for (int k = 0; k < cnt; k++) {
    int h = ps->i < ps->n ? hexval(ps->p[ps->i]) : -1;
    if (h < 0) { char m[64]; snprintf(m, sizeof m, "incomplete escape \\%c%.*s", (char)ps->p[start + 1], ps->i - start - 2 < 0 ? 0 : 0, ""); 
      char buf[80]; int len = 0; buf[len++] = '\\'; for (int q = start + 1; q < ps->i && len < 60; q++) buf[len++] = (char)ps->p[q]; buf[len] = 0;
      char m2[120]; snprintf(m2, sizeof m2, "incomplete escape %s", buf); perr(ps, start, m2); }
    v = v * 16 + h; ps->i++;
  }
  return v;
}
/* parse an escape after backslash (inside class when incls). returns: >=0 char; -(cat) for category; special codes returned via *spec */
static int parse_escape(Pstate *ps, int incls, int *spec) {
  int start = ps->i - 1; *spec = 0;
  if (ps->i >= ps->n) perr(ps, start, "bad escape (end of pattern)");
  int c = ps->p[ps->i++];
  switch (c) {
  case 'n': return '\n'; case 't': return '\t'; case 'r': return '\r'; case 'f': return '\f'; case 'v': return '\v'; case 'a': return 7;
  case '\\': return '\\';
  case 'd': case 'D': case 'w': case 'W': case 's': case 'S': *spec = c; return 0;
  case 'x': return read_hex(ps, 2, start);
  case 'u': return read_hex(ps, 4, start);
  case 'U': return read_hex(ps, 8, start);
  case '0': { int v = 0, k = 0; while (k < 2 && ps->i < ps->n && ps->p[ps->i] >= '0' && ps->p[ps->i] <= '7') { v = v * 8 + (ps->p[ps->i++] - '0'); k++; } return v; }
  case 'b': if (incls) return 8; *spec = 'b'; return 0;
  case 'B': if (incls) break; *spec = 'B'; return 0;
  case 'A': if (incls) break; *spec = 'A'; return 0;
  case 'Z': if (incls) break; *spec = 'Z'; return 0;
  }
  if (c >= '1' && c <= '9') {
    if (incls) {
      if (c <= '7') { int v = c - '0', k = 1; while (k < 3 && ps->i < ps->n && ps->p[ps->i] >= '0' && ps->p[ps->i] <= '7') { v = v * 8 + (ps->p[ps->i++] - '0'); k++; } return v; }
    } else {
      int v = c - '0';
      if (c <= '7' && ps->i + 1 < ps->n && ps->p[ps->i] >= '0' && ps->p[ps->i] <= '7' && ps->p[ps->i + 1] >= '0' && ps->p[ps->i + 1] <= '7') {
        int o = v * 64 + (ps->p[ps->i] - '0') * 8 + (ps->p[ps->i + 1] - '0');
        if (o > 0377) perr(ps, start, "octal escape value outside of range 0-0o377");
        ps->i += 2; return o;
      }
      if (ps->i < ps->n && ps->p[ps->i] >= '0' && ps->p[ps->i] <= '9') {
        int d2 = ps->p[ps->i];
        if (c <= '3' && d2 <= '7' && ps->i + 1 < ps->n && ps->p[ps->i + 1] >= '0' && ps->p[ps->i + 1] <= '7' && 0) {}
        v = v * 10 + (d2 - '0'); ps->i++;
      }
      *spec = 'R'; return v;
    }
  }
  if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')) {
    char m[40]; snprintf(m, sizeof m, "bad escape \\%c", c); perr(ps, start, m);
  }
  return c;
}
static void set_add_ci(RNode *s, int lo, int hi) { rg_add(s, lo, hi); }
static RNode *parse_set(Pstate *ps) {
  int start = ps->i - 1;
  RNode *s = nn(RN_SET); s->fl = ps->flags;
  if (PEEK == '^') { s->neg = 1; ps->i++; }
  int first = 1;
  for (;;) {
    if (ps->i >= ps->n) perr(ps, start, "unterminated character set");
    int c = ps->p[ps->i++];
    if (c == ']' && !first) break;
    first = 0;
    int lo, spec = 0;
    if (c == '[' && PEEK == ':') { /* POSIX class warning only in CPython; treat literally */ }
    if (c == '\\') { lo = parse_escape(ps, 1, &spec); if (spec) { rg_add(s, -1, spec); continue; } }
    else lo = c;
    if (PEEK == '-' && ps->i + 1 < ps->n && ps->p[ps->i + 1] != ']') {
      ps->i++;
      int hi, sp2 = 0; int c2 = ps->p[ps->i++];
      if (c2 == '\\') { hi = parse_escape(ps, 1, &sp2); if (sp2) { char m[64]; snprintf(m, sizeof m, "bad character range \\%c-\\%c", 0, 0); 
          perr(ps, ps->i - 1, "bad character range"); } }
      else hi = c2;
      if (hi < lo) { char m[80]; snprintf(m, sizeof m, "bad character range %s", "");
        Buf b; buf_init(&b); utf8_put(&b, lo); buf_addc(&b, '-'); utf8_put(&b, hi); buf_addc(&b, 0);
        char mm[160]; snprintf(mm, sizeof mm, "bad character range %s", b.p); free(b.p); (void)m; perr(ps, start + 1, mm); }
      set_add_ci(s, lo, hi);
    } else set_add_ci(s, lo, lo);
  }
  return s;
}
static int is_quant_start(Pstate *ps) {
  int c = PEEK;
  if (c == '*' || c == '+' || c == '?') return 1;
  if (c == '{') {
    int j = ps->i + 1, d1 = 0, d2 = 0, comma = 0;
    while (j < ps->n && ps->p[j] >= '0' && ps->p[j] <= '9') { j++; d1++; }
    if (j < ps->n && ps->p[j] == ',') { comma = 1; j++; while (j < ps->n && ps->p[j] >= '0' && ps->p[j] <= '9') { j++; d2++; } }
    if (j < ps->n && ps->p[j] == '}' && (d1 || (comma && d2) || (comma && !d1 && !d2 && 0))) return 1;
    if (j < ps->n && ps->p[j] == '}' && comma && !d1 && !d2) return 1;
  }
  return 0;
}
static int name_lookup(Pstate *ps, const char *nm) { for (int k = 0; k < ps->nnames; k++) if (!strcmp(ps->names[k], nm)) return ps->nidx[k]; return -1; }
static char *read_name(Pstate *ps, int term, int pos) {
  Buf b; buf_init(&b); buf_add(&b, "", 0);
  while (ps->i < ps->n && ps->p[ps->i] != term) { utf8_put(&b, ps->p[ps->i]); ps->i++; }
  if (ps->i >= ps->n) { free(b.p); perr(ps, pos, term == '>' ? "missing >, unterminated name" : "missing ), unterminated name"); }
  ps->i++;
  buf_addc(&b, 0);
  if (!b.p[0]) { free(b.p); perr(ps, pos, "missing group name"); }
  return b.p;
}
static int parse_flags_chars(Pstate *ps, int *on, int *off, int *scoped_colon) {
  int neg = 0; *on = 0; *off = 0;
  for (;;) {
    int c = PEEK;
    if (c < 0) perr(ps, ps->i, "missing -, : or )");
    int f = 0;
    if (c == 'i') f = F_I; else if (c == 'm') f = F_M; else if (c == 's') f = F_S; else if (c == 'x') f = F_X; else if (c == 'a') f = F_A; else if (c == 'u') f = F_U; else if (c == 'L') f = F_L;
    if (f) { ps->i++; if (neg) *off |= f; else *on |= f; continue; }
    if (c == '-' && !neg) { neg = 1; ps->i++; continue; }
    if (c == ')') { ps->i++; *scoped_colon = 0; return 1; }
    if (c == ':') { ps->i++; *scoped_colon = 1; return 1; }
    if (neg) perr(ps, ps->i, "missing :"); 
    { char m[48]; snprintf(m, sizeof m, "unknown flag"); perr(ps, ps->i, m); }
  }
}
static RNode *parse_atom(Pstate *ps, int depth, int *skip) {
  *skip = 0;
  int pos = ps->i;
  int c = ps->p[ps->i++];
  RNode *x;
  switch (c) {
  case '.': x = nn(RN_ANY); x->fl = ps->flags; return x;
  case '^': x = nn(RN_BOL); x->fl = ps->flags; return x;
  case '$': x = nn(RN_EOL); x->fl = ps->flags; return x;
  case '[': return parse_set(ps);
  case '\\': {
    int spec; int ch = parse_escape(ps, 0, &spec);
    if (spec == 'b') { x = nn(RN_WB); x->fl = ps->flags; return x; }
    if (spec == 'B') { x = nn(RN_NWB); x->fl = ps->flags; return x; }
    if (spec == 'A') return nn(RN_BOS);
    if (spec == 'Z') return nn(RN_EOS);
    if (spec == 'R') {
      if (ch > ps->ngroups) { char m[64]; snprintf(m, sizeof m, "invalid group reference %d", ch); perr(ps, pos + 1, m); }
      x = nn(RN_BREF); x->c = ch; x->fl = ps->flags; return x;
    }
    if (spec) { x = nn(RN_SET); x->fl = ps->flags; rg_add(x, -1, spec); return x; }
    x = nn(RN_CHAR); x->c = ch; x->fl = ps->flags; return x;
  }
  case '(': {
    if (PEEK == '?') {
      ps->i++;
      int d = PEEK;
      if (d < 0) perr(ps, pos, "unexpected end of pattern");
      if (d == ':') { ps->i++; int saved = ps->flags; x = nn(RN_NC); kid_add(x, parse_alt(ps, depth + 1)); ps->flags = saved;
        if (PEEK != ')') perr(ps, pos, "missing ), unterminated subpattern"); ps->i++; return x; }
      if (d == '#') { while (ps->i < ps->n && ps->p[ps->i] != ')') ps->i++; if (ps->i >= ps->n) perr(ps, pos, "missing ), unterminated comment"); ps->i++; *skip = 1; return NULL; }
      if (d == '=' || d == '!') { ps->i++; int saved = ps->flags; x = nn(RN_LOOK); x->neg = (d == '!'); kid_add(x, parse_alt(ps, depth + 1)); ps->flags = saved;
        if (PEEK != ')') perr(ps, pos, "missing ), unterminated subpattern"); ps->i++; return x; }
      if (d == '>') { ps->i++; int saved = ps->flags; x = nn(RN_ATOM); kid_add(x, parse_alt(ps, depth + 1)); ps->flags = saved;
        if (PEEK != ')') perr(ps, pos, "missing ), unterminated subpattern"); ps->i++; return x; }
      if (d == '<') {
        ps->i++; int e = PEEK;
        if (e == '=' || e == '!') { ps->i++; int saved = ps->flags; x = nn(RN_LOOK); x->behind = 1; x->neg = (e == '!'); kid_add(x, parse_alt(ps, depth + 1)); ps->flags = saved;
          if (PEEK != ')') perr(ps, pos, "missing ), unterminated subpattern"); ps->i++; return x; }
        perr(ps, pos + 2, "unknown extension ?<");
      }
      if (d == 'P') {
        ps->i++; int e = PEEK;
        if (e == '<') { ps->i++; char *nm = read_name(ps, '>', pos + 3);
          if (name_lookup(ps, nm) >= 0) { char m[200]; snprintf(m, sizeof m, "redefinition of group name '%s' as group %d; was group %d", nm, ps->ngroups + 1, name_lookup(ps, nm)); perr(ps, pos + 4, m); }
          int idx = ++ps->ngroups; ps->names = xrealloc(ps->names, sizeof(char *) * (ps->nnames + 1)); ps->nidx = xrealloc(ps->nidx, sizeof(int) * (ps->nnames + 1));
          ps->names[ps->nnames] = nm; ps->nidx[ps->nnames] = idx; ps->nnames++;
          int saved = ps->flags; x = nn(RN_GROUP); x->c = idx; kid_add(x, parse_alt(ps, depth + 1)); ps->flags = saved;
          if (PEEK != ')') perr(ps, pos, "missing ), unterminated subpattern"); ps->i++; return x; }
        if (e == '=') { ps->i++; char *nm = read_name(ps, ')', pos + 3); int idx = name_lookup(ps, nm);
          if (idx < 0) { char m[200]; snprintf(m, sizeof m, "unknown group name '%s'", nm); perr(ps, pos + 4, m); }
          free(nm); x = nn(RN_BREF); x->c = idx; x->fl = ps->flags; return x; }
        perr(ps, pos + 2, "unknown extension ?P");
      }
      if (d == '(') { /* conditional */
        ps->i++; char *nm = read_name(ps, ')', pos + 3); int idx;
        if (nm[0] >= '0' && nm[0] <= '9') idx = atoi(nm); else idx = name_lookup(ps, nm);
        if (idx < 0) { char m[200]; snprintf(m, sizeof m, "unknown group name '%s'", nm); perr(ps, pos + 3, m); }
        free(nm);
        x = nn(RN_COND); x->c = idx; int saved = ps->flags;
        RNode *body = parse_alt(ps, depth + 1); ps->flags = saved;
        if (PEEK != ')') perr(ps, pos, "missing ), unterminated subpattern"); ps->i++;
        if (body->t == RN_ALT) { if (body->nkid > 2) perr(ps, pos, "conditional backref with more than two branches"); kid_add(x, body->kid[0]); kid_add(x, body->nkid > 1 ? body->kid[1] : nn(RN_EMPTY)); }
        else { kid_add(x, body); kid_add(x, nn(RN_EMPTY)); }
        return x;
      }
      /* inline flags */
      int on, off, colon;
      parse_flags_chars(ps, &on, &off, &colon);
      if (!colon) { ps->flags = (ps->flags | on) & ~off; *skip = 1; return NULL; }
      int saved = ps->flags; ps->flags = (ps->flags | on) & ~off;
      x = nn(RN_NC); kid_add(x, parse_alt(ps, depth + 1)); ps->flags = saved;
      if (PEEK != ')') perr(ps, pos, "missing ), unterminated subpattern"); ps->i++; return x;
    }
    int idx = ++ps->ngroups; int saved = ps->flags;
    x = nn(RN_GROUP); x->c = idx; kid_add(x, parse_alt(ps, depth + 1)); ps->flags = saved;
    if (PEEK != ')') perr(ps, pos, "missing ), unterminated subpattern"); ps->i++; return x;
  }
  }
  x = nn(RN_CHAR); x->c = c; x->fl = ps->flags; return x;
}
static int node_width(RNode *x, int *lo, int *hi) {  /* fixed-width check: returns 1 if computed */
  switch (x->t) {
  case RN_CHAR: case RN_ANY: case RN_SET: *lo = *hi = 1; return 1;
  case RN_SEQ: { int l = 0, h = 0; for (int k = 0; k < x->nkid; k++) { int a, b; if (!node_width(x->kid[k], &a, &b)) return 0; l += a; h += b; } *lo = l; *hi = h; return 1; }
  case RN_ALT: { int l = 1 << 30, h = 0; for (int k = 0; k < x->nkid; k++) { int a, b; if (!node_width(x->kid[k], &a, &b)) return 0; if (a < l) l = a; if (b > h) h = b; } *lo = l; *hi = h; return 1; }
  case RN_GROUP: case RN_NC: case RN_ATOM: return node_width(x->kid[0], lo, hi);
  case RN_REP: { int a, b; if (!node_width(x->kid[0], &a, &b)) return 0; if (x->max < 0) return 0; *lo = a * x->min; *hi = b * x->max; return 1; }
  case RN_BREF: case RN_COND: return 0;
  default: *lo = *hi = 0; return 1;
  }
}
static RNode *parse_seq(Pstate *ps, int depth) {
  RNode *seq = nn(RN_SEQ);
  for (;;) {
    if (ps->flags & F_X) {
      for (;;) {
        int c = PEEK;
        if (c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\f' || c == '\v') ps->i++;
        else if (c == '#') { while (ps->i < ps->n && ps->p[ps->i] != '\n') ps->i++; }
        else break;
      }
    }
    int c = PEEK;
    if (c < 0 || c == '|') break;
    if (c == ')') { if (depth == 0) perr(ps, ps->i, "unbalanced parenthesis"); break; }
    if (is_quant_start(ps)) {
      if (seq->nkid == 0 || 1) { perr(ps, ps->i, seq->nkid == 0 || seq->kid[seq->nkid - 1]->t == RN_EMPTY ? "nothing to repeat" : "multiple repeat"); }
    }
    int skip; int apos = ps->i;
    RNode *atom = parse_atom(ps, depth, &skip);
    if (skip) continue;
    /* quantifier loop */
    for (;;) {
      if (ps->flags & F_X) { while (PEEK == ' ' || PEEK == '\t' || PEEK == '\n') ps->i++; }
      if (!is_quant_start(ps)) break;
      int qpos = ps->i; int q = ps->p[ps->i++]; int mn, mx;
      if (q == '*') { mn = 0; mx = -1; } else if (q == '+') { mn = 1; mx = -1; } else if (q == '?') { mn = 0; mx = 1; }
      else {
        int v1 = 0, has1 = 0, v2 = 0, has2 = 0, comma = 0;
        while (PEEK >= '0' && PEEK <= '9') { v1 = v1 * 10 + (ps->p[ps->i++] - '0'); has1 = 1; }
        if (PEEK == ',') { comma = 1; ps->i++; while (PEEK >= '0' && PEEK <= '9') { v2 = v2 * 10 + (ps->p[ps->i++] - '0'); has2 = 1; } }
        ps->i++; /* } */
        mn = has1 ? v1 : 0; mx = comma ? (has2 ? v2 : -1) : mn;
        if (mx >= 0 && mx < mn) perr(ps, qpos + 1, "min repeat greater than max repeat");
      }
      if (atom->t == RN_BOL || atom->t == RN_EOL || atom->t == RN_WB || atom->t == RN_NWB || atom->t == RN_BOS || atom->t == RN_EOS || (atom->t == RN_REP && 0)) {}
      if (atom->t == RN_REP && !atom->poss && 0) {}
      RNode *r = nn(RN_REP); r->min = mn; r->max = mx; kid_add(r, atom);
      if (PEEK == '?') { r->greedy = 0; ps->i++; } else if (PEEK == '+') { r->poss = 1; ps->i++; }
      atom = r;
      if (is_quant_start(ps)) perr(ps, ps->i, "multiple repeat");
    }
    (void)apos;
    kid_add(seq, atom);
  }
  return seq;
}
static RNode *parse_alt(Pstate *ps, int depth) {
  RNode *first = parse_seq(ps, depth);
  if (PEEK != '|') return first;
  RNode *alt = nn(RN_ALT); kid_add(alt, first);
  while (PEEK == '|') { ps->i++; kid_add(alt, parse_seq(ps, depth)); }
  return alt;
}
static void fix_look(Pstate *ps, RNode *x) {
  for (int k = 0; k < x->nkid; k++) fix_look(ps, x->kid[k]);
  if (x->t == RN_LOOK && x->behind) {
    int lo, hi;
    if (!node_width(x->kid[0], &lo, &hi) || lo != hi) perr(ps, -1, "look-behind requires fixed-width pattern");
    x->width = lo;
  }
}

/* ---------------- matcher ---------------- */
struct RM;
typedef struct RK { int (*f)(struct RM *, struct RK *, int); struct RK *up; RNode *nd; int a, b; } RK;
#ifdef __SANITIZE_ADDRESS__
#define RE_FIRST_BUDGET (24L * 1024 * 1024)
#else
#define RE_FIRST_BUDGET (3L * 1024 * 1024)
#endif
typedef struct RM { long budget; char *base; const int *s; int n; int lo, hi; int *caps; int ng; int depth; int toodeep; int must_adv; int adv_pos; } RM;
static int run(RM *m, RNode *x, int i, RK *k);
static int callk(RM *m, RK *k, int i) { return k->f(m, k, i); }
static int k_final(RM *m, RK *k, int i) { (void)m; k->a = i; return 1; }
static int k_final_adv(RM *m, RK *k, int i) { if (m->must_adv && i == m->adv_pos) return 0; k->a = i; return 1; }
static int set_match(RNode *x, int c) {
  int ascii = (x->fl & F_A) != 0, hit = 0;
  for (int k = 0; k < x->nrg && !hit; k++) {
    RRange r = x->rg[k];
    if (r.lo == -1) hit = in_cat(r.hi, c, ascii);
    else if (c >= r.lo && c <= r.hi) hit = 1;
    else if (x->fl & F_I) { int l = lower_cp(c), u = upper_cp(c); if ((l >= r.lo && l <= r.hi) || (u >= r.lo && u <= r.hi)) hit = 1; }
  }
  return hit != x->neg;
}
static int one_match(RNode *x, RM *m, int i) {   /* single-char node at i */
  if (i >= m->hi) return 0;
  int c = m->s[i];
  switch (x->t) {
  case RN_CHAR: return x->c == c || ((x->fl & F_I) && lower_cp(c) == lower_cp(x->c));
  case RN_ANY: return (x->fl & F_S) || c != '\n';
  case RN_SET: return set_match(x, c);
  }
  return 0;
}
static int is_single(RNode *x) { return x->t == RN_CHAR || x->t == RN_ANY || x->t == RN_SET; }
static int word_at(RM *m, int i, int fl) { return i >= 0 && i < m->n && is_word(m->s[i], (fl & F_A) != 0); }
static int seq_from(RM *m, RNode *x, int idx, int i, RK *k);
static int k_seqn(RM *m, RK *k, int i) { return seq_from(m, k->nd, k->a, i, k->up); }
static int seq_from(RM *m, RNode *x, int idx, int i, RK *k) {
  if (idx >= x->nkid) return callk(m, k, i);
  if (idx == x->nkid - 1) return run(m, x->kid[idx], i, k);
  RK nk = { k_seqn, k, x, idx + 1, 0 };
  return run(m, x->kid[idx], i, &nk);
}
static int k_gend(RM *m, RK *k, int i) {
  int g = k->nd->c; int os = m->caps[2 * g], oe = m->caps[2 * g + 1];
  m->caps[2 * g] = k->a; m->caps[2 * g + 1] = i;
  if (callk(m, k->up, i)) return 1;
  m->caps[2 * g] = os; m->caps[2 * g + 1] = oe; return 0;
}
static int rep_try(RM *m, RNode *x, int i, int count, int last, RK *k);
static int k_rep(RM *m, RK *k, int i) {
  /* k->a = count so far (after this iteration), k->b = start of this iteration */
  if (i == k->b) return callk(m, k->up, i);   /* zero-width iteration: stop looping, continue with the tail (sre semantics) */
  return rep_try(m, k->nd, i, k->a, i, k->up);
}
static int rep_try(RM *m, RNode *x, int i, int count, int last, RK *k) {
  (void)last;
  int canmore = (x->max < 0 || count < x->max);
  if (x->greedy) {
    if (canmore) { RK nk = { k_rep, k, x, count + 1, i }; if (run(m, x->kid[0], i, &nk)) return 1; }
    if (count >= x->min) return callk(m, k, i);
    return 0;
  }
  if (count >= x->min && callk(m, k, i)) return 1;
  if (canmore) { RK nk = { k_rep, k, x, count + 1, i }; return run(m, x->kid[0], i, &nk); }
  return 0;
}
static int bref_match(RM *m, RNode *x, int i, int *end) {
  int s = m->caps[2 * x->c], e = m->caps[2 * x->c + 1];
  if (s < 0) return 0;
  int len = e - s;
  if (i + len > m->hi) return 0;
  for (int q = 0; q < len; q++) { int a = m->s[s + q], b = m->s[i + q]; if (a != b && !((x->fl & F_I) && lower_cp(a) == lower_cp(b))) return 0; }
  *end = i + len; return 1;
}
static int run(RM *m, RNode *x, int i, RK *k) {
  { long d = (long)(m->base - (char *)__builtin_frame_address(0)); if (d < 0) d = -d; if (d > m->budget) { m->toodeep = 1; return 0; } }
  ++m->depth;
  int r = 0;
  switch (x->t) {
  case RN_EMPTY: r = callk(m, k, i); break;
  case RN_CHAR: case RN_ANY: case RN_SET: r = one_match(x, m, i) ? callk(m, k, i + 1) : 0; break;
  case RN_SEQ: r = seq_from(m, x, 0, i, k); break;
  case RN_NC: r = run(m, x->kid[0], i, k); break;
  case RN_ALT: for (int j = 0; j < x->nkid && !r; j++) r = run(m, x->kid[j], i, k); break;
  case RN_GROUP: { RK nk = { k_gend, k, x, i, 0 }; r = run(m, x->kid[0], i, &nk); break; }
  case RN_BOL: r = (i == 0 || ((x->fl & F_M) && m->s[i - 1] == '\n')) ? callk(m, k, i) : 0; break;
  case RN_EOL: r = (i == m->n || ((x->fl & F_M) ? m->s[i] == '\n' : (i == m->n - 1 && m->s[i] == '\n'))) ? callk(m, k, i) : 0; break;
  case RN_BOS: r = (i == 0) ? callk(m, k, i) : 0; break;
  case RN_EOS: r = (i == m->n) ? callk(m, k, i) : 0; break;
  case RN_WB: case RN_NWB: { int b = word_at(m, i - 1, x->fl) != word_at(m, i, x->fl); r = ((x->t == RN_WB) == (b != 0)) ? callk(m, k, i) : 0; break; }
  case RN_BREF: { int e; r = bref_match(m, x, i, &e) ? callk(m, k, e) : 0; break; }
  case RN_COND: { int g = x->c; int set = g <= m->ng && m->caps[2 * g] >= 0; r = run(m, x->kid[set ? 0 : 1], i, k); break; }
  case RN_ATOM: { RK fin = { k_final, NULL, NULL, 0, 0 }; if (run(m, x->kid[0], i, &fin)) r = callk(m, k, fin.a); break; }
  case RN_LOOK: {
    int *save = NULL;
    if (x->neg || 1) { save = xmalloc(sizeof(int) * 2 * (m->ng + 1)); memcpy(save, m->caps, sizeof(int) * 2 * (m->ng + 1)); }
    RK fin = { k_final, NULL, NULL, 0, 0 };
    int ok;
    if (x->behind) { int st = i - x->width; ok = st >= 0 ? run(m, x->kid[0], st, &fin) && fin.a == i : 0;
      if (st >= 0 && !ok) { /* alternation of equal widths: fin may end elsewhere only if widths differ; retry impossible */ } }
    else ok = run(m, x->kid[0], i, &fin);
    if (x->neg) { memcpy(m->caps, save, sizeof(int) * 2 * (m->ng + 1)); r = ok ? 0 : callk(m, k, i); }
    else { if (ok) { r = callk(m, k, i); if (!r) memcpy(m->caps, save, sizeof(int) * 2 * (m->ng + 1)); } }
    free(save); break;
  }
  case RN_REP: {
    RNode *c = x->kid[0];
    if (is_single(c)) {
      int cnt = 0; int lim = x->max < 0 ? 1 << 30 : x->max;
      if (x->greedy || x->poss) {
        while (cnt < lim && one_match(c, m, i + cnt)) cnt++;
        if (cnt < x->min) { r = 0; break; }
        if (x->poss) { r = callk(m, k, i + cnt); break; }
        for (; cnt >= x->min; cnt--) if (callk(m, k, i + cnt)) { r = 1; break; }
      } else {
        while (cnt < x->min) { if (!one_match(c, m, i + cnt)) { cnt = -1; break; } cnt++; }
        if (cnt < 0) { r = 0; break; }
        for (;;) {
          if (callk(m, k, i + cnt)) { r = 1; break; }
          if (cnt >= lim || !one_match(c, m, i + cnt)) break;
          cnt++;
        }
      }
      break;
    }
    if (x->poss) {
      /* possessive: atomically match the greedy repeat */
      RNode tmp = *x; tmp.poss = 0; tmp.greedy = 1;
      RK fin = { k_final, NULL, NULL, 0, 0 };
      if (run(m, &tmp, i, &fin)) r = callk(m, k, fin.a);
      break;
    }
    r = rep_try(m, x, i, 0, i, k); break;
  }
  }
  m->depth--;
  return r;
}
static int *decode(Str *s, int *outn) {
  int *p = xmalloc(sizeof(int) * (s->len + 1)); int n = 0;
  for (int i = 0; i < s->len;) {
    unsigned char c = (unsigned char)s->s[i];
    if (c < 0x80) { p[n++] = c; i++; }
    else if (c < 0xE0 && i + 1 < s->len) { p[n++] = ((c & 0x1F) << 6) | (s->s[i + 1] & 0x3F); i += 2; }
    else if (c < 0xF0 && i + 2 < s->len) { p[n++] = ((c & 0x0F) << 12) | ((s->s[i + 1] & 0x3F) << 6) | (s->s[i + 2] & 0x3F); i += 3; }
    else if (i + 3 < s->len) { p[n++] = ((c & 0x07) << 18) | ((s->s[i + 1] & 0x3F) << 12) | ((s->s[i + 2] & 0x3F) << 6) | (s->s[i + 3] & 0x3F); i += 4; }
    else { p[n++] = c; i++; }
  }
  *outn = n; return p;
}
static int try_at(Prog *pg, RM *m, int st, int fullend, int adv) {
  for (int g = 0; g <= pg->ngroups; g++) { m->caps[2 * g] = -1; m->caps[2 * g + 1] = -1; }
  m->depth = 0; m->must_adv = adv; m->adv_pos = st;
  RK fin = { k_final_adv, NULL, NULL, 0, 0 };
  if (fullend) {
    /* fullmatch: require end == hi; wrap using group-0 style check via a final continuation */
    RK f2 = { k_final, NULL, NULL, 0, 0 };
    (void)f2;
  }
  if (!run(m, pg->root, st, &fin)) return 0;
  m->caps[0] = st; m->caps[1] = fin.a; return 1;
}
static int k_full(RM *m, RK *k, int i) { if (i != m->hi) return 0; k->a = i; return 1; }
static int try_full(Prog *pg, RM *m, int st) {
  for (int g = 0; g <= pg->ngroups; g++) { m->caps[2 * g] = -1; m->caps[2 * g + 1] = -1; }
  m->depth = 0; m->must_adv = 0;
  RK fin = { k_full, NULL, NULL, 0, 0 };
  if (!run(m, pg->root, st, &fin)) return 0;
  m->caps[0] = st; m->caps[1] = fin.a; return 1;
}
static Value caps_list(RM *m, int ng) {
  Value l = V_list_new();
  for (int g = 0; g <= ng; g++) { Value a = V_int(m->caps[2 * g]), b = V_int(m->caps[2 * g + 1]); list_append_own(((List *)l.o), a); list_append_own(((List *)l.o), b); }
  return l;
}
static Prog *get_prog(Value v) { if (v.t != T_INT || v.i < 0 || v.i >= nprogs) throw_error("ValueError", "bad regex handle"); return progs[v.i]; }
static void setup(RM *m, Prog *pg, const int *s, int n, int pos, int endpos) {
  m->s = s; m->n = n; m->lo = pos; m->hi = endpos; m->ng = pg->ngroups; m->caps = xmalloc(sizeof(int) * 2 * (pg->ngroups + 1)); m->toodeep = 0; m->depth = 0; m->budget = RE_FIRST_BUDGET; m->base = (char *)__builtin_frame_address(0);
}
static Value re_compile(ARGS) {
  UNUSED; chk("compile", n, 2, 2);
  if (a[0].t != T_STR) throw_error("TypeError", "first argument must be string");
  int pn; int *pat = decode((Str *)a[0].o, &pn);
  Pstate ps; memset(&ps, 0, sizeof ps); ps.p = pat; ps.n = pn; ps.flags = (int)a[1].i;
  RNode *root = parse_alt(&ps, 0);
  if (ps.i < ps.n) { perr(&ps, ps.i, "unbalanced parenthesis"); }
  fix_look(&ps, root);
  /* check backrefs to groups still open / conds referencing undefined groups are left to runtime */
  Prog *pg = xmalloc(sizeof(Prog)); pg->root = root; pg->ngroups = ps.ngroups; pg->gname = ps.names; pg->gidx = ps.nidx; pg->nnames = ps.nnames; pg->flags = ps.flags;
  free(pat);
  if (nprogs == capprogs) { capprogs = capprogs ? capprogs * 2 : 64; progs = xrealloc(progs, sizeof(Prog *) * capprogs); }
  progs[nprogs] = pg;
  Value names = V_list_new();
  for (int k = 0; k < pg->nnames; k++) { Value t[2] = { V_str(pg->gname[k]), V_int(pg->gidx[k]) }; Value tv = V_tuple(t, 2); decref(t[0]); list_append_own((List *)names.o, tv); }
  Value t[4] = { V_int(nprogs), V_int(pg->ngroups), names, V_int(pg->flags) };
  nprogs++;
  Value r = V_tuple(t, 4); decref(names); return r;
}
static void clamp(int n, int *pos, int *endpos) { if (*pos < 0) *pos = 0; if (*endpos > n) *endpos = n; if (*endpos < *pos) *endpos = *pos; }
typedef struct Job { Prog *pg; RM *m; int mode, pos, endpos; int found; Value out; } Job;
static void job_exec(Job *j) {
  RM *m = j->m; Prog *pg = j->pg; j->found = 0;
  if (j->mode == 2) j->found = try_full(pg, m, j->pos);
  else if (j->mode == 1) j->found = try_at(pg, m, j->pos, 0, 0);
  else for (int st = j->pos; st <= j->endpos; st++) { if (try_at(pg, m, st, 0, 0)) { j->found = 1; break; } if (m->toodeep) break; }
}
static void job_all(Job *j) {
  RM *m = j->m; Prog *pg = j->pg;
  int st = j->pos, adv = 0;
  while (st <= j->endpos) {
    int found = 0, at = st;
    for (; at <= j->endpos; at++) { if (try_at(pg, m, at, 0, at == st ? adv : 0)) { found = 1; break; } if (m->toodeep) break; }
    if (!found) break;
    Value cl = caps_list(m, pg->ngroups); list_append_own((List *)j->out.o, cl);
    int e = m->caps[1]; adv = (e == m->caps[0]); st = e;
  }
}
static void *job_thread(void *arg) {
  Job *j = (Job *)arg;
  j->m->budget = 480L * 1024 * 1024; j->m->base = (char *)__builtin_frame_address(0); j->m->toodeep = 0;
  if (j->mode >= 10) job_all(j); else job_exec(j);
  return NULL;
}
/* run on the current stack first; if the pattern needs deep recursion, retry on a huge lazily-committed stack */
static void run_job(Job *j) {
  int all = j->mode >= 10;
  if (all) job_all(j); else job_exec(j);
  if (!j->m->toodeep) return;
  if (all) { decref(j->out); j->out = V_list_new(); }
  pthread_attr_t at; pthread_t th;
  pthread_attr_init(&at); pthread_attr_setstacksize(&at, (size_t)512 << 20);
  if (pthread_create(&th, &at, job_thread, j) == 0) pthread_join(th, NULL);
  pthread_attr_destroy(&at);
}
static Value re_exec(ARGS) {
  UNUSED; chk("exec", n, 5, 5);
  Prog *pg = get_prog(a[0]);
  if (a[1].t != T_STR) throw_error("TypeError", "expected string or bytes-like object");
  int sn; int *s = decode((Str *)a[1].o, &sn);
  int pos = (int)a[2].i, endpos = (int)a[3].i, mode = (int)a[4].i; clamp(sn, &pos, &endpos);
  RM m; setup(&m, pg, s, sn, pos, endpos);
  Job j = { pg, &m, mode, pos, endpos, 0, V_none() };
  run_job(&j);
  Value r = V_none(); int deep = m.toodeep;
  if (j.found) r = caps_list(&m, pg->ngroups);
  free(m.caps); free(s);
  if (deep && !j.found) throw_error("RecursionError", "maximum recursion limit exceeded in regular expression");
  return r;
}
static Value re_execall(ARGS) {
  UNUSED; chk("execall", n, 4, 4);
  Prog *pg = get_prog(a[0]);
  if (a[1].t != T_STR) throw_error("TypeError", "expected string or bytes-like object");
  int sn; int *s = decode((Str *)a[1].o, &sn);
  int pos = (int)a[2].i, endpos = (int)a[3].i; clamp(sn, &pos, &endpos);
  RM m; setup(&m, pg, s, sn, pos, endpos);
  Job j = { pg, &m, 10, pos, endpos, 0, V_list_new() };
  run_job(&j);
  int deep = m.toodeep; free(m.caps); free(s);
  if (deep) { decref(j.out); throw_error("RecursionError", "maximum recursion limit exceeded in regular expression"); }
  return j.out;
}
static void regf(Module *m, const char *name, BuiltinFn fn) { Value b = new_builtin(name, fn); dict_set_cstr(m->attrs, name, b); decref(b); }
Value re_module(void) {
  Module *m = xmalloc(sizeof(Module));
  m->h.rc = 1; m->h.type = T_MODULE; m->name = INTERN("_re"); oinc(m->name); m->attrs = dict_new();
  regf(m, "compile", re_compile); regf(m, "exec", re_exec); regf(m, "execall", re_execall);
  return V_obj(m, T_MODULE);
}
