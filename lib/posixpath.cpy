import _os
import _osx
from _os import path as _np

sep = '/'
curdir = '.'
pardir = '..'
extsep = '.'
pathsep = ':'
altsep = None
defpath = '/bin:/usr/bin'
devnull = '/dev/null'

join = _np.join
exists = _np.exists
isfile = _np.isfile
isdir = _np.isdir
basename = _np.basename
dirname = _np.dirname
split = _np.split
splitext = _np.splitext
abspath = _np.abspath
normpath = _np.normpath
expanduser = _np.expanduser
isabs = _np.isabs
getsize = _np.getsize
getmtime = _np.getmtime
realpath = _np.realpath

def _fs(p):
    if isinstance(p, str):
        return p
    if hasattr(p, '__fspath__'):
        return p.__fspath__()
    return p

def islink(p):
    try:
        st = _osx.stat(_fs(p), False)
    except OSError:
        return False
    return (st[0] & 0o170000) == 0o120000

def lexists(p):
    try:
        _osx.stat(_fs(p), False)
        return True
    except OSError:
        return False

def getatime(p):
    return _osx.stat(_fs(p))[7]

def getctime(p):
    return _osx.stat(_fs(p))[9]

def samefile(a, b):
    x = _osx.stat(_fs(a))
    y = _osx.stat(_fs(b))
    return x[1] == y[1] and x[2] == y[2]

def ismount(p):
    p = _fs(p)
    try:
        s1 = _osx.stat(p, False)
    except OSError:
        return False
    if (s1[0] & 0o170000) == 0o120000:
        return False
    par = join(p, '..')
    try:
        s2 = _osx.stat(par)
    except OSError:
        return False
    return s1[2] != s2[2] or s1[1] == s2[1]

def splitdrive(p):
    return (p[:0], p)

def commonprefix(m):
    if not m:
        return ''
    s1 = min(m)
    s2 = max(m)
    for i in range(len(s1)):
        if s1[i] != s2[i]:
            return s1[:i]
    return s1

def commonpath(paths):
    paths = [_fs(p) for p in paths]
    if not paths:
        raise ValueError('commonpath() arg is an empty sequence')
    absn = [p.startswith('/') for p in paths]
    if any(absn) and not all(absn):
        raise ValueError("Can't mix absolute and relative paths")
    parts = [[c for c in p.split('/') if c and c != '.'] for p in paths]
    s1 = min(parts)
    s2 = max(parts)
    common = s1
    for i in range(len(s1)):
        if s1[i] != s2[i]:
            common = s1[:i]
            break
    return ('/' if absn[0] else '') + '/'.join(common)

def relpath(path, start=None):
    path = _fs(path)
    if not path:
        raise ValueError("no path specified")
    if start is None:
        start = '.'
    start = _fs(start)
    sl = [x for x in abspath(start).split('/') if x]
    pl = [x for x in abspath(path).split('/') if x]
    i = 0
    n = min(len(sl), len(pl))
    while i < n and sl[i] == pl[i]:
        i += 1
    rel = ['..'] * (len(sl) - i) + pl[i:]
    if not rel:
        return '.'
    return '/'.join(rel)

def expandvars(p):
    if '$' not in p:
        return p
    out = []
    i = 0
    n = len(p)
    while i < n:
        c = p[i]
        if c == '$' and i + 1 < n:
            if p[i + 1] == '{':
                j = p.find('}', i + 2)
                if j > 0:
                    name = p[i + 2:j]
                    v = _os.getenv(name)
                    if v is None:
                        out.append(p[i:j + 1])
                    else:
                        out.append(v)
                    i = j + 1
                    continue
            else:
                j = i + 1
                while j < n and (p[j].isalnum() or p[j] == '_'):
                    j += 1
                name = p[i + 1:j]
                if name:
                    v = _os.getenv(name)
                    out.append(p[i:j] if v is None else v)
                    i = j
                    continue
        out.append(c)
        i += 1
    return ''.join(out)

def normcase(p):
    return _fs(p)

def fspath(p):
    return _fs(p)
