import os
import io
import stat as _stat
import time as _time
import zlib

_bopen = open

REGTYPE = '0'
AREGTYPE = '\0'
LNKTYPE = '1'
SYMTYPE = '2'
CHRTYPE = '3'
BLKTYPE = '4'
DIRTYPE = '5'
FIFOTYPE = '6'
CONTTYPE = '7'
GNUTYPE_LONGNAME = 'L'
GNUTYPE_LONGLINK = 'K'
XHDTYPE = 'x'
XGLTYPE = 'g'
BLOCKSIZE = 512
RECORDSIZE = BLOCKSIZE * 20
USTAR_FORMAT = 0
GNU_FORMAT = 1
PAX_FORMAT = 2
DEFAULT_FORMAT = PAX_FORMAT
ENCODING = 'utf-8'

class TarError(Exception):
    pass

class ReadError(TarError):
    pass

class CompressionError(TarError):
    pass

class StreamError(TarError):
    pass

class ExtractError(TarError):
    pass

class HeaderError(TarError):
    pass

class FilterError(TarError):
    def __init__(self, tarinfo):
        self.tarinfo = tarinfo
        super().__init__(str(tarinfo.name))

class AbsolutePathError(FilterError):
    def __str__(self):
        return "member %r has an absolute path" % self.tarinfo.name

class OutsideDestinationError(FilterError):
    def __init__(self, tarinfo, path):
        self.tarinfo = tarinfo
        self._path = path
        TarError.__init__(self, tarinfo.name)
    def __str__(self):
        return "%r would be extracted to %r, which is outside the destination" % (self.tarinfo.name, self._path)

class SpecialFileError(FilterError):
    def __str__(self):
        return "%r is a special file" % self.tarinfo.name

class AbsoluteLinkError(FilterError):
    def __str__(self):
        return "%r is a link to an absolute path" % self.tarinfo.name

class LinkOutsideDestinationError(FilterError):
    def __init__(self, tarinfo, path):
        self.tarinfo = tarinfo
        self._path = path
        TarError.__init__(self, tarinfo.name)
    def __str__(self):
        return "%r would link to %r, which is outside the destination" % (self.tarinfo.name, self._path)

def _l1_text(s):
    return _mk_bytes(s).decode('utf-8', 'replace')

def _nts(s):
    i = s.find('\0')
    return s if i < 0 else s[:i]

def _nti(s):
    if s and ord(s[0]) in (0x80, 0xff):
        n = 0
        for c in s[1:]:
            n = (n << 8) | ord(c)
        if ord(s[0]) == 0xff:
            n -= 1 << (8 * (len(s) - 1))
        return n
    t = _nts(s).strip(' ')
    if not t:
        return 0
    try:
        return int(t, 8)
    except ValueError:
        raise HeaderError("invalid header")

def _itn(n, digits):
    if 0 <= n < 8 ** (digits - 1):
        return ('%0*o' % (digits - 1, n)) + '\0'
    out = []
    for _ in range(digits - 1):
        out.append(chr(n & 255))
        n >>= 8
    out.append(chr(0x80))
    return ''.join(reversed(out))

