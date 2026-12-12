# glob - pure cpy
import os
import fnmatch

def has_magic(s):
    return '*' in s or '?' in s or '[' in s

def _ishidden(p):
    return p[:1] == '.'

def glob(pathname, *, root_dir=None, dir_fd=None, recursive=False, include_hidden=False):
    return list(iglob(pathname, root_dir=root_dir, dir_fd=dir_fd,
                      recursive=recursive, include_hidden=include_hidden))

def iglob(pathname, *, root_dir=None, dir_fd=None, recursive=False, include_hidden=False):
    res = _glob(pathname, root_dir, recursive, include_hidden, False)
    if recursive and pathname[-2:] == '**' and os.path.basename(pathname) == '**' and res and res[0] == '':
        res = res[1:]
    for p in res:
        yield p

def _exists(root_dir, p):
    full = p if root_dir is None else os.path.join(root_dir, p)
    return os.path.exists(full)

def _isdir(root_dir, p):
    full = p if root_dir is None else os.path.join(root_dir, p)
    return os.path.isdir(full)

def _listdir(root_dir, d, dironly):
    if d == '':
        full = root_dir if root_dir is not None else '.'
    else:
        full = d if root_dir is None else os.path.join(root_dir, d)
    try:
        names = os.listdir(full)
    except Exception:
        return []
    if dironly:
        names = [x for x in names if os.path.isdir(os.path.join(full, x))]
    return names

def _isrec(p, recursive):
    return recursive and p == '**'

def _glob(pathname, root_dir, recursive, include_hidden, dironly):
    dirname, basename = os.path.split(pathname)
    if not has_magic(pathname):
        if basename:
            if _exists(root_dir, pathname):
                return [pathname]
        else:
            if _isdir(root_dir, dirname):
                return [pathname]
        return []
    if not dirname:
        if _isrec(basename, recursive):
            return _glob2(root_dir, dirname, include_hidden, bool(basename) and dironly)
        return _glob1(root_dir, dirname, basename, include_hidden, dironly)
    if dirname != pathname and has_magic(dirname):
        dirs = _glob(dirname, root_dir, recursive, include_hidden, True)
    else:
        dirs = [dirname]
    res = []
    for d in dirs:
        if has_magic(basename):
            if _isrec(basename, recursive):
                names = _glob2(root_dir, d, include_hidden, dironly)
            else:
                names = _glob1(root_dir, d, basename, include_hidden, dironly)
        else:
            if _exists(root_dir, os.path.join(d, basename)):
                names = [basename]
            else:
                names = []
        for n in names:
            res.append(os.path.join(d, n))
    return res

def _glob1(root_dir, dirname, pattern, include_hidden, dironly):
    names = _listdir(root_dir, dirname, dironly)
    if not include_hidden and not _ishidden(pattern):
        names = [x for x in names if not _ishidden(x)]
    return fnmatch.filter(names, pattern)

def _glob2(root_dir, dirname, include_hidden, dironly):
    return [''] + _rlistdir(root_dir, dirname, include_hidden, dironly)

def _rlistdir(root_dir, dirname, include_hidden, dironly):
    names = _listdir(root_dir, dirname, dironly)
    res = []
    for x in names:
        if not include_hidden and _ishidden(x):
            continue
        res.append(x)
        p = os.path.join(dirname, x) if dirname else x
        if _isdir(root_dir, p):
            for y in _rlistdir(root_dir, p, include_hidden, dironly):
                res.append(os.path.join(x, y))
    return res

def escape(pathname):
    out = []
    for c in pathname:
        if c in '*?[':
            out.append('[' + c + ']')
        else:
            out.append(c)
    return ''.join(out)
