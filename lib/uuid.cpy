# lib/uuid.cpy - pure-cpy uuid (UUID class, uuid1/3/4/5; 3/5 need hashlib)
import random as _random
import time as _time


class SafeUUID:
    safe = 0
    unsafe = -1
    unknown = None


RESERVED_NCS = "reserved for NCS compatibility"
RFC_4122 = "specified in RFC 4122"
RESERVED_MICROSOFT = "reserved for Microsoft compatibility"
RESERVED_FUTURE = "reserved for future definition"


def _hexint_to_hex(i):
    return "%032x" % i


class UUID:
    def __init__(self, hex=None, bytes=None, bytes_le=None, fields=None, int=None, version=None, *, is_safe=None):
        if [hex, bytes, bytes_le, fields, int].count(None) != 4:
            raise TypeError("one of the hex, bytes, bytes_le, fields, or int arguments must be given")
        if hex is not None:
            hex = hex.replace("urn:", "").replace("uuid:", "")
            hex = hex.strip("{}").replace("-", "")
            if len(hex) != 32:
                raise ValueError("badly formed hexadecimal UUID string")
            int_ = _int(hex, 16)
        elif bytes_le is not None:
            if len(bytes_le) != 16:
                raise ValueError("bytes_le is not a 16-char string")
            b = list(bytes_le)
            b = [b[3], b[2], b[1], b[0], b[5], b[4], b[7], b[6]] + b[8:]
            int_ = 0
            for x in b:
                int_ = (int_ << 8) | (_ord(x))
        elif bytes is not None:
            if len(bytes) != 16:
                raise ValueError("bytes is not a 16-char string")
            int_ = 0
            for x in bytes:
                int_ = (int_ << 8) | (_ord(x))
        elif fields is not None:
            if len(fields) != 6:
                raise ValueError("fields is not a 6-tuple")
            time_low, time_mid, time_hi_version, clock_seq_hi_variant, clock_seq_low, node = fields
            if not 0 <= time_low < (1 << 32):
                raise ValueError("field 1 out of range (need a 32-bit value)")
            if not 0 <= time_mid < (1 << 16):
                raise ValueError("field 2 out of range (need a 16-bit value)")
            if not 0 <= time_hi_version < (1 << 16):
                raise ValueError("field 3 out of range (need a 16-bit value)")
            if not 0 <= clock_seq_hi_variant < (1 << 8):
                raise ValueError("field 4 out of range (need an 8-bit value)")
            if not 0 <= clock_seq_low < (1 << 8):
                raise ValueError("field 5 out of range (need an 8-bit value)")
            if not 0 <= node < (1 << 48):
                raise ValueError("field 6 out of range (need a 48-bit value)")
            clock_seq = (clock_seq_hi_variant << 8) | clock_seq_low
            int_ = (time_low << 96) | (time_mid << 80) | (time_hi_version << 64) | (clock_seq << 48) | node
        else:
            int_ = int
            if not 0 <= int_ < (1 << 128):
                raise ValueError("int is out of range (need a 128-bit value)")
        if version is not None:
            if not 1 <= version <= 5:
                raise ValueError("illegal version number")
            int_ &= ~(0xC000 << 48)
            int_ |= 0x8000 << 48
            int_ &= ~(0xF000 << 64)
            int_ |= version << 76
        self._int = int_
        self.is_safe = SafeUUID.unknown if is_safe is None else is_safe

    @property
    def int(self):
        return self._int

    @property
    def hex(self):
        return "%032x" % self._int

    @property
    def bytes(self):
        return [(self._int >> (8 * (15 - i))) & 0xFF for i in range(16)]

    @property
    def fields(self):
        return (self.time_low, self.time_mid, self.time_hi_version, self.clock_seq_hi_variant, self.clock_seq_low, self.node)

    @property
    def time_low(self):
        return self._int >> 96

    @property
    def time_mid(self):
        return (self._int >> 80) & 0xFFFF

    @property
    def time_hi_version(self):
        return (self._int >> 64) & 0xFFFF

    @property
    def clock_seq_hi_variant(self):
        return (self._int >> 56) & 0xFF

    @property
    def clock_seq_low(self):
        return (self._int >> 48) & 0xFF

    @property
    def time(self):
        return ((self.time_hi_version & 0x0FFF) << 48) | (self.time_mid << 32) | self.time_low

    @property
    def clock_seq(self):
        return ((self.clock_seq_hi_variant & 0x3F) << 8) | self.clock_seq_low

    @property
    def node(self):
        return self._int & 0xFFFFFFFFFFFF

    @property
    def urn(self):
        return "urn:uuid:" + str(self)

    @property
    def variant(self):
        if not self._int & (0x8000 << 48):
            return RESERVED_NCS
        elif not self._int & (0x4000 << 48):
            return RFC_4122
        elif not self._int & (0x2000 << 48):
            return RESERVED_MICROSOFT
        return RESERVED_FUTURE

    @property
    def version(self):
        if self.variant == RFC_4122:
            return (self._int >> 76) & 0xF
        return None

    def __str__(self):
        h = "%032x" % self._int
        return "%s-%s-%s-%s-%s" % (h[:8], h[8:12], h[12:16], h[16:20], h[20:])

    def __repr__(self):
        return "UUID('%s')" % str(self)

    def __int__(self):
        return self._int

    def __eq__(self, other):
        if isinstance(other, UUID):
            return self._int == other._int
        return False

    def __ne__(self, other):
        return not self.__eq__(other)

    def __lt__(self, other):
        if isinstance(other, UUID):
            return self._int < other._int
        raise TypeError("'<' not supported between instances of 'UUID' and '%s'" % type(other).__name__)

    def __gt__(self, other):
        if isinstance(other, UUID):
            return self._int > other._int
        raise TypeError("'>' not supported between instances of 'UUID' and '%s'" % type(other).__name__)

    def __le__(self, other):
        if isinstance(other, UUID):
            return self._int <= other._int
        raise TypeError("'<=' not supported between instances of 'UUID' and '%s'" % type(other).__name__)

    def __ge__(self, other):
        if isinstance(other, UUID):
            return self._int >= other._int
        raise TypeError("'>=' not supported between instances of 'UUID' and '%s'" % type(other).__name__)

    def __hash__(self):
        return hash(self._int)


