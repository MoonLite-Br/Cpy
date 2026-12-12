import _native

class error(Exception):
    pass

_SIZES = {'x': 1, 'c': 1, 'b': 1, 'B': 1, '?': 1, 'h': 2, 'H': 2, 'i': 4, 'I': 4, 'l': 8, 'L': 8,
          'q': 8, 'Q': 8, 'n': 8, 'N': 8, 'e': 2, 'f': 4, 'd': 8, 'P': 8, 's': 1, 'p': 1}
_STD = {'l': 4, 'L': 4, 'n': None, 'N': None, 'P': None}
_INTS = 'bBhHiIlLqQnNP'

def _parse(fmt):
    if isinstance(fmt, bytes):
        fmt = fmt.decode('latin-1')
    if not isinstance(fmt, str):
        raise TypeError("Struct() argument 1 must be a str or bytes object, not %s" % type(fmt).__name__)
    order = '@'
    i = 0
    if fmt and fmt[0] in '@=<>!':
        order = fmt[0]
        i = 1
    native = (order == '@')
    big = order in '>!'
    items = []   # (code, count, size, offset)
    off = 0
    n = len(fmt)
    while i < n:
        c = fmt[i]
        if c in ' \t\n\r\v\f':
            i += 1
            continue
        cnt = None
        j = i
        while j < n and fmt[j].isdigit():
            j += 1
        if j > i:
            cnt = int(fmt[i:j])
            i = j
            if i >= n:
                raise error("repeat count given without format specifier")
            c = fmt[i]
        i += 1
        if c not in _SIZES:
            raise error("bad char in struct format")
        if not native and c in 'nNP':
            raise error("bad char in struct format")
        size = _SIZES[c]
        if not native and c in _STD:
            size = _STD[c]
        if c == 'e' and False:
            pass
        count = 1 if cnt is None else cnt
        if native and c not in 'xcsp?' and size > 1:
            off = (off + size - 1) // size * size
        if c in 'sp':
            items.append((c, count, count, off))
            off += count
        elif c == 'x':
            items.append((c, count, count, off))
            off += count
        else:
            for _ in range(count):
                items.append((c, 1, size, off))
                off += size
    return items, off, big or False, native

def _tobytes(v, size, big, signed, c):
    if not isinstance(v, int):
        raise error("required argument is not an integer")
    lim = 1 << (8 * size)
    if signed:
        if v < -(lim >> 1) or v >= (lim >> 1):
            raise error("'%s' format requires %d <= number <= %d" % (c, -(lim >> 1), (lim >> 1) - 1))
    else:
        if v < 0 or v >= lim:
            raise error("'%s' format requires 0 <= number <= %d" % (c, lim - 1))
    v &= lim - 1
    out = []
    for _ in range(size):
        out.append(chr(v & 255))
        v >>= 8
    if big:
        out.reverse()
    return ''.join(out)

def _half_pack(x, big):
    import math
    if x != x:
        h = 0x7e00
    elif x in (float('inf'), float('-inf')):
        h = 0x7c00 | (0x8000 if x < 0 else 0)
    else:
        sign = 0x8000 if (x < 0 or (x == 0 and math.copysign(1.0, x) < 0)) else 0
        a = abs(x)
        if a == 0:
            h = sign
        else:
            m, e = math.frexp(a)
            e -= 1
            if e > 15:
                raise OverflowError("float too large to pack with e format")
            if e < -14:
                q = round(a * (1 << 24))
                h = sign | q
            else:
                q = round((m * 2 - 1) * 1024)
                if q == 1024:
                    q = 0
                    e += 1
                    if e > 15:
                        raise OverflowError("float too large to pack with e format")
                h = sign | ((e + 15) << 10) | q
    lo = chr(h & 255)
    hi = chr(h >> 8)
    return hi + lo if big else lo + hi

def _half_unpack(s, big):
    if big:
        h = (ord(s[0]) << 8) | ord(s[1])
    else:
        h = (ord(s[1]) << 8) | ord(s[0])
    sign = -1.0 if h & 0x8000 else 1.0
    e = (h >> 10) & 31
    m = h & 1023
    if e == 0:
        return sign * m * 2.0 ** -24
    if e == 31:
        return sign * float('inf') if m == 0 else float('nan')
    return sign * (1 + m / 1024.0) * 2.0 ** (e - 15)

