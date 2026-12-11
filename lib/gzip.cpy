import zlib
import io
import os
import time as _time

_bopen = open

class BadGzipFile(OSError):
    pass

def compress(data, compresslevel=9, *, mtime=None):
    return zlib.compress(data, compresslevel, 31)

def decompress(data):
    try:
        return zlib.decompress(data, 31)
    except zlib.error as e:
        raise BadGzipFile("Not a gzipped file (%s)" % e)

class GzipFile:
    def __init__(self, filename=None, mode=None, compresslevel=9, fileobj=None, mtime=None):
        mode = mode or 'rb'
        self.mode = mode
        self.name = filename if isinstance(filename, str) else getattr(fileobj, 'name', '')
        self._lvl = compresslevel
        self._own = False
        self.closed = False
        if fileobj is None:
            fileobj = _bopen(filename, 'rb' if mode.startswith('r') else mode.replace('t', '') if 'b' in mode else mode + 'b')
            self._own = True
        self._f = fileobj
        self._pos = 0
        if mode.startswith('r'):
            raw = fileobj.read()
            try:
                self._data = zlib.decompress(raw, 31)
            except zlib.error as e:
                raise BadGzipFile("Not a gzipped file")
        else:
            self._buf = io.BytesIO()

    def read(self, n=-1):
        if n is None or n < 0:
            r = self._data[self._pos:]
        else:
            r = self._data[self._pos:self._pos + n]
        self._pos += len(r)
        return r

    def readline(self):
        i = self._data.find(b'\n', self._pos)
        end = len(self._data) if i < 0 else i + 1
        r = self._data[self._pos:end]
        self._pos = end
        return r

    def readlines(self):
        out = []
        while True:
            l = self.readline()
            if not l:
                break
            out.append(l)
        return out

    def __iter__(self):
        return iter(self.readlines())

    def peek(self, n=1):
        return self._data[self._pos:self._pos + n]

    def seek(self, pos, whence=0):
        if whence == 0:
            self._pos = pos
        elif whence == 1:
            self._pos += pos
        else:
            self._pos = len(self._data) + pos
        return self._pos

    def tell(self):
        return self._pos

    def write(self, data):
        if isinstance(data, str):
            raise TypeError("a bytes-like object is required, not 'str'")
        self._buf.write(data)
        return len(data)

    def flush(self):
        pass

    def readable(self):
        return self.mode.startswith('r')

    def writable(self):
        return not self.mode.startswith('r')

    def close(self):
        if self.closed:
            return
        self.closed = True
        if not self.mode.startswith('r'):
            self._f.write(zlib.compress(self._buf.getvalue(), self._lvl, 31))
        if self._own:
            self._f.close()

    def __enter__(self):
        return self

    def __exit__(self, *a):
        self.close()
        return False

def open(filename, mode='rb', compresslevel=9, encoding=None, errors=None, newline=None):
    gz_mode = mode.replace('t', '')
    if hasattr(filename, 'read') or hasattr(filename, 'write'):
        g = GzipFile(None, gz_mode, compresslevel, filename)
    else:
        g = GzipFile(os.fspath(filename), gz_mode, compresslevel)
    if 't' in mode:
        if gz_mode.startswith('r'):
            return io.StringIO(g.read().decode(encoding or 'utf-8'))
        raise NotImplementedError("text-mode gzip writing")
    return g
