#define _GNU_SOURCE
/* osx.c - `_osx`: POSIX primitives for lib/os.cpy, subprocess.cpy, shutil.cpy, tempfile.cpy.
 * Binary data crosses as "latin-1 strs" (one code point per byte), like _native. */
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <unistd.h>
#include <dirent.h>
#include <limits.h>
#include <utime.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <sys/types.h>
#include <sys/utsname.h>
#include <sys/time.h>
#include "cpy.h"

#define ARGS Value *a, int n, Kw *kw
#define UNUSED (void)a; (void)n; (void)kw
extern char **environ;

static const char *S(Value v, const char *what) {
  if (v.t != T_STR) throw_error("TypeError", "%s: expected str, not %s", what, type_name(v));
  return ((Str *)v.o)->s;
}
static unsigned char *l1_raw(Value v, int *len) {
  Str *s = (Str *)v.o; unsigned char *raw = xmalloc(s->len + 1); int m = 0;
  for (int i = 0; i < s->len;) {
    unsigned char c = (unsigned char)s->s[i];
    if (c < 0x80) { raw[m++] = c; i++; }
    else if ((c & 0xE0) == 0xC0 && i + 1 < s->len) { raw[m++] = (unsigned char)(((c & 0x1F) << 6) | (s->s[i + 1] & 0x3F)); i += 2; }
    else { raw[m++] = c; i++; }
  }
  *len = m; return raw;
}
static Value raw_l1(const unsigned char *p, int len) {
  Buf b; buf_init(&b);
  for (int i = 0; i < len; i++) utf8_put(&b, p[i]);
  if (!b.p) buf_add(&b, "", 0);
  Value r = V_strn(b.p, b.len); free(b.p); return r;
}
#define ERR(path) do { int e_ = errno; throw_errno(e_, (path), NULL); } while (0)

