# lib/_prelude.cpy - loaded at startup. Methods/builtins that are easiest to
# write in cpy itself, registered into the native method tables.

class code:
    def __init__(self, source, filename, mode):
        self.co_source = source
        self.co_filename = filename
        self.co_mode = mode
    def __repr__(self):
        return '<code object <module> at 0x7f0000000000, file "' + self.co_filename + '">'

def compile(source, filename, mode, flags=0, dont_inherit=False, optimize=-1):
    _syntax_check(source, mode)
    return code(source, filename, mode)

def ascii(o):
    r = repr(o)
    out = []
    for ch in r:
        c = ord(ch)
        if c < 128: out.append(ch)
        elif c < 256: out.append('\\x%02x' % c)
        elif c < 65536: out.append('\\u%04x' % c)
        else: out.append('\\U%08x' % c)
    return ''.join(out)

_regbuiltin('compile', compile)
_regbuiltin('ascii', ascii)

# ---------------------------------------------------------------- str
def _s_rpartition(self, sep):
    i = self.rfind(sep)
    if i < 0:
        return ('', '', self)
    return (self[:i], sep, self[i + len(sep):])

def _s_rsplit(self, sep=None, maxsplit=-1):
    if maxsplit < 0:
        return self.split(sep)
    if sep is None:
        parts = []
        s = self.rstrip()
        while maxsplit > 0 and s:
            j = len(s)
            while j > 0 and not s[j - 1].isspace():
                j -= 1
            parts.append(s[j:])
            s = s[:j].rstrip()
            maxsplit -= 1
        if s:
            parts.append(s)
        parts.reverse()
        return parts
    parts = []
    s = self
    while maxsplit > 0:
        i = s.rfind(sep)
        if i < 0:
            break
        parts.append(s[i + len(sep):])
        s = s[:i]
        maxsplit -= 1
    parts.append(s)
    parts.reverse()
    return parts

def _s_expandtabs(self, tabsize=8):
    out = []
    col = 0
    for ch in self:
        if ch == '\t':
            if tabsize > 0:
                k = tabsize - (col % tabsize)
                out.append(' ' * k)
                col += k
        elif ch == '\n' or ch == '\r':
            out.append(ch)
            col = 0
        else:
            out.append(ch)
            col += 1
    return ''.join(out)

def _s_istitle(self):
    cased = False
    prev = False
    for ch in self:
        if ch.isupper():
            if prev: return False
            prev = True
            cased = True
        elif ch.islower():
            if not prev: return False
            prev = True
            cased = True
        else:
            prev = False
    return cased

def _s_maketrans(x, y=None, z=None):
    t = {}
    if y is None:
        if not isinstance(x, dict):
            raise TypeError('if you give only one argument to maketrans it must be a dict')
        for k in x:
            t[ord(k) if isinstance(k, str) else k] = x[k]
        return t
    if len(x) != len(y):
        raise ValueError('the first two maketrans arguments must have equal length')
    for i in range(len(x)):
        t[ord(x[i])] = ord(y[i])
    if z is not None:
        for c in z:
            t[ord(c)] = None
    return t

def _s_translate(self, table):
    out = []
    for ch in self:
        o = ord(ch)
        try:
            r = table[o]
        except (KeyError, IndexError):
            out.append(ch)
            continue
        if r is None:
            continue
        if isinstance(r, int):
            out.append(chr(r))
        else:
            out.append(r)
    return ''.join(out)

def _s_casefold(self):
    return self.lower().replace('ß', 'ss')

def _s_removeprefix(self, p):
    if p and self.startswith(p):
        return self[len(p):]
    return self

def _s_removesuffix(self, p):
    if p and self.endswith(p):
        return self[:len(self) - len(p)]
    return self

def _s_isidentifier(self):
    if not self:
        return False
    for i in range(len(self)):
        c = self[i]
        if not (c == '_' or c.isalpha() or (i > 0 and c.isdigit())):
            return False
    return True

def _s_isascii(self):
    for ch in self:
        if ord(ch) > 127: return False
    return True

def _s_isprintable(self):
    for ch in self:
        o = ord(ch)
        if o < 32 or o == 127 or (128 <= o < 160): return False
    return True

def _s_format_map(self, m):
    return self.format(**m)

def _s_isdecimal(self):
    return self.isdigit()

