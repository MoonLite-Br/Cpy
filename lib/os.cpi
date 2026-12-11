import _os
import _osx
from _os import *
import posixpath as path
import sys as _sys
_sys.modules['os.path'] = path

name = 'posix'
sep = '/'
pardir = '..'
extsep = '.'
altsep = None
curdir = '.'
pathsep = ':'
linesep = '\n'
devnull = '/dev/null'
defpath = '/bin:/usr/bin'

SEEK_SET = 0
SEEK_CUR = 1
SEEK_END = 2
F_OK = 0
X_OK = 1
W_OK = 2
R_OK = 4
EX_OK = 0

error = OSError

class _Environ:
    def __init__(self, d):
        self._d = d
    def __getitem__(self, k):
        return self._d[k]
    def __setitem__(self, k, v):
        if not isinstance(k, str) or not isinstance(v, str):
            raise TypeError("str expected, not %s" % type(v if isinstance(k, str) else k).__name__)
        _osx.putenv(k, v)
        self._d[k] = v
    def __delitem__(self, k):
        del self._d[k]
        _osx.unsetenv(k)
    def __contains__(self, k):
        return k in self._d
    def __iter__(self):
        return iter(list(self._d))
    def __len__(self):
        return len(self._d)
    def get(self, k, default=None):
        return self._d.get(k, default)
    def keys(self):
        return self._d.keys()
    def values(self):
        return self._d.values()
    def items(self):
        return self._d.items()
    def pop(self, k, *d):
        if k in self._d:
            v = self._d[k]
            del self[k]
            return v
        if d:
            return d[0]
        raise KeyError(k)
    def setdefault(self, k, v=None):
        if k not in self._d:
            self[k] = v
        return self._d[k]
    def update(self, other=(), **kw):
        for k, v in dict(other).items():
            self[k] = v
        for k, v in kw.items():
            self[k] = v
    def copy(self):
        return dict(self._d)
    def __repr__(self):
        return "environ(" + repr(self._d) + ")"

environ = _Environ(_osx.environ())

def getenv(key, default=None):
    return environ.get(key, default)

def putenv(k, v):
    _osx.putenv(k, v)

def unsetenv(k):
    _osx.unsetenv(k)

def fspath(p):
    if isinstance(p, (str, bytes)):
        return p
    if hasattr(p, '__fspath__'):
        return p.__fspath__()
    raise TypeError("expected str, bytes or os.PathLike object, not %s" % type(p).__name__)

def fsencode(p):
    p = fspath(p)
    return p.encode('utf-8') if isinstance(p, str) else p

def fsdecode(p):
    p = fspath(p)
    return p.decode('utf-8') if isinstance(p, bytes) else p

class PathLike:
    pass

class stat_result:
    def __init__(self, t):
        self._t = t
        self.st_mode = t[0]
        self.st_ino = t[1]
        self.st_dev = t[2]
        self.st_nlink = t[3]
        self.st_uid = t[4]
        self.st_gid = t[5]
        self.st_size = t[6]
        self.st_atime = t[7]
        self.st_mtime = t[8]
        self.st_ctime = t[9]
        self.st_mtime_ns = int(t[8] * 1000000000)
        self.st_atime_ns = int(t[7] * 1000000000)
        self.st_ctime_ns = int(t[9] * 1000000000)
    def __getitem__(self, i):
        return self._t[i]
    def __iter__(self):
        return iter(self._t)
    def __len__(self):
        return 10
    def __repr__(self):
        return "os.stat_result(st_mode=%d, st_ino=%d, st_dev=%d, st_nlink=%d, st_uid=%d, st_gid=%d, st_size=%d, st_atime=%d, st_mtime=%d, st_ctime=%d)" % (
            self.st_mode, self.st_ino, self.st_dev, self.st_nlink, self.st_uid, self.st_gid, self.st_size, int(self.st_atime), int(self.st_mtime), int(self.st_ctime))

def stat(path, *, follow_symlinks=True):
    return stat_result(_osx.stat(fspath(path), follow_symlinks))

def lstat(path):
    return stat_result(_osx.stat(fspath(path), False))

def chmod(path, mode, *, follow_symlinks=True):
    _osx.chmod(fspath(path), mode)

def symlink(src, dst, target_is_directory=False):
    _osx.symlink(fspath(src), fspath(dst))

def link(src, dst):
    _osx.link(fspath(src), fspath(dst))

def readlink(path):
    return _osx.readlink(fspath(path))

def utime(path, times=None):
    if times is None:
        import time
        t = time.time()
        times = (t, t)
    _osx.utime(fspath(path), times[0], times[1])

def access(path, mode):
    return _osx.access(fspath(path), mode)

def replace(src, dst):
    _os.rename(fspath(src), fspath(dst))

def rename(src, dst):
    _os.rename(fspath(src), fspath(dst))