static Value pack_stat(struct stat *st) {
  Value t[10] = { V_int(st->st_mode), V_int((int64_t)st->st_ino), V_int((int64_t)st->st_dev), V_int((int64_t)st->st_nlink), V_int(st->st_uid), V_int(st->st_gid),
                  V_int((int64_t)st->st_size), V_float((double)st->st_atime), V_float((double)st->st_mtime), V_float((double)st->st_ctime) };
  return V_tuple(t, 10);
}
static Value x_stat(ARGS) {
  UNUSED; chk("stat", n, 1, 2); const char *p = S(a[0], "stat"); struct stat st;
  int follow = n < 2 || val_truthy(a[1]);
  if ((follow ? stat(p, &st) : lstat(p, &st)) != 0) ERR(p);
  return pack_stat(&st);
}
static Value x_chmod(ARGS) { UNUSED; chk("chmod", n, 2, 2); const char *p = S(a[0], "chmod"); if (chmod(p, (mode_t)a[1].i) != 0) ERR(p); return V_none(); }
static Value x_symlink(ARGS) { UNUSED; chk("symlink", n, 2, 2); const char *d = S(a[1], "symlink"); if (symlink(S(a[0], "symlink"), d) != 0) ERR(d); return V_none(); }
static Value x_link(ARGS) { UNUSED; chk("link", n, 2, 2); const char *d = S(a[1], "link"); if (link(S(a[0], "link"), d) != 0) ERR(d); return V_none(); }
static Value x_readlink(ARGS) { UNUSED; chk("readlink", n, 1, 1); const char *p = S(a[0], "readlink"); char buf[PATH_MAX + 1]; ssize_t k = readlink(p, buf, PATH_MAX); if (k < 0) ERR(p); return V_strn(buf, (int)k); }
static Value x_realpath(ARGS) { UNUSED; chk("realpath", n, 1, 1); const char *p = S(a[0], "realpath"); char buf[PATH_MAX + 1]; if (!realpath(p, buf)) return inc(a[0]); return V_str(buf); }
static Value x_utime(ARGS) {
  UNUSED; chk("utime", n, 3, 3); const char *p = S(a[0], "utime");
  struct utimbuf ub; ub.actime = (time_t)(a[1].t == T_FLOAT ? a[1].d : (double)a[1].i); ub.modtime = (time_t)(a[2].t == T_FLOAT ? a[2].d : (double)a[2].i);
  if (utime(p, &ub) != 0) ERR(p); return V_none();
}
static Value x_access(ARGS) { UNUSED; chk("access", n, 2, 2); return V_bool(access(S(a[0], "access"), (int)a[1].i) == 0); }
static Value x_listdir_t(ARGS) {
  UNUSED; chk("listdir_t", n, 1, 1); const char *p = S(a[0], "scandir");
  DIR *d = opendir(p); if (!d) ERR(p);
  Value out = V_list_new(); struct dirent *e;
  while ((e = readdir(d))) {
    if (!strcmp(e->d_name, ".") || !strcmp(e->d_name, "..")) continue;
    char t = 'o';
#ifdef DT_DIR
    if (e->d_type == DT_DIR) t = 'd'; else if (e->d_type == DT_REG) t = 'f'; else if (e->d_type == DT_LNK) t = 'l';
    else if (e->d_type == DT_UNKNOWN) { char fp[PATH_MAX * 2]; struct stat st; snprintf(fp, sizeof fp, "%s/%s", p, e->d_name); if (lstat(fp, &st) == 0) t = S_ISDIR(st.st_mode) ? 'd' : S_ISREG(st.st_mode) ? 'f' : S_ISLNK(st.st_mode) ? 'l' : 'o'; }
#endif
    Value tv[2] = { V_str(e->d_name), V_strn(&t, 1) }; Value tup = V_tuple(tv, 2); decref(tv[0]); decref(tv[1]);
    list_append_own((List *)out.o, tup);
  }
  closedir(d); return out;
}
static Value x_uname(ARGS) {
  UNUSED; struct utsname u; if (uname(&u) != 0) ERR("uname");
  Value t[5] = { V_str(u.sysname), V_str(u.nodename), V_str(u.release), V_str(u.version), V_str(u.machine) };
  Value r = V_tuple(t, 5); for (int i = 0; i < 5; i++) decref(t[i]); return r;
}
static Value x_gethostname(ARGS) { UNUSED; char b[256]; if (gethostname(b, sizeof b) != 0) strcpy(b, "localhost"); b[255] = 0; return V_str(b); }
static Value x_getuid(ARGS) { UNUSED; return V_int(getuid()); }
static Value x_getppid(ARGS) { UNUSED; return V_int(getppid()); }
static Value x_umask(ARGS) { UNUSED; mode_t old = umask((mode_t)a[0].i); return V_int(old); }
static Value x_kill(ARGS) { UNUSED; chk("kill", n, 2, 2); if (kill((pid_t)a[0].i, (int)a[1].i) != 0) ERR("kill"); return V_none(); }
static Value x_putenv(ARGS) { UNUSED; chk("putenv", n, 2, 2); setenv(S(a[0], "putenv"), S(a[1], "putenv"), 1); return V_none(); }
static Value x_unsetenv(ARGS) { UNUSED; chk("unsetenv", n, 1, 1); unsetenv(S(a[0], "unsetenv")); return V_none(); }
static Value x_environ(ARGS) {
  UNUSED; Dict *d = dict_new(); Value dv = V_obj(d, T_DICT);
  for (char **e = environ; e && *e; e++) { char *eq = strchr(*e, '='); if (!eq) continue; Value k = V_strn(*e, (int)(eq - *e)), v = V_str(eq + 1); dict_set(d, k, v); decref(k); decref(v); }
  return dv;
}
static Value x_copyfile(ARGS) {
  UNUSED; chk("copyfile", n, 2, 2); const char *s = S(a[0], "copyfile"), *d = S(a[1], "copyfile");
  int in = open(s, O_RDONLY); if (in < 0) ERR(s);
  struct stat st; fstat(in, &st);
  if (S_ISDIR(st.st_mode)) { close(in); errno = EISDIR; ERR(s); }
  int out = open(d, O_WRONLY | O_CREAT | O_TRUNC, 0666); if (out < 0) { int e = errno; close(in); errno = e; ERR(d); }
  char buf[65536]; ssize_t k;
  while ((k = read(in, buf, sizeof buf)) > 0) { ssize_t off = 0; while (off < k) { ssize_t w = write(out, buf + off, k - off); if (w < 0) { int e = errno; close(in); close(out); errno = e; ERR(d); } off += w; } }
  close(in); close(out); return V_int((int64_t)st.st_size);
}
static Value x_mkdtemp(ARGS) {
  UNUSED; chk("mkdtemp", n, 1, 1); char *t = xstrdup(S(a[0], "mkdtemp"));
  if (!mkdtemp(t)) { int e = errno; throw_errno(e, t, NULL); }
  Value r = V_str(t); free(t); return r;
}
static Value x_mkstemp(ARGS) {
  UNUSED; chk("mkstemp", n, 1, 1); char *t = xstrdup(S(a[0], "mkstemp"));
  int fd = mkstemp(t); if (fd < 0) { int e = errno; throw_errno(e, t, NULL); }
  close(fd); Value r = V_str(t); free(t); return r;
}
static Value x_sleep_ms(ARGS) { UNUSED; usleep((useconds_t)(a[0].i * 1000)); return V_none(); }

