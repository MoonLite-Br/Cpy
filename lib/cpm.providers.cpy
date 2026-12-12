# cpm.providers - where packages come from: static registry (URL or dir), GitHub, url, path
import os
import json
import shutil
import tempfile
import urllib
from cpm import config, semver
from cpm.errors import FetchError, IntegrityError
from cpm.cache import Cache, sha256_file

def _is_url(s):
    return s.startswith('http://') or s.startswith('https://')

def _check_scheme(url):
    if url.startswith('http://') and not config.allow_http():
        host = url[7:].split('/')[0].split(':')[0]
        if host not in ('localhost', '127.0.0.1', '::1'):
            raise FetchError("refusing plain http: %s (use https, or set CPI_ALLOW_HTTP=1)" % url)

def http_get_json(url, headers=None, cache=None, ttl=None):
    if cache is not None:
        hit = cache.meta_get(url, ttl if ttl is not None else config.meta_ttl())
        if hit is not None:
            return hit
    if config.offline():
        if cache is not None:
            old = cache.meta_get(url, None, True)
            if old is not None:
                return old
        raise FetchError("offline: %s not cached" % url)
    _check_scheme(url)
    h = {'Accept': 'application/json', 'User-Agent': 'cpm/' + '0.1'}
    if headers:
        h.update(headers)
    try:
        r = urllib.get(url, headers=h, timeout=30)
    except Exception as e:
        if cache is not None:
            old = cache.meta_get(url, None, True)
            if old is not None:
                return old
        raise FetchError("cannot fetch %s: %s" % (url, e))
    if r.status == 404:
        return None
    if r.status >= 400:
        raise FetchError("GET %s -> HTTP %d" % (url, r.status))
    try:
        data = json.loads(r.text())
    except ValueError:
        raise FetchError("%s did not return valid JSON" % url)
    if cache is not None:
        cache.meta_put(url, data)
    return data

def http_download(url, dest, headers=None, sha256=None):
    if config.offline():
        raise FetchError("offline: cannot download %s" % url)
    _check_scheme(url)
    h = {'User-Agent': 'cpm/0.1'}
    if headers:
        h.update(headers)
    try:
        urllib.download(url, dest, headers=h, timeout=60, sha256=sha256)
    except Exception as e:
        name = type(e).__name__
        if 'ntegrity' in name or 'checksum' in str(e) or 'sha256' in str(e):
            raise IntegrityError("%s: %s" % (url, e))
        raise FetchError("download failed %s: %s" % (url, e))

class Candidate:
    """One concrete installable version of a package."""
    def __init__(self, name, version, deps, source, dist=None, cpy=None, yanked=False, extra=None):
        self.name = name
        self.version = version
        self.deps = deps or {}      # name -> spec string
        self.source = source        # provider id string, stored in the lock file
        self.dist = dist or {}      # {url, sha256, size} or {path} ...
        self.cpy = cpy
        self.yanked = yanked
        self.extra = extra or {}

    def __repr__(self):
        return "%s@%s" % (self.name, self.version)

# ---------------------------------------------------------------- static registry
class StaticRegistry:
    """Static JSON registry. base = https URL or local directory."""
    kind = 'registry'

    def __init__(self, base, cache=None):
        self.base = base.rstrip('/')
        self.cache = cache or Cache()
        self.local = not _is_url(self.base)
        if self.local and self.base.startswith('file://'):
            self.base = self.base[7:]
        self._memo = {}

    @property
    def id(self):
        return self.base

    def _load(self, relpath):
        if self.local:
            p = os.path.join(self.base, relpath)
            if not os.path.exists(p):
                return None
            with open(p) as f:
                return json.loads(f.read())
        return http_get_json(self.base + '/' + relpath, cache=self.cache)

    def packument(self, name):
        if name in self._memo:
            return self._memo[name]
        d = self._load('packages/%s.json' % name)
        if d is not None and not isinstance(d.get('versions'), dict):
            raise FetchError("registry %s: bad metadata for %s" % (self.base, name))
        self._memo[name] = d
        return d

    def has(self, name):
        return self.packument(name) is not None

    def candidates(self, name):
        d = self.packument(name)
        if d is None:
            return []
        out = []
        for v, info in d['versions'].items():
            if not semver.valid(v):
                continue
            out.append(Candidate(name, v, info.get('dependencies') or {}, 'registry+' + self.base,
                                 info.get('dist') or {}, info.get('cpy'), bool(info.get('yanked')),
                                 {'description': info.get('description')}))
        return out

    def dist_tags(self, name):
        d = self.packument(name) or {}
        return d.get('dist-tags') or {}

    def search(self, term):
        idx = self._load('index.json')
        if not idx:
            return []
        term = term.lower()
        out = []
        for n, info in sorted((idx.get('packages') or {}).items()):
            if term in n.lower() or term in (info.get('description') or '').lower():
                out.append((n, info.get('latest'), info.get('description') or ''))
        return out

    def fetch(self, cand, dest_dir):
        """Obtain the tarball for cand; returns (path_in_cache_or_dest, sha256)."""
        dist = cand.dist
        sha = (dist.get('sha256') or '').lower()
        if not sha:
            raise IntegrityError("%s@%s has no sha256 in the registry" % (cand.name, cand.version))
        if self.cache.blob_has(sha) and self.cache.blob_verify(sha):
            return self.cache.blob_path(sha), sha
        url = dist.get('url')
        if not url:
            url = 'packages/%s/%s-%s.tar.gz' % (cand.name, cand.name, cand.version)
        tmp = os.path.join(dest_dir, '.dl-%s-%s.tar.gz' % (cand.name, cand.version))
        if self.local or not _is_url(url) and self.local:
            src = url if os.path.isabs(url) else os.path.join(self.base, url)
            if not os.path.exists(src):
                raise FetchError("missing tarball %s" % src)
            shutil.copyfile(src, tmp)
        else:
            full = url if _is_url(url) else self.base + '/' + url.lstrip('/')
            http_download(full, tmp, sha256=sha)
        try:
            got = self.cache.blob_put(tmp, sha)
        finally:
            if os.path.exists(tmp):
                os.remove(tmp)
        return self.cache.blob_path(got), got

