# cpm.core - high level operations used by the CLI
import os
import json
import shutil
import tarfile
import tempfile
from cpm import config, manifest, semver, lock as _lock, installer, providers
from cpm.cache import Cache, sha256_file
from cpm.resolver import Resolver
from cpm.errors import CpmError, ManifestError, ResolveError, InstallError, FetchError

EXCLUDE_DIRS = ('cpi_modules', '.git', '__pycache__', 'node_modules', '.hg', '.svn')
EXCLUDE_FILES = ('cpi.lock', '.DS_Store')

def _top(vs):
    return max(vs, key=lambda v: semver.Version.parse(v).key())

def _log(msg, quiet=False):
    if not quiet:
        print(msg)

# --------------------------------------------------------------------- pack / publish
def _files_for_pack(root, m):
    sel = m.get('files')
    out = []
    def walk(rel):
        full = os.path.join(root, rel) if rel else root
        if os.path.isdir(full):
            for n in sorted(os.listdir(full)):
                if n in EXCLUDE_DIRS and os.path.isdir(os.path.join(full, n)):
                    continue
                if n in EXCLUDE_FILES or n.endswith('.tar.gz') or n.endswith('.pyc'):
                    continue
                r = n if not rel else rel + '/' + n
                if os.path.islink(os.path.join(root, r)):
                    continue
                walk(r)
        else:
            out.append(rel)
    if sel:
        for s in sel:
            if '..' in s.split('/') or os.path.isabs(s):
                raise ManifestError("'files' entry %r escapes the package" % s)
            if not os.path.exists(os.path.join(root, s)):
                raise ManifestError("'files' entry %r does not exist" % s)
            walk(s.rstrip('/'))
        if 'cpi.json' not in out:
            out.append('cpi.json')
        out = sorted(set(out))
    else:
        walk('')
    return out

def pack(root, outdir=None):
    m = manifest.load(root).validate(publish=True)
    name, ver = m.name, m.version
    files = _files_for_pack(root, m)
    src = m.get('src', '.')
    if not any(f == src or f.startswith(src.rstrip('/') + '/') or src == '.' for f in files):
        raise ManifestError("no files under src %r" % src)
    outdir = outdir or root
    os.makedirs(outdir, exist_ok=True)
    top = '%s-%s' % (name, ver)
    path = os.path.join(outdir, top + '.tar.gz')
    with tarfile.open(path, 'w:gz') as tf:
        for rel in files:
            full = os.path.join(root, rel)
            ti = tf.gettarinfo(full, top + '/' + rel)
            ti.uid = 0
            ti.gid = 0
            ti.uname = ''
            ti.gname = ''
            ti.mtime = 0
            ti.mode = 0o755 if os.access(full, os.X_OK) else 0o644
            with open(full, 'rb') as f:
                tf.addfile(ti, f)
    return path, sha256_file(path), m, files

def publish(root, registry_dir, force=False):
    """Publish into a *local* static registry directory (upload that dir to any static host)."""
    tmp = tempfile.mkdtemp()
    try:
        tarpath, sha, m, files = pack(root, tmp)
        name, ver = m.name, m.version
        pdir = os.path.join(registry_dir, 'packages', name)
        os.makedirs(pdir, exist_ok=True)
        meta_path = os.path.join(registry_dir, 'packages', name + '.json')
        meta = {'name': name, 'versions': {}, 'dist-tags': {}}
        if os.path.exists(meta_path):
            with open(meta_path) as f:
                meta = json.loads(f.read())
        if ver in meta['versions'] and not force:
            raise CpmError("%s@%s is already published (versions are immutable; bump the version)" % (name, ver))
        dst = os.path.join(pdir, '%s-%s.tar.gz' % (name, ver))
        shutil.copyfile(tarpath, dst)
        info = {'dependencies': m.get('dependencies') or {},
                'dist': {'url': 'packages/%s/%s-%s.tar.gz' % (name, name, ver), 'sha256': sha,
                         'size': os.path.getsize(dst)}}
        if m.get('cpy'):
            info['cpy'] = m['cpy']
        if m.get('description'):
            info['description'] = m['description']
        meta['versions'][ver] = info
        vs = [v for v in meta['versions'] if not meta['versions'][v].get('yanked')]
        stable = [v for v in vs if not semver.Version.parse(v).is_prerelease] or vs
        meta['dist-tags']['latest'] = _top(stable)
        if m.get('description'):
            meta['description'] = m['description']
        with open(meta_path, 'w') as f:
            f.write(json.dumps(meta, indent=2, sort_keys=True) + '\n')
        _write_index(registry_dir)
        return name, ver, sha, len(files)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)

