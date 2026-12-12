import _re

NOFLAG = 0
TEMPLATE = T = 1
IGNORECASE = I = 2
LOCALE = L = 4
MULTILINE = M = 8
DOTALL = S = 16
UNICODE = U = 32
VERBOSE = X = 64
DEBUG = 128
ASCII = A = 256

__all__ = ["match", "fullmatch", "search", "sub", "subn", "split", "findall", "finditer", "compile", "purge",
           "escape", "error", "Pattern", "Match", "A", "I", "L", "M", "S", "X", "U", "ASCII", "IGNORECASE",
           "LOCALE", "MULTILINE", "DOTALL", "VERBOSE", "UNICODE", "NOFLAG", "RegexFlag", "PatternError"]

RegexFlag = int

class error(Exception):
    def __init__(self, msg, pattern=None, pos=None):
        self.msg = msg
        self.pattern = pattern
        self.pos = pos
        self.lineno = None
        self.colno = None
        if pattern is not None and pos is not None:
            msg = '%s at position %d' % (msg, pos)
            nl = '\n' if isinstance(pattern, str) else b'\n'
            if nl in pattern:
                self.lineno = pattern.count(nl, 0, pos) + 1
                self.colno = pos - pattern.rfind(nl, 0, pos)
                msg = '%s (line %d, column %d)' % (msg, self.lineno, self.colno)
        Exception.__init__(self, msg)

PatternError = error

_FLAGNAMES = [(1, 'TEMPLATE'), (2, 'IGNORECASE'), (4, 'LOCALE'), (8, 'MULTILINE'), (16, 'DOTALL'),
              (32, 'UNICODE'), (64, 'VERBOSE'), (128, 'DEBUG'), (256, 'ASCII')]

def _isbytes(x):
    return isinstance(x, (bytes, bytearray))

class Match:
    def __init__(self, pat, string, ss, pos, endpos, caps):
        self.re = pat
        self.string = string
        self._ss = ss
        self.pos = pos
        self.endpos = endpos
        regs = []
        for i in range(0, len(caps), 2):
            regs.append((caps[i], caps[i + 1]))
        self.regs = tuple(regs)
        li = None
        best = -1
        for g in range(1, len(regs)):
            if regs[g][1] >= 0 and regs[g][1] >= best:
                pass
        # lastindex: group that closed last (highest end; ties -> outermost = lowest index closing last)
        last = None
        lastend = -1
        for g in range(1, len(regs)):
            s, e = regs[g]
            if s >= 0 and e >= lastend:
                # a group that ends at same position as an enclosing group is closed earlier;
                # prefer the later-closing (enclosing) one, which has the lower index
                if e > lastend or last is None:
                    last = g
                    lastend = e
        self.lastindex = last
        self.lastgroup = None
        if last is not None:
            for name, idx in self.re._names:
                if idx == last:
                    self.lastgroup = name

    def _idx(self, g):
        if isinstance(g, int):
            if g < 0 or g >= len(self.regs):
                raise IndexError("no such group")
            return g
        if isinstance(g, (str, bytes)):
            i = self.re.groupindex.get(g)
            if i is None:
                raise IndexError("no such group")
            return i
        if hasattr(g, '__index__'):
            return self._idx(g.__index__())
        raise IndexError("no such group")

    def _get(self, i, default=None):
        s, e = self.regs[i]
        if s < 0:
            return default
        r = self._ss[s:e]
        return _mk_bytes(r) if self.re._b else r

    def group(self, *args):
        if not args:
            return self._get(0)
        if len(args) == 1:
            return self._get(self._idx(args[0]))
        return tuple([self._get(self._idx(g)) for g in args])

    def __getitem__(self, g):
        return self._get(self._idx(g))

    def groups(self, default=None):
        return tuple([self._get(i, default) for i in range(1, len(self.regs))])

    def groupdict(self, default=None):
        d = {}
        for name, idx in self.re._names:
            d[name] = self._get(idx, default)
        return d

    def start(self, group=0):
        return self.regs[self._idx(group)][0]

    def end(self, group=0):
        return self.regs[self._idx(group)][1]

    def span(self, group=0):
        return self.regs[self._idx(group)]

    def expand(self, template):
        return _expand_template(self.re, template, self)

    def __bool__(self):
        return True

    def __repr__(self):
        return "<re.Match object; span=%r, match=%r>" % (self.regs[0], self.group(0))

    def __copy__(self):
        return self

    def __deepcopy__(self, memo):
        return self

