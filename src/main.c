#include <signal.h>
/* main.c - command line driver: run files, -c code, stdin, and the REPL */
#include <errno.h>
#include <pthread.h>
#include <unistd.h>
#include <sys/stat.h>
#include "cpy.h"
/* -Wclobbered is a false positive for every setjmp in this file (audited): each local read after a longjmp is either
 * volatile or was assigned before the setjmp and never changed afterwards (C11 7.13.2.1). */
#pragma GCC diagnostic ignored "-Wclobbered"

static int g_argc;
static char **g_argvp;
static int g_exit_code;

#define B  "\033[1m"
#define D  "\033[2m"
#define R  "\033[0m"
#define CY "\033[36m"
#define GR "\033[32m"
#define YE "\033[33m"
#define MG "\033[35m"
#define RD "\033[1;31m"

#if defined(__ANDROID__)
#define CPY_OS "android"
#elif defined(__APPLE__)
#define CPY_OS "macos"
#elif defined(__linux__)
#define CPY_OS "linux"
#else
#define CPY_OS "unix"
#endif
#if defined(__aarch64__)
#define CPY_ARCH "arm64"
#elif defined(__x86_64__)
#define CPY_ARCH "x86_64"
#else
#define CPY_ARCH "unknown-arch"
#endif

static void print_info(void) {
  int c = cpy_color(1);
  printf("%scpy %s%s  (%s %s)\n", c ? B : "", CPY_VERSION, c ? R : "", CPY_OS, CPY_ARCH);
  #ifdef __clang__
  printf("  compiler : clang %s\n", __clang_version__);
#else
  printf("  compiler : gcc %s\n", __VERSION__);
#endif
#ifdef CPY_HAVE_OPENSSL
  puts("  openssl  : yes (TLS, hashlib, hmac, pbkdf2)");
#else
  puts("  openssl  : no  (https/hashlib disabled)");
#endif
#ifdef CPY_HAVE_ZLIB
  puts("  zlib     : yes (zlib, gzip, zipfile, tarfile.gz)");
#else
  puts("  zlib     : no");
#endif
#ifdef CPY_HAVE_UCONTEXT
  puts("  generators: ucontext coroutines");
#else
  puts("  generators: sigaltstack/setjmp coroutines");
#endif
  printf("  vm       : %s\n", g_vm_enabled ? "bytecode (default)" : "tree-walker only");
  puts("  license  : MIT   source: https://github.com/MoonLite-Br/Cpy");
}

static void usage(void) {
  int c = cpy_color(1);
  const char *b = c ? B : "", *d = c ? D : "", *r = c ? R : "", *cy = c ? CY : "", *gr = c ? GR : "", *ye = c ? YE : "";
  printf("%s%scpy%s %s%s%s  %s- a small, fast, Python-inspired language (.cpi)%s\n\n", b, cy, r, ye, CPY_VERSION, r, d, r);
  printf("%sUSAGE%s\n", b, r);
  printf("  %scpy%s [options] %sscript.cpi%s [args...]    run a script\n", gr, r, cy, r);
  printf("  %scpy%s -c %s\"code\"%s [args...]            run code from the command line\n", gr, r, cy, r);
  printf("  %scpy%s -m %smodule%s [args...]              run a module's main()   (e.g. cpy -m cpm.cli help)\n", gr, r, cy, r);
  printf("  %scpy%s                                   start the REPL (or read a program from a pipe)\n\n", gr, r);
  printf("%sOPTIONS%s\n", b, r);
  printf("  %s-c%s CODE          run CODE and exit (extra args go to sys.argv)\n", cy, r);
  printf("  %s-m%s MODULE        import MODULE and call its main()\n", cy, r);
  printf("  %s-i%s               start the REPL even if stdin is not a terminal\n", cy, r);
  printf("  %s--no-vm%s          tree-walking interpreter only (same as CPY_NOVM=1)\n", cy, r);
  printf("  %s--color%s[=WHEN]   colour output: always | never | auto (default)\n", cy, r);
  printf("  %s--no-color%s       same as --color=never (NO_COLOR is honoured too)\n", cy, r);
  printf("  %s-v%s, %s-V%s, %s--version%s   print the version     %s-vv%s, %s--info%s  build details\n", cy, r, cy, r, cy, r, cy, r, cy, r);
  printf("  %s-h%s, %s--help%s       show this help\n\n", cy, r, cy, r);
  printf("%sEXAMPLES%s\n", b, r);
  printf("  %scpy hello.cpi%s                      run a file\n", d, r);
  printf("  %scpy -c \"print(2**100)\"%s            big integers just work\n", d, r);
  printf("  %scpm new mylib --template lib%s       scaffold a package   (cpm help for more)\n", d, r);
  printf("  %saotc fib.cpi -o fib && ./fib%s       compile a numeric script to native code\n\n", d, r);
  printf("%sENVIRONMENT%s\n", b, r);
  printf("  %sCPY_PATH%s=dir:dir   extra module search dirs     %sCPI_HOME%s  package cache/global dir (~/.cpi)\n", cy, r, cy, r);
  printf("  %sNO_COLOR%s / %sFORCE_COLOR%s   colour control          %sCPY_GC_STRESS%s=N   stress the cycle collector\n\n", cy, r, cy, r, cy, r);
  printf("%sMore:%s docs/ in the source tree  %s|%s  https://github.com/MoonLite-Br/Cpy\n", b, r, d, r);
}

