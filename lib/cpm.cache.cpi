# cpm.cache - metadata cache (TTL) and content-addressed tarball store
import os
import json
import time
import hashlib
import shutil
from cpm import config
from cpm.errors import IntegrityError

def _hexid(s):
    return hashlib.sha256(s.encode('utf-8')).hexdigest()

def sha256_file(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        while True:
            b = f.read(65536)
            if not b:
                break
            h.update(b)
    return h.hexdigest()

class Cache:
    def __init__(self, root=None):
        self.root = root or config.cache_dir()
        self.meta = os.path.join(self.root, 'meta')
        self.blobs = os.path.join(self.root, 'blobs')

    def _ensure(self):
        os.makedirs(self.meta, exist_ok=True)
        os.makedirs(self.blobs, exist_ok=True)

    # ---- metadata -------------------------------------------------------
    def meta_get(self, key, ttl=None, stale_ok=False):
        p = os.path.join(self.meta, _hexid(key) + '.json')
        if not os.path.exists(p):
            return None
        try:
            with open(p) as f:
                rec = json.loads(f.read())
        except ValueError:
            return None
        age = time.time() - rec.get('t', 0)
        if ttl is not None and age > ttl and not stale_ok:
            return None
        return rec.get('v')

    def meta_put(self, key, value):
        self._ensure()
        p = os.path.join(self.meta, _hexid(key) + '.json')
        tmp = p + '.tmp'
        with open(tmp, 'w') as f:
            f.write(json.dumps({'key': key, 't': time.time(), 'v': value}))
        os.replace(tmp, p)

    # ---- blobs ------------------------------------------------------------
    def blob_path(self, sha):
        return os.path.join(self.blobs, sha[:2], sha + '.tar.gz')

    def blob_has(self, sha):
        return os.path.exists(self.blob_path(sha))

    def blob_put(self, src_path, expect=None):
        """Move/copy a finished download into the store; returns its sha256."""
        self._ensure()
        sha = sha256_file(src_path)
        if expect and sha != expect.lower():
            raise IntegrityError("checksum mismatch: expected sha256 %s, got %s" % (expect, sha))
        dst = self.blob_path(sha)
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        if not os.path.exists(dst):
            shutil.copyfile(src_path, dst)
        return sha

    def blob_verify(self, sha):
        p = self.blob_path(sha)
        return os.path.exists(p) and sha256_file(p) == sha

    def clean(self):
        n = 0
        if os.path.isdir(self.root):
            for r, ds, fs in os.walk(self.root):
                n += len(fs)
            shutil.rmtree(self.root)
        return n

    def size(self):
        total = 0
        if os.path.isdir(self.root):
            for r, ds, fs in os.walk(self.root):
                for f in fs:
                    try:
                        total += os.path.getsize(r + '/' + f)
                    except OSError:
                        pass
        return total