def _write_index(registry_dir):
    pk = {}
    d = os.path.join(registry_dir, 'packages')
    for fn in sorted(os.listdir(d)):
        if fn.endswith('.json'):
            with open(os.path.join(d, fn)) as f:
                m = json.loads(f.read())
            pk[m['name']] = {'latest': (m.get('dist-tags') or {}).get('latest'),
                             'description': m.get('description', ''),
                             'versions': len(m.get('versions', {}))}
    with open(os.path.join(registry_dir, 'index.json'), 'w') as f:
        f.write(json.dumps({'registryVersion': 1, 'packages': pk}, indent=2, sort_keys=True) + '\n')

def yank(registry_dir, name, version, undo=False):
    p = os.path.join(registry_dir, 'packages', name + '.json')
    if not os.path.exists(p):
        raise CpmError("no such package in registry: %s" % name)
    with open(p) as f:
        meta = json.loads(f.read())
    if version not in meta['versions']:
        raise CpmError("%s has no version %s" % (name, version))
    if undo:
        meta['versions'][version].pop('yanked', None)
    else:
        meta['versions'][version]['yanked'] = True
    vs = [v for v in meta['versions'] if not meta['versions'][v].get('yanked')]
    if vs:
        meta['dist-tags']['latest'] = _top(vs)
    with open(p, 'w') as f:
        f.write(json.dumps(meta, indent=2, sort_keys=True) + '\n')
    _write_index(registry_dir)