static int run_guarded(const char *src, const char *file) {
  set_error_source(file, src);
  Handler h; h.prev = NULL; h.frame = NULL; h.depth = 0; h.exc = V_none();
  g_handler = &h;
  if (setjmp(h.jb) == 0) {
    run_module_source(src, file, g_globals);
    g_handler = NULL;
    return 0;
  }
  g_handler = NULL; g_frame = NULL; g_depth = 0;
  report_uncaught(h.exc);
  return 1;
}

/* ------------------------------------------------------------- REPL */
static int bracket_depth(const char *s) {
  int d = 0; char q = 0;
  for (; *s; s++) {
    if (q) { if (*s == '\\' && s[1]) s++; else if (*s == q) q = 0; continue; }
    if (*s == '#') { while (*s && *s != '\n') s++; if (!*s) break; continue; }
    if (*s == '"' || *s == '\'') q = *s;
    else if (*s == '(' || *s == '[' || *s == '{') d++;
    else if (*s == ')' || *s == ']' || *s == '}') d--;
  }
  return d;
}
static int ends_with_colon(const char *s) {
  int n = (int)strlen(s);
  while (n > 0 && isspace((unsigned char)s[n - 1])) n--;
  return n > 0 && s[n - 1] == ':';
}
static int is_blank(const char *s) { while (*s) { if (!isspace((unsigned char)*s)) return 0; s++; } return 1; }

static void repl_exec(const char *src) {
  set_error_source("<stdin>", src);
  Handler h; h.prev = NULL; h.frame = NULL; h.depth = 0; h.exc = V_none();
  g_handler = &h;
  if (setjmp(h.jb) == 0) {
    int n; Node **prog = parse_program(src, "<stdin>", &n);
    Frame fr; fr.prev = NULL; fr.fn = NULL; fr.env = g_globals; fr.file = "<stdin>"; fr.name = "<module>"; fr.line = 0; fr.exc = V_none();
    g_frame = &fr;
    for (int i = 0; i < n; i++) {
      g_line = prog[i]->line;
      if (prog[i]->k == N_EXPR) {
        Value v = eval(prog[i]->a, g_globals);
        if (v.t != T_NONE) { Str *r = val_repr(v); printf("%s\n", r->s); odec(r); }
        decref(v);
      } else exec_block(&prog[i], 1, g_globals);
    }
    g_frame = NULL; g_handler = NULL;
    return;
  }
  g_handler = NULL; g_frame = NULL; g_depth = 0;
  report_uncaught(h.exc);
}