class TarInfo:
    def __init__(self, name=''):
        self.name = name
        self.mode = 0o644
        self.uid = 0
        self.gid = 0
        self.size = 0
        self.mtime = 0
        self.chksum = 0
        self.type = REGTYPE
        self.linkname = ''
        self.uname = ''
        self.gname = ''
        self.devmajor = 0
        self.devminor = 0
        self.offset = 0
        self.offset_data = 0
        self.pax_headers = {}

    @property
    def path(self):
        return self.name

    @path.setter
    def path(self, v):
        self.name = v

    @property
    def linkpath(self):
        return self.linkname

    def isfile(self):
        return self.type in (REGTYPE, AREGTYPE, CONTTYPE)
    isreg = isfile

    def isdir(self):
        return self.type == DIRTYPE

    def issym(self):
        return self.type == SYMTYPE

    def islnk(self):
        return self.type == LNKTYPE

    def ischr(self):
        return self.type == CHRTYPE

    def isblk(self):
        return self.type == BLKTYPE

    def isfifo(self):
        return self.type == FIFOTYPE

    def isdev(self):
        return self.type in (CHRTYPE, BLKTYPE, FIFOTYPE)

    def replace(self, name=None, mtime=None, mode=None, linkname=None, uid=None, gid=None, uname=None, gname=None, deep=True):
        n = TarInfo(self.name)
        n.__dict__.update(self.__dict__)
        if name is not None: n.name = name
        if mtime is not None: n.mtime = mtime
        if mode is not None: n.mode = mode
        if linkname is not None: n.linkname = linkname
        if uid is not None: n.uid = uid
        if gid is not None: n.gid = gid
        if uname is not None: n.uname = uname
        if gname is not None: n.gname = gname
        return n

    def __repr__(self):
        return "<%s %r at 0x7f0000000000>" % (type(self).__name__, self.name)

    def _header(self):
        name = self.name.encode('utf-8')._s
        link = self.linkname.encode('utf-8')._s
        uname = self.uname.encode('utf-8')._s
        gname = self.gname.encode('utf-8')._s
        size = self.size if self.type not in (DIRTYPE, SYMTYPE, LNKTYPE, CHRTYPE, BLKTYPE, FIFOTYPE) else 0
        prefix = ''
        fields = [
            name[:100].ljust(100, '\0'),
            _itn(self.mode & 0o7777, 8),
            _itn(self.uid, 8),
            _itn(self.gid, 8),
            _itn(size, 12),
            _itn(int(self.mtime), 12),
            '        ',
            self.type,
            link[:100].ljust(100, '\0'),
            'ustar\0' + '00',
            uname[:32].ljust(32, '\0'),
            gname[:32].ljust(32, '\0'),
            _itn(self.devmajor, 8),
            _itn(self.devminor, 8),
            prefix.ljust(155, '\0'),
        ]
        h = ''.join(fields).ljust(512, '\0')
        chk = sum([ord(c) for c in h])
        h = h[:148] + ('%06o' % chk) + '\0 ' + h[156:]
        return h

def _parse_header(block):
    if block == '\0' * 512:
        return None
    if len(block) < 512:
        raise HeaderError("truncated header")
    chk = _nti(block[148:156])
    unsigned = sum([ord(c) for c in block[:148]]) + 256 + sum([ord(c) for c in block[156:]])
    if chk != unsigned:
        raise HeaderError("bad checksum")
    ti = TarInfo()
    name = _nts(block[0:100])
    ti.mode = _nti(block[100:108])
    ti.uid = _nti(block[108:116])
    ti.gid = _nti(block[116:124])
    ti.size = _nti(block[124:136])
    ti.mtime = _nti(block[136:148])
    ti.chksum = chk
    ti.type = block[156]
    ti.linkname = _l1_text(_nts(block[157:257]))
    magic = block[257:263]
    if magic.startswith('ustar'):
        ti.uname = _l1_text(_nts(block[265:297]))
        ti.gname = _l1_text(_nts(block[297:329]))
        ti.devmajor = _nti(block[329:337])
        ti.devminor = _nti(block[337:345])
        prefix = _nts(block[345:500])
        if prefix and not magic.startswith('ustar  '):
            name = prefix + '/' + name
    ti.name = _l1_text(name)
    if ti.type == AREGTYPE and ti.name.endswith('/'):
        ti.type = DIRTYPE
    if ti.isdir():
        ti.name = ti.name.rstrip('/')
    return ti

def _parse_pax(data):
    out = {}
    i = 0
    while i < len(data):
        j = data.find(' ', i)
        if j < 0:
            break
        try:
            ln = int(data[i:j])
        except ValueError:
            break
        rec = data[j + 1:i + ln - 1]
        k, _, v = rec.partition('=')
        out[_l1_text(k)] = _l1_text(v)
        i += ln
    return out

