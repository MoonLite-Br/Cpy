import os
import stat as _st
import _osx

class Error(OSError):
    pass

class SameFileError(Error):
    pass

class SpecialFileError(OSError):
    pass

class ReadError(OSError):
    pass

class RegistryError(Exception):
    pass

def _fs(p):
    return os.fspath(p)

def copyfileobj(fsrc, fdst, length=65536):
    while True:
        b = fsrc.read(length)
        if not b:
            break
        fdst.write(b)

def copyfile(src, dst, *, follow_symlinks=True):
    src = _fs(src)
    dst = _fs(dst)
    if os.path.exists(dst) and os.path.exists(src) and os.path.samefile(src, dst):
        raise SameFileError("%r and %r are the same file" % (src, dst))
    if not follow_symlinks and os.path.islink(src):
        if os.path.lexists(dst):
            os.unlink(dst)
        os.symlink(os.readlink(src), dst)
        return dst
    if os.path.isdir(dst):
        raise IsADirectoryError(21, "Is a directory: %r" % dst)
    _osx.copyfile(src, dst)
    return dst

def copymode(src, dst, *, follow_symlinks=True):
    os.chmod(dst, _st.S_IMODE(os.stat(src).st_mode))

def copystat(src, dst, *, follow_symlinks=True):
    st = os.stat(src)
    os.utime(dst, (st.st_atime, st.st_mtime))
    os.chmod(dst, _st.S_IMODE(st.st_mode))

def copy(src, dst, *, follow_symlinks=True):
    src = _fs(src)
    dst = _fs(dst)
    if os.path.isdir(dst):
        dst = os.path.join(dst, os.path.basename(src))
    copyfile(src, dst, follow_symlinks=follow_symlinks)
    copymode(src, dst)
    return dst

def copy2(src, dst, *, follow_symlinks=True):
    src = _fs(src)
    dst = _fs(dst)
    if os.path.isdir(dst):
        dst = os.path.join(dst, os.path.basename(src))
    copyfile(src, dst, follow_symlinks=follow_symlinks)
    copystat(src, dst)
    return dst

def ignore_patterns(*patterns):
    import fnmatch
    def _ignore_patterns(path, names):
        ignored = set()
        for pattern in patterns:
            for n in fnmatch.filter(names, pattern):
                ignored.add(n)
        return ignored
    return _ignore_patterns

def copytree(src, dst, symlinks=False, ignore=None, copy_function=copy2, ignore_dangling_symlinks=False, dirs_exist_ok=False):
    src = _fs(src)
    dst = _fs(dst)
    names = os.listdir(src)
    ignored = ignore(src, names) if ignore is not None else set()
    os.makedirs(dst, exist_ok=dirs_exist_ok)
    errors = []
    for name in names:
        if name in ignored:
            continue
        s = src + '/' + name
        d = dst + '/' + name
        try:
            if os.path.islink(s):
                if symlinks:
                    os.symlink(os.readlink(s), d)
                    continue
                if not os.path.exists(s):
                    if ignore_dangling_symlinks:
                        continue
                    raise FileNotFoundError(2, "No such file or directory: %r" % s)
            if os.path.isdir(s):
                copytree(s, d, symlinks, ignore, copy_function, ignore_dangling_symlinks, dirs_exist_ok)
            else:
                copy_function(s, d)
        except Error as err:
            errors.extend(err.args[0])
        except OSError as why:
            errors.append((s, d, str(why)))
    try:
        copystat(src, dst)
    except OSError as why:
        errors.append((src, dst, str(why)))
    if errors:
        raise Error(errors)
    return dst

