# cpm.semver - semantic versions and npm-style ranges.
#   ^1.2.3  ~1.2.3  >=1.0.0 <2.0.0  1.2.x  *  1.2.3 - 2.0.0  ||  =1.0.0
import re

_VER = re.compile(r'^v?(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(?:-([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?(?:\+([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?$')

class SemverError(ValueError):
    pass

def _pre_key(pre):
    out = []
    for p in pre:
        if p.isdigit():
            out.append((0, int(p), ''))
        else:
            out.append((1, 0, p))
    return tuple(out)

class Version:
    def __init__(self, major, minor=0, patch=0, pre=(), build=()):
        self.major = major
        self.minor = minor
        self.patch = patch
        self.pre = tuple(pre)
        self.build = tuple(build)

    @staticmethod
    def parse(s):
        if isinstance(s, Version):
            return s
        m = _VER.match(s.strip())
        if not m:
            raise SemverError("invalid version: %r" % (s,))
        pre = tuple(m.group(4).split('.')) if m.group(4) else ()
        build = tuple(m.group(5).split('.')) if m.group(5) else ()
        return Version(int(m.group(1)), int(m.group(2)), int(m.group(3)), pre, build)

    def key(self):
        # a release sorts after any of its pre-releases
        return (self.major, self.minor, self.patch, 0 if self.pre else 1, _pre_key(self.pre))

    def __str__(self):
        s = '%d.%d.%d' % (self.major, self.minor, self.patch)
        if self.pre:
            s += '-' + '.'.join(self.pre)
        if self.build:
            s += '+' + '.'.join(self.build)
        return s

    def __repr__(self):
        return "Version(%r)" % str(self)

    def __eq__(self, o):
        return isinstance(o, Version) and self.key() == o.key()

    def __ne__(self, o):
        return not self.__eq__(o)

    def __lt__(self, o):
        return self.key() < o.key()

    def __le__(self, o):
        return self.key() <= o.key()

    def __gt__(self, o):
        return self.key() > o.key()

    def __ge__(self, o):
        return self.key() >= o.key()

    def __hash__(self):
        return hash(self.key())

    @property
    def is_prerelease(self):
        return bool(self.pre)

    def core(self):
        return (self.major, self.minor, self.patch)

    def bump(self, kind):
        if kind == 'major':
            return Version(self.major + 1, 0, 0)
        if kind == 'minor':
            return Version(self.major, self.minor + 1, 0)
        if kind == 'patch':
            return Version(self.major, self.minor, self.patch + 1)
        raise SemverError("unknown bump kind %r" % kind)

def valid(s):
    try:
        Version.parse(s)
        return True
    except SemverError:
        return False

# ---------------------------------------------------------------- ranges
_PART = re.compile(r'^v?(\*|[xX]|0|[1-9]\d*)(?:\.(\*|[xX]|0|[1-9]\d*))?(?:\.(\*|[xX]|0|[1-9]\d*))?(?:-([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?(?:\+[0-9A-Za-z.-]+)?$')

def _is_x(p):
    return p is None or p in ('*', 'x', 'X')

def _parse_partial(s):
    m = _PART.match(s)
    if not m:
        raise SemverError("invalid version range: %r" % (s,))
    ma, mi, pa = m.group(1), m.group(2), m.group(3)
    pre = tuple(m.group(4).split('.')) if m.group(4) else ()
    return (None if _is_x(ma) else int(ma), None if _is_x(mi) else int(mi), None if _is_x(pa) else int(pa), pre)

class Comparator:
    # op in '<', '<=', '>', '>=', '='
    def __init__(self, op, ver):
        self.op = op
        self.ver = ver

    def test(self, v):
        c = v.key()
        k = self.ver.key()
        if self.op == '=':
            return c == k
        if self.op == '<':
            return c < k
        if self.op == '<=':
            return c <= k
        if self.op == '>':
            return c > k
        return c >= k

    def __str__(self):
        return ('' if self.op == '=' else self.op) + str(self.ver)

_ANY = Comparator('>=', Version(0, 0, 0))

