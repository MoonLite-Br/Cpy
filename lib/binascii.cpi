import _native

class Error(ValueError):
    pass

class Incomplete(Exception):
    pass

def _l1(d):
    if isinstance(d, str):
        try:
            return d.encode('ascii')._s
        except Exception:
            raise ValueError("string argument should contain only ASCII characters")
    s = getattr(d, '_s', None)
    if s is None:
        raise TypeError("a bytes-like object is required, not '%s'" % type(d).__name__)
    return s

_HEX = '0123456789abcdef'

def hexlify(data, sep=None, bytes_per_sep=1):
    s = _l1(data)
    parts = [_HEX[ord(c) >> 4] + _HEX[ord(c) & 15] for c in s]
    if sep is None:
        return _mk_bytes(''.join(parts))
    if isinstance(sep, bytes):
        sep = sep._s
    n = bytes_per_sep
    if n == 0:
        return _mk_bytes(''.join(parts))
    out = []
    if n > 0:
        # group from the right
        k = len(parts)
        first = k % n
        groups = []
        if first:
            groups.append(''.join(parts[:first]))
        i = first
        while i < k:
            groups.append(''.join(parts[i:i + n]))
            i += n
    else:
        n = -n
        groups = [''.join(parts[i:i + n]) for i in range(0, len(parts), n)]
    return _mk_bytes(sep.join(groups))

b2a_hex = hexlify

def unhexlify(h):
    s = _l1(h)
    if len(s) % 2:
        raise Error("Odd-length string")
    out = []
    for i in range(0, len(s), 2):
        a = s[i]; b = s[i + 1]
        try:
            v = int(a + b, 16)
            if a in '+- ' or b in '+- ' or '_' in (a + b):
                raise ValueError
        except ValueError:
            raise Error("Non-hexadecimal digit found")
        out.append(chr(v))
    return _mk_bytes(''.join(out))

a2b_hex = unhexlify

_B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
_B64REV = {}
for _i in range(64):
    _B64REV[_B64[_i]] = _i

def b2a_base64(data, newline=True):
    s = _l1(data)
    out = []
    n = len(s)
    i = 0
    while i + 2 < n:
        v = (ord(s[i]) << 16) | (ord(s[i + 1]) << 8) | ord(s[i + 2])
        out.append(_B64[(v >> 18) & 63] + _B64[(v >> 12) & 63] + _B64[(v >> 6) & 63] + _B64[v & 63])
        i += 3
    r = n - i
    if r == 1:
        v = ord(s[i]) << 16
        out.append(_B64[(v >> 18) & 63] + _B64[(v >> 12) & 63] + '==')
    elif r == 2:
        v = (ord(s[i]) << 16) | (ord(s[i + 1]) << 8)
        out.append(_B64[(v >> 18) & 63] + _B64[(v >> 12) & 63] + _B64[(v >> 6) & 63] + '=')
    res = ''.join(out)
    if newline:
        res += '\n'
    return _mk_bytes(res)

def a2b_base64(data, strict_mode=False):
    s = _l1(data)
    acc = 0
    bits = 0
    out = []
    pad = 0
    nchars = 0
    for c in s:
        if c == '=':
            pad += 1
            continue
        v = _B64REV.get(c)
        if v is None:
            if strict_mode:
                raise Error("Only base64 data is allowed")
            continue
        if pad and strict_mode:
            raise Error("Excess data after padding")
        if pad:
            # data after padding: restart as CPython does (ignore padding seen)
            pad = 0
        nchars += 1
        acc = (acc << 6) | v
        bits += 6
        if bits >= 8:
            bits -= 8
            out.append(chr((acc >> bits) & 255))
            acc &= (1 << bits) - 1
    if nchars % 4 == 1:
        raise Error("Invalid base64-encoded string: number of data characters (%d) cannot be 1 more than a multiple of 4" % nchars)
    if nchars % 4 and pad == 0 or (nchars % 4 and (nchars % 4) + pad < 4):
        raise Error("Incorrect padding")
    return _mk_bytes(''.join(out))

def crc32(data, value=0):
    return _native.crc32(_l1(data), value)

def crc_hqx(data, value):
    crc = value
    for c in _l1(data):
        crc ^= ord(c) << 8
        for _ in range(8):
            if crc & 0x8000:
                crc = ((crc << 1) ^ 0x1021) & 0xFFFF
            else:
                crc = (crc << 1) & 0xFFFF
    return crc

def b2a_qp(data, quotetabs=False, istext=True, header=False):
    s = _l1(data)
    out = []
    for c in s:
        o = ord(c)
        if c == '=' or o > 126 or (o < 32 and c not in '\t\n') or (header and c == '_') or (quotetabs and c in '\t '):
            out.append('=%02X' % o)
        elif header and c == ' ':
            out.append('_')
        else:
            out.append(c)
    return _mk_bytes(''.join(out))

def a2b_qp(data, header=False):
    s = _l1(data)
    out = []
    i = 0
    n = len(s)
    while i < n:
        c = s[i]
        if c == '=':
            if i + 1 < n and s[i + 1] == '\n':
                i += 2
                continue
            if i + 2 < n + 0 and i + 2 <= n - 1:
                try:
                    out.append(chr(int(s[i + 1:i + 3], 16)))
                    i += 3
                    continue
                except ValueError:
                    pass
            out.append('=')
            i += 1
        elif header and c == '_':
            out.append(' ')
            i += 1
        else:
            out.append(c)
            i += 1
    return _mk_bytes(''.join(out))