def rmtree(path, ignore_errors=False, onerror=None, *, onexc=None, dir_fd=None):
    path = _fs(path)
    def handle(func, p, exc):
        if ignore_errors:
            return
        if onexc is not None:
            onexc(func, p, exc)
        elif onerror is not None:
            onerror(func, p, (type(exc), exc, None))
        else:
            raise exc
    if os.path.islink(path):
        handle(os.path.islink, path, OSError("Cannot call rmtree on a symbolic link"))
        return
    try:
        entries = _osx.listdir_t(path)
    except OSError as e:
        handle(os.listdir, path, e)
        return
    for (n, k) in entries:
        p = path + '/' + n
        if k == 'd':
            rmtree(p, ignore_errors, onerror, onexc=onexc)
        else:
            try:
                os.unlink(p)
            except OSError as e:
                handle(os.unlink, p, e)
    try:
        os.rmdir(path)
    except OSError as e:
        handle(os.rmdir, path, e)

def move(src, dst, copy_function=copy2):
    src = _fs(src)
    dst = _fs(dst)
    real_dst = dst
    if os.path.isdir(dst):
        real_dst = os.path.join(dst, os.path.basename(src.rstrip('/')))
        if os.path.exists(real_dst):
            raise Error("Destination path '%s' already exists" % real_dst)
    try:
        os.rename(src, real_dst)
    except OSError:
        if os.path.islink(src):
            os.symlink(os.readlink(src), real_dst)
            os.unlink(src)
        elif os.path.isdir(src):
            copytree(src, real_dst, copy_function=copy_function, symlinks=True)
            rmtree(src)
        else:
            copy_function(src, real_dst)
            os.unlink(src)
    return real_dst

def which(cmd, mode=1, path=None):
    if os.path.dirname(cmd):
        if os.path.exists(cmd) and os.access(cmd, mode) and not os.path.isdir(cmd):
            return cmd
        return None
    if path is None:
        path = os.environ.get('PATH', '/bin:/usr/bin')
    for d in path.split(':'):
        p = (d or '.') + '/' + cmd
        if os.path.exists(p) and os.access(p, mode) and not os.path.isdir(p):
            return p
    return None

class _usage:
    def __init__(self, t, u, f):
        self.total = t
        self.used = u
        self.free = f
    def __repr__(self):
        return "usage(total=%d, used=%d, free=%d)" % (self.total, self.used, self.free)

def get_terminal_size(fallback=(80, 24)):
    return os.get_terminal_size()

def make_archive(base_name, format, root_dir=None, base_dir=None, **kw):
    if format in ('gztar', 'tar', 'bztar', 'xztar'):
        import tarfile
        ext = {'gztar': '.tar.gz', 'tar': '.tar'}.get(format, '.tar')
        mode = 'w:gz' if format == 'gztar' else 'w'
        base_dir = base_dir or '.'
        cwd = os.getcwd()
        out = os.path.abspath(base_name) + ext
        if root_dir:
            os.chdir(root_dir)
        try:
            with tarfile.open(out, mode) as tf:
                tf.add(base_dir)
        finally:
            os.chdir(cwd)
        return out
    if format == 'zip':
        import zipfile
        out = os.path.abspath(base_name) + '.zip'
        base_dir = base_dir or '.'
        cwd = os.getcwd()
        if root_dir:
            os.chdir(root_dir)
        try:
            with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as zf:
                if os.path.isdir(base_dir):
                    for r, ds, fs in os.walk(base_dir):
                        for f in fs:
                            p = os.path.normpath(r + '/' + f)
                            zf.write(p, p)
                else:
                    zf.write(base_dir, base_dir)
        finally:
            os.chdir(cwd)
        return out
    raise ValueError("unknown archive format '%s'" % format)

def unpack_archive(filename, extract_dir=None, format=None, **kw):
    filename = _fs(filename)
    if extract_dir is None:
        extract_dir = os.getcwd()
    extract_dir = _fs(extract_dir)
    lower = filename.lower()
    if format == 'zip' or lower.endswith('.zip'):
        import zipfile
        with zipfile.ZipFile(filename) as zf:
            zf.extractall(extract_dir)
    elif format in ('tar', 'gztar', 'bztar', 'xztar') or lower.endswith(('.tar', '.tar.gz', '.tgz')):
        import tarfile
        with tarfile.open(filename) as tf:
            tf.extractall(extract_dir)
    else:
        raise ReadError("Unknown archive format '%s'" % filename)