class Pattern:
    def __init__(self, pattern, flags):
        self._b = _isbytes(pattern)
        self.pattern = pattern
        src = pattern._s if self._b else pattern
        if isinstance(flags, Pattern):
            raise ValueError("cannot process flags argument with a compiled pattern")
        f = int(flags)
        if self._b:
            if f & 32:
                raise ValueError("cannot use UNICODE flag with a bytes pattern")
            ef = f | 256
        else:
            if f & 4:
                raise ValueError("cannot use LOCALE flag with a str pattern")
            if f & 256 and f & 32:
                raise ValueError("ASCII and UNICODE flags are incompatible")
            if not (f & 256):
                f |= 32
            ef = f
        try:
            h, ng, names, fl = _re.compile(src, ef)
        except ValueError as e:
            msg = str(e)
            if msg.startswith('RE\x01'):
                parts = msg.split('\x01')
                raise error(parts[2], pattern, int(parts[1]) if int(parts[1]) >= 0 else None)
            raise
        self._h = h
        self.groups = ng
        self._names = names
        self.groupindex = {}
        for nm, ix in names:
            self.groupindex[nm] = ix
        if self._b:
            fl &= ~256
            self.groupindex = {}
            for nm, ix in names:
                self.groupindex[nm] = ix
        self.flags = fl
        self._tmpl = {}

    def _prep(self, string):
        if self._b:
            s = getattr(string, '_s', None)
            if s is None:
                if isinstance(string, str):
                    raise TypeError("cannot use a bytes pattern on a string-like object")
                raise TypeError("expected string or bytes-like object, got '%s'" % type(string).__name__)
            return s
        if not isinstance(string, str):
            if getattr(string, '_s', None) is not None:
                raise TypeError("cannot use a string pattern on a bytes-like object")
            raise TypeError("expected string or bytes-like object, got '%s'" % type(string).__name__)
        return string

    def _run(self, string, pos, endpos, mode):
        ss = self._prep(string)
        n = len(ss)
        if endpos is None or endpos > n:
            endpos = n
        if pos < 0:
            pos = 0
        caps = _re.exec(self._h, ss, pos, endpos, mode)
        if caps is None:
            return None
        return Match(self, string, ss, pos, endpos, caps)

    def match(self, string, pos=0, endpos=None):
        return self._run(string, pos, endpos, 1)

    def fullmatch(self, string, pos=0, endpos=None):
        return self._run(string, pos, endpos, 2)

    def search(self, string, pos=0, endpos=None):
        return self._run(string, pos, endpos, 0)

    def _all(self, string, pos=0, endpos=None):
        ss = self._prep(string)
        n = len(ss)
        if endpos is None or endpos > n:
            endpos = n
        if pos < 0:
            pos = 0
        return ss, _re.execall(self._h, ss, pos, endpos), endpos

    def finditer(self, string, pos=0, endpos=None):
        ss, allc, ep = self._all(string, pos, endpos)
        return iter([Match(self, string, ss, pos, ep, c) for c in allc])

    def findall(self, string, pos=0, endpos=None):
        ss, allc, ep = self._all(string, pos, endpos)
        out = []
        ng = self.groups
        b = self._b
        for c in allc:
            if ng == 0:
                v = ss[c[0]:c[1]]
                out.append(_mk_bytes(v) if b else v)
            elif ng == 1:
                v = ss[c[2]:c[3]] if c[2] >= 0 else ''
                out.append(_mk_bytes(v) if b else v)
            else:
                t = []
                for g in range(1, ng + 1):
                    v = ss[c[2 * g]:c[2 * g + 1]] if c[2 * g] >= 0 else ''
                    t.append(_mk_bytes(v) if b else v)
                out.append(tuple(t))
        return out

    def split(self, string, maxsplit=0):
        ss, allc, ep = self._all(string)
        out = []
        last = 0
        cnt = 0
        b = self._b
        for c in allc:
            if maxsplit and cnt >= maxsplit:
                break
            v = ss[last:c[0]]
            out.append(_mk_bytes(v) if b else v)
            for g in range(1, self.groups + 1):
                if c[2 * g] >= 0:
                    v = ss[c[2 * g]:c[2 * g + 1]]
                    out.append(_mk_bytes(v) if b else v)
                else:
                    out.append(None)
            last = c[1]
            cnt += 1
        v = ss[last:]
        out.append(_mk_bytes(v) if b else v)
        return out

    def subn(self, repl, string, count=0):
        ss, allc, ep = self._all(string)
        b = self._b
        if callable(repl):
            fn = repl
            lit = None
        else:
            r = repl
            if b:
                if not _isbytes(r):
                    raise TypeError("expected a bytes-like object, %s found" % type(r).__name__)
                r = r._s
            elif not isinstance(r, str):
                raise TypeError("expected str instance, %s found" % type(r).__name__)
            fn = None
            lit = self._template(r)
        out = []
        last = 0
        n = 0
        for c in allc:
            if count and n >= count:
                break
            out.append(ss[last:c[0]])
            if fn is not None:
                m = Match(self, string, ss, 0, ep, c)
                v = fn(m)
                if v is None:
                    v = ''
                elif b:
                    v = v._s if _isbytes(v) else _bad_repl(v)
                elif not isinstance(v, str):
                    raise TypeError("expected str instance, %s found" % type(v).__name__)
                out.append(v)
            elif lit is True:
                out.append(self._lit)
            else:
                for seg in lit:
                    if isinstance(seg, int):
                        if seg <= self.groups and c[2 * seg] >= 0:
                            out.append(ss[c[2 * seg]:c[2 * seg + 1]])
                    else:
                        out.append(seg)
            last = c[1]
            n += 1
        out.append(ss[last:])
        res = ''.join(out)
        if b:
            res = _mk_bytes(res)
        return (res, n)

    def sub(self, repl, string, count=0):
        return self.subn(repl, string, count)[0]

    def _template(self, r):
        if '\\' not in r:
            self._lit = r
            return True
        t = self._tmpl.get(r)
        if t is None:
            t = _parse_template(self, r)
            self._tmpl[r] = t
        return t

    def scanner(self, string, pos=0, endpos=None):
        raise NotImplementedError("scanner")

    def __repr__(self):
        p = repr(self.pattern)
        if len(p) > 200:
            p = p[:200]
        fl = self.flags
        if not self._b:
            fl &= ~32
        if not fl:
            return "re.compile(%s)" % p
        names = [nm for (v, nm) in _FLAGNAMES if fl & v]
        rest = fl
        for v, nm in _FLAGNAMES:
            rest &= ~v
        parts = ['re.' + nm for nm in names]
        if rest:
            parts.append(hex(rest))
        return "re.compile(%s, %s)" % (p, '|'.join(parts))

    def __eq__(self, other):
        return isinstance(other, Pattern) and self.pattern == other.pattern and self.flags == other.flags

    def __hash__(self):
        return hash((self.pattern, self.flags))

    def __copy__(self):
        return self

    def __deepcopy__(self, memo):
        return self

