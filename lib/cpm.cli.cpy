# cpm.cli - the `cpm` command line
import sys
import os
import json
import shutil
from cpm import config, manifest, core, semver, installer, lock as _lock, providers, templates
from cpm.cache import Cache
from cpm.errors import CpmError

VERSION = '0.1.0'

HELP = """cpm %s - package manager for cpy (.cpi)

usage: cpm <command> [options]

project
  init [--name N]              create cpi.json in this directory
  new DIR [--template T]       scaffold a project (lib | app | cli)
  test [filter]                run tests/test*.cpi
  build                        run tests, then pack into dist/
  install [--frozen] [--prod]  install everything from cpi.json / cpi.lock
  add [-D] pkg[@range] ...     add dependencies (github:owner/repo[#ref], url:..., path:...)
  remove pkg ...               remove dependencies
  update [pkg ...]             re-resolve to the newest allowed versions
  run script [-- args]         run a script from cpi.json "scripts"
queries
  list                         installed packages
  tree                         dependency tree
  why pkg                      who requires pkg
  outdated                     newer versions available
  search term                  search the registries' index.json
publishing (static registry directory)
  pack [--out DIR]             build NAME-VERSION.tar.gz
  publish --registry DIR       add this package to a local static registry
  yank [--undo] pkg@ver --registry DIR
settings
  registry list|add URL|remove URL
  cache info|clean|path
  config get|set KEY [VALUE]

env: CPI_HOME, CPI_REGISTRY, GITHUB_TOKEN, CPI_OFFLINE=1, CPI_ALLOW_HTTP=1
""" % VERSION

def _parse(args, flags, opts=()):
    """flags: set of boolean names; opts: names taking a value.  returns (pos, flagdict)"""
    pos = []
    f = {}
    i = 0
    while i < len(args):
        a = args[i]
        if a == '--':
            pos.extend(args[i + 1:])
            break
        if a.startswith('-') and len(a) > 1:
            k = a.lstrip('-')
            if '=' in k:
                k, v = k.split('=', 1)
                if k not in opts:
                    raise CpmError("unknown option --%s" % k)
                f[k] = v
            elif k in opts:
                i += 1
                if i >= len(args):
                    raise CpmError("option --%s needs a value" % k)
                f[k] = args[i]
            elif k in flags:
                f[k] = True
            else:
                raise CpmError("unknown option %s" % a)
        else:
            pos.append(a)
        i += 1
    return pos, f

def _project(quiet=False):
    d = manifest.find('.')
    if d is None:
        raise CpmError("no cpi.json found here or in a parent directory (run `cpm init`)")
    return core.Project(d, quiet)

def _summary(res):
    return "%d package%s installed" % (len(res), '' if len(res) == 1 else 's')

def cmd_init(a):
    pos, f = _parse(a, set(), ('name', 'version'))
    p = core.init_project('.', f.get('name'), f.get('version', '0.1.0'))
    print("created " + p)

def cmd_new(a):
    pos, f = _parse(a, set(), ('template', 't'))
    if len(pos) != 1:
        raise CpmError("usage: cpm new DIR [--template lib|app|cli]")
    files = templates.create(pos[0], f.get('template') or f.get('t') or 'lib')
    print("created %s (%d files)" % (pos[0], len(files)))

def cmd_test(a):
    import subprocess
    pr = _project()
    tdir = os.path.join(pr.root, 'tests')
    if not os.path.isdir(tdir):
        raise CpmError("no tests/ directory")
    names = sorted(n for n in os.listdir(tdir) if n.startswith('test') and (n.endswith('.cpi') or n.endswith('.cpy')))
    if a:
        names = [n for n in names if any(x in n for x in a)]
    ok = bad = 0
    env = os.environ.copy()
    src = os.path.join(pr.root, pr.manifest().get('src', '.'))
    env['CPY_PATH'] = src + (':' + env['CPY_PATH'] if env.get('CPY_PATH') else '')
    for n in names:
        r = subprocess.run([sys.executable, os.path.join(tdir, n)], cwd=pr.root, env=dict(env), capture_output=True)
        if r.returncode == 0:
            ok += 1
            print("ok    " + n)
        else:
            bad += 1
            print("FAIL  " + n)
            sys.stdout.write(r.stdout.decode('utf-8', 'replace'))
            sys.stdout.write(r.stderr.decode('utf-8', 'replace'))
    print("%d passed, %d failed" % (ok, bad))
    if bad:
        raise CpmError("tests failed")