static int repl(void) {
  int c = cpy_color(1);
  printf("%s%scpy%s %s%s%s  %s(%s %s)%s\n", c ? B : "", c ? CY : "", c ? R : "", c ? YE : "", CPY_VERSION, c ? R : "", c ? D : "", CPY_OS, CPY_ARCH, c ? R : "");
  printf("%sType an expression to evaluate it. Ctrl-D or exit() quits, cpy --help for options.%s\n", c ? D : "", c ? R : "");
  char *line = NULL; size_t cap = 0;
  for (;;) {
    fputs(c ? GR B ">>> " R : ">>> ", stdout); fflush(stdout);
    if (getline(&line, &cap, stdin) < 0) { putchar('\n'); break; }
    Buf b; buf_init(&b); buf_adds(&b, line);
    if (is_blank(line)) { free(b.p); continue; }
    { char *t = line; while (isspace((unsigned char)*t)) t++;
      size_t tl = strlen(t); while (tl && isspace((unsigned char)t[tl - 1])) tl--;
      if ((tl == 4 && !strncmp(t, "exit", 4)) || (tl == 4 && !strncmp(t, "quit", 4))) { free(b.p); break; } }
    int block = ends_with_colon(line);
    int depth = bracket_depth(b.p);
    while (block || depth > 0) {
      fputs(c ? D "... " R : "... ", stdout); fflush(stdout);
      if (getline(&line, &cap, stdin) < 0) break;
      if (block && is_blank(line)) break;
      buf_adds(&b, line);
      depth = bracket_depth(b.p);
    }
    buf_adds(&b, "\n");
    repl_exec(b.p);
    free(b.p);
  }
  free(line);
  return 0;
}

/* ------------------------------------------------------------- main */
static void set_script_dir(const char *path) {
  const char *slash = strrchr(path, '/');
  if (!slash) { strcpy(g_script_dir, "."); return; }
  size_t n = (size_t)(slash - path);
  if (n == 0) n = 1;
  if (n >= 1024) n = 1023;
  memcpy(g_script_dir, path, n); g_script_dir[n] = 0;
}