# --------------------------------------------------------------------- project
class Project:
    def __init__(self, root, quiet=False, registries=None):
        self.root = os.path.abspath(root)
        self.quiet = quiet
        self.cache = Cache()
        self._regs = registries

    def manifest(self):
        return manifest.load(self.root)

    def registries(self, m=None):
        if self._regs is not None:
            return self._regs
        urls = config.registries(m.data if m else None)
        regs = []
        for u in urls:
            if not providers._is_url(u) and not os.path.isabs(u):
                u = os.path.abspath(u)
            regs.append(providers.StaticRegistry(u, self.cache))
        return regs

    def log(self, msg):
        _log(msg, self.quiet)

    # ---- install ----------------------------------------------------------
    def install(self, dev=True, frozen=False, update=None, only=None):
        m = self.manifest()
        roots = m.deps(dev)
        lk = _lock.load(self.root)
        locked = _lock.versions(lk)
        specs = {n: d.spec for n, d in roots.items()}
        resolved = None
        if lk and update is None and self._lock_satisfies(lk, roots):
            resolved = self._from_lock(lk, roots)
        if resolved is None:
            if frozen:
                raise CpmError("cpi.lock is missing or out of date with cpi.json (run `cpm install` without --frozen)")
            upd = () if update is None else (list(roots) if update == [] else update)
            r = Resolver(self.registries(m), self.cache, locked, self.root, update=upd)
            resolved = r.resolve(roots)
        self._materialize(resolved)
        newlock = _lock.build(resolved, specs)
        if lk != newlock and not frozen:
            _lock.save(self.root, newlock)
        return resolved

    def _lock_satisfies(self, lk, roots):
        pk = lk.get('packages', {})
        if lk.get('root') != {n: d.spec for n, d in roots.items()}:
            return False
        for n, d in roots.items():
            e = pk.get(n)
            if not e or not d.accepts(e['version']):
                return False
        # closure complete?
        for n, e in pk.items():
            for dn in (e.get('dependencies') or {}):
                if dn not in pk:
                    return False
        return True

    def _from_lock(self, lk, roots):
        """Rebuild Candidates from the lock without hitting the network metadata."""
        out = {}
        for n, e in lk['packages'].items():
            src = e['source']
            dist = {}
            if e.get('sha256'):
                dist['sha256'] = e['sha256']
            if e.get('ref'):
                dist['ref'] = e['ref']
            if e.get('commit'):
                dist['commit'] = e['commit']
            if src.startswith('path+'):
                p = src[5:]
                dist['path'] = p if os.path.isabs(p) else os.path.normpath(os.path.join(self.root, p))
                try:
                    dist_m = manifest.load(dist['path']).data
                except ManifestError:
                    dist_m = {}
                out[n] = providers.Candidate(n, e['version'], e.get('dependencies'), src, dist, None, False, {'manifest': dist_m})
                continue
            if src.startswith('url+'):
                dist['url'] = src[4:]
            out[n] = providers.Candidate(n, e['version'], e.get('dependencies'), src, dist)
        return out

    def _provider_for(self, cand, m=None):
        s = cand.source
        if s.startswith('registry+'):
            base = s[9:]
            for r in self.registries(m):
                if r.base == base:
                    return r
            return providers.StaticRegistry(base, self.cache)
        if s.startswith('github+'):
            return providers.GitHub(self.cache)
        if s.startswith('url+'):
            return providers.UrlProvider(self.cache)
        raise InstallError("unknown source %r for %s" % (s, cand.name))

    def _materialize(self, resolved):
        metas = {}
        tmp = os.path.join(self.root, 'cpi_modules', '.tmp')
        os.makedirs(tmp, exist_ok=True)
        try:
            for n in sorted(resolved):
                c = resolved[n]
                if c.source.startswith('path+'):
                    meta, changed = installer.link_path_pkg(self.root, c)
                else:
                    prov = self._provider_for(c)
                    tarpath, sha = prov.fetch(c, tmp)
                    want = c.dist.get('sha256')
                    if want and want != sha:
                        raise providers.IntegrityError("%s@%s: checksum mismatch (lock/registry says %s, got %s)" % (n, c.version, want, sha))
                    c.dist['sha256'] = sha
                    meta, changed = installer.install_one(self.root, c, tarpath, sha)
                    if changed:
                        self.log("  + %s@%s" % (n, c.version))
                metas[n] = meta
        finally:
            shutil.rmtree(tmp, ignore_errors=True)
        for n in installer.remove_stale(self.root, set(metas)):
            self.log("  - %s" % n)
        installer.write_pth(self.root, metas)
        bins = installer.write_bins(self.root, metas)
        return metas, bins

    # ---- add / remove -----------------------------------------------------
    def add(self, reqs, dev=False):
        m = self.manifest()
        key = 'devDependencies' if dev else 'dependencies'
        data = m.data
        backup = json.loads(json.dumps(data))
        data.setdefault(key, {})
        regs = None
        for req in reqs:
            name, spec = split_req(req)
            if spec is None:
                # pick latest from registries and write ^version
                if regs is None:
                    regs = self.registries(m)
                latest = None
                for r in regs:
                    cs = [c for c in r.candidates(name) if not c.yanked]
                    if cs:
                        tags = r.dist_tags(name).get('latest')
                        vs = [c.version for c in cs if not semver.Version.parse(c.version).is_prerelease] or [c.version for c in cs]
                        latest = tags if tags in vs else _top(vs)
                        break
                if latest is None:
                    raise ResolveError("package %r not found in any registry" % name)
                spec = '^' + latest
            manifest.parse_dep(name, spec)
            other = 'dependencies' if dev else 'devDependencies'
            if name in data.get(other, {}):
                del data[other][name]
            data[key][name] = spec
        m.save()
        try:
            res = self.install()
        except Exception:
            m.data.clear()
            m.data.update(backup)
            m.save()
            raise
        return res

    def remove(self, names):
        m = self.manifest()
        hit = False
        for k in ('dependencies', 'devDependencies'):
            for n in names:
                if n in m.data.get(k, {}):
                    del m.data[k][n]
                    hit = True
        if not hit:
            raise CpmError("not a dependency: %s" % ", ".join(names))
        m.save()
        return self.install()

    # ---- queries ------------------------------------------------------------
    def tree(self):
        lk = _lock.load(self.root)
        if not lk:
            raise CpmError("no cpi.lock yet (run `cpm install`)")
        pk = lk['packages']
        lines = []
        m = self.manifest()
        lines.append("%s@%s" % (m.name or os.path.basename(self.root), m.version or '0.0.0'))
        seen = set()
        def rec(names, prefix):
            names = sorted(names)
            for i, n in enumerate(names):
                last = i == len(names) - 1
                e = pk[n]
                again = n in seen
                lines.append("%s%s %s@%s%s" % (prefix, '└─' if last else '├─', n, e['version'], ' (*)' if again and e.get('dependencies') else ''))
                if not again:
                    seen.add(n)
                    rec(list(e.get('dependencies') or {}), prefix + ('   ' if last else '│  '))
        rec(list(lk.get('root', {})), '')
        return lines

    def why(self, name):
        lk = _lock.load(self.root)
        if not lk or name not in lk['packages']:
            raise CpmError("%s is not installed" % name)
        pk = lk['packages']
        out = []
        if name in lk.get('root', {}):
            out.append("<root> requires %s (%s)" % (name, lk['root'][name]))
        for n, e in sorted(pk.items()):
            spec = (e.get('dependencies') or {}).get(name)
            if spec is not None:
                out.append("%s@%s requires %s (%s)" % (n, e['version'], name, spec))
        return out

    def outdated(self):
        m = self.manifest()
        lk = _lock.load(self.root) or {'packages': {}}
        rows = []
        regs = self.registries(m)
        for n, d in sorted(m.deps(True).items()):
            if d.kind != 'range':
                continue
            cur = (lk['packages'].get(n) or {}).get('version')
            latest = None
            wanted = None
            for r in regs:
                cs = [c for c in r.candidates(n) if not c.yanked]
                if cs:
                    vs = [c.version for c in cs if not semver.Version.parse(c.version).is_prerelease] or [c.version for c in cs]
                    latest = _top(vs)
                    ok = [v for v in vs if d.accepts(v)]
                    wanted = _top(ok) if ok else None
                    break
            if latest and cur != latest:
                rows.append((n, cur or '-', wanted or '-', latest))
        return rows

def split_req(req):
    """'foo' | 'foo@^1.2' | 'foo@github:o/r#v1' | 'github:o/r' (name = repo) -> (name, spec|None)"""
    if req.startswith('github:'):
        body = req[7:].split('#')[0]
        return body.split('/')[-1].lower().replace('.cpi', ''), req
    if '@' in req:
        n, s = req.split('@', 1)
        return n, s
    return req, None

def init_project(root, name=None, version='0.1.0'):
    p = os.path.join(root, manifest.MANIFEST)
    if os.path.exists(p):
        raise CpmError("%s already exists" % p)
    name = name or os.path.basename(os.path.abspath(root)).lower().replace(' ', '-').replace('_', '-')
    data = {'name': name, 'version': version, 'description': '', 'license': 'MIT', 'src': '.',
            'cpy': '>=1.13', 'dependencies': {}}
    if not manifest.valid_name(name):
        raise ManifestError("invalid project name %r; pass --name" % name)
    with open(p, 'w') as f:
        f.write(manifest.dumps(data))
    return p