def cmd_build(a):
    pos, f = _parse(a, {'notest'})
    if not f.get('notest') and os.path.isdir('tests'):
        cmd_test([])
    path, sha, m, files = core.pack('.', 'dist')
    print("built %s  (%d files)\nsha256 %s" % (path, len(files), sha))

def cmd_install(a):
    pos, f = _parse(a, {'frozen', 'prod', 'quiet', 'q'})
    pr = _project(bool(f.get('quiet') or f.get('q')))
    res = pr.install(dev=not f.get('prod'), frozen=bool(f.get('frozen')))
    print(_summary(res))

def cmd_add(a):
    pos, f = _parse(a, {'D', 'dev', 'save-dev'})
    if not pos:
        raise CpmError("usage: cpm add [-D] pkg[@range] ...")
    pr = _project()
    res = pr.add(pos, dev=bool(f.get('D') or f.get('dev') or f.get('save-dev')))
    print(_summary(res))

def cmd_remove(a):
    pos, f = _parse(a, set())
    if not pos:
        raise CpmError("usage: cpm remove pkg ...")
    res = _project().remove(pos)
    print(_summary(res))

def cmd_update(a):
    pos, f = _parse(a, set())
    res = _project().install(update=pos)
    print(_summary(res))

def cmd_list(a):
    pr = _project()
    inst = installer.installed(pr.root)
    if not inst:
        print("(nothing installed)")
    for n, m in sorted(inst.items()):
        print("%s@%s  %s" % (n, m['version'], m['source']))

def cmd_tree(a):
    for l in _project().tree():
        print(l)

def cmd_why(a):
    if len(a) != 1:
        raise CpmError("usage: cpm why pkg")
    for l in _project().why(a[0]):
        print(l)

def cmd_outdated(a):
    rows = _project().outdated()
    if not rows:
        print("everything is up to date")
        return
    print("%-24s %-10s %-10s %-10s" % ('package', 'current', 'wanted', 'latest'))
    for r in rows:
        print("%-24s %-10s %-10s %-10s" % r)

def cmd_search(a):
    if len(a) != 1:
        raise CpmError("usage: cpm search term")
    pr = core.Project('.')
    n = 0
    for r in pr.registries(None):
        for name, latest, desc in r.search(a[0]):
            print("%-24s %-10s %s" % (name, latest or '-', desc))
            n += 1
    if not n:
        print("no matches")

def cmd_pack(a):
    pos, f = _parse(a, set(), ('out',))
    path, sha, m, files = core.pack('.', f.get('out'))
    print("%s  (%d files)\nsha256 %s" % (path, len(files), sha))

def cmd_publish(a):
    pos, f = _parse(a, {'force'}, ('registry',))
    reg = f.get('registry') or (config.registries() or [None])[0]
    if not reg or providers._is_url(reg):
        raise CpmError("publish needs --registry DIR (a local directory you then host statically)")
    name, ver, sha, nf = core.publish('.', os.path.abspath(reg), bool(f.get('force')))
    print("published %s@%s to %s (%d files)\nsha256 %s" % (name, ver, reg, nf, sha))

def cmd_yank(a):
    pos, f = _parse(a, {'undo'}, ('registry',))
    if len(pos) != 1 or '@' not in pos[0] or not f.get('registry'):
        raise CpmError("usage: cpm yank [--undo] name@version --registry DIR")
    n, v = pos[0].split('@', 1)
    core.yank(os.path.abspath(f['registry']), n, v, bool(f.get('undo')))
    print(("unyanked " if f.get('undo') else "yanked ") + pos[0])

