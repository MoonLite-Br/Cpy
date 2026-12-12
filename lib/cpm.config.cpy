# cpm.config - locations and settings (env vars win over config.json)
import os
import json

def home():
    h = os.environ.get('CPI_HOME')
    if h:
        return h
    return os.path.join(os.path.expanduser('~'), '.cpi')

def cache_dir():
    return os.path.join(home(), 'cache')

def global_dir():
    return os.path.join(home(), 'global')

def config_path():
    return os.path.join(home(), 'config.json')

_cfg = None

def load():
    global _cfg
    if _cfg is not None:
        return _cfg
    _cfg = {}
    p = config_path()
    if os.path.exists(p):
        try:
            with open(p) as f:
                _cfg = json.loads(f.read())
        except Exception:
            _cfg = {}
    return _cfg

def reset():
    global _cfg
    _cfg = None

def save(cfg):
    os.makedirs(home(), exist_ok=True)
    with open(config_path(), 'w') as f:
        f.write(json.dumps(cfg, indent=2, sort_keys=True) + '\n')
    reset()

def registries(project_manifest=None):
    """Ordered registry list: CPI_REGISTRY env, project cpi.json, user config."""
    out = []
    env = os.environ.get('CPI_REGISTRY')
    if env:
        for r in env.replace(',', ' ').split():
            out.append(r)
    if project_manifest:
        for r in project_manifest.get('registries', []) or []:
            if r not in out:
                out.append(r)
    for r in load().get('registries', []) or []:
        if r not in out:
            out.append(r)
    return out

def github_token():
    return os.environ.get('GITHUB_TOKEN') or os.environ.get('GH_TOKEN') or load().get('github_token')

def offline():
    return os.environ.get('CPI_OFFLINE') == '1'

def meta_ttl():
    try:
        return int(os.environ.get('CPI_META_TTL', '600'))
    except ValueError:
        return 600

def allow_http():
    return os.environ.get('CPI_ALLOW_HTTP') == '1'
