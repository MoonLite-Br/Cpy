import _native

def _l1(data):
    if isinstance(data, str):
        raise TypeError("Strings must be encoded before hashing")
    s = getattr(data, '_s', None)
    if s is None:
        raise TypeError("object supporting the buffer API required")
    return s

_NAMES = ('md5', 'sha1', 'sha224', 'sha256', 'sha384', 'sha512', 'sha512_224', 'sha512_256',
          'sha3_224', 'sha3_256', 'sha3_384', 'sha3_512', 'blake2b', 'blake2s', 'sha3_224', 'shake_128', 'shake_256', 'ripemd160')
algorithms_guaranteed = {'md5', 'sha1', 'sha224', 'sha256', 'sha384', 'sha512', 'sha3_224', 'sha3_256',
                         'sha3_384', 'sha3_512', 'blake2b', 'blake2s', 'shake_128', 'shake_256'}
algorithms_available = set(algorithms_guaranteed) | {'sha512_224', 'sha512_256'}

class _Hash:
    def __init__(self, name, data=b'', digest_size=None):
        self._name = name.lower()
        self._ossl = self._name.replace('_', '-')
        if self._ossl == 'sha3-224' or True:
            pass
        info = _native.digest_info(self._name)
        self.digest_size = info[0]
        self.block_size = info[1]
        self._xof = self._name.startswith('shake_')
        if self._xof:
            self.digest_size = 0
        self._buf = ''
        if data:
            self.update(data)

    @property
    def name(self):
        return self._name.replace('sha3_', 'sha3_')

    def update(self, data):
        self._buf += _l1(data)

    def _mk(self, s):
        return _mk_bytes(s)

    def digest(self, length=None):
        if self._xof:
            if length is None:
                raise TypeError("digest() missing required argument 'length' (pos 1)")
            return _mk_bytes(_native.digest(self._name, self._buf, length))
        return _mk_bytes(_native.digest(self._name, self._buf))

    def hexdigest(self, length=None):
        d = self.digest(length)._s
        return ''.join(['%02x' % ord(c) for c in d])

    def copy(self):
        h = _Hash(self._name)
        h._buf = self._buf
        return h

    def __repr__(self):
        return "<%s _hashlib.HASH object @ 0x7f0000000000>" % self._name

def new(name, data=b'', **kw):
    return _Hash(name, data)

def _mkctor(nm):
    def ctor(data=b'', **kw):
        return _Hash(nm, data)
    ctor.__name__ = nm
    return ctor

md5 = _mkctor('md5')
sha1 = _mkctor('sha1')
sha224 = _mkctor('sha224')
sha256 = _mkctor('sha256')
sha384 = _mkctor('sha384')
sha512 = _mkctor('sha512')
sha3_224 = _mkctor('sha3_224')
sha3_256 = _mkctor('sha3_256')
sha3_384 = _mkctor('sha3_384')
sha3_512 = _mkctor('sha3_512')
blake2b = _mkctor('blake2b')
blake2s = _mkctor('blake2s')
shake_128 = _mkctor('shake_128')
shake_256 = _mkctor('shake_256')

def pbkdf2_hmac(hash_name, password, salt, iterations, dklen=None):
    nm = hash_name.lower()
    info = _native.digest_info(nm)
    if dklen is None:
        dklen = info[0]
    if dklen < 1:
        raise ValueError("key length must be greater than 0.")
    return _mk_bytes(_native.pbkdf2(nm, _l1(password), _l1(salt), iterations, dklen))

def file_digest(fileobj, digest):
    h = new(digest) if isinstance(digest, str) else digest()
    while True:
        b = fileobj.read(65536)
        if not b:
            break
        h.update(b)
    return h