def cmd_run(a):
    if not a:
        pr = _project()
        sc = pr.manifest().get('scripts') or {}
        for k in sorted(sc):
            print("%-16s %s" % (k, sc[k]))
        return
    pr = _project()
    sc = pr.manifest().get('scripts') or {}
    if a[0] not in sc:
        raise CpmError("no such script: %s" % a[0])
    import subprocess
    env = dict(os.environ.copy())
    mods = os.path.join(pr.root, 'cpi_modules')
    env['PATH'] = os.path.join(mods, 'bin') + ':' + env.get('PATH', '')
    cmd = sc[a[0]]
    for x in a[1:]:
        cmd += " '" + x.replace("'", "'\\''") + "'"
    r = subprocess.run(['sh', '-c', cmd], cwd=pr.root, env=env)
    sys.exit(r.returncode)

def cmd_registry(a):
    cfg = dict(config.load())
    regs = list(cfg.get('registries') or [])
    if not a or a[0] == 'list':
        for r in regs:
            print(r)
        if not regs:
            print("(none; use `cpm registry add URL_OR_DIR` or CPI_REGISTRY)")
        return
    if a[0] == 'add' and len(a) == 2:
        u = a[1]
        if not providers._is_url(u):
            u = os.path.abspath(u)
        if u not in regs:
            regs.append(u)
    elif a[0] == 'remove' and len(a) == 2:
        u = a[1] if providers._is_url(a[1]) else os.path.abspath(a[1])
        if u in regs:
            regs.remove(u)
        else:
            raise CpmError("not configured: " + a[1])
    else:
        raise CpmError("usage: cpm registry list|add URL|remove URL")
    cfg['registries'] = regs
    config.save(cfg)
    print("ok (%d registr%s)" % (len(regs), 'y' if len(regs) == 1 else 'ies'))

def cmd_cache(a):
    c = Cache()
    sub = a[0] if a else 'info'
    if sub == 'path':
        print(c.root)
    elif sub == 'info':
        print("%s  %d bytes" % (c.root, c.size()))
    elif sub == 'clean':
        print("removed %d files" % c.clean())
    else:
        raise CpmError("usage: cpm cache info|clean|path")

def cmd_config(a):
    cfg = dict(config.load())
    if not a or a[0] == 'get' and len(a) == 1:
        print(json.dumps(cfg, indent=2, sort_keys=True))
    elif a[0] == 'get' and len(a) == 2:
        print(cfg.get(a[1], ''))
    elif a[0] == 'set' and len(a) == 3:
        cfg[a[1]] = a[2]
        config.save(cfg)
    else:
        raise CpmError("usage: cpm config get [KEY] | set KEY VALUE")

COMMANDS = {
    'new': cmd_new, 'test': cmd_test, 'build': cmd_build, 'init': cmd_init, 'install': cmd_install, 'i': cmd_install, 'add': cmd_add, 'remove': cmd_remove,
    'rm': cmd_remove, 'update': cmd_update, 'list': cmd_list, 'ls': cmd_list, 'tree': cmd_tree,
    'why': cmd_why, 'outdated': cmd_outdated, 'search': cmd_search, 'pack': cmd_pack,
    'publish': cmd_publish, 'yank': cmd_yank, 'run': cmd_run, 'registry': cmd_registry,
    'cache': cmd_cache, 'config': cmd_config,
}

def run(argv):
    if not argv or argv[0] in ('-h', '--help', 'help'):
        print(HELP)
        return 0
    if argv[0] in ('-V', '--version', 'version'):
        print('cpm ' + VERSION)
        return 0
    fn = COMMANDS.get(argv[0])
    if fn is None:
        sys.stderr.write("cpm: unknown command %r (try `cpm help`)\n" % argv[0])
        return 2
    try:
        fn(argv[1:])
    except CpmError as e:
        sys.stderr.write("cpm: error: %s\n" % e)
        return getattr(e, 'exit_code', 1)
    return 0

def main(argv=None):
    if argv is None:
        argv = sys.argv[1:]
    sys.exit(run(argv))
