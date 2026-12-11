# platform - best effort, reads /proc
def _read(path, default):
    try:
        f = open(path)
        s = f.read()
        f.close()
        return s.strip()
    except Exception:
        return default

def system():
    return _read('/proc/sys/kernel/ostype', 'Linux')

def node():
    return _read('/proc/sys/kernel/hostname', '')

def release():
    return _read('/proc/sys/kernel/osrelease', '')

def version():
    return _read('/proc/sys/kernel/version', '')

def machine():
    return _read('/proc/sys/kernel/arch', 'x86_64')

def processor():
    return ''

def architecture(executable=None, bits='', linkage=''):
    return ('64bit', 'ELF')

def python_version():
    return '3.12.0'

def python_version_tuple():
    return ('3', '12', '0')

def python_implementation():
    return 'CPython'

def python_compiler():
    return 'GCC'

def python_build():
    return ('main', '')

def python_branch():
    return ''

def python_revision():
    return ''

class uname_result:
    def __init__(self, system, node, release, version, machine):
        self.system = system
        self.node = node
        self.release = release
        self.version = version
        self.machine = machine
        self.processor = ''
    def __iter__(self):
        return iter(self._t())
    def __getitem__(self, i):
        return self._t()[i]
    def _t(self):
        return (self.system, self.node, self.release, self.version, self.machine, self.processor)
    def __len__(self):
        return 6
    def __eq__(self, other):
        return tuple(self) == tuple(other)
    def __repr__(self):
        return "uname_result(system=%r, node=%r, release=%r, version=%r, machine=%r)" % self._t()[:5]

def uname():
    return uname_result(system(), node(), release(), version(), machine())

def platform(aliased=False, terse=False):
    if terse:
        return system() + '-' + release()
    return system() + '-' + release() + '-' + machine() + '-with-glibc2.39'

def libc_ver(executable=None, lib='', version='', chunksize=16384):
    return ('glibc', '2.39')

def mac_ver(release='', versioninfo=('', '', ''), machine=''):
    return (release, versioninfo, machine)

def win32_ver(release='', version='', csd='', ptype=''):
    return (release, version, csd, ptype)

def java_ver(release='', vendor='', vminfo=('', '', ''), osinfo=('', '', '')):
    return (release, vendor, vminfo, osinfo)

def freedesktop_os_release():
    d = {}
    txt = _read('/etc/os-release', '')
    for line in txt.split('\n'):
        if '=' in line:
            k, v = line.split('=', 1)
            d[k] = v.strip('"\'')
    return d
