# cpm.templates - project scaffolds for `cpm new`
import os
from cpm import manifest
from cpm.errors import CpmError

def _lib(name):
    return {
        'cpi.json': '{\n  "name": "%s",\n  "version": "0.1.0",\n  "description": "",\n  "license": "MIT",\n  "src": "src",\n  "cpy": ">=1.13",\n  "scripts": {\n    "test": "cpm test"\n  },\n  "dependencies": {}\n}\n' % name,
        'src/%s.cpi' % name.replace('-', '_'): '"""%s"""\n\n__version__ = "0.1.0"\n\ndef hello(who="world"):\n    return "hello, " + who\n' % name,
        'tests/test_basic.cpi': 'import %s\n\nassert %s.hello() == "hello, world"\nassert %s.hello("cpy") == "hello, cpy"\nprint("ok")\n' % ((name.replace('-', '_'),) * 3),
        'README.md': '# %s\n\n```\ncpm add %s\n```\n\n```python\nimport %s\nprint(%s.hello())\n```\n' % ((name,) + (name.replace('-', '_'),) * 3 if False else (name, name, name.replace('-', '_'), name.replace('-', '_'))),
        '.gitignore': 'cpi_modules/\ndist/\n*.tar.gz\n',
    }

def _app(name):
    return {
        'cpi.json': '{\n  "name": "%s",\n  "version": "0.1.0",\n  "license": "MIT",\n  "src": ".",\n  "cpy": ">=1.13",\n  "scripts": {\n    "start": "cpy main.cpi",\n    "test": "cpm test"\n  },\n  "dependencies": {}\n}\n' % name,
        'main.cpi': 'def main():\n    print("hello from %s")\n\nif __name__ == "__main__":\n    main()\n' % name,
        'tests/test_main.cpi': 'print("ok")\n',
        '.gitignore': 'cpi_modules/\ndist/\n*.tar.gz\n',
    }

def _cli(name):
    mod = name.replace('-', '_')
    return {
        'cpi.json': '{\n  "name": "%s",\n  "version": "0.1.0",\n  "license": "MIT",\n  "src": "src",\n  "cpy": ">=1.13",\n  "bin": {\n    "%s": "bin/%s.cpi"\n  },\n  "dependencies": {}\n}\n' % (name, name, name),
        'src/%s.cpi' % mod: 'import sys\n\ndef main(argv=None):\n    argv = sys.argv[1:] if argv is None else argv\n    if not argv:\n        print("usage: %s NAME")\n        return 1\n    print("hello, " + argv[0])\n    return 0\n' % name,
        'bin/%s.cpi' % name: 'import sys\nimport %s\nsys.exit(%s.main())\n' % (mod, mod),
        'tests/test_cli.cpi': 'import %s\nassert %s.main(["x"]) == 0\nprint("ok")\n' % (mod, mod),
        '.gitignore': 'cpi_modules/\ndist/\n*.tar.gz\n',
    }

TEMPLATES = {'lib': _lib, 'app': _app, 'cli': _cli}

def create(dirname, template='lib', name=None):
    if template not in TEMPLATES:
        raise CpmError("unknown template %r (choose: %s)" % (template, ', '.join(sorted(TEMPLATES))))
    name = (name or os.path.basename(os.path.abspath(dirname))).lower().replace('_', '-').replace(' ', '-')
    if not manifest.valid_name(name):
        raise CpmError("invalid package name %r" % name)
    if os.path.exists(dirname) and os.listdir(dirname):
        raise CpmError("directory %s exists and is not empty" % dirname)
    files = TEMPLATES[template](name)
    for rel in sorted(files):
        p = os.path.join(dirname, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, 'w') as f:
            f.write(files[rel])
    return sorted(files)
