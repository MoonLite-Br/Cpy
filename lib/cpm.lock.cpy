# cpm.lock - cpi.lock read/write
import os
import json
from cpm.errors import CpmError

def path(project):
    return os.path.join(project, 'cpi.lock')

def load(project):
    p = path(project)
    if not os.path.exists(p):
        return None
    try:
        with open(p) as f:
            d = json.loads(f.read())
    except ValueError:
        raise CpmError("cpi.lock is corrupt (delete it and run `cpm install`)")
    if d.get('lockfileVersion') != 1:
        raise CpmError("unsupported cpi.lock version %r" % (d.get('lockfileVersion'),))
    return d

def build(resolved, root_specs):
    pk = {}
    for n in sorted(resolved):
        c = resolved[n]
        e = {'version': c.version, 'source': c.source}
        sha = c.dist.get('sha256')
        if sha:
            e['sha256'] = sha
        if c.dist.get('commit'):
            e['commit'] = c.dist['commit']
        if c.dist.get('ref'):
            e['ref'] = c.dist['ref']
        if c.deps:
            e['dependencies'] = {k: c.deps[k] for k in sorted(c.deps)}
        pk[n] = e
    return {'lockfileVersion': 1, 'root': {k: root_specs[k] for k in sorted(root_specs)}, 'packages': pk}

def save(project, data):
    with open(path(project), 'w') as f:
        f.write(json.dumps(data, indent=2) + '\n')

def versions(lock):
    if not lock:
        return {}
    return {n: e['version'] for n, e in lock.get('packages', {}).items()}