def remove(path):
    _os.remove(fspath(path))

unlink = remove

def mkdir(path, mode=0o777):
    _os.mkdir(fspath(path))

def listdir(path='.'):
    return _os.listdir(fspath(path))

def rmdir(path):
    _os.rmdir(fspath(path))

def removedirs(name):
    rmdir(name)
    head, tail = path.split(name)
    if not tail:
        head, tail = path.split(head)
    while head and tail:
        try:
            rmdir(head)
        except OSError:
            break
        head, tail = path.split(head)

def renames(old, new):
    head, tail = path.split(new)
    if head and tail and not path.exists(head):
        _os.makedirs(head)
    rename(old, new)

class uname_result:
    def __init__(self, t):
        self.sysname, self.nodename, self.release, self.version, self.machine = t
        self._t = t
    def __getitem__(self, i):
        return self._t[i]
    def __iter__(self):
        return iter(self._t)
    def __len__(self):
        return 5
    def __repr__(self):
        return "posix.uname_result(sysname=%r, nodename=%r, release=%r, version=%r, machine=%r)" % self._t

def uname():
    return uname_result(_osx.uname())

def getuid():
    return _osx.getuid()

geteuid = getuid

def getgid():
    return getuid()

def getppid():
    return _osx.getppid()

def umask(mask):
    return _osx.umask(mask)

def kill(pid, sig):
    _osx.kill(pid, sig)

def getlogin():
    return environ.get('USER') or environ.get('LOGNAME') or 'user'

def urandom(n):
    import _native
    return _mk_bytes(_native.urandom(n))

def sync():
    pass

class terminal_size:
    def __init__(self, cols, lines):
        self.columns = cols
        self.lines = lines
        self._t = (cols, lines)
    def __getitem__(self, i):
        return self._t[i]
    def __iter__(self):
        return iter(self._t)
    def __repr__(self):
        return "os.terminal_size(columns=%d, lines=%d)" % self._t

def get_terminal_size(fd=1):
    try:
        c = int(environ.get('COLUMNS', 80))
        l = int(environ.get('LINES', 24))
    except ValueError:
        c, l = 80, 24
    return terminal_size(c, l)

class DirEntry:
    def __init__(self, dirpath, name, kind):
        self.name = name
        self.path = dirpath + '/' + name if dirpath != '.' or True else name
        if dirpath == '.':
            self.path = './' + name
        self._kind = kind
        self._st = None
    def __fspath__(self):
        return self.path
    def is_dir(self, *, follow_symlinks=True):
        if self._kind == 'l' and follow_symlinks:
            return path.isdir(self.path)
        return self._kind == 'd'
    def is_file(self, *, follow_symlinks=True):
        if self._kind == 'l' and follow_symlinks:
            return path.isfile(self.path)
        return self._kind == 'f'
    def is_symlink(self):
        return self._kind == 'l'
    def stat(self, *, follow_symlinks=True):
        return stat(self.path, follow_symlinks=follow_symlinks)
    def inode(self):
        return self.stat(follow_symlinks=False).st_ino
    def __repr__(self):
        return "<DirEntry %r>" % self.name

class _ScandirIter:
    def __init__(self, entries):
        self._it = iter(entries)
    def __iter__(self):
        return self
    def __next__(self):
        return next(self._it)
    def __enter__(self):
        return self
    def __exit__(self, *a):
        return False
    def close(self):
        pass

def scandir(p='.'):
    p = fspath(p)
    return _ScandirIter([DirEntry(p, n, k) for (n, k) in _osx.listdir_t(p)])

def walk(top, topdown=True, onerror=None, followlinks=False):
    top = fspath(top)
    try:
        entries = _osx.listdir_t(top)
    except OSError as e:
        if onerror is not None:
            onerror(e)
        return
    dirs = []
    nondirs = []
    walk_dirs = []
    for (n, k) in entries:
        isd = k == 'd'
        if k == 'l':
            isd = path.isdir(top + '/' + n)
        if isd:
            dirs.append(n)
            if followlinks or k != 'l':
                walk_dirs.append(n)
        else:
            nondirs.append(n)
    if topdown:
        yield top, dirs, nondirs
        keep = [d for d in walk_dirs if d in dirs]
    else:
        keep = walk_dirs
    for d in keep:
        for x in walk(top + '/' + d, topdown, onerror, followlinks):
            yield x
    if not topdown:
        yield top, dirs, nondirs

def popen(cmd, mode='r', buffering=-1):
    import subprocess
    p = subprocess.run(cmd, shell=True, stdout=subprocess.PIPE, text=True)
    import io
    f = io.StringIO(p.stdout)
    f.close_orig = f.close
    return f

def _exit(code):
    import sys
    sys.exit(code)

def get_exec_path(env=None):
    e = environ if env is None else env
    return e.get('PATH', defpath).split(':')

def cpu_count():
    return _os.cpu_count()