_int = int
_ord = lambda x: x if isinstance(x, int) else ord(x)


def _rbits(n):
    r = 0
    got = 0
    while got < n:
        k = min(32, n - got)
        r = (r << k) | _random.getrandbits(k)
        got += k
    return r


def getnode():
    return _rbits(48) | (1 << 40)


_last_ts = None


def uuid1(node=None, clock_seq=None):
    global _last_ts
    nanoseconds = _time.time_ns()
    timestamp = nanoseconds // 100 + 0x01B21DD213814000
    if _last_ts is not None and timestamp <= _last_ts:
        timestamp = _last_ts + 1
    _last_ts = timestamp
    if clock_seq is None:
        clock_seq = _random.getrandbits(14)
    time_low = timestamp & 0xFFFFFFFF
    time_mid = (timestamp >> 32) & 0xFFFF
    time_hi_version = (timestamp >> 48) & 0x0FFF
    clock_seq_low = clock_seq & 0xFF
    clock_seq_hi_variant = (clock_seq >> 8) & 0x3F
    if node is None:
        node = getnode()
    return UUID(fields=(time_low, time_mid, time_hi_version, clock_seq_hi_variant, clock_seq_low, node), version=1)


def uuid4():
    return UUID(int=_rbits(128), version=4)


def _hash_uuid(name, namespace, algo, version):
    import hashlib
    data = bytes_ns(namespace) + name
    h = getattr(hashlib, algo)(data).hexdigest()
    return UUID(int=_int(h[:32], 16), version=version)


def bytes_ns(namespace):
    return bytes(namespace.bytes)


def uuid3(namespace, name):
    return _hash_uuid(name if not isinstance(name, str) else name.encode(), namespace, "md5", 3)


def uuid5(namespace, name):
    return _hash_uuid(name if not isinstance(name, str) else name.encode(), namespace, "sha1", 5)


NAMESPACE_DNS = UUID("6ba7b810-9dad-11d1-80b4-00c04fd430c8")
NAMESPACE_URL = UUID("6ba7b811-9dad-11d1-80b4-00c04fd430c8")
NAMESPACE_OID = UUID("6ba7b812-9dad-11d1-80b4-00c04fd430c8")
NAMESPACE_X500 = UUID("6ba7b814-9dad-11d1-80b4-00c04fd430c8")
NIL = UUID("00000000-0000-0000-0000-000000000000")
MAX = UUID("ffffffff-ffff-ffff-ffff-ffffffffffff")