# ---- extraction filters (PEP 706) ----
def _strip_abs(name):
    return name.lstrip('/')

def fully_trusted_filter(member, dest_path):
    return member

def tar_filter(member, dest_path):
    name = member.name
    dest_path = os.path.realpath(dest_path)
    new = {}
    if name.startswith('/'):
        name = name.lstrip('/')
        new['name'] = name
    target = os.path.realpath(os.path.join(dest_path, name))
    if os.path.commonpath([target, dest_path]) != dest_path:
        raise OutsideDestinationError(member, target)
    mode = member.mode
    if mode is not None:
        mode = mode & 0o755 if False else mode & ~0o022 & 0o7777
        mode &= ~(_stat.S_ISUID | _stat.S_ISGID)
        if member.isreg() or member.isdir():
            pass
        new['mode'] = mode
    if member.islnk() or member.issym():
        if member.issym():
            lt = os.path.join(dest_path, os.path.dirname(name), member.linkname)
        else:
            lt = os.path.join(dest_path, member.linkname)
        if member.linkname.startswith('/'):
            raise AbsoluteLinkError(member)
        lt = os.path.realpath(lt)
        if os.path.commonpath([lt, dest_path]) != dest_path:
            raise LinkOutsideDestinationError(member, lt)
    if new:
        return member.replace(**new)
    return member

def data_filter(member, dest_path):
    m = tar_filter(member, dest_path)
    if m.isdev() or m.type in (CHRTYPE, BLKTYPE, FIFOTYPE):
        raise SpecialFileError(m)
    new = {}
    if m.isreg() or m.isdir():
        mode = m.mode if m.mode is not None else 0o644
        mode = mode | 0o600 if m.isreg() else mode | 0o700
        if m.isreg() and not (m.mode & 0o100):
            mode &= ~0o111
        new['mode'] = mode & 0o7777
    new['uid'] = None
    new['gid'] = None
    new['uname'] = None
    new['gname'] = None
    n = m.replace(mode=new.get('mode', m.mode))
    return n