def _bad_repl(v):
    raise TypeError("expected a bytes-like object, %s found" % type(v).__name__)

_ESC = {'n': '\n', 't': '\t', 'r': '\r', 'f': '\f', 'v': '\v', 'a': '\a', 'b': '\b', '\\': '\\'}

def _parse_template(pat, r):
    out = []
    lit = []
    i = 0
    n = len(r)
    def flush():
        if lit:
            out.append(''.join(lit))
            del lit[:]
    while i < n:
        c = r[i]
        if c != '\\':
            lit.append(c)
            i += 1
            continue
        i += 1
        if i >= n:
            raise error("bad escape (end of pattern)", r, i - 1)
        c = r[i]
        if c == 'g':
            i += 1
            if i >= n or r[i] != '<':
                raise error("missing <", r, i)
            j = r.find('>', i)
            if j < 0:
                raise error("missing >, unterminated name", r, i + 1)
            name = r[i + 1:j]
            if not name:
                raise error("missing group name", r, i + 1)
            if name.isdigit():
                idx = int(name)
                if idx > pat.groups:
                    raise error("invalid group reference %d" % idx, r, i + 1)
            elif name.isidentifier():
                if name not in pat.groupindex:
                    raise IndexError("unknown group name '%s'" % name)
                idx = pat.groupindex[name]
            else:
                raise error("bad character in group name %r" % name, r, i + 1)
            flush()
            out.append(idx)
            i = j + 1
        elif c == '0':
            v = 0
            k = 0
            while k < 2 and i < n and r[i] in '01234567':
                v = v * 8 + int(r[i])
                i += 1
                k += 1
            lit.append(chr(v))
        elif c in '123456789':
            j = i + 1
            if j < n and r[j].isdigit():
                if c in '0123' and j + 1 < n and r[j] in '01234567' and r[j + 1] in '01234567':
                    v = int(r[i:j + 2], 8)
                    lit.append(chr(v))
                    i = j + 2
                    continue
                j += 1
            idx = int(r[i:j])
            if idx > pat.groups:
                raise error("invalid group reference %d" % idx, r, i)
            flush()
            out.append(idx)
            i = j
        elif c in _ESC:
            lit.append(_ESC[c])
            i += 1
        elif c.isalpha() and c.isascii():
            raise error("bad escape \\%s" % c, r, i - 1)
        else:
            lit.append('\\' + c)
            i += 1
    flush()
    return out