def _s_isnumeric(self):
    return self.isdigit()

for _n, _f in (('rpartition', _s_rpartition), ('rsplit', _s_rsplit), ('expandtabs', _s_expandtabs),
               ('istitle', _s_istitle), ('maketrans', _s_maketrans), ('translate', _s_translate),
               ('casefold', _s_casefold), ('removeprefix', _s_removeprefix), ('removesuffix', _s_removesuffix),
               ('isidentifier', _s_isidentifier), ('isascii', _s_isascii), ('isprintable', _s_isprintable),
               ('format_map', _s_format_map), ('isdecimal', _s_isdecimal), ('isnumeric', _s_isnumeric)):
    _regmethod('str', _n, _f)

# ---------------------------------------------------------------- int / float
def _i_bit_length(self):
    if self == 0:
        return 0
    return len(bin(abs(self))) - 2

def _i_bit_count(self):
    return bin(abs(self)).count('1')

def _i_conjugate(self):
    return self

def _i_is_integer(self):
    return True

def _i_as_integer_ratio(self):
    return (int(self), 1)

def _f_is_integer(self):
    if self - self != 0:
        return False
    return self == int(self)

def _f_as_integer_ratio(self):
    if self != self:
        raise ValueError('cannot convert NaN to integer ratio')
    if self - self != 0:
        raise OverflowError('cannot convert Infinity to integer ratio')
    from math import gcd
    n = self
    d = 1
    while n != int(n):
        n *= 2
        d *= 2
    n = int(n)
    g = gcd(n, d)
    return (n // g, d // g)

def _f_conjugate(self):
    return self

for _n, _f in (('bit_length', _i_bit_length), ('bit_count', _i_bit_count), ('conjugate', _i_conjugate),
               ('is_integer', _i_is_integer), ('as_integer_ratio', _i_as_integer_ratio)):
    _regmethod('int', _n, _f)
for _n, _f in (('is_integer', _f_is_integer), ('as_integer_ratio', _f_as_integer_ratio), ('conjugate', _f_conjugate)):
    _regmethod('float', _n, _f)

# ---------------------------------------------------------------- misc builtins
class _NotImplementedType:
    def __repr__(self):
        return 'NotImplemented'
    def __bool__(self):
        return True
NotImplemented = _NotImplementedType()
_regbuiltin('NotImplemented', NotImplemented)
_regbuiltin('__debug__', True)

# ---------------------------------------------------------------- bytes / bytearray
# A byte string is stored as a "latin-1 str" (one code point 0..255 per byte).
def _norm_enc(e):
    e = e.lower().replace('_', '-')
    if e in ('utf-8', 'utf8', 'u8'): return 'utf-8'
    if e in ('ascii', 'us-ascii', '646'): return 'ascii'
    if e in ('latin-1', 'latin1', 'iso-8859-1', 'iso8859-1', 'l1', 'latin', 'cp819'): return 'latin-1'
    if e in ('utf-16', 'utf16', 'utf-16-le', 'utf-16le', 'utf-16-be', 'utf-16be'): return e.replace('utf16', 'utf-16').replace('utf-16le', 'utf-16-le').replace('utf-16be', 'utf-16-be')
    raise LookupError('unknown encoding: ' + e)

def _enc_error(enc, ch, pos, reason):
    return UnicodeEncodeError("'%s' codec can't encode character %s in position %d: %s" % (enc, ascii(ch)[1:-1] if True else ch, pos, reason))

def _encode_l1(s, encoding='utf-8', errors='strict'):
    enc = _norm_enc(encoding)
    if enc == 'utf-8':
        if errors == 'strict' or errors == 'surrogatepass':
            return _str_to_l1(s)
        return _str_to_l1(s)
    if enc.startswith('utf-16'):
        out = []
        bo = 'big' if enc.endswith('-be') else 'little'
        if enc == 'utf-16':
            out.append('\xff\xfe')
        for ch in s:
            c = ord(ch)
            if c >= 0x10000:
                c -= 0x10000
                units = [0xD800 + (c >> 10), 0xDC00 + (c & 0x3FF)]
            else:
                units = [c]
            for u in units:
                if bo == 'little': out.append(chr(u & 255) + chr(u >> 8))
                else: out.append(chr(u >> 8) + chr(u & 255))
        return ''.join(out)
    limit = 128 if enc == 'ascii' else 256
    out = []
    pos = 0
    for ch in s:
        c = ord(ch)
        if c < limit:
            out.append(ch)
        elif errors == 'strict':
            raise UnicodeEncodeError("'%s' codec can't encode character '%s' in position %d: ordinal not in range(%d)" % (enc, ascii(ch)[1:-1], pos, limit))
        elif errors == 'ignore':
            pass
        elif errors == 'replace':
            out.append('?')
        elif errors == 'xmlcharrefreplace':
            out.append('&#%d;' % c)
        elif errors == 'backslashreplace':
            out.append(ascii(ch)[1:-1])
        else:
            raise LookupError("unknown error handler name '%s'" % errors)
        pos += 1
    return ''.join(out)

def _utf8_decode_slow(s, errors):
    out = []
    i = 0
    n = len(s)
    while i < n:
        c = ord(s[i])
        if c < 128:
            out.append(s[i]); i += 1; continue
        k = 0
        lo = 0x80
        hi = 0xBF
        reason = 'invalid start byte'
        if 0xC2 <= c <= 0xDF: k = 1
        elif 0xE0 <= c <= 0xEF:
            k = 2
            if c == 0xE0: lo = 0xA0
            if c == 0xED: hi = 0x9F
        elif 0xF0 <= c <= 0xF4:
            k = 3
            if c == 0xF0: lo = 0x90
            if c == 0xF4: hi = 0x8F
        bad = k == 0
        bad_len = 1
        if not bad:
            j = 1
            while j <= k:
                if i + j >= n:
                    bad = True; reason = 'unexpected end of data'; bad_len = j; break
                d = ord(s[i + j])
                l2 = lo if j == 1 else 0x80
                h2 = hi if j == 1 else 0xBF
                if d < l2 or d > h2:
                    bad = True; reason = 'invalid continuation byte'; bad_len = j; break
                j += 1
        if not bad:
            cp = c & (0x3F >> k)
            for j in range(1, k + 1):
                cp = (cp << 6) | (ord(s[i + j]) & 0x3F)
            out.append(chr(cp)); i += k + 1; continue
        if errors == 'strict':
            raise UnicodeDecodeError("'utf-8' codec can't decode byte 0x%02x in position %d: %s" % (c, i, reason))
        elif errors == 'ignore': pass
        elif errors == 'replace': out.append('�')
        elif errors == 'backslashreplace':
            for j in range(bad_len): out.append('\\x%02x' % ord(s[i + j]))
        else:
            raise LookupError("unknown error handler name '%s'" % errors)
        i += bad_len
    return ''.join(out)

def _decode_l1(s, encoding='utf-8', errors='strict'):
    enc = _norm_enc(encoding)
    if enc == 'utf-8':
        r = _l1_to_str(s)
        if r is not None: return r
        return _utf8_decode_slow(s, errors)
    if enc == 'latin-1': return s
    if enc == 'ascii':
        out = []
        for i in range(len(s)):
            c = ord(s[i])
            if c < 128: out.append(s[i])
            elif errors == 'strict':
                raise UnicodeDecodeError("'ascii' codec can't decode byte 0x%02x in position %d: ordinal not in range(128)" % (c, i))
            elif errors == 'replace': out.append('�')
            elif errors == 'ignore': pass
            else: out.append('\\x%02x' % c)
        return ''.join(out)
    if enc.startswith('utf-16'):
        bo = 'big' if enc.endswith('-be') else 'little'
        if enc == 'utf-16':
            if s[:2] == '\xff\xfe': s = s[2:]
            elif s[:2] == '\xfe\xff': s = s[2:]; bo = 'big'
        out = []
        units = []
        for i in range(0, len(s) - 1, 2):
            a = ord(s[i]); b = ord(s[i + 1])
            units.append((a | (b << 8)) if bo == 'little' else ((a << 8) | b))
        i = 0
        while i < len(units):
            u = units[i]
            if 0xD800 <= u < 0xDC00 and i + 1 < len(units):
                out.append(chr(0x10000 + ((u - 0xD800) << 10) + (units[i + 1] - 0xDC00))); i += 2
            else:
                out.append(chr(u)); i += 1
        return ''.join(out)
    raise LookupError('unknown encoding: ' + encoding)

def _bytes_repr_body(s):
    q = "'"
    if "'" in s and '"' not in s:
        q = '"'
    out = [q]
    for ch in s:
        c = ord(ch)
        if ch == q or ch == '\\': out.append('\\' + ch)
        elif ch == '\t': out.append('\\t')
        elif ch == '\n': out.append('\\n')
        elif ch == '\r': out.append('\\r')
        elif c < 32 or c >= 127: out.append('\\x%02x' % c)
        else: out.append(ch)
    out.append(q)
    return ''.join(out)

def _to_l1(x):
    if isinstance(x, _BytesBase): return x._s
    if isinstance(x, str): raise TypeError("a bytes-like object is required, not 'str'")
    try:
        out = []
        for v in x:
            if not isinstance(v, int): raise TypeError("'%s' object cannot be interpreted as an integer" % type(v).__name__)
            if v < 0 or v > 255: raise ValueError('bytes must be in range(0, 256)')
            out.append(chr(v))
        return ''.join(out)
    except TypeError:
        raise TypeError("a bytes-like object is required, not '%s'" % type(x).__name__)

def _mk_bytes(s):
    b = bytes.__new__(bytes)
    b._s = s
    return b

class _BytesBase:
    def __init__(self, source=None, encoding=None, errors='strict'):
        if source is None:
            self._s = ''
        elif isinstance(source, str):
            if encoding is None: raise TypeError('string argument without an encoding')
            self._s = _encode_l1(source, encoding, errors)
        elif encoding is not None:
            raise TypeError('encoding without a string argument')
        elif isinstance(source, bool) or isinstance(source, int):
            if source < 0: raise ValueError('negative count')
            self._s = '\0' * source
        elif isinstance(source, _BytesBase):
            self._s = source._s
        else:
            self._s = _to_l1(source)
    def _new(self, s):
        return _mk_bytes(s)
    def __len__(self): return len(self._s)
    def __bool__(self): return len(self._s) > 0
    def __iter__(self):
        for ch in self._s:
            yield ord(ch)
    def __getitem__(self, i):
        if isinstance(i, slice):
            return self._new(self._s[i])
        if not isinstance(i, int): raise TypeError('byte indices must be integers or slices, not ' + type(i).__name__)
        if i < -len(self._s) or i >= len(self._s): raise IndexError('index out of range')
        return ord(self._s[i])
    def __contains__(self, x):
        if isinstance(x, int):
            if x < 0 or x > 255: raise ValueError('byte must be in range(0, 256)')
            return chr(x) in self._s
        return _to_l1(x) in self._s
    def __add__(self, o):
        return self._new(self._s + _to_l1(o))
    def __radd__(self, o):
        return self._new(_to_l1(o) + self._s)
    def __mul__(self, n):
        return self._new(self._s * n)
    __rmul__ = __mul__
    def __eq__(self, o):
        if isinstance(o, _BytesBase): return self._s == o._s
        return False
    def __ne__(self, o):
        return not self.__eq__(o)
    def __lt__(self, o): return self._s < _to_l1(o)
    def __le__(self, o): return self._s <= _to_l1(o)
    def __gt__(self, o): return self._s > _to_l1(o)
    def __ge__(self, o): return self._s >= _to_l1(o)
    def __hash__(self): return hash(self._s)
    def __bytes__(self): return _mk_bytes(self._s)
    def __repr__(self): return 'b' + _bytes_repr_body(self._s)
    def __str__(self): return 'b' + _bytes_repr_body(self._s)
    def __mod__(self, args):
        if not isinstance(args, tuple): args = (args,)
        conv = []
        for a in args:
            conv.append(a._s if isinstance(a, _BytesBase) else a)
        return self._new(self._s % tuple(conv))
    def decode(self, encoding='utf-8', errors='strict'):
        return _decode_l1(self._s, encoding, errors)
    def hex(self, sep=None, bytes_per_sep=1):
        parts = ['%02x' % ord(c) for c in self._s]
        if sep is None: return ''.join(parts)
        return sep.join(parts)
    @staticmethod
    def fromhex(s):
        s = ''.join(s.split())
        if len(s) % 2: raise ValueError('non-hexadecimal number found in fromhex() arg at position %d' % len(s))
        out = []
        for i in range(0, len(s), 2):
            try:
                out.append(chr(int(s[i:i + 2], 16)))
            except ValueError:
                raise ValueError('non-hexadecimal number found in fromhex() arg at position %d' % i)
        return _mk_bytes(''.join(out))
    def startswith(self, p, start=0, end=None):
        if isinstance(p, tuple):
            for q in p:
                if self.startswith(q, start, end): return True
            return False
        return self._s[start:end].startswith(_to_l1(p))
    def endswith(self, p, start=0, end=None):
        if isinstance(p, tuple):
            for q in p:
                if self.endswith(q, start, end): return True
            return False
        return self._s[start:end].endswith(_to_l1(p))
    def _sub(self, x):
        if isinstance(x, int): return chr(x)
        return _to_l1(x)
    def find(self, sub, start=0, end=None): return self._s.find(self._sub(sub), start, end)
    def rfind(self, sub, start=0, end=None): return self._s.rfind(self._sub(sub), start, end)
    def index(self, sub, start=0, end=None):
        i = self.find(sub, start, end)
        if i < 0: raise ValueError('subsection not found')
        return i
    def rindex(self, sub, start=0, end=None):
        i = self.rfind(sub, start, end)
        if i < 0: raise ValueError('subsection not found')
        return i
    def count(self, sub, start=0, end=None): return self._s.count(self._sub(sub), start, end)
    def replace(self, old, new, count=-1):
        return self._new(self._s.replace(_to_l1(old), _to_l1(new), count))
    def split(self, sep=None, maxsplit=-1):
        if sep is None: return [self._new(p) for p in self._s.split(None, maxsplit)]
        return [self._new(p) for p in self._s.split(_to_l1(sep), maxsplit)]
    def rsplit(self, sep=None, maxsplit=-1):
        if sep is None: return [self._new(p) for p in self._s.rsplit(None, maxsplit)]
        return [self._new(p) for p in self._s.rsplit(_to_l1(sep), maxsplit)]
    def splitlines(self, keepends=False):
        return [self._new(p) for p in self._s.splitlines(keepends)]
    def join(self, it):
        return self._new(self._s.join([_to_l1(x) for x in it]))
    def strip(self, chars=None): return self._new(self._s.strip(None if chars is None else _to_l1(chars)))
    def lstrip(self, chars=None): return self._new(self._s.lstrip(None if chars is None else _to_l1(chars)))
    def rstrip(self, chars=None): return self._new(self._s.rstrip(None if chars is None else _to_l1(chars)))
    def partition(self, sep):
        a, b, c = self._s.partition(_to_l1(sep))
        return (self._new(a), self._new(b), self._new(c))
    def rpartition(self, sep):
        a, b, c = self._s.rpartition(_to_l1(sep))
        return (self._new(a), self._new(b), self._new(c))
    def _ascii_only(self, f):
        out = []
        for ch in self._s:
            out.append(f(ch) if ord(ch) < 128 else ch)
        return ''.join(out)
    def upper(self): return self._new(self._ascii_only(lambda c: c.upper()))
    def lower(self): return self._new(self._ascii_only(lambda c: c.lower()))
    def swapcase(self): return self._new(self._ascii_only(lambda c: c.swapcase()))
    def capitalize(self):
        return self._new(self._ascii_only(lambda c: c.lower()).capitalize() if self._s else '')
    def title(self): return self._new(self._s.title())
    def isdigit(self): return len(self._s) > 0 and all(c in '0123456789' for c in self._s)
    def isalpha(self): return len(self._s) > 0 and all(c.isalpha() and ord(c) < 128 for c in self._s)
    def isalnum(self): return len(self._s) > 0 and all((c.isalnum()) and ord(c) < 128 for c in self._s)
    def isspace(self): return len(self._s) > 0 and all(c in ' \t\n\r\x0b\x0c' for c in self._s)
    def isupper(self): return self._s.isupper() and self._ascii_only(lambda c: c) == self._s
    def islower(self): return self._s.islower()
    def isascii(self): return all(ord(c) < 128 for c in self._s)
    def center(self, w, fill=None): return self._new(self._s.center(w, ' ' if fill is None else _to_l1(fill)))
    def ljust(self, w, fill=None): return self._new(self._s.ljust(w, ' ' if fill is None else _to_l1(fill)))
    def rjust(self, w, fill=None): return self._new(self._s.rjust(w, ' ' if fill is None else _to_l1(fill)))
    def zfill(self, w): return self._new(self._s.zfill(w))
    def expandtabs(self, tabsize=8): return self._new(self._s.expandtabs(tabsize))
    def removeprefix(self, p): return self._new(self._s.removeprefix(_to_l1(p)))
    def removesuffix(self, p): return self._new(self._s.removesuffix(_to_l1(p)))
    def translate(self, table, delete=None):
        d = '' if delete is None else _to_l1(delete)
        out = []
        for ch in self._s:
            if ch in d: continue
            out.append(ch if table is None else table._s[ord(ch)])
        return self._new(''.join(out))
    @staticmethod
    def maketrans(frm, to):
        f = _to_l1(frm); t = _to_l1(to)
        if len(f) != len(t): raise ValueError('maketranslate arguments must have equal length')
        tab = [chr(i) for i in range(256)]
        for i in range(len(f)): tab[ord(f[i])] = t[i]
        return _mk_bytes(''.join(tab))
    def __getstate__(self): return self._s

class bytes(_BytesBase):
    def __new__(cls, *args, **kw):
        return object.__new__(cls)
    def __init__(self, source=None, encoding=None, errors='strict'):
        _BytesBase.__init__(self, source, encoding, errors)

class bytearray(_BytesBase):
    def __new__(cls, *args, **kw):
        return object.__new__(cls)
    def _new(self, s):
        b = bytearray()
        b._s = s
        return b
    def __hash__(self): raise TypeError("unhashable type: 'bytearray'")
    def __repr__(self): return 'bytearray(b' + _bytes_repr_body(self._s) + ')'
    __str__ = __repr__
    def __setitem__(self, i, v):
        if isinstance(i, slice):
            n = len(self._s)
            idx = list(range(*i.indices(n)))
            nv = _to_l1(v)
            if i.step is None or i.step == 1:
                st = idx[0] if idx else min(max(i.start or 0, 0), n) if (i.start is None or i.start >= 0) else max(n + i.start, 0)
                if not idx:
                    st = i.indices(n)[0]
                self._s = self._s[:st] + nv + self._s[st + len(idx):]
            else:
                if len(idx) != len(nv): raise ValueError('attempt to assign bytes of size %d to extended slice of size %d' % (len(nv), len(idx)))
                l = list(self._s)
                for k, j in enumerate(idx): l[j] = nv[k]
                self._s = ''.join(l)
            return
        if i < -len(self._s) or i >= len(self._s): raise IndexError('bytearray index out of range')
        if not isinstance(v, int): raise TypeError("'%s' object cannot be interpreted as an integer" % type(v).__name__)
        if v < 0 or v > 255: raise ValueError('byte must be in range(0, 256)')
        if i < 0: i += len(self._s)
        self._s = self._s[:i] + chr(v) + self._s[i + 1:]
    def __delitem__(self, i):
        if isinstance(i, slice):
            idx = set(range(*i.indices(len(self._s))))
            self._s = ''.join([c for k, c in enumerate(self._s) if k not in idx])
        else:
            if i < 0: i += len(self._s)
            if i < 0 or i >= len(self._s): raise IndexError('bytearray index out of range')
            self._s = self._s[:i] + self._s[i + 1:]
    def append(self, v):
        if v < 0 or v > 255: raise ValueError('byte must be in range(0, 256)')
        self._s += chr(v)
    def extend(self, it): self._s += _to_l1(it)
    def insert(self, i, v):
        if i < 0: i = max(0, len(self._s) + i)
        self._s = self._s[:i] + chr(v) + self._s[i:]
    def pop(self, i=-1):
        if not self._s: raise IndexError('pop from empty bytearray')
        if i < 0: i += len(self._s)
        v = ord(self._s[i])
        self._s = self._s[:i] + self._s[i + 1:]
        return v
    def remove(self, v):
        i = self._s.find(chr(v))
        if i < 0: raise ValueError('value not found in bytearray')
        self._s = self._s[:i] + self._s[i + 1:]
    def clear(self): self._s = ''
    def copy(self): return self._new(self._s)
    def reverse(self): self._s = self._s[::-1]
    def __iadd__(self, o):
        self._s += _to_l1(o)
        return self
    def __imul__(self, n):
        self._s *= n
        return self

def _bytes_lit(s):
    return _mk_bytes(s)

def _s_encode(self, encoding='utf-8', errors='strict'):
    return _mk_bytes(_encode_l1(self, encoding, errors))

def _i_to_bytes(self, length=1, byteorder='big', signed=False):
    v = self
    if v < 0 and not signed:
        raise OverflowError("can't convert negative int to unsigned")
    if signed and v < 0:
        v += 1 << (8 * length)
    if v < 0 or v >= (1 << (8 * length)):
        raise OverflowError('int too big to convert')
    out = []
    for k in range(length):
        out.append(chr(v & 255))
        v >>= 8
    if byteorder == 'big': out.reverse()
    return _mk_bytes(''.join(out))

def _i_from_bytes(b, byteorder='big', signed=False):
    s = _to_l1(b)
    if byteorder == 'little': s = s[::-1]
    v = 0
    for ch in s:
        v = (v << 8) | ord(ch)
    if signed and s and ord(s[0]) >= 128:
        v -= 1 << (8 * len(s))
    return v

_regmethod('str', 'encode', _s_encode)
_regmethod('int', 'to_bytes', _i_to_bytes)
_regmethod('int', 'from_bytes', _i_from_bytes)
_regbuiltin('bytes', bytes)
_regbuiltin('bytearray', bytearray)
_regbuiltin('_bytes_lit', _bytes_lit)

# ---------------------------------------------------------------- slice
class slice:
    def __init__(self, *args):
        n = len(args)
        if n == 0: raise TypeError('slice expected at least 1 argument, got 0')
        if n > 3: raise TypeError('slice expected at most 3 arguments, got %d' % n)
        if n == 1:
            self.start = None; self.stop = args[0]; self.step = None
        else:
            self.start = args[0]; self.stop = args[1]
            self.step = args[2] if n == 3 else None
    def indices(self, length):
        step = 1 if self.step is None else self.step
        if step == 0: raise ValueError('slice step cannot be zero')
        if step > 0: lo, hi = 0, length
        else: lo, hi = -1, length - 1
        def clamp(v, default):
            if v is None: return default
            if v < 0:
                v += length
                if v < lo: v = lo
            elif v > hi: v = hi
            return v
        if step > 0:
            start = clamp(self.start, 0); stop = clamp(self.stop, length)
        else:
            start = clamp(self.start, length - 1); stop = clamp(self.stop, -1 if self.stop is None else hi)
            if self.stop is None: stop = -1
        return (start, stop, step)
    def __repr__(self):
        return 'slice(%r, %r, %r)' % (self.start, self.stop, self.step)
    def __eq__(self, o):
        return isinstance(o, slice) and (self.start, self.stop, self.step) == (o.start, o.stop, o.step)
    def __hash__(self):
        return hash((self.start, self.stop, self.step))
_regbuiltin('slice', slice)

# ---------------------------------------------------------------- match helpers
def _m_seq(x, n, star):
    if isinstance(x, (str, bytes, bytearray, dict)):
        return False
    if not (isinstance(x, (list, tuple, range)) or (hasattr(x, '__getitem__') and hasattr(x, '__len__'))):
        return False
    if star:
        return len(x) >= n
    return len(x) == n

def _m_map(x):
    return isinstance(x, dict) or (hasattr(x, 'keys') and hasattr(x, '__getitem__'))

def _m_rest(x, keys):
    r = {}
    for k in x:
        if k not in keys:
            r[k] = x[k]
    return r

def _m_has(x, name):
    return hasattr(x, name)

def _m_get(x, name):
    return getattr(x, name)

_m_self_types = (int, float, str, bool, list, dict, tuple, set, frozenset, bytes, bytearray)

def _m_has_pos(x, cls, i):
    ma = getattr(cls, '__match_args__', None)
    if ma is None:
        return i == 0 and cls in _m_self_types
    return i < len(ma) and hasattr(x, ma[i])

def _m_attr(x, cls, i):
    ma = getattr(cls, '__match_args__', None)
    if ma is None:
        return x
    return getattr(x, ma[i])

for _n, _f in (('_m_seq', _m_seq), ('_m_map', _m_map), ('_m_rest', _m_rest), ('_m_has', _m_has),
               ('_m_get', _m_get), ('_m_has_pos', _m_has_pos), ('_m_attr', _m_attr)):
    _regbuiltin(_n, _f)
_regbuiltin('_mk_bytes', _mk_bytes)