def _expand(tok):
    """one token -> list of comparators (AND)"""
    tok = tok.strip()
    if tok == '' or tok == '*':
        return [_ANY]
    op = ''
    for o in ('>=', '<=', '>', '<', '=', '^', '~>', '~'):
        if tok.startswith(o):
            op = o
            tok = tok[len(o):].strip()
            break
    ma, mi, pa, pre = _parse_partial(tok)
    if ma is None:
        if op in ('<', '>'):
            return [Comparator('<', Version(0, 0, 0))]
        return [_ANY]
    if op in ('', '='):
        if mi is None:
            return [Comparator('>=', Version(ma, 0, 0)), Comparator('<', Version(ma + 1, 0, 0))]
        if pa is None:
            return [Comparator('>=', Version(ma, mi, 0)), Comparator('<', Version(ma, mi + 1, 0))]
        return [Comparator('=', Version(ma, mi, pa, pre))]
    if op in ('^',):
        if mi is None:
            return [Comparator('>=', Version(ma, 0, 0)), Comparator('<', Version(ma + 1, 0, 0))]
        if pa is None:
            lo = Version(ma, mi, 0)
            hi = Version(ma + 1, 0, 0) if ma > 0 else Version(0, mi + 1, 0)
            return [Comparator('>=', lo), Comparator('<', hi)]
        lo = Version(ma, mi, pa, pre)
        if ma > 0:
            hi = Version(ma + 1, 0, 0)
        elif mi > 0:
            hi = Version(0, mi + 1, 0)
        else:
            hi = Version(0, 0, pa + 1)
        return [Comparator('>=', lo), Comparator('<', hi)]
    if op in ('~', '~>'):
        if mi is None:
            return [Comparator('>=', Version(ma, 0, 0)), Comparator('<', Version(ma + 1, 0, 0))]
        lo = Version(ma, mi, pa or 0, pre)
        return [Comparator('>=', lo), Comparator('<', Version(ma, mi + 1, 0))]
    if op == '>=':
        return [Comparator('>=', Version(ma, mi or 0, pa or 0, pre))]
    if op == '>':
        if mi is None:
            return [Comparator('>=', Version(ma + 1, 0, 0))]
        if pa is None:
            return [Comparator('>=', Version(ma, mi + 1, 0))]
        return [Comparator('>', Version(ma, mi, pa, pre))]
    if op == '<':
        return [Comparator('<', Version(ma, mi or 0, pa or 0, pre))]
    if op == '<=':
        if mi is None:
            return [Comparator('<', Version(ma + 1, 0, 0))]
        if pa is None:
            return [Comparator('<', Version(ma, mi + 1, 0))]
        return [Comparator('<=', Version(ma, mi, pa, pre))]
    raise SemverError("invalid comparator: %r" % tok)

class Range:
    def __init__(self, spec='*'):
        self.spec = spec.strip() if spec else '*'
        self.sets = []
        for alt in self.spec.split('||'):
            alt = alt.strip()
            if ' - ' in alt:
                lo, hi = alt.split(' - ', 1)
                a = _parse_partial(lo.strip())
                b = _parse_partial(hi.strip())
                comps = [Comparator('>=', Version(a[0] or 0, a[1] or 0, a[2] or 0, a[3]))]
                if b[1] is None:
                    comps.append(Comparator('<', Version((b[0] or 0) + 1, 0, 0)))
                elif b[2] is None:
                    comps.append(Comparator('<', Version(b[0], b[1] + 1, 0)))
                else:
                    comps.append(Comparator('<=', Version(b[0], b[1], b[2], b[3])))
                self.sets.append(comps)
                continue
            toks = alt.replace('>= ', '>=').replace('<= ', '<=').replace('> ', '>').replace('< ', '<').replace('= ', '=').replace('^ ', '^').replace('~ ', '~').split()
            comps = []
            if not toks:
                comps = [_ANY]
            for t in toks:
                comps.extend(_expand(t))
            self.sets.append(comps)

    def test(self, v, include_prerelease=False):
        v = Version.parse(v)
        for comps in self.sets:
            if not all([c.test(v) for c in comps]):
                continue
            if v.pre and not include_prerelease:
                # a prerelease only satisfies if some comparator names the same major.minor.patch with a prerelease
                ok = False
                for c in comps:
                    if c.ver.pre and c.ver.core() == v.core():
                        ok = True
                if not ok:
                    continue
            return True
        return False

    def __contains__(self, v):
        return self.test(v)

    def __str__(self):
        return ' || '.join([' '.join([str(c) for c in comps]) for comps in self.sets])

    def __repr__(self):
        return "Range(%r)" % self.spec

def satisfies(version, spec, include_prerelease=False):
    try:
        return Range(spec).test(version, include_prerelease)
    except SemverError:
        return False

def max_satisfying(versions, spec, include_prerelease=False):
    r = Range(spec)
    best = None
    for s in versions:
        v = Version.parse(s)
        if r.test(v, include_prerelease) and (best is None or v > best):
            best = v
    return best

def sort_versions(versions, reverse=False):
    vs = [Version.parse(v) for v in versions]
    vs.sort(key=lambda v: v.key(), reverse=reverse)
    return vs

def valid_range(spec):
    try:
        Range(spec)
        return True
    except SemverError:
        return False
