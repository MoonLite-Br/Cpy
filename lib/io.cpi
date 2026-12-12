class UnsupportedOperation(OSError, ValueError):
    pass

class IOBase:
    pass

class StringIO(IOBase):
    def __init__(self, initial_value='', newline='\n'):
        self._buf = initial_value
        self._pos = 0
        self.closed = False
    def _chk(self):
        if self.closed:
            raise ValueError('I/O operation on closed file')
    def write(self, s):
        self._chk()
        if not isinstance(s, str):
            raise TypeError('string argument expected, got ' + repr(type(s).__name__))
        b = self._buf
        if self._pos == len(b):
            self._buf = b + s
        else:
            if self._pos > len(b):
                b = b + '\0' * (self._pos - len(b))
            self._buf = b[:self._pos] + s + b[self._pos + len(s):]
        self._pos += len(s)
        return len(s)
    def writelines(self, lines):
        for l in lines:
            self.write(l)
    def read(self, n=-1):
        self._chk()
        if n is None or n < 0:
            r = self._buf[self._pos:]
        else:
            r = self._buf[self._pos:self._pos + n]
        self._pos += len(r)
        return r
    def readline(self, size=-1):
        self._chk()
        i = self._buf.find('\n', self._pos)
        end = len(self._buf) if i < 0 else i + 1
        if size is not None and size >= 0 and self._pos + size < end:
            end = self._pos + size
        r = self._buf[self._pos:end]
        self._pos = end
        return r
    def readlines(self, hint=-1):
        out = []
        while True:
            l = self.readline()
            if not l:
                break
            out.append(l)
        return out
    def seek(self, pos, whence=0):
        self._chk()
        if whence == 0:
            self._pos = pos
        elif whence == 1:
            self._pos += pos
        else:
            self._pos = len(self._buf) + pos
        return self._pos
    def tell(self):
        self._chk()
        return self._pos
    def getvalue(self):
        self._chk()
        return self._buf
    def truncate(self, size=None):
        if size is None:
            size = self._pos
        self._buf = self._buf[:size]
        return size
    def flush(self):
        pass
    def close(self):
        self.closed = True
    def readable(self):
        return True
    def writable(self):
        return True
    def seekable(self):
        return True
    def isatty(self):
        return False
    def __iter__(self):
        return self
    def __next__(self):
        l = self.readline()
        if not l:
            raise StopIteration
        return l
    def __enter__(self):
        return self
    def __exit__(self, *a):
        self.close()
        return False

class TextIOWrapper(IOBase):
    pass


class BytesIO(IOBase):
    def __init__(self, initial_bytes=b''):
        self._buf = initial_bytes._s if initial_bytes else ''
        self._pos = 0
        self.closed = False
    def _chk(self):
        if self.closed:
            raise ValueError('I/O operation on closed file.')
    def write(self, b):
        self._chk()
        s = getattr(b, '_s', None)
        if s is None:
            raise TypeError("a bytes-like object is required, not '%s'" % type(b).__name__)
        buf = self._buf
        if self._pos == len(buf):
            self._buf = buf + s
        else:
            if self._pos > len(buf):
                buf = buf + '\0' * (self._pos - len(buf))
            self._buf = buf[:self._pos] + s + buf[self._pos + len(s):]
        self._pos += len(s)
        return len(s)
    def read(self, n=-1):
        self._chk()
        if n is None or n < 0:
            r = self._buf[self._pos:]
        else:
            r = self._buf[self._pos:self._pos + n]
        self._pos += len(r)
        return _mk_bytes(r)
    read1 = read
    def readline(self, size=-1):
        self._chk()
        i = self._buf.find('\n', self._pos)
        end = len(self._buf) if i < 0 else i + 1
        if size is not None and size >= 0 and self._pos + size < end:
            end = self._pos + size
        r = self._buf[self._pos:end]
        self._pos = end
        return _mk_bytes(r)
    def readlines(self, hint=-1):
        out = []
        while True:
            l = self.readline()
            if not l:
                break
            out.append(l)
        return out
    def readinto(self, b):
        d = self.read(len(b))
        b[:len(d)] = d
        return len(d)
    def getvalue(self):
        self._chk()
        return _mk_bytes(self._buf)
    def getbuffer(self):
        return _mk_bytes(self._buf)
    def seek(self, pos, whence=0):
        self._chk()
        if whence == 0:
            self._pos = pos
        elif whence == 1:
            self._pos += pos
        else:
            self._pos = len(self._buf) + pos
        return self._pos
    def tell(self):
        self._chk()
        return self._pos
    def truncate(self, size=None):
        if size is None:
            size = self._pos
        self._buf = self._buf[:size]
        return size
    def close(self):
        self.closed = True
    def flush(self):
        pass
    def readable(self):
        return True
    def writable(self):
        return True
    def seekable(self):
        return True
    def __enter__(self):
        return self
    def __exit__(self, *a):
        self.close()
        return False
    def __iter__(self):
        return self
    def __next__(self):
        l = self.readline()
        if not l:
            raise StopIteration
        return l

SEEK_SET = 0
SEEK_CUR = 1
SEEK_END = 2
DEFAULT_BUFFER_SIZE = 8192
TextIOWrapper = StringIO
BufferedReader = BytesIO
BufferedWriter = BytesIO
RawIOBase = IOBase
BufferedIOBase = IOBase
TextIOBase = IOBase

def open(file, mode='r', *args, **kwargs):
    import builtins
    return builtins.open(file, mode)
