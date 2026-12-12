import os
import posixpath
import fnmatch
import re as _re

__all__ = ['PurePath', 'PurePosixPath', 'Path', 'PosixPath']

class PurePath:
    def __init__(self, *args):
        parts = []
        for a in args:
            if isinstance(a, PurePath):
                a = str(a)
            elif hasattr(a, '__fspath__'):
                a = a.__fspath__()
            if not isinstance(a, str):
                raise TypeError("argument should be a str or an os.PathLike object where __fspath__ returns a str, not %r" % type(a).__name__)
            if a.startswith('/'):
                parts = [a]
            elif a:
                parts.append(a)
        self._raw = '/'.join(parts) if parts else ''
        self._norm()

    def _norm(self):
        raw = self._raw
        if not raw:
            self._root = ''
            self._parts = []
            return
        root = ''
        if raw.startswith('/'):
            root = '/'
            if raw.startswith('//') and not raw.startswith('///'):
                root = '//'
        comps = [c for c in raw.split('/') if c and c != '.']
        self._root = root
        self._parts = comps

    @classmethod
    def _make(cls, root, parts):
        o = cls.__new__(cls)
        o._root = root
        o._parts = list(parts)
        o._raw = root + '/'.join(parts)
        return o

    def __fspath__(self):
        return str(self)

    def __str__(self):
        s = self._root + '/'.join(self._parts)
        return s if s else '.'

    def as_posix(self):
        return str(self)

    def __repr__(self):
        return "%s(%r)" % (type(self).__name__, str(self))

    def __bytes__(self):
        return str(self).encode('utf-8')

    def __hash__(self):
        return hash(str(self))

    def __eq__(self, other):
        if not isinstance(other, PurePath):
            return NotImplemented
        return self._root == other._root and self._parts == other._parts

    def __ne__(self, other):
        r = self.__eq__(other)
        if r is NotImplemented:
            return True
        return not r

    def _key(self):
        return (self._root, self._parts)

    def __lt__(self, other):
        return self._key() < other._key()

    def __le__(self, other):
        return self._key() <= other._key()

    def __gt__(self, other):
        return self._key() > other._key()

    def __ge__(self, other):
        return self._key() >= other._key()

    def __truediv__(self, key):
        try:
            return self.joinpath(key)
        except TypeError:
            return NotImplemented

    def __rtruediv__(self, key):
        try:
            return type(self)(key, str(self))
        except TypeError:
            return NotImplemented

    def joinpath(self, *others):
        return type(self)(str(self) if (self._parts or self._root) else '', *others)

    @property
    def parts(self):
        if self._root:
            return tuple([self._root] + self._parts)
        return tuple(self._parts)

    @property
    def drive(self):
        return ''

    @property
    def root(self):
        return self._root

    @property
    def anchor(self):
        return self._root

    @property
    def name(self):
        return self._parts[-1] if self._parts else ''

    @property
    def suffix(self):
        n = self.name
        i = n.rfind('.')
        if 0 < i < len(n) - 1:
            return n[i:]
        return ''

    @property
    def suffixes(self):
        n = self.name
        if n.endswith('.'):
            return []
        n = n.lstrip('.')
        return ['.' + s for s in n.split('.')[1:]]

    @property
    def stem(self):
        n = self.name
        i = n.rfind('.')
        if 0 < i < len(n) - 1:
            return n[:i]
        return n

    @property
    def parent(self):
        if not self._parts:
            return self
        return self._make(self._root, self._parts[:-1])

    @property
    def parents(self):
        out = []
        p = self
        while p._parts:
            p = p.parent
            out.append(p)
        return tuple(out)

    def is_absolute(self):
        return bool(self._root)

    def is_reserved(self):
        return False

    def with_name(self, name):
        if not self.name:
            raise ValueError("%r has an empty name" % (self,))
        if not name or '/' in name or name == '.':
            raise ValueError("Invalid name %r" % (name,))
        return self._make(self._root, self._parts[:-1] + [name])

    def with_stem(self, stem):
        return self.with_name(stem + self.suffix)

    def with_suffix(self, suffix):
        if '/' in suffix or (suffix and not suffix.startswith('.')) or suffix == '.':
            raise ValueError("Invalid suffix %r" % (suffix,))
        if not self.name:
            raise ValueError("%r has an empty name" % (self,))
        return self.with_name(self.stem + suffix)

    def relative_to(self, *other, walk_up=False):
        o = type(self)(*other)
        if o._root != self._root:
            raise ValueError("%r is not in the subpath of %r" % (str(self), str(o)))
        n = len(o._parts)
        if self._parts[:n] != o._parts:
            if walk_up:
                i = 0
                while i < len(o._parts) and i < len(self._parts) and o._parts[i] == self._parts[i]:
                    i += 1
                return self._make('', ['..'] * (len(o._parts) - i) + self._parts[i:])
            raise ValueError("%r is not in the subpath of %r" % (str(self), str(o)))
        return self._make('', self._parts[n:])

    def is_relative_to(self, *other):
        try:
            self.relative_to(*other)
            return True
        except ValueError:
            return False

    def match(self, pattern, *, case_sensitive=None):
        pat = type(self)(pattern)
        pp = pat._parts
        if not pp:
            raise ValueError("empty pattern")
        sp = self._parts
        if pat._root:
            if self._root != pat._root or len(sp) != len(pp):
                return False
        elif len(pp) > len(sp):
            return False
        for a, b in zip(reversed(sp), reversed(pp)):
            if not fnmatch.fnmatchcase(a, b):
                return False
        return True

    def full_match(self, pattern):
        return self.match(pattern)

    def as_uri(self):
        if not self.is_absolute():
            raise ValueError("relative path can't be expressed as a file URI")
        from urllib.parse import quote
        return 'file://' + quote(str(self))