class TarFile:
    def __init__(self, name=None, mode='r', fileobj=None, format=None, tarinfo=None, dereference=False,
                 ignore_zeros=False, encoding=None, errors='surrogateescape', pax_headers=None, debug=None,
                 errorlevel=None, _gz=False, _gzlevel=9):
        self.name = os.fspath(name) if name is not None else None
        self.mode = mode
        self.members = []
        self._loaded = False
        self.closed = False
        self._own = False
        self._gz = _gz
        self._gzlevel = _gzlevel
        self.extraction_filter = None
        self.dereference = dereference
        self.ignore_zeros = ignore_zeros
        self.format = format if format is not None else DEFAULT_FORMAT
        if mode not in ('r', 'w', 'a', 'x'):
            raise ValueError("mode must be 'r', 'a', 'w' or 'x'")
        if fileobj is None:
            fileobj = _bopen(self.name, {'r': 'rb', 'w': 'wb', 'a': 'r+b', 'x': 'xb'}[mode])
            self._own = True
        self._f = fileobj
        if mode == 'r':
            raw = fileobj.read()._s
            if raw[:2] == '\x1f\x8b':
                try:
                    raw = zlib.decompress(_mk_bytes(raw), 31)._s
                except zlib.error as e:
                    raise ReadError("not a gzip file")
            elif raw[:3] == 'BZh' or raw[:6] == '\xfd7zXZ\0':
                raise CompressionError("bz2/xz compressed archives are not supported")
            self._data = raw
            self._pos = 0
            self._load()
        else:
            self._out = []
            if mode == 'a' and self._own:
                raw = fileobj.read()._s
                if raw:
                    self._data = raw
                    self._pos = 0
                    self._load()
                    end = len(raw)
                    # drop the end-of-archive marker
                    self._out.append(raw[:self._eof_offset])
                    fileobj.seek(0)
                    fileobj.truncate()

    def _load(self):
        d = self._data
        p = 0
        n = len(d)
        pending = {}
        longname = None
        longlink = None
        self._eof_offset = 0
        while p + 512 <= n:
            block = d[p:p + 512]
            try:
                ti = _parse_header(block)
            except HeaderError as e:
                if not self.members and not pending:
                    raise ReadError("file could not be opened successfully: " + str(e))
                break
            if ti is None:
                if self.ignore_zeros:
                    p += 512
                    continue
                self._eof_offset = p
                break
            ti.offset = p
            ti.offset_data = p + 512
            size = ti.size
            adv = 512 + ((size + 511) // 512) * 512
            if ti.type in (XHDTYPE, XGLTYPE):
                px = _parse_pax(d[p + 512:p + 512 + size])
                if ti.type == XHDTYPE:
                    pending.update(px)
                p += adv
                continue
            if ti.type == GNUTYPE_LONGNAME:
                longname = _l1_text(_nts(d[p + 512:p + 512 + size]))
                p += adv
                continue
            if ti.type == GNUTYPE_LONGLINK:
                longlink = _l1_text(_nts(d[p + 512:p + 512 + size]))
                p += adv
                continue
            if longname is not None:
                ti.name = longname
                longname = None
            if longlink is not None:
                ti.linkname = longlink
                longlink = None
            if pending:
                if 'path' in pending:
                    ti.name = pending['path']
                if 'linkpath' in pending:
                    ti.linkname = pending['linkpath']
                if 'size' in pending:
                    ti.size = int(pending['size'])
                    size = ti.size
                    adv = 512 + ((size + 511) // 512) * 512
                if 'mtime' in pending:
                    ti.mtime = float(pending['mtime'])
                if 'uid' in pending:
                    ti.uid = int(pending['uid'])
                if 'gid' in pending:
                    ti.gid = int(pending['gid'])
                if 'uname' in pending:
                    ti.uname = pending['uname']
                if 'gname' in pending:
                    ti.gname = pending['gname']
                ti.pax_headers = pending
                pending = {}
            if ti.isdir():
                ti.name = ti.name.rstrip('/')
            self.members.append(ti)
            p += adv
        else:
            self._eof_offset = p
        if not self._eof_offset:
            self._eof_offset = min(p, n)

    def getmembers(self):
        return list(self.members)

    def getnames(self):
        return [m.name for m in self.members]

    def getmember(self, name):
        for m in reversed(self.members):
            if m.name == name:
                return m
        raise KeyError("filename %r not found" % name)

    def __iter__(self):
        return iter(list(self.members))

    def __len__(self):
        return len(self.members)

    def __contains__(self, name):
        try:
            self.getmember(name)
            return True
        except KeyError:
            return False

    def next(self):
        return None

    def list(self, verbose=True, *, members=None):
        for m in (members if members is not None else self.members):
            if verbose:
                print("%s %s/%s %10d %s %s" % (_stat.filemode(m.mode | {DIRTYPE: 0o040000, SYMTYPE: 0o120000}.get(m.type, 0o100000)),
                      m.uname or m.uid, m.gname or m.gid, m.size, _time.strftime("%Y-%m-%d %H:%M:%S", _time.gmtime(m.mtime)), m.name + ('/' if m.isdir() else '')))
            else:
                print(m.name + ('/' if m.isdir() else ''))

    def extractfile(self, member):
        if isinstance(member, str):
            member = self.getmember(member)
        if member.isreg():
            return io.BytesIO(_mk_bytes(self._data[member.offset_data:member.offset_data + member.size]))
        if member.islnk() or member.issym():
            return self.extractfile(self.getmember(member.linkname))
        return None

    def _get_filter(self, filter):
        if filter is None:
            filter = self.extraction_filter
            if filter is None:
                return data_filter
        if callable(filter):
            return filter
        return {'fully_trusted': fully_trusted_filter, 'tar': tar_filter, 'data': data_filter}[filter]

    def extract(self, member, path='', set_attrs=True, *, numeric_owner=False, filter=None):
        if isinstance(member, str):
            member = self.getmember(member)
        f = self._get_filter(filter)
        if path == '' or path is None:
            path = '.'
        path = os.fspath(path)
        m = f(member, path)
        if m is None:
            return
        self._extract_one(m, path, member, set_attrs)

    def _extract_one(self, m, path, orig, set_attrs):
        target = os.path.join(path, m.name)
        d = os.path.dirname(target)
        if d and not os.path.isdir(d):
            os.makedirs(d, exist_ok=True)
        if m.isdir():
            if not os.path.isdir(target):
                os.makedirs(target, exist_ok=True)
            if set_attrs and m.mode is not None:
                os.chmod(target, m.mode & 0o7777)
            return
        if m.isreg():
            if os.path.lexists(target):
                os.unlink(target)
            with _bopen(target, 'wb') as f:
                f.write(_mk_bytes(self._data[orig.offset_data:orig.offset_data + orig.size]))
            if set_attrs:
                if m.mode is not None:
                    os.chmod(target, m.mode & 0o7777)
                try:
                    os.utime(target, (m.mtime, m.mtime))
                except OSError:
                    pass
            return
        if m.issym():
            if os.path.lexists(target):
                os.unlink(target)
            os.symlink(m.linkname, target)
            return
        if m.islnk():
            if os.path.lexists(target):
                os.unlink(target)
            src = os.path.join(path, m.linkname)
            try:
                os.link(src, target)
            except OSError:
                import shutil
                shutil.copyfile(src, target)
            return
        raise ExtractError("unsupported member type %r for %r" % (m.type, m.name))

    def extractall(self, path='.', members=None, *, numeric_owner=False, filter=None):
        f = self._get_filter(filter)
        if path == '' or path is None:
            path = '.'
        path = os.fspath(path)
        os.makedirs(path, exist_ok=True)
        dirs = []
        for orig in (members if members is not None else self.members):
            m = f(orig, path)
            if m is None:
                continue
            self._extract_one(m, path, orig, False)
            if orig.isdir():
                dirs.append((os.path.join(path, m.name), m))
            elif m.isreg() and m.mode is not None:
                os.chmod(os.path.join(path, m.name), m.mode & 0o7777)
                try:
                    os.utime(os.path.join(path, m.name), (m.mtime, m.mtime))
                except OSError:
                    pass
        for t, m in reversed(dirs):
            if m.mode is not None:
                os.chmod(t, m.mode & 0o7777)

    def gettarinfo(self, name=None, arcname=None, fileobj=None):
        if arcname is None:
            arcname = name
        st = os.lstat(name)
        ti = TarInfo(arcname.replace(os.sep, '/').lstrip('/'))
        ti.mode = _stat.S_IMODE(st.st_mode)
        ti.uid = 0
        ti.gid = 0
        ti.mtime = int(st.st_mtime)
        if _stat.S_ISDIR(st.st_mode):
            ti.type = DIRTYPE
        elif _stat.S_ISLNK(st.st_mode):
            ti.type = SYMTYPE
            ti.linkname = os.readlink(name)
        elif _stat.S_ISREG(st.st_mode):
            ti.type = REGTYPE
            ti.size = st.st_size
        else:
            return None
        return ti

    def _emit(self, ti, data_l1):
        name = ti.name + ('/' if ti.isdir() else '')
        nb = name.encode('utf-8')._s
        lb = ti.linkname.encode('utf-8')._s
        if len(nb) > 100 or len(lb) > 100 or any(ord(c) > 127 for c in nb):
            recs = []
            for k, v in (('path', name), ('linkpath', ti.linkname)):
                if (k == 'path' and (len(nb) > 100 or any(ord(c) > 127 for c in nb))) or (k == 'linkpath' and len(lb) > 100):
                    kv = k.encode('utf-8')._s + '=' + v.encode('utf-8')._s + '\n'
                    ln = len(kv) + 3
                    while len(str(ln)) + 1 + len(kv) + 0 != ln - 0 and False:
                        ln += 1
                    ln = len(kv) + 1 + len(str(len(kv) + 1 + len(str(len(kv) + 2))))
                    rec = str(ln) + ' ' + kv
                    while len(rec) != ln:
                        ln = len(rec)
                        rec = str(ln) + ' ' + kv
                    recs.append(rec)
            payload = ''.join(recs)
            px = TarInfo('PaxHeader/' + ti.name[:80])
            px.type = XHDTYPE
            px.size = len(payload)
            px.mode = 0o644
            px.mtime = int(ti.mtime)
            self._out.append(px._header())
            self._out.append(payload + '\0' * ((-len(payload)) % 512))
        h = TarInfo(ti.name + ('/' if ti.isdir() else ''))
        h.__dict__.update(ti.__dict__)
        h.name = ti.name + ('/' if ti.isdir() else '')
        self._out.append(h._header())
        if data_l1:
            self._out.append(data_l1 + '\0' * ((-len(data_l1)) % 512))

    def addfile(self, tarinfo, fileobj=None):
        data = ''
        if fileobj is not None and tarinfo.size:
            raw = fileobj.read(tarinfo.size)
            data = raw._s
            if len(data) != tarinfo.size:
                raise OSError("unexpected end of data")
        self._emit(tarinfo, data)
        self.members.append(tarinfo)

    def add(self, name, arcname=None, recursive=True, *, filter=None):
        name = os.fspath(name)
        if arcname is None:
            arcname = name
        ti = self.gettarinfo(name, arcname)
        if ti is None:
            return
        if filter is not None:
            ti = filter(ti)
            if ti is None:
                return
        if ti.isreg():
            with _bopen(name, 'rb') as f:
                self.addfile(ti, f)
        elif ti.isdir():
            self.addfile(ti)
            if recursive:
                for n in sorted(os.listdir(name)):
                    self.add(os.path.join(name, n), os.path.join(arcname, n), recursive, filter=filter)
        else:
            self.addfile(ti)

    def close(self):
        if self.closed:
            return
        self.closed = True
        if self.mode in ('w', 'a', 'x'):
            body = ''.join(self._out) + '\0' * 1024
            body += '\0' * ((-len(body)) % RECORDSIZE)
            data = _mk_bytes(body)
            if self._gz:
                data = zlib.compress(data, self._gzlevel, 31)
            self._f.write(data)
        if self._own:
            self._f.close()

    def __enter__(self):
        return self

    def __exit__(self, *a):
        self.close()
        return False

def open(name=None, mode='r', fileobj=None, bufsize=10240, **kwargs):
    gz = False
    base = mode
    if ':' in mode:
        base, comp = mode.split(':', 1)
        if comp == 'gz':
            gz = True
        elif comp in ('*', ''):
            pass
        elif comp in ('bz2', 'xz'):
            raise CompressionError("%s compression is not supported" % comp)
        else:
            raise ValueError("undiscernible mode")
    elif '|' in mode:
        base, comp = mode.split('|', 1)
        gz = comp == 'gz'
    if base == 'w' and fileobj is None and name is None:
        raise ValueError("nothing to open")
    lvl = kwargs.pop('compresslevel', 9)
    return TarFile(name, base, fileobj, _gz=gz, _gzlevel=lvl, **kwargs)

def is_tarfile(name):
    try:
        t = open(name)
        t.close()
        return True
    except (TarError, OSError):
        return False

TarFile.open = staticmethod(open)