def _expand_template(pat, template, m):
    b = pat._b
    t = template._s if b else template
    segs = _parse_template(pat, t)
    out = []
    for seg in segs:
        if isinstance(seg, int):
            s, e = m.regs[seg]
            if s >= 0:
                out.append(m._ss[s:e])
        else:
            out.append(seg)
    res = ''.join(out)
    return _mk_bytes(res) if b else res

_cache = {}

def compile(pattern, flags=0):
    if isinstance(pattern, Pattern):
        if flags:
            raise ValueError("cannot process flags argument with a compiled pattern")
        return pattern
    if not isinstance(pattern, (str, bytes, bytearray)):
        raise TypeError("first argument must be string or compiled pattern")
    key = (pattern if isinstance(pattern, str) else ('b', pattern._s), int(flags))
    p = _cache.get(key)
    if p is None:
        if len(_cache) > 512:
            _cache.clear()
        p = Pattern(pattern, flags)
        _cache[key] = p
    return p

def purge():
    _cache.clear()

def match(pattern, string, flags=0):
    return compile(pattern, flags).match(string)

def fullmatch(pattern, string, flags=0):
    return compile(pattern, flags).fullmatch(string)

def search(pattern, string, flags=0):
    return compile(pattern, flags).search(string)

def sub(pattern, repl, string, count=0, flags=0):
    return compile(pattern, flags).sub(repl, string, count)

def subn(pattern, repl, string, count=0, flags=0):
    return compile(pattern, flags).subn(repl, string, count)

def split(pattern, string, maxsplit=0, flags=0):
    return compile(pattern, flags).split(string, maxsplit)

def findall(pattern, string, flags=0):
    return compile(pattern, flags).findall(string)

def finditer(pattern, string, flags=0):
    return compile(pattern, flags).finditer(string)

_SPECIAL = '()[]{}?*+-|^$\\.&~# \t\n\r\v\f'

def escape(pattern):
    if isinstance(pattern, str):
        return ''.join(['\\' + c if c in _SPECIAL else c for c in pattern])
    s = pattern._s
    return _mk_bytes(''.join(['\\' + c if c in _SPECIAL else c for c in s]))
