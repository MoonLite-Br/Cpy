import os
import _osx

tempdir = None
template = 'tmp'

def gettempdir():
    global tempdir
    if tempdir is not None:
        return tempdir
    for k in ('TMPDIR', 'TEMP', 'TMP'):
        d = os.environ.get(k)
        if d and os.path.isdir(d):
            tempdir = d
            return d
    for d in ('/tmp', '/data/data/com.termux/files/usr/tmp', '/var/tmp', os.getcwd()):
        if os.path.isdir(d):
            tempdir = d
            return d
    raise FileNotFoundError(2, "No usable temporary directory found")

def gettempprefix():
    return 'tmp'

def _tmpl(suffix, prefix, dir):
    if dir is None:
        dir = gettempdir()
    dir = os.fspath(dir)
    return dir + '/' + (prefix if prefix is not None else 'tmp') + 'XXXXXX' + (suffix or '')

def _split_suffix(path, suffix):
    return path

def mkdtemp(suffix=None, prefix=None, dir=None):
    if suffix:
        # mkdtemp can't take a suffix: create then rename
        p = _osx.mkdtemp(_tmpl(None, prefix, dir))
        np = p + suffix
        os.rename(p, np)
        return np
    return _osx.mkdtemp(_tmpl(None, prefix, dir))

def mkstemp(suffix=None, prefix=None, dir=None, text=False):
    # returns (fd, path); cpy has no raw fds, so fd is -1 and the file is created empty
    t = _tmpl(None, prefix, dir)
    p = _osx.mkstemp(t)
    if suffix:
        np = p + suffix
        os.rename(p, np)
        p = np
    return (-1, p)

def mktemp(suffix='', prefix='tmp', dir=None):
    import random
    chars = 'abcdefghijklmnopqrstuvwxyz0123456789_'
    d = dir or gettempdir()
    while True:
        name = prefix + ''.join([random.choice(chars) for _ in range(8)]) + suffix
        p = d + '/' + name
        if not os.path.exists(p):
            return p

class _TempFile:
    def __init__(self, f, name, delete, close_dir=None):
        self.file = f
        self.name = name
        self._delete = delete
        self._closed = False
    def __getattr__(self, a):
        return getattr(self.file, a)
    def write(self, d):
        return self.file.write(d)
    def read(self, *a):
        return self.file.read(*a)
    def close(self):
        if not self._closed:
            self._closed = True
            self.file.close()
            if self._delete:
                try:
                    os.unlink(self.name)
                except OSError:
                    pass
    def __enter__(self):
        return self
    def __exit__(self, *a):
        self.close()
        return False
    def __iter__(self):
        return iter(self.file)

def NamedTemporaryFile(mode='w+b', buffering=-1, encoding=None, newline=None, suffix=None, prefix=None, dir=None, delete=True, *, errors=None):
    fd, name = mkstemp(suffix, prefix, dir)
    m = mode
    if '+' in m:
        # open for read/write, truncating
        m = m.replace('+', '')
        m = 'wb' if 'b' in m else 'w'
        f = open(name, m + '+') if False else open(name, 'r+b' if 'b' in mode else 'r+')
    else:
        f = open(name, mode)
    return _TempFile(f, name, delete)

TemporaryFile = NamedTemporaryFile

class TemporaryDirectory:
    def __init__(self, suffix=None, prefix=None, dir=None, ignore_cleanup_errors=False, *, delete=True):
        self.name = mkdtemp(suffix, prefix, dir)
        self._delete = delete
        self._ignore = ignore_cleanup_errors
    def __repr__(self):
        return "<TemporaryDirectory %r>" % self.name
    def __enter__(self):
        return self.name
    def __exit__(self, *a):
        self.cleanup()
        return False
    def cleanup(self):
        if self._delete and os.path.isdir(self.name):
            import shutil
            shutil.rmtree(self.name, ignore_errors=self._ignore)

class SpooledTemporaryFile:
    def __init__(self, max_size=0, mode='w+b', **kw):
        import io
        self._f = io.BytesIO() if 'b' in mode else io.StringIO()
    def __getattr__(self, a):
        return getattr(self._f, a)
    def __enter__(self):
        return self
    def __exit__(self, *a):
        self._f.close()
        return False