# ---------------------------------------------------------------- github
class GitHub:
    kind = 'github'
    api = 'https://api.github.com'
    raw = 'https://raw.githubusercontent.com'
    codeload = 'https://codeload.github.com'

    def __init__(self, cache=None):
        self.cache = cache or Cache()

    def _hdr(self):
        t = config.github_token()
        return {'Authorization': 'Bearer ' + t} if t else {}

    def tags(self, owner, repo):
        url = '%s/repos/%s/%s/tags?per_page=100' % (self.api, owner, repo)
        d = http_get_json(url, self._hdr(), self.cache)
        if d is None:
            raise FetchError("github repo not found: %s/%s" % (owner, repo))
        out = []
        for t in d:
            nm = t.get('name', '')
            v = nm[1:] if nm[:1] == 'v' else nm
            if semver.valid(v):
                out.append((v, nm, (t.get('commit') or {}).get('sha')))
        return out

    def manifest_at(self, owner, repo, ref):
        url = '%s/%s/%s/%s/cpi.json' % (self.raw, owner, repo, ref)
        d = http_get_json(url, self._hdr(), self.cache, ttl=86400 * 365 if len(ref) == 40 else None)
        if d is None:
            raise FetchError("%s/%s@%s has no cpi.json" % (owner, repo, ref))
        return d

    def candidates(self, dep):
        sid = 'github+%s/%s' % (dep.owner, dep.repo)
        if dep.range is not None:
            out = []
            for v, tag, sha in self.tags(dep.owner, dep.repo):
                if not dep.range.test(v):
                    continue
                m = self.manifest_at(dep.owner, dep.repo, tag)
                out.append(Candidate(dep.name, v, m.get('dependencies') or {}, sid,
                                     {'ref': tag, 'commit': sha}, m.get('cpy'), False, {'manifest': m}))
            return out
        ref = dep.ref or 'HEAD'
        m = self.manifest_at(dep.owner, dep.repo, ref)
        v = m.get('version') or '0.0.0'
        return [Candidate(dep.name, v, m.get('dependencies') or {}, sid + '#' + ref,
                          {'ref': ref}, m.get('cpy'), False, {'manifest': m})]

    def fetch(self, cand, dest_dir):
        owner, repo = cand.source[7:].split('#')[0].split('/')
        ref = cand.dist['ref']
        url = '%s/%s/%s/tar.gz/%s' % (self.codeload, owner, repo, ref)
        tmp = os.path.join(dest_dir, '.dl-%s.tar.gz' % cand.name)
        http_download(url, tmp, self._hdr())
        try:
            sha = self.cache.blob_put(tmp)
        finally:
            if os.path.exists(tmp):
                os.remove(tmp)
        return self.cache.blob_path(sha), sha

# ---------------------------------------------------------------- url / path
class UrlProvider:
    kind = 'url'
    def __init__(self, cache=None):
        self.cache = cache or Cache()

    def candidates(self, dep):
        # the manifest is only known after download; do it now and cache the blob
        tmpd = tempfile.mkdtemp()
        try:
            tmp = os.path.join(tmpd, 'p.tar.gz')
            http_download(dep.url, tmp, sha256=dep.sha256)
            sha = self.cache.blob_put(tmp, dep.sha256)
        finally:
            shutil.rmtree(tmpd, ignore_errors=True)
        from cpm import installer
        m = installer.read_manifest_from_tar(self.cache.blob_path(sha), dep.name)
        return [Candidate(dep.name, m.get('version') or '0.0.0', m.get('dependencies') or {},
                          'url+' + dep.url, {'sha256': sha, 'url': dep.url}, m.get('cpy'), False, {'manifest': m})]

    def fetch(self, cand, dest_dir):
        sha = cand.dist['sha256']
        if not self.cache.blob_has(sha):
            tmp = os.path.join(dest_dir, '.dl.tar.gz')
            http_download(cand.dist['url'], tmp, sha256=sha)
            self.cache.blob_put(tmp, sha)
            os.remove(tmp)
        return self.cache.blob_path(sha), sha

class PathProvider:
    kind = 'path'
    def __init__(self, base_dir='.'):
        self.base_dir = base_dir

    def resolve_dir(self, dep):
        p = dep.path
        return p if os.path.isabs(p) else os.path.normpath(os.path.join(self.base_dir, p))

    def candidates(self, dep):
        d = self.resolve_dir(dep)
        from cpm import manifest
        m = manifest.load(d)
        return [Candidate(dep.name, m.get('version') or '0.0.0', m.get('dependencies') or {},
                          'path+' + dep.path, {'path': d}, m.get('cpy'), False, {'manifest': m.data})]