class Struct:
    def __init__(self, format):
        self.format = format if isinstance(format, str) else format.decode('latin-1')
        self._items, self.size, self._big, self._native = _parse(format)

    def _argcount(self):
        n = 0
        for it in self._items:
            if it[0] in 'sp':
                n += 1
            elif it[0] != 'x':
                n += 1
        return n

    def pack(self, *args):
        need = self._argcount()
        if len(args) != need:
            raise error("pack expected %d items for packing (got %d)" % (need, len(args)))
        out = []
        pos = 0
        k = 0
        for (c, count, size, off) in self._items:
            if off > pos:
                out.append('\0' * (off - pos))
                pos = off
            if c == 'x':
                out.append('\0' * count)
            elif c == 's' or c == 'p':
                v = args[k]; k += 1
                if not isinstance(v, (bytes, bytearray)):
                    raise error("argument for '%s' must be a bytes object" % c)
                d = v._s
                if c == 's':
                    d = d[:count]
                    d = d + '\0' * (count - len(d))
                else:
                    if count == 0:
                        d = ''
                    else:
                        d = d[:count - 1]
                        d = chr(min(len(d), 255)) + d
                        d = d + '\0' * (count - len(d))
                out.append(d)
            elif c == 'c':
                v = args[k]; k += 1
                if not isinstance(v, bytes) or len(v) != 1:
                    raise error("char format requires a bytes object of length 1")
                out.append(v._s)
            elif c == '?':
                v = args[k]; k += 1
                out.append('\1' if v else '\0')
            elif c in 'efd':
                v = args[k]; k += 1
                if not isinstance(v, (int, float)):
                    raise error("required argument is not a float")
                v = float(v)
                if c == 'e':
                    out.append(_half_pack(v, self._big))
                else:
                    out.append(_native.fpack(size, self._big, v))
            else:
                v = args[k]; k += 1
                if hasattr(v, '__index__') and not isinstance(v, int):
                    v = v.__index__()
                out.append(_tobytes(v, size, self._big, c in 'bhilqn', c))
            pos = off + size
        return _mk_bytes(''.join(out))

    def unpack(self, buf):
        s = getattr(buf, '_s', None)
        if s is None:
            raise TypeError("a bytes-like object is required, not '%s'" % type(buf).__name__)
        if len(s) != self.size:
            raise error("unpack requires a buffer of %d bytes" % self.size)
        return self._unpack(s, 0)

    def _unpack(self, s, base):
        res = []
        for (c, count, size, off) in self._items:
            o = base + off
            if c == 'x':
                continue
            chunk = s[o:o + size]
            if c == 's':
                res.append(_mk_bytes(chunk))
            elif c == 'p':
                if count == 0:
                    res.append(b'')
                else:
                    n = min(ord(chunk[0]), count - 1)
                    res.append(_mk_bytes(chunk[1:1 + n]))
            elif c == 'c':
                res.append(_mk_bytes(chunk))
            elif c == '?':
                res.append(chunk != '\0')
            elif c == 'e':
                res.append(_half_unpack(chunk, self._big))
            elif c in 'fd':
                res.append(_native.funpack(size, self._big, chunk))
            else:
                b = chunk[::-1] if self._big else chunk
                v = 0
                for ch in b[::-1]:
                    v = (v << 8) | ord(ch)
                if c in 'bhilqn' and v >= (1 << (8 * size - 1)):
                    v -= 1 << (8 * size)
                res.append(v)
        return tuple(res)

    def unpack_from(self, buffer, offset=0):
        s = buffer._s
        if offset < 0:
            offset += len(s)
        if len(s) - offset < self.size:
            raise error("unpack_from requires a buffer of at least %d bytes for unpacking %d bytes at offset %d (actual buffer size is %d)" % (self.size + offset, self.size, offset, len(s)))
        return self._unpack(s, offset)

    def iter_unpack(self, buffer):
        s = buffer._s
        if self.size == 0:
            raise error("cannot iteratively unpack with a struct of length 0")
        if len(s) % self.size:
            raise error("iterative unpacking requires a buffer of a multiple of %d bytes" % self.size)
        return iter([self._unpack(s, i) for i in range(0, len(s), self.size)])

    def pack_into(self, buffer, offset, *args):
        d = self.pack(*args)._s
        if offset + len(d) > len(buffer._s):
            raise error("pack_into requires a buffer of at least %d bytes for packing %d bytes at offset %d (actual buffer size is %d)" % (len(d) + offset, len(d), offset, len(buffer._s)))
        buffer._s = buffer._s[:offset] + d + buffer._s[offset + len(d):]

_cache = {}

def _get(fmt):
    key = fmt if isinstance(fmt, str) else fmt.decode('latin-1')
    s = _cache.get(key)
    if s is None:
        s = Struct(fmt)
        _cache[key] = s
    return s

def pack(fmt, *args):
    return _get(fmt).pack(*args)

def unpack(fmt, buffer):
    return _get(fmt).unpack(buffer)

def unpack_from(fmt, buffer, offset=0):
    return _get(fmt).unpack_from(buffer, offset)

def iter_unpack(fmt, buffer):
    return _get(fmt).iter_unpack(buffer)

def pack_into(fmt, buffer, offset, *args):
    return _get(fmt).pack_into(buffer, offset, *args)

def calcsize(fmt):
    return _get(fmt).size