static void *real_main(void *unused) {
  (void)unused;
  int argc = g_argc; char **argv = g_argvp;
#ifndef __SANITIZE_ADDRESS__  /* ASan owns SIGSEGV and the alt stack */
  { static char altstk[65536]; stack_t ss; ss.ss_sp = altstk; ss.ss_size = sizeof altstk; ss.ss_flags = 0; sigaltstack(&ss, NULL);
    struct sigaction sa; memset(&sa, 0, sizeof sa); sa.sa_handler = crash_report; sa.sa_flags = SA_ONSTACK | SA_NODEFER; sigemptyset(&sa.sa_mask);
    sigaction(SIGSEGV, &sa, NULL); sigaction(SIGBUS, &sa, NULL); }
#endif
  { const char *nv = getenv("CPY_NOVM"); if (nv && *nv && strcmp(nv, "0")) g_vm_enabled = 0; }
  const char *code = NULL, *script = NULL, *modname = NULL; int i = 1, force_repl = 0;
  /* Multi-call: a single prebuilt binary can be installed/linked as `cpm`
   * (like busybox). Behaves as `cpy -m cpm.cli ...` so Termux users who only
   * download cpy-termux-arm64.bin still get a real `cpm` command via:
   *   ln -sf cpy $PREFIX/bin/cpm
   */
  {
    const char *prog = (argv[0] && argv[0][0]) ? argv[0] : "cpy";
    const char *base = strrchr(prog, '/');
    base = base ? base + 1 : prog;
    if (!strcmp(base, "cpm")) {
      static char mcode[128];
      snprintf(mcode, sizeof mcode,
               "import cpm.cli as __m\n"
               "if hasattr(__m, 'main'):\n"
               "    __m.main()\n");
      code = mcode;
      modname = "cpm";
      i = 1; /* argv[1..] become sys.argv[1:] */
      goto after_cli_opts;
    }
  }
  for (; i < argc; i++) {
    if (!strcmp(argv[i], "--no-color")) { g_color_mode = 2; continue; }
    if (!strcmp(argv[i], "--color") || !strcmp(argv[i], "--color=always")) { g_color_mode = 1; continue; }
    if (!strcmp(argv[i], "--color=never")) { g_color_mode = 2; continue; }
    if (!strcmp(argv[i], "--color=auto")) { g_color_mode = 0; continue; }
    if (!strcmp(argv[i], "-h") || !strcmp(argv[i], "--help")) { usage(); return NULL; }
    if (!strcmp(argv[i], "-v") || !strcmp(argv[i], "-V") || !strcmp(argv[i], "--version")) { puts("cpy " CPY_VERSION); return NULL; }
    if (!strcmp(argv[i], "-vv") || !strcmp(argv[i], "--info")) { print_info(); return NULL; }
    if (!strcmp(argv[i], "-i")) { force_repl = 1; continue; }
    if (!strcmp(argv[i], "--no-vm")) { g_vm_enabled = 0; continue; }
    if (!strcmp(argv[i], "-m")) {
      if (i + 1 >= argc) { fprintf(stderr, "%scpy: error:%s -m needs a module name\n", cpy_color(2) ? RD : "", cpy_color(2) ? R : ""); g_exit_code = 2; return NULL; }
      static char mcode[512]; snprintf(mcode, sizeof mcode, "import %s as __m\nif hasattr(__m, 'main'):\n    __m.main()\n", argv[i + 1]);
      code = mcode; modname = argv[i + 1]; i += 2; break;
    }
    if (!strcmp(argv[i], "-c")) {
      if (i + 1 >= argc) { fprintf(stderr, "%scpy: error:%s -c needs an argument\n", cpy_color(2) ? RD : "", cpy_color(2) ? R : ""); g_exit_code = 2; return NULL; }
      code = argv[++i]; i++; break;
    }
    if (argv[i][0] == '-' && argv[i][1]) {
      int c = cpy_color(2);
      fprintf(stderr, "%scpy: error:%s unknown option %s\n  try %scpy --help%s\n", c ? RD : "", c ? R : "", argv[i], c ? B : "", c ? R : "");
      g_exit_code = 2; return NULL;
    }
    script = argv[i]; break;
  }
after_cli_opts:
  if (code) {
    int rest = argc - i; if (rest < 0) rest = 0;
    char **av = malloc(sizeof(char *) * (rest + 1)); av[0] = modname ? (char *)modname : "-c";
    for (int k = 0; k < rest; k++) av[k + 1] = argv[i + k];
    set_sys_argv(rest + 1, av);
  }
  else if (script) set_sys_argv(argc - i, argv + i);
  else { char *av[1] = {""}; set_sys_argv(1, av); }
  interp_init();
  oom_init();
  interp_setup_path(".");
  if (code) { g_exit_code = run_guarded(code, "<string>"); }
  else if (script) {
    int64_t len; struct stat stt; int serr = 0;
    if (stat(script, &stt) != 0) serr = errno; else if (S_ISDIR(stt.st_mode)) serr = EISDIR;
    char *src = serr ? NULL : read_file(script, &len);
    if (!src) {
      int c = cpy_color(2);
      fprintf(stderr, "%scpy: error:%s cannot open '%s': %s\n", c ? RD : "", c ? R : "", script, serr ? strerror(serr) : "read failed");
      g_exit_code = 2; return NULL;
    }
    { size_t sl = strlen(script);
      if ((sl > 3 && !strcmp(script + sl - 3, ".py")) || (sl > 4 && !strcmp(script + sl - 4, ".cpy"))) {
        int c = cpy_color(2);
        fprintf(stderr, "%scpy: warning:%s '%s' is not a .cpi file - cpy is its own language, not Python; rename it to .cpi\n", c ? YE : "", c ? R : "", script);
      } }
    set_script_dir(script);
    interp_setup_path(g_script_dir);
    { Value fv = V_str(script); dict_set_cstr(g_globals->vars, "__file__", fv); decref(fv); }
    g_exit_code = run_guarded(src, xstrdup(script));
  } else if (force_repl || isatty(0)) g_exit_code = repl();
  else {
    Buf b; buf_init(&b); buf_add(&b, "", 0); char tmp[4096]; size_t k;
    while ((k = fread(tmp, 1, sizeof tmp, stdin)) > 0) buf_add(&b, tmp, (int)k);
    g_exit_code = run_guarded(b.p, "<stdin>");
  }
  fflush(stdout);
  return NULL;
}

int main(int argc, char **argv) {
  g_argc = argc; g_argvp = argv;
  size_t sizes[] = {(size_t)512 << 20, (size_t)128 << 20, (size_t)32 << 20, 0};
  for (int i = 0; sizes[i]; i++) {
    pthread_attr_t at; pthread_t th;
    pthread_attr_init(&at);
    if (pthread_attr_setstacksize(&at, sizes[i]) != 0) continue;
    if (pthread_create(&th, &at, real_main, NULL) == 0) { pthread_join(th, NULL); return g_exit_code; }
  }
  real_main(NULL);
  return g_exit_code;
}
