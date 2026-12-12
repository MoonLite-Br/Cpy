# ffi - call C libraries from cpy (dlopen/dlsym).  ctypes-like but small.
#
#   libm = ffi.CDLL('libm.so.6')
#   cos = libm.func('cos', 'f64', ['f64'])      # name, restype, argtypes
#   cos(0.0)                                      # 1.0
#   libc = ffi.CDLL()                             # the process itself (libc, libm, ...)
#   libc.strlen.argtypes = ['str']; libc.strlen.restype = 'u64'   # ctypes style also works
#
# types: void i8 u8 i16 u16 i32 u32 i64 u64 f32 f64 ptr str bytes bool (+ C names: int long size_t char float double)
# limits: <= 6 int/pointer args and <= 8 float args, no struct-by-value, no variadics, no callbacks.
import _ffi
import struct as _struct

POINTER_SIZE = _ffi.ptrsize()
NULL = 0

class FFIError(OSError):
    pass

class Func:
    def __init__(self, lib, name, addr, restype='i32', argtypes=None):
        self._lib = lib
        self.name = name
        self.addr = addr
        self.restype = restype
        self.argtypes = argtypes

    def __call__(self, *args):
        ats = self.argtypes
        if ats is None:
            ats = []
            for a in args:
                if isinstance(a, float):
                    ats.append('f64')
                elif isinstance(a, str):
                    ats.append('str')
                elif isinstance(a, bytes):
                    ats.append('bytes')
                elif isinstance(a, Buffer):
                    ats.append('ptr')
                else:
                    ats.append('i64')
        args = [_conv(x) for x in args]
        r = _ffi.call(self.addr, self.restype, list(ats), args)
        if self.restype == 'str' and r is not None:
            return _ffi_decode(r)
        return r

    def __repr__(self):
        return '<ffi.Func %s at 0x%x>' % (self.name, self.addr)

def _conv(x):
    if isinstance(x, Buffer):
        return x.addr
    if isinstance(x, bytes):
        return x.decode('latin-1')
    return x

def _ffi_decode(l1):
    r = _l1_to_str(l1)
    return r if r is not None else l1

class CDLL:
    def __init__(self, name=None, mode=None):
        self.name = name
        self._h = _ffi.dlopen(name, False)
        self._funcs = {}

    def func(self, name, restype='i32', argtypes=None):
        addr = _ffi.dlsym(self._h, name)
        if not addr:
            raise AttributeError("symbol %r not found in %s" % (name, self.name or '<process>'))
        return Func(self, name, addr, restype, argtypes)

    def __getattr__(self, name):
        if name.startswith('__'):
            raise AttributeError(name)
        f = self._funcs.get(name)
        if f is None:
            f = self.func(name)
            self._funcs[name] = f
        return f

    def has(self, name):
        return _ffi.dlsym(self._h, name) != 0

    def symbol(self, name):
        return _ffi.dlsym(self._h, name)

    def close(self):
        _ffi.dlclose(self._h)

def find_library(name):
    """Try the usual shared-object names; returns a loadable name or None."""
    cands = ['lib%s.so' % name, 'lib%s.so.6' % name, 'lib%s.so.1' % name, 'lib%s.so.0' % name,
             'lib%s.so.3' % name, 'lib%s.so.2' % name, 'lib%s.dylib' % name]
    for c in cands:
        try:
            h = _ffi.dlopen(c, False)
            _ffi.dlclose(h)
            return c
        except OSError:
            pass
    return None

def load(name, restricted=False):
    """CDLL for 'libm' / 'm' / a path.  Raises FFIError if not found."""
    if '/' in name or name.endswith('.so') or '.so.' in name or name.endswith('.dylib'):
        try:
            return CDLL(name)
        except OSError as e:
            raise FFIError(str(e))
    base = name[3:] if name.startswith('lib') else name
    n = find_library(base)
    if n is None:
        raise FFIError("cannot find shared library %r" % name)
    return CDLL(n)

class Buffer:
    """A malloc'd block of native memory.  Use as a context manager or call free()."""
    def __init__(self, size_or_data):
        if isinstance(size_or_data, int):
            self.size = size_or_data
            self.addr = _ffi.malloc(self.size)
        else:
            data = size_or_data.encode('utf-8') if isinstance(size_or_data, str) else bytes(size_or_data)
            self.size = len(data)
            self.addr = _ffi.malloc(self.size + 1)
            _ffi.poke(self.addr, data.decode('latin-1'))

    def read(self, n=None, offset=0):
        if self.addr == 0:
            raise ValueError('buffer is freed')
        if n is None:
            n = self.size - offset
        if offset < 0 or n < 0 or offset + n > self.size:
            raise ValueError('read out of bounds')
        return _mk_bytes(_ffi.peek(self.addr + offset, n))

    def write(self, data, offset=0):
        if self.addr == 0:
            raise ValueError('buffer is freed')
        if offset < 0 or offset + len(data) > self.size:
            raise ValueError('write out of bounds')
        _ffi.poke(self.addr + offset, bytes(data).decode('latin-1'))
        return len(data)

    def cstring(self):
        return _ffi_decode(_ffi.cstring(self.addr))

    def unpack(self, fmt, offset=0):
        return _struct.unpack(fmt, self.read(_struct.calcsize(fmt), offset))

    def pack(self, fmt, *vals, offset=0):
        return self.write(_struct.pack(fmt, *vals), offset)

    def __len__(self):
        return self.size

    def free(self):
        if self.addr:
            _ffi.free(self.addr)
            self.addr = 0

    def __enter__(self):
        return self

    def __exit__(self, *a):
        self.free()
        return False

def cstring(addr, n=None):
    """Read a C string at a raw address (as returned by a 'ptr' restype)."""
    r = _ffi.cstring(addr, n) if n is not None else _ffi.cstring(addr)
    return None if r is None else _ffi_decode(r)

def errno():
    return _ffi.errno()

def sizeof(t):
    return {'i8': 1, 'u8': 1, 'bool': 1, 'char': 1, 'i16': 2, 'u16': 2, 'short': 2, 'i32': 4, 'u32': 4, 'int': 4,
            'uint': 4, 'f32': 4, 'float': 4, 'i64': 8, 'u64': 8, 'long': 8, 'ulong': 8, 'size_t': 8, 'f64': 8,
            'double': 8, 'ptr': POINTER_SIZE, 'str': POINTER_SIZE}[t]
