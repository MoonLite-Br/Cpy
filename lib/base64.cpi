import binascii

__all__ = ['encode', 'decode', 'encodebytes', 'decodebytes', 'b64encode', 'b64decode', 'b32encode', 'b32decode',
           'b32hexencode', 'b32hexdecode', 'b16encode', 'b16decode', 'b85encode', 'b85decode', 'a85encode',
           'a85decode', 'standard_b64encode', 'standard_b64decode', 'urlsafe_b64encode', 'urlsafe_b64decode']

def _bytes_from(s):
    if isinstance(s, str):
        try:
            return s.encode('ascii')
        except Exception:
            raise ValueError('string argument should contain only ASCII characters')
    if getattr(s, '_s', None) is not None:
        return s
    raise TypeError("a bytes-like object is required, not '%s'" % type(s).__name__)

def _tr(b, f, t):
    s = b._s
    out = []
    for c in s:
        i = f.find(c)
        out.append(t[i] if i >= 0 else c)
    return _mk_bytes(''.join(out))

def b64encode(s, altchars=None):
    s = _bytes_from(s)
    enc = binascii.b2a_base64(s, newline=False)
    if altchars is not None:
        altchars = _bytes_from(altchars)
        enc = _tr(enc, '+/', altchars._s)
    return enc

def b64decode(s, altchars=None, validate=False):
    s = _bytes_from(s)
    if altchars is not None:
        altchars = _bytes_from(altchars)
        s = _tr(s, altchars._s, '+/')
    if validate:
        for c in s._s:
            if not (c.isalnum() and ord(c) < 128 or c in '+/='):
                raise binascii.Error('Non-base64 digit found')
    return binascii.a2b_base64(s, strict_mode=validate)

def standard_b64encode(s):
    return b64encode(s)

def standard_b64decode(s):
    return b64decode(s)

def urlsafe_b64encode(s):
    return b64encode(s, b'-_')

def urlsafe_b64decode(s):
    return b64decode(s, b'-_')

_b32a = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567'
_b32hexa = '0123456789ABCDEFGHIJKLMNOPQRSTUV'

def _b32enc(s, alpha):
    s = _bytes_from(s)._s
    out = []
    for i in range(0, len(s), 5):
        chunk = s[i:i + 5]
        n = len(chunk)
        v = 0
        for c in chunk:
            v = (v << 8) | ord(c)
        v <<= 8 * (5 - n)
        chars = [alpha[(v >> (35 - 5 * k)) & 31] for k in range(8)]
        keep = {1: 2, 2: 4, 3: 5, 4: 7, 5: 8}[n]
        out.append(''.join(chars[:keep]) + '=' * (8 - keep))
    return _mk_bytes(''.join(out))

def _b32dec(s, alpha, casefold, map01):
    s = _bytes_from(s)._s
    if len(s) % 8:
        raise binascii.Error('Incorrect padding')
    if map01 is not None:
        m = _bytes_from(map01)._s
        s = s.replace('0', 'O').replace('1', m)
    if casefold:
        s = s.upper()
    stripped = s.rstrip('=')
    padlen = len(s) - len(stripped)
    acc = 0
    bits = 0
    out = []
    for c in stripped:
        i = alpha.find(c)
        if i < 0:
            raise binascii.Error('Non-base32 digit found')
        acc = (acc << 5) | i
        bits += 5
        if bits >= 8:
            bits -= 8
            out.append(chr((acc >> bits) & 255))
            acc &= (1 << bits) - 1
    return _mk_bytes(''.join(out))

def b32encode(s):
    return _b32enc(s, _b32a)

def b32decode(s, casefold=False, map01=None):
    return _b32dec(s, _b32a, casefold, map01)

def b32hexencode(s):
    return _b32enc(s, _b32hexa)

def b32hexdecode(s, casefold=False):
    return _b32dec(s, _b32hexa, casefold, None)

def b16encode(s):
    return binascii.hexlify(_bytes_from(s)).upper()

def b16decode(s, casefold=False):
    s = _bytes_from(s)
    if not casefold:
        for c in s._s:
            if c in 'abcdef':
                raise binascii.Error('Non-base16 digit found')
    try:
        return binascii.unhexlify(s)
    except binascii.Error:
        raise binascii.Error('Non-base16 digit found') if len(s) % 2 == 0 else binascii.Error('Odd-length string')