/* spawn(argv, env|None, cwd|None, input_l1|None, mode, timeout_s|None) -> (rc, out_l1, err_l1)
 * mode bit0: capture stdout, bit1: capture stderr, bit2: stderr -> stdout, bit3: stdin from /dev/null */
static Value x_spawn(ARGS) {
  UNUSED; chk("spawn", n, 5, 6);
  if (a[0].t != T_LIST) throw_error("TypeError", "argv must be a list");
  List *al = (List *)a[0].o; int argc = al->len;
  if (!argc) throw_error("ValueError", "empty argv");
  char **argv = xmalloc(sizeof(char *) * (argc + 1));
  for (int i = 0; i < argc; i++) argv[i] = (char *)S(al->items[i], "argv");
  argv[argc] = NULL;
  char **envp = NULL;
  if (a[1].t == T_LIST) { List *el = (List *)a[1].o; envp = xmalloc(sizeof(char *) * (el->len + 1)); for (int i = 0; i < el->len; i++) envp[i] = (char *)S(el->items[i], "env"); envp[el->len] = NULL; }
  const char *cwd = a[2].t == T_STR ? ((Str *)a[2].o)->s : NULL;
  unsigned char *inp = NULL; int inlen = 0;
  if (a[3].t == T_STR) inp = l1_raw(a[3], &inlen);
  int mode = (int)a[4].i;
  double timeout = (n >= 6 && a[5].t != T_NONE) ? (a[5].t == T_FLOAT ? a[5].d : (double)a[5].i) : -1;
  int pin[2] = {-1, -1}, pout[2] = {-1, -1}, perr[2] = {-1, -1}, pex[2];
  if (inp && pipe(pin) != 0) ERR("pipe");
  if ((mode & 1) && pipe(pout) != 0) ERR("pipe");
  if ((mode & 2) && !(mode & 4) && pipe(perr) != 0) ERR("pipe");
  if (pipe(pex) != 0) ERR("pipe");
  fcntl(pex[1], F_SETFD, FD_CLOEXEC);
  fflush(stdout); fflush(stderr);
  pid_t pid = fork();
  if (pid < 0) ERR("fork");
  if (pid == 0) {
    if (inp) { dup2(pin[0], 0); close(pin[0]); close(pin[1]); }
    else if (mode & 8) { int nf = open("/dev/null", O_RDONLY); if (nf >= 0) { dup2(nf, 0); close(nf); } }
    if (mode & 1) { dup2(pout[1], 1); close(pout[0]); close(pout[1]); }
    if (mode & 16) { int nf = open("/dev/null", O_WRONLY); if (nf >= 0) { dup2(nf, 1); close(nf); } }
    if (mode & 32) { int nf = open("/dev/null", O_WRONLY); if (nf >= 0) { dup2(nf, 2); close(nf); } }
    if (mode & 4) dup2(1, 2);
    else if (mode & 2) { dup2(perr[1], 2); close(perr[0]); close(perr[1]); }
    close(pex[0]);
    if (cwd && chdir(cwd) != 0) { int e = errno; (void)!write(pex[1], &e, sizeof e); _exit(127); }
    if (envp) execvpe(argv[0], argv, envp); else execvp(argv[0], argv);
    int e = errno; (void)!write(pex[1], &e, sizeof e); _exit(127);
  }
  close(pex[1]);
  if (inp) close(pin[0]);
  if (mode & 1) close(pout[1]);
  if ((mode & 2) && !(mode & 4)) close(perr[1]);
  int ee = 0; ssize_t er = read(pex[0], &ee, sizeof ee); close(pex[0]);
  if (er == (ssize_t)sizeof ee) {
    waitpid(pid, NULL, 0);
    if (inp) close(pin[1]);
    if (mode & 1) close(pout[0]);
    if ((mode & 2) && !(mode & 4)) close(perr[0]);
    free(argv); free(envp); free(inp);
    throw_errno(ee, argv ? ((cwd && ee == ENOENT && 0) ? cwd : S(al->items[0], "argv")) : "", NULL);
  }
  Buf bo, be; buf_init(&bo); buf_init(&be);
  int off = 0, status = 0, done = 0, killed = 0;
  if (inp) fcntl(pin[1], F_SETFL, fcntl(pin[1], F_GETFL) | O_NONBLOCK);
  struct timeval t0; gettimeofday(&t0, NULL);
  signal(SIGPIPE, SIG_IGN);
  int ofd = (mode & 1) ? pout[0] : -1, efd = ((mode & 2) && !(mode & 4)) ? perr[0] : -1, ifd = inp ? pin[1] : -1;
  if (ifd >= 0 && inlen == 0) { close(ifd); ifd = -1; }
  while (ofd >= 0 || efd >= 0 || ifd >= 0) {
    struct pollfd pf[3]; int np = 0, ix[3];
    if (ofd >= 0) { pf[np].fd = ofd; pf[np].events = POLLIN; ix[np++] = 0; }
    if (efd >= 0) { pf[np].fd = efd; pf[np].events = POLLIN; ix[np++] = 1; }
    if (ifd >= 0) { pf[np].fd = ifd; pf[np].events = POLLOUT; ix[np++] = 2; }
    int to = -1;
    if (timeout >= 0) { struct timeval t1; gettimeofday(&t1, NULL); double el = (t1.tv_sec - t0.tv_sec) + (t1.tv_usec - t0.tv_usec) / 1e6; to = (int)((timeout - el) * 1000); if (to < 0) { kill(pid, SIGKILL); killed = 1; break; } }
    int pr = poll(pf, np, to);
    if (pr < 0) { if (errno == EINTR) continue; break; }
    if (pr == 0) { kill(pid, SIGKILL); killed = 1; break; }
    for (int q = 0; q < np; q++) {
      if (!pf[q].revents) continue;
      if (ix[q] == 2) {
        ssize_t w = write(ifd, inp + off, inlen - off);
        if (w > 0) off += (int)w;
        if (w < 0 && errno != EAGAIN) { close(ifd); ifd = -1; }
        else if (off >= inlen) { close(ifd); ifd = -1; }
      } else {
        char tmp[65536]; ssize_t k = read(ix[q] == 0 ? ofd : efd, tmp, sizeof tmp);
        if (k > 0) buf_add(ix[q] == 0 ? &bo : &be, tmp, (int)k);
        else { close(ix[q] == 0 ? ofd : efd); if (ix[q] == 0) ofd = -1; else efd = -1; }
      }
    }
  }
  if (ifd >= 0) close(ifd);
  if (ofd >= 0) close(ofd);
  if (efd >= 0) close(efd);
  if (timeout >= 0 && !killed) {
    for (;;) {
      pid_t w = waitpid(pid, &status, WNOHANG);
      if (w == pid) { pid = -1; break; }
      struct timeval t1; gettimeofday(&t1, NULL);
      double el = (t1.tv_sec - t0.tv_sec) + (t1.tv_usec - t0.tv_usec) / 1e6;
      if (el >= timeout) { kill(pid, SIGKILL); killed = 1; break; }
      usleep(5000);
    }
  }
  if (pid > 0) waitpid(pid, &status, 0);
  (void)done;
  int rc = WIFEXITED(status) ? WEXITSTATUS(status) : (WIFSIGNALED(status) ? -WTERMSIG(status) : -1);
  Value o = raw_l1((unsigned char *)(bo.p ? bo.p : ""), bo.len), e = raw_l1((unsigned char *)(be.p ? be.p : ""), be.len);
  free(bo.p); free(be.p); free(argv); free(envp); free(inp);
  Value t[4] = { V_int(rc), o, e, V_bool(killed) };
  Value r = V_tuple(t, 4); decref(o); decref(e); return r;
}