class PurePosixPath(PurePath):
    pass

class Path(PurePath):
    def __new__(cls, *args, **kw):
        if cls is Path:
            cls = PosixPath
        return object.__new__(cls)

    @classmethod
    def cwd(cls):
        return cls(os.getcwd())

    @classmethod
    def home(cls):
        return cls(os.path.expanduser('~'))

    def stat(self, *, follow_symlinks=True):
        return os.stat(str(self), follow_symlinks=follow_symlinks)

    def lstat(self):
        return os.lstat(str(self))

    def exists(self, *, follow_symlinks=True):
        try:
            self.stat(follow_symlinks=follow_symlinks)
            return True
        except OSError:
            return False

    def is_dir(self):
        return os.path.isdir(str(self))

    def is_file(self):
        return os.path.isfile(str(self))

    def is_symlink(self):
        return os.path.islink(str(self))

    def is_mount(self):
        return os.path.ismount(str(self))

    def is_socket(self):
        import stat
        try:
            return stat.S_ISSOCK(self.stat().st_mode)
        except OSError:
            return False

    def is_fifo(self):
        import stat
        try:
            return stat.S_ISFIFO(self.stat().st_mode)
        except OSError:
            return False

    def samefile(self, other):
        return os.path.samefile(str(self), str(other))

    def open(self, mode='r', buffering=-1, encoding=None, errors=None, newline=None):
        return open(str(self), mode)

    def read_text(self, encoding=None, errors=None):
        with open(str(self), 'r') as f:
            return f.read()

    def read_bytes(self):
        with open(str(self), 'rb') as f:
            return f.read()

    def write_text(self, data, encoding=None, errors=None, newline=None):
        if not isinstance(data, str):
            raise TypeError('data must be str, not %s' % type(data).__name__)
        with open(str(self), 'w') as f:
            return f.write(data)

    def write_bytes(self, data):
        with open(str(self), 'wb') as f:
            return f.write(data)

    def iterdir(self):
        for n in os.listdir(str(self)):
            yield self._make(self._root, self._parts + [n])

    def _glob(self, parts, results):
        # parts: list of pattern components; self is a directory
        pass

    def glob(self, pattern, *, case_sensitive=None, recurse_symlinks=False):
        pat = type(self)(pattern)
        if pat._root:
            raise NotImplementedError("Non-relative patterns are unsupported")
        comps = pat._parts
        if not comps:
            raise ValueError("Unacceptable pattern: %r" % (pattern,))
        out = []
        self._glob_walk(self, comps, out)
        for p in out:
            yield p

    def _glob_walk(self, base, comps, out):
        if not comps:
            out.append(base)
            return
        c = comps[0]
        rest = comps[1:]
        if c == '**':
            self._glob_walk(base, rest, out)
            try:
                names = sorted(os.listdir(str(base)))
            except OSError:
                return
            for n in names:
                p = base._make(base._root, base._parts + [n])
                if os.path.isdir(str(p)) and not os.path.islink(str(p)):
                    self._glob_walk(p, comps, out)
            return
        if not any(ch in c for ch in '*?['):
            p = base._make(base._root, base._parts + [c])
            if rest:
                if os.path.isdir(str(p)):
                    self._glob_walk(p, rest, out)
            elif os.path.lexists(str(p)):
                out.append(p)
            return
        try:
            names = sorted(os.listdir(str(base)))
        except OSError:
            return
        for n in names:
            if n.startswith('.') and not c.startswith('.'):
                continue
            if fnmatch.fnmatchcase(n, c):
                p = base._make(base._root, base._parts + [n])
                if rest:
                    if os.path.isdir(str(p)):
                        self._glob_walk(p, rest, out)
                else:
                    out.append(p)

    def rglob(self, pattern, *, case_sensitive=None, recurse_symlinks=False):
        return self.glob('**/' + pattern)

    def walk(self, top_down=True, on_error=None, follow_symlinks=False):
        for r, d, f in os.walk(str(self), top_down, on_error, follow_symlinks):
            yield (type(self)(r), d, f)

    def absolute(self):
        if self.is_absolute():
            return self
        return type(self)(os.getcwd(), str(self))

    def resolve(self, strict=False):
        p = os.path.realpath(str(self.absolute()))
        if strict and not os.path.exists(p):
            raise FileNotFoundError(2, "No such file or directory: %r" % str(self))
        return type(self)(p)

    def expanduser(self):
        return type(self)(os.path.expanduser(str(self)))

    def mkdir(self, mode=0o777, parents=False, exist_ok=False):
        s = str(self)
        if parents:
            if os.path.isdir(s):
                if exist_ok:
                    return
                raise FileExistsError(17, "File exists: %r" % s)
            os.makedirs(s, exist_ok=exist_ok)
            return
        try:
            os.mkdir(s)
        except FileExistsError:
            if not exist_ok or not os.path.isdir(s):
                raise

    def rmdir(self):
        os.rmdir(str(self))

    def unlink(self, missing_ok=False):
        try:
            os.unlink(str(self))
        except FileNotFoundError:
            if not missing_ok:
                raise

    def rename(self, target):
        os.rename(str(self), str(target))
        return type(self)(target)

    def replace(self, target):
        os.replace(str(self), str(target))
        return type(self)(target)

    def touch(self, mode=0o666, exist_ok=True):
        s = str(self)
        if os.path.exists(s):
            if not exist_ok:
                raise FileExistsError(17, "File exists: %r" % s)
            os.utime(s)
        else:
            open(s, 'a').close()

    def chmod(self, mode, *, follow_symlinks=True):
        os.chmod(str(self), mode)

    def symlink_to(self, target, target_is_directory=False):
        os.symlink(str(target), str(self))

    def hardlink_to(self, target):
        os.link(str(target), str(self))

    def readlink(self):
        return type(self)(os.readlink(str(self)))

    def owner(self):
        return str(os.stat(str(self)).st_uid)

    def group(self):
        return str(os.stat(str(self)).st_gid)

    def __enter__(self):
        return self

    def __exit__(self, *a):
        return False

class PosixPath(Path, PurePosixPath):
    pass
