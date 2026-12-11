import os
import zlib
import io
import time as _time

ZIP_STORED = 0
ZIP_DEFLATED = 8
ZIP_BZIP2 = 12
ZIP_LZMA = 14
ZIP64_LIMIT = (1 << 31) - 1

class BadZipFile(Exception):
    pass

BadZipfile = BadZipFile

class LargeZipFile(Exception):
    pass

def _u16(s, i):
    return ord(s[i]) | (ord(s[i + 1]) << 8)

def _u32(s, i):
    return ord(s[i]) | (ord(s[i + 1]) << 8) | (ord(s[i + 2]) << 16) | (ord(s[i + 3]) << 24)

def _p16(v):
    return chr(v & 255) + chr((v >> 8) & 255)

def _p32(v):
    return chr(v & 255) + chr((v >> 8) & 255) + chr((v >> 16) & 255) + chr((v >> 24) & 255)

def _dec_name(l1, flags):
    return _mk_bytes(l1).decode('utf-8' if flags & 0x800 else 'cp437' if False else 'utf-8', 'replace')

class ZipInfo:
    def __init__(self, filename='NoName', date_time=(1980, 1, 1, 0, 0, 0)):
        self.filename = filename
        self.date_time = date_time
        self.compress_type = ZIP_STORED
        self.comment = b''
        self.extra = b''
        self.create_system = 3
        self.create_version = 20
        self.extract_version = 20
        self.flag_bits = 0
        self.volume = 0
        self.internal_attr = 0
        self.external_attr = 0
        self.header_offset = 0
        self.CRC = 0
        self.compress_size = 0
        self.file_size = 0

    def is_dir(self):
        return self.filename.endswith('/')

    def __repr__(self):
        return "<ZipInfo filename=%r file_size=%d>" % (self.filename, self.file_size)

    @classmethod
    def from_file(cls, filename, arcname=None, *, strict_timestamps=True):
        st = os.stat(filename)
        isdir = os.path.isdir(filename)
        if arcname is None:
            arcname = filename
        arcname = os.path.normpath(os.path.splitdrive(arcname)[1])
        while arcname[0:1] == '/':
            arcname = arcname[1:]
        if isdir:
            arcname += '/'
        t = _time.localtime(st.st_mtime)
        zi = cls(arcname, (t[0], t[1], t[2], t[3], t[4], t[5]))
        zi.external_attr = (st.st_mode & 0xFFFF) << 16
        if isdir:
            zi.external_attr |= 0x10
            zi.file_size = 0
        else:
            zi.file_size = st.st_size
        return zi

