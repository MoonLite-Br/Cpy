# cpm.manifest - cpi.json and dependency specifiers
import os
import re
import json
from cpm.errors import ManifestError
from cpm import semver as _semver

MANIFEST = 'cpi.json'
LOCKFILE = 'cpi.lock'
NAME_RE = re.compile(r'^[a-z0-9][a-z0-9._-]{0,63}$')

def valid_name(name):
    return isinstance(name, str) and NAME_RE.match(name) is not None and '..' not in name

class Dep:
    """A dependency specifier.  kind: 'range' | 'github' | 'url' | 'path'."""
    def __init__(self, name, kind, spec, **kw):
        self.name = name
        self.kind = kind
        self.spec = spec            # canonical text as written in cpi.json
        self.range = kw.get('range')       # semver Range for kind 'range'/'github' with semver: ref
        self.owner = kw.get('owner')
        self.repo = kw.get('repo')
        self.ref = kw.get('ref')
        self.url = kw.get('url')
        self.sha256 = kw.get('sha256')
        self.path = kw.get('path')

    def __repr__(self):
        return "Dep(%s=%s)" % (self.name, self.spec)

    def is_pinned(self):
        """Pinned deps provide exactly one version (github ref / url / path)."""
        if self.kind == 'range':
            return False
        if self.kind == 'github' and self.range is not None:
            return False
        return True

    def accepts(self, version):
        if self.range is not None:
            return self.range.test(version, True) if (self.kind == 'github') else self.range.test(version)
        return True

def parse_dep(name, spec):
    if not valid_name(name):
        raise ManifestError("invalid package name %r (use lowercase letters, digits, '.', '_' and '-')" % (name,))
    if not isinstance(spec, str):
        raise ManifestError("dependency %r must be a string, got %s" % (name, type(spec).__name__))
    s = spec.strip()
    if s.startswith('github:'):
        body = s[7:]
        ref = None
        if '#' in body:
            body, ref = body.split('#', 1)
        parts = body.split('/')
        if len(parts) != 2 or not parts[0] or not parts[1]:
            raise ManifestError("bad github spec for %r: %r (expected github:owner/repo[#ref])" % (name, spec))
        rng = None
        if ref and ref.startswith('semver:'):
            rng = _semver.Range(ref[7:])
            ref = None
        return Dep(name, 'github', s, owner=parts[0], repo=parts[1], ref=ref, range=rng)
    if s.startswith('url:') or s.startswith('https://') or s.startswith('http://'):
        u = s[4:] if s.startswith('url:') else s
        sha = None
        if '#sha256=' in u:
            u, sha = u.split('#sha256=', 1)
            sha = sha.lower()
        return Dep(name, 'url', s, url=u, sha256=sha)
    if s.startswith('path:') or s.startswith('file:'):
        return Dep(name, 'path', s, path=s[5:])
    if s.startswith('./') or s.startswith('../') or s.startswith('/'):
        return Dep(name, 'path', s, path=s)
    try:
        rng = _semver.Range(s or '*')
    except _semver.SemverError as e:
        raise ManifestError("bad version range for %r: %r" % (name, spec))
    return Dep(name, 'range', s or '*', range=rng)

class Manifest:
    def __init__(self, data, path=None):
        self.data = data
        self.path = path
        self.dir = os.path.dirname(path) if path else None

    def get(self, key, default=None):
        return self.data.get(key, default)

    def __getitem__(self, k):
        return self.data[k]

    def __contains__(self, k):
        return k in self.data

    @property
    def name(self):
        return self.data.get('name')

    @property
    def version(self):
        return self.data.get('version')

    def deps(self, dev=False):
        out = {}
        for k in ('dependencies',) + (('devDependencies',) if dev else ()):
            for n, s in (self.data.get(k) or {}).items():
                out[n] = parse_dep(n, s)
        return out

    def validate(self, publish=False):
        d = self.data
        if 'name' in d or publish:
            if not valid_name(d.get('name')):
                raise ManifestError("invalid or missing 'name' (lowercase letters, digits, '.', '_', '-'; max 64 chars)")
        if 'version' in d or publish:
            if not _semver.valid(d.get('version') or ''):
                raise ManifestError("invalid or missing 'version': %r (expected MAJOR.MINOR.PATCH)" % (d.get('version'),))
        for k in ('dependencies', 'devDependencies'):
            v = d.get(k)
            if v is not None and not isinstance(v, dict):
                raise ManifestError("'%s' must be an object" % k)
        self.deps(True)
        if d.get('cpy') is not None and not _semver.valid_range(d['cpy']):
            raise ManifestError("bad 'cpy' range: %r" % (d['cpy'],))
        src = d.get('src', '.')
        if not isinstance(src, str) or os.path.isabs(src) or '..' in src.split('/'):
            raise ManifestError("'src' must be a relative path inside the package")
        return self

    def save(self, path=None):
        path = path or self.path
        with open(path, 'w') as f:
            f.write(dumps(self.data))
        self.path = path

def dumps(data):
    order = ['name', 'version', 'description', 'license', 'author', 'repository', 'cpy', 'src', 'main', 'bin',
             'registries', 'dependencies', 'devDependencies', 'scripts', 'files']
    out = {}
    for k in order:
        if k in data:
            out[k] = data[k]
    for k in sorted(data):
        if k not in out:
            out[k] = data[k]
    for k in ('dependencies', 'devDependencies'):
        if k in out and isinstance(out[k], dict):
            out[k] = {n: out[k][n] for n in sorted(out[k])}
    return json.dumps(out, indent=2) + '\n'

def find(start='.'):
    """Walk up from start to find a cpi.json; returns its directory or None."""
    d = os.path.abspath(start)
    while True:
        if os.path.exists(os.path.join(d, MANIFEST)):
            return d
        parent = os.path.dirname(d)
        if parent == d:
            return None
        d = parent

def load(dirpath='.', must_exist=True):
    p = os.path.join(dirpath, MANIFEST)
    if not os.path.exists(p):
        if must_exist:
            raise ManifestError("no %s in %s (run `cpm init`)" % (MANIFEST, os.path.abspath(dirpath)))
        return None
    try:
        with open(p) as f:
            data = json.loads(f.read())
    except ValueError as e:
        raise ManifestError("%s is not valid JSON: %s" % (p, e))
    if not isinstance(data, dict):
        raise ManifestError("%s must contain a JSON object" % p)
    return Manifest(data, p).validate()

def loads(text, path=None):
    try:
        data = json.loads(text)
    except ValueError as e:
        raise ManifestError("invalid manifest JSON: %s" % e)
    if not isinstance(data, dict):
        raise ManifestError("manifest must be a JSON object")
    return Manifest(data, path).validate()