static void regf(Module *m, const char *name, BuiltinFn fn) { Value b = new_builtin(name, fn); dict_set_cstr(m->attrs, name, b); decref(b); }
Value osx_module(void) {
  Module *m = xmalloc(sizeof(Module));
  m->h.rc = 1; m->h.type = T_MODULE; m->name = INTERN("_osx"); oinc(m->name); m->attrs = dict_new();
  regf(m, "stat", x_stat); regf(m, "chmod", x_chmod); regf(m, "symlink", x_symlink); regf(m, "link", x_link);
  regf(m, "readlink", x_readlink); regf(m, "realpath", x_realpath); regf(m, "utime", x_utime); regf(m, "access", x_access);
  regf(m, "listdir_t", x_listdir_t); regf(m, "uname", x_uname); regf(m, "gethostname", x_gethostname);
  regf(m, "getuid", x_getuid); regf(m, "getppid", x_getppid); regf(m, "umask", x_umask); regf(m, "kill", x_kill);
  regf(m, "putenv", x_putenv); regf(m, "unsetenv", x_unsetenv); regf(m, "environ", x_environ);
  regf(m, "copyfile", x_copyfile); regf(m, "mkdtemp", x_mkdtemp); regf(m, "mkstemp", x_mkstemp);
  regf(m, "spawn", x_spawn); regf(m, "sleep_ms", x_sleep_ms);
  return V_obj(m, T_MODULE);
}