def encodebytes(s):
    s = _bytes_from(s)._s
    out = []
    for i in range(0, len(s), 57):
        out.append(binascii.b2a_base64(_mk_bytes(s[i:i + 57]))._s)
    return _mk_bytes(''.join(out))

def decodebytes(s):
    return binascii.a2b_base64(_bytes_from(s))

def encode(input, output):
    while True:
        chunk = input.read(57)
        if not chunk:
            break
        output.write(binascii.b2a_base64(chunk))

def decode(input, output):
    while True:
        line = input.readline()
        if not line:
            break
        output.write(binascii.a2b_base64(line))

_a85chars = [chr(i) for i in range(33, 118)]
_b85alpha = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz!#$%&()*+-;<=>?@^_`{|}~'

def b85encode(b, pad=False):
    s = _bytes_from(b)._s
    padding = (-len(s)) % 4
    s = s + '\0' * padding
    out = []
    for i in range(0, len(s), 4):
        v = (ord(s[i]) << 24) | (ord(s[i + 1]) << 16) | (ord(s[i + 2]) << 8) | ord(s[i + 3])
        chunk = []
        for _ in range(5):
            chunk.append(_b85alpha[v % 85])
            v //= 85
        out.append(''.join(reversed(chunk)))
    r = ''.join(out)
    if padding and not pad:
        r = r[:-padding]
    return _mk_bytes(r)

def b85decode(b):
    s = _bytes_from(b)._s
    padding = (-len(s)) % 5
    s = s + '~' * padding
    out = []
    for i in range(0, len(s), 5):
        v = 0
        for c in s[i:i + 5]:
            k = _b85alpha.find(c)
            if k < 0:
                raise ValueError('bad base85 character at position %d' % i)
            v = v * 85 + k
        out.append(chr((v >> 24) & 255) + chr((v >> 16) & 255) + chr((v >> 8) & 255) + chr(v & 255))
    r = ''.join(out)
    if padding:
        r = r[:-padding]
    return _mk_bytes(r)

def a85encode(b, foldspaces=False, wrapcol=0, pad=False, adobe=False):
    s = _bytes_from(b)._s
    padding = (-len(s)) % 4
    s = s + '\0' * padding
    out = []
    for i in range(0, len(s), 4):
        v = (ord(s[i]) << 24) | (ord(s[i + 1]) << 16) | (ord(s[i + 2]) << 8) | ord(s[i + 3])
        if v == 0 and not (i + 4 == len(s) and padding):
            out.append('z')
            continue
        chunk = []
        for _ in range(5):
            chunk.append(chr(33 + v % 85))
            v //= 85
        out.append(''.join(reversed(chunk)))
    r = ''.join(out)
    if padding and not pad:
        r = r[:-padding]
    if adobe:
        r = '<~' + r + '~>'
    return _mk_bytes(r)

def a85decode(b, foldspaces=False, adobe=False, ignorechars=b' \t\n\r\v'):
    s = _bytes_from(b)._s
    if adobe:
        if s.startswith('<~'):
            s = s[2:]
        if s.endswith('~>'):
            s = s[:-2]
    out = []
    group = []
    for c in s:
        if c in ' \t\n\r\v':
            continue
        if c == 'z' and not group:
            out.append('\0\0\0\0')
            continue
        o = ord(c)
        if o < 33 or o > 117:
            raise ValueError('Non-Ascii85 digit found: %s' % c)
        group.append(o - 33)
        if len(group) == 5:
            v = 0
            for g in group:
                v = v * 85 + g
            out.append(chr((v >> 24) & 255) + chr((v >> 16) & 255) + chr((v >> 8) & 255) + chr(v & 255))
            group = []
    r = ''.join(out)
    if group:
        padn = 5 - len(group)
        group += [84] * padn
        v = 0
        for g in group:
            v = v * 85 + g
        tail = chr((v >> 24) & 255) + chr((v >> 16) & 255) + chr((v >> 8) & 255) + chr(v & 255)
        r += tail[:4 - padn]
    return _mk_bytes(r)
