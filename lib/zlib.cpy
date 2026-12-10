import _native

MAX_WBITS = 15
DEFLATED = 8
DEF_MEM_LEVEL = 8
DEF_BUF_SIZE = 16384
Z_NO_COMPRESSION = 0
Z_BEST_SPEED = 1
Z_BEST_COMPRESSION = 9
Z_DEFAULT_COMPRESSION = -1
Z_DEFAULT_STRATEGY = 0
Z_FILTERED = 1
Z_HUFFMAN_ONLY = 2
Z_FINISH = 4
Z_SYNC_FLUSH = 2
Z_NO_FLUSH = 0
ZLIB_VERSION = '1.3.1'

class error(Exception):
    pass

def _l1(d):
    s = getattr(d, '_s', None)
    if s is None:
        raise TypeError("a bytes-like object is required, not '%s'" % type(d).__name__)
    return s

def crc32(data, value=0):
    return _native.crc32(_l1(data), value)

def adler32(data, value=1):
    if value == 1:
        return _native.adler32(_l1(data))
    return _native.adler32(_l1(data), value)

def compress(data, level=-1, wbits=15):
    if level < -1 or level > 9:
        raise error("Bad compression level")
    return _mk_bytes(_native.zcompress(_l1(data), level, wbits))

def decompress(data, wbits=15, bufsize=16384):
    try:
        return _mk_bytes(_native.zdecompress(_l1(data), wbits))
    except ValueError as e:
        raise error(str(e))

class _Compress:
    def __init__(self, level, wbits):
        self._l = level; self._w = wbits; self._b = ''
    def compress(self, data):
        self._b += _l1(data)
        return b''
    def flush(self, mode=4):
        r = _mk_bytes(_native.zcompress(self._b, self._l, self._w))
        self._b = ''
        return r

class _Decompress:
    def __init__(self, wbits):
        self._w = wbits; self._b = ''; self.eof = False
        self.unused_data = b''; self.unconsumed_tail = b''
    def decompress(self, data, max_length=0):
        self._b += _l1(data)
        try:
            r = _native.zdecompress(self._b, self._w)
        except ValueError:
            return b''
        self._b = ''
        self.eof = True
        return _mk_bytes(r)
    def flush(self, length=0):
        return b''

def compressobj(level=-1, method=8, wbits=15, memLevel=8, strategy=0, zdict=None):
    return _Compress(level, wbits)

def decompressobj(wbits=15, zdict=b''):
    return _Decompress(wbits)
