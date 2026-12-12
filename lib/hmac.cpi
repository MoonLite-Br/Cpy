import _native
import hashlib

trans_5C = None
digest_size = None

def _l1(x):
    if isinstance(x, str):
        raise TypeError("Strings must be encoded before hashing")
    return x._s

def _dname(d):
    if isinstance(d, str):
        return d.lower()
    if callable(d):
        return d()._name
    return d._name

class HMAC:
    def __init__(self, key, msg=None, digestmod=''):
        if not digestmod:
            raise TypeError("Missing required argument 'digestmod'.")
        if isinstance(key, str):
            raise TypeError("Strings must be encoded before hashing")
        self._dn = _dname(digestmod)
        self._key = _l1(key)
        self._msg = ''
        info = _native.digest_info(self._dn)
        self.digest_size = info[0]
        self.block_size = info[1]
        self.name = 'hmac-' + self._dn
        if msg is not None:
            self.update(msg)
    def update(self, msg):
        self._msg += _l1(msg)
    def digest(self):
        return _mk_bytes(_native.hmac(self._dn, self._key, self._msg))
    def hexdigest(self):
        return ''.join(['%02x' % ord(c) for c in self.digest()._s])
    def copy(self):
        h = HMAC(_mk_bytes(self._key), None, self._dn)
        h._msg = self._msg
        return h

def new(key, msg=None, digestmod=''):
    return HMAC(key, msg, digestmod)

def digest(key, msg, digest):
    return _mk_bytes(_native.hmac(_dname(digest), _l1(key), _l1(msg)))

def compare_digest(a, b):
    if isinstance(a, str) and isinstance(b, str):
        x, y = a, b
    else:
        x, y = _l1(a), _l1(b)
    if len(x) != len(y):
        return False
    r = 0
    for i in range(len(x)):
        r |= ord(x[i]) ^ ord(y[i])
    return r == 0
