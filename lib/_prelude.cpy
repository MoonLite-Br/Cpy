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