def _dos_time(dt):
    y, mo, d, h, mi, s = dt
    return ((h << 11) | (mi << 5) | (s // 2)) & 0xFFFF, (((y - 1980) << 9) | (mo << 5) | d) & 0xFFFF

def is_zipfile(f):
    try:
        if hasattr(f, 'read'):
            pos = f.tell()
            data = f.read()
            f.seek(pos)
        else:
            with open(f, 'rb') as fh:
                data = fh.read()
        return data._s.rfind('PK\x05\x06') >= 0
    except OSError:
        return False

class ZipExtFile(io.BytesIO):
    pass

class ZipFile:
    def __init__(self, file, mode='r', compression=ZIP_STORED, allowZip64=True, compresslevel=None, *, strict_timestamps=True, metadata_encoding=None):
        self.mode = mode
        self.compression = compression
        self.compresslevel = compresslevel if compresslevel is not None else -1
        self.filelist = []
        self.NameToInfo = {}
        self.comment = b''
        self._own = False
        self.debug = 0
        self.filename = file if isinstance(file, (str,)) else (str(file) if hasattr(file, '__fspath__') else getattr(file, 'name', None))
        if hasattr(file, '__fspath__'):
            file = os.fspath(file)
        if isinstance(file, str):
            self._own = True
            self._fp = open(file, {'r': 'rb', 'w': 'wb', 'a': 'ab', 'x': 'xb'}[mode] if mode != 'a' else 'rb')
            if mode == 'a':
                self._fp.close()
                self._fp = open(file, 'rb')
        else:
            self._fp = file
        self._data = None
        self._out = None
        if mode == 'r':
            self._data = self._fp.read()._s
            self._read_dir()
        elif mode in ('w', 'x'):
            self._out = []
            self._outlen = 0
        elif mode == 'a':
            self._data = self._fp.read()._s
            try:
                self._read_dir()
            except BadZipFile:
                self.filelist = []
            if self._own:
                self._fp.close()
                self._fp = open(file, 'wb')
            self._out = []
            self._outlen = 0
            for zi in list(self.filelist):
                # rewrite existing entries verbatim
                raw = self._raw_entry(zi)
                zi._old_hdr = self._outlen
                self._out.append(raw)
                self._outlen += len(raw)
                zi.header_offset = zi._old_hdr
        else:
            raise ValueError("ZipFile requires mode 'r', 'w', 'x', or 'a'")

    def _read_dir(self):
        d = self._data
        i = d.rfind('PK\x05\x06')
        if i < 0:
            raise BadZipFile("File is not a zip file")
        n = _u16(d, i + 10)
        cdsize = _u32(d, i + 12)
        cdoff = _u32(d, i + 16)
        clen = _u16(d, i + 20)
        self.comment = _mk_bytes(d[i + 22:i + 22 + clen])
        if cdoff == 0xFFFFFFFF or n == 0xFFFF:
            j = d.rfind('PK\x06\x07', 0, i)
            if j >= 0:
                z64 = _u32(d, j + 8) | (_u32(d, j + 12) << 32)
                n = _u32(d, z64 + 32)
                cdoff = _u32(d, z64 + 48)
        p = cdoff
        for _ in range(n):
            if d[p:p + 4] != 'PK\x01\x02':
                raise BadZipFile("Bad magic number for central directory")
            flags = _u16(d, p + 8)
            zi = ZipInfo()
            zi.create_version = ord(d[p + 4])
            zi.create_system = ord(d[p + 5])
            zi.extract_version = ord(d[p + 6])
            zi.flag_bits = flags
            zi.compress_type = _u16(d, p + 10)
            t = _u16(d, p + 12)
            dt = _u16(d, p + 14)
            zi.date_time = (((dt >> 9) & 127) + 1980, (dt >> 5) & 15, dt & 31, t >> 11, (t >> 5) & 63, (t & 31) * 2)
            zi.CRC = _u32(d, p + 16)
            zi.compress_size = _u32(d, p + 20)
            zi.file_size = _u32(d, p + 24)
            nl = _u16(d, p + 28)
            el = _u16(d, p + 30)
            cl = _u16(d, p + 32)
            zi.internal_attr = _u16(d, p + 36)
            zi.external_attr = _u32(d, p + 38)
            zi.header_offset = _u32(d, p + 42)
            zi.filename = _dec_name(d[p + 46:p + 46 + nl], flags | 0x800)
            zi.extra = _mk_bytes(d[p + 46 + nl:p + 46 + nl + el])
            zi.comment = _mk_bytes(d[p + 46 + nl + el:p + 46 + nl + el + cl])
            ex = d[p + 46 + nl:p + 46 + nl + el]
            q = 0
            while q + 4 <= len(ex):
                tag = _u16(ex, q)
                sz = _u16(ex, q + 2)
                if tag == 1:
                    r = q + 4
                    if zi.file_size == 0xFFFFFFFF:
                        zi.file_size = _u32(ex, r) | (_u32(ex, r + 4) << 32)
                        r += 8
                    if zi.compress_size == 0xFFFFFFFF:
                        zi.compress_size = _u32(ex, r) | (_u32(ex, r + 4) << 32)
                        r += 8
                    if zi.header_offset == 0xFFFFFFFF:
                        zi.header_offset = _u32(ex, r) | (_u32(ex, r + 4) << 32)
                q += 4 + sz
            self.filelist.append(zi)
            self.NameToInfo[zi.filename] = zi
            p += 46 + nl + el + cl

    def namelist(self):
        return [z.filename for z in self.filelist]

    def infolist(self):
        return list(self.filelist)

    def getinfo(self, name):
        zi = self.NameToInfo.get(name)
        if zi is None:
            raise KeyError("There is no item named %r in the archive" % name)
        return zi

    def printdir(self, file=None):
        print("%-46s %19s %12s" % ("File Name", "Modified    ", "Size"), file=file)
        for zi in self.filelist:
            print("%-46s %s %12d" % (zi.filename, "%d-%02d-%02d %02d:%02d:%02d" % zi.date_time, zi.file_size), file=file)

    def read(self, name, pwd=None):
        zi = name if isinstance(name, ZipInfo) else self.getinfo(name)
        d = self._data
        if d is None:
            raise ValueError("Attempt to read ZIP archive that was already closed")
        o = zi.header_offset
        if d[o:o + 4] != 'PK\x03\x04':
            raise BadZipFile("Bad magic number for file header")
        nl = _u16(d, o + 26)
        el = _u16(d, o + 28)
        start = o + 30 + nl + el
        raw = d[start:start + zi.compress_size]
        if zi.flag_bits & 1:
            raise NotImplementedError("encrypted zip members are not supported")
        if zi.compress_type == ZIP_STORED:
            out = raw
        elif zi.compress_type == ZIP_DEFLATED:
            out = zlib.decompress(_mk_bytes(raw), -15)._s
        else:
            raise NotImplementedError("compression type %d (%s) is not supported" % (zi.compress_type, 'bzip2' if zi.compress_type == 12 else 'lzma' if zi.compress_type == 14 else 'unknown'))
        if zlib.crc32(_mk_bytes(out)) != zi.CRC:
            raise BadZipFile("Bad CRC-32 for file %r" % zi.filename)
        return _mk_bytes(out)

    def open(self, name, mode='r', pwd=None, *, force_zip64=False):
        if mode == 'r':
            return ZipExtFile(self.read(name))
        if mode == 'w':
            return _ZipWriteFile(self, name)
        raise ValueError('open() requires mode "r" or "w"')

    def testzip(self):
        for zi in self.filelist:
            try:
                self.read(zi)
            except BadZipFile:
                return zi.filename
        return None

    def _safe_target(self, member, path):
        name = member.filename if isinstance(member, ZipInfo) else member
        parts = [p for p in name.replace('\\', '/').split('/') if p not in ('', '.')]
        parts = [p for p in parts if p != '..']
        return os.path.join(path, *parts) if parts else path

    def extract(self, member, path=None, pwd=None):
        zi = member if isinstance(member, ZipInfo) else self.getinfo(member)
        if path is None:
            path = os.getcwd()
        path = os.fspath(path)
        target = self._safe_target(zi, path)
        if zi.is_dir():
            os.makedirs(target, exist_ok=True)
            return target
        d = os.path.dirname(target)
        if d:
            os.makedirs(d, exist_ok=True)
        with open(target, 'wb') as f:
            f.write(self.read(zi))
        mode = (zi.external_attr >> 16) & 0o7777
        if zi.create_system == 3 and mode:
            try:
                os.chmod(target, mode)
            except OSError:
                pass
        return target

    def extractall(self, path=None, members=None, pwd=None):
        if members is None:
            members = self.filelist
        for m in members:
            self.extract(m, path, pwd)

    def setpassword(self, pwd):
        pass

    # ---- writing ----
    def _raw_entry(self, zi):
        d = self._data
        o = zi.header_offset
        nl = _u16(d, o + 26)
        el = _u16(d, o + 28)
        return d[o:o + 30 + nl + el + zi.compress_size]

    def _add(self, zi, data_l1):
        if self._out is None:
            raise ValueError("write() requires mode 'w', 'x', or 'a'")
        crc = zlib.crc32(_mk_bytes(data_l1))
        comp = zi.compress_type
        if comp == ZIP_DEFLATED and data_l1:
            cdata = zlib.compress(_mk_bytes(data_l1), self.compresslevel, -15)._s
        else:
            comp = ZIP_STORED
            cdata = data_l1
        zi.compress_type = comp
        zi.CRC = crc
        zi.file_size = len(data_l1)
        zi.compress_size = len(cdata)
        zi.header_offset = self._outlen
        name = zi.filename.encode('utf-8')._s
        flags = 0x800 if any(ord(c) > 127 for c in zi.filename) else 0
        zi.flag_bits = flags
        t, dd = _dos_time(zi.date_time)
        hdr = ('PK\x03\x04' + _p16(20) + _p16(flags) + _p16(comp) + _p16(t) + _p16(dd) + _p32(crc) +
               _p32(len(cdata)) + _p32(len(data_l1)) + _p16(len(name)) + _p16(0) + name)
        self._out.append(hdr)
        self._out.append(cdata)
        self._outlen += len(hdr) + len(cdata)
        self.filelist.append(zi)
        self.NameToInfo[zi.filename] = zi

    def write(self, filename, arcname=None, compress_type=None, compresslevel=None):
        filename = os.fspath(filename)
        zi = ZipInfo.from_file(filename, arcname)
        zi.compress_type = self.compression if compress_type is None else compress_type
        if zi.is_dir():
            zi.compress_type = ZIP_STORED
            self._add(zi, '')
        else:
            with open(filename, 'rb') as f:
                self._add(zi, f.read()._s)

    def writestr(self, zinfo_or_arcname, data, compress_type=None, compresslevel=None):
        if isinstance(data, str):
            data = data.encode('utf-8')
        if isinstance(zinfo_or_arcname, ZipInfo):
            zi = zinfo_or_arcname
            if compress_type is not None:
                zi.compress_type = compress_type
        else:
            t = _time.localtime()
            zi = ZipInfo(zinfo_or_arcname, (t[0], t[1], t[2], t[3], t[4], t[5]))
            zi.compress_type = self.compression if compress_type is None else compress_type
            zi.external_attr = 0o600 << 16
        self._add(zi, data._s)

    def mkdir(self, zinfo_or_directory_name, mode=0o777):
        name = zinfo_or_directory_name
        if not name.endswith('/'):
            name += '/'
        t = _time.localtime()
        zi = ZipInfo(name, (t[0], t[1], t[2], t[3], t[4], t[5]))
        zi.external_attr = (0o40000 | mode) << 16 | 0x10
        self._add(zi, '')

    def close(self):
        if self._fp is None:
            return
        if self._out is not None:
            cd = []
            start = self._outlen
            for zi in self.filelist:
                name = zi.filename.encode('utf-8')._s
                t, dd = _dos_time(zi.date_time)
                cd.append('PK\x01\x02' + chr(20) + chr(3) + _p16(20) + _p16(zi.flag_bits) + _p16(zi.compress_type) + _p16(t) + _p16(dd) +
                          _p32(zi.CRC) + _p32(zi.compress_size) + _p32(zi.file_size) + _p16(len(name)) + _p16(0) + _p16(0) +
                          _p16(0) + _p16(zi.internal_attr) + _p32(zi.external_attr) + _p32(zi.header_offset) + name)
            cdata = ''.join(cd)
            end = 'PK\x05\x06' + _p16(0) + _p16(0) + _p16(len(self.filelist)) + _p16(len(self.filelist)) + _p32(len(cdata)) + _p32(start) + _p16(len(self.comment))
            self._fp.write(_mk_bytes(''.join(self._out) + cdata + end))
            self._out = None
        if self._own:
            self._fp.close()
        self._fp = None
        self._data = None

    def __enter__(self):
        return self

    def __exit__(self, *a):
        self.close()
        return False

class _ZipWriteFile:
    def __init__(self, zf, name):
        self._zf = zf
        self._name = name
        self._b = io.BytesIO()
    def write(self, d):
        return self._b.write(d)
    def close(self):
        self._zf.writestr(self._name, self._b.getvalue())
    def __enter__(self):
        return self
    def __exit__(self, *a):
        self.close()
        return False

class Path:
    def __init__(self, root, at=''):
        self.root = root if isinstance(root, ZipFile) else ZipFile(root)
        self.at = at
    def read_text(self, encoding='utf-8'):
        return self.root.read(self.at).decode(encoding)
    def read_bytes(self):
        return self.root.read(self.at)
