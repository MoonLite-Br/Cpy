# lib/fractions.cpy - pure-cpy Fraction
from math import gcd as _gcd

_HASH_MOD = 2305843009213693951
_HASH_INF = 314159


def _parse(s):
    t = s.strip()
    bad = ValueError("Invalid literal for Fraction: %r" % s)
    if not t:
        raise bad
    sign = 1
    if t[0] in "+-":
        if t[0] == "-":
            sign = -1
        t = t[1:]
    exp = 0
    low = t.lower()
    if "e" in low:
        k = low.index("e")
        es = t[k + 1:]
        t = t[:k]
        if not es:
            raise bad
        esg = 1
        if es[0] in "+-":
            if es[0] == "-":
                esg = -1
            es = es[1:]
        if not es.isdigit():
            raise bad
        exp = esg * int(es.replace("_", ""))
    if "/" in t:
        if exp:
            raise bad
        a, b = t.split("/", 1)
        if not _isdig(a) or not _isdig(b):
            raise bad
        num = int(a.replace("_", ""))
        den = int(b.replace("_", ""))
        if den == 0:
            raise ZeroDivisionError("Fraction(%s, 0)" % (sign * num))
        return sign * num, den
    if "." in t:
        a, b = t.split(".", 1)
        if (a and not _isdig(a)) or (b and not _isdig(b)) or (not a and not b):
            raise bad
        a = a.replace("_", "")
        b = b.replace("_", "")
        num = int((a + b) or "0")
        den = 10 ** len(b)
    else:
        if not _isdig(t):
            raise bad
        num = int(t.replace("_", ""))
        den = 1
    if exp > 0:
        num *= 10 ** exp
    elif exp < 0:
        den *= 10 ** (-exp)
    return sign * num, den


def _isdig(x):
    if not x:
        return False
    if x[0] == "_" or x[-1] == "_" or "__" in x:
        return False
    return x.replace("_", "").isdigit()


def _isnum(x):
    return isinstance(x, int) and not isinstance(x, bool) or isinstance(x, bool)


class Fraction:
    def __init__(self, numerator=0, denominator=None):
        if denominator is None:
            if isinstance(numerator, Fraction):
                self._numerator = numerator._numerator
                self._denominator = numerator._denominator
                return
            if isinstance(numerator, int):
                self._numerator = int(numerator)
                self._denominator = 1
                return
            if isinstance(numerator, float):
                if numerator != numerator:
                    raise ValueError("cannot convert NaN to integer ratio")
                if numerator in (float("inf"), float("-inf")):
                    raise OverflowError("cannot convert Infinity to integer ratio")
                n, d = numerator.as_integer_ratio()
                self._numerator = n
                self._denominator = d
                return
            if isinstance(numerator, str):
                n, d = _parse(numerator)
                g = _gcd(n, d)
                self._numerator = n // g
                self._denominator = d // g
                return
            if hasattr(numerator, "as_integer_ratio"):
                n, d = numerator.as_integer_ratio()
                self._numerator = n
                self._denominator = d
                return
            raise TypeError("argument should be a string or a Rational instance")
        if isinstance(numerator, Fraction) or isinstance(denominator, Fraction):
            a = Fraction(numerator)
            b = Fraction(denominator)
            n = a._numerator * b._denominator
            d = a._denominator * b._numerator
        elif isinstance(numerator, int) and isinstance(denominator, int):
            n = numerator
            d = denominator
        else:
            raise TypeError("both arguments should be Rational instances")
        if d == 0:
            raise ZeroDivisionError("Fraction(%s, 0)" % n)
        g = _gcd(n, d)
        if d < 0:
            g = -g
        self._numerator = n // g
        self._denominator = d // g

    @classmethod
    def _make(cls, n, d):
        # n/d already in lowest terms, d > 0
        r = cls.__new__(cls)
        r._numerator = n
        r._denominator = d
        return r

    @classmethod
    def from_float(cls, f):
        if isinstance(f, int):
            return cls(int(f))
        if not isinstance(f, float):
            raise TypeError("%s.from_float() only takes floats, not %r (%s)" % (cls.__name__, f, type(f).__name__))
        return cls(f)

    @classmethod
    def from_decimal(cls, dec):
        return cls(dec.as_integer_ratio()[0], dec.as_integer_ratio()[1])

    @property
    def numerator(self):
        return self._numerator

    @property
    def denominator(self):
        return self._denominator

    @property
    def real(self):
        return self

    @property
    def imag(self):
        return 0

    def conjugate(self):
        return self

    def as_integer_ratio(self):
        return (self._numerator, self._denominator)

    def is_integer(self):
        return self._denominator == 1

    def limit_denominator(self, max_denominator=1000000):
        if max_denominator < 1:
            raise ValueError("max_denominator should be at least 1")
        if self._denominator <= max_denominator:
            return Fraction(self)
        p0, q0, p1, q1 = 0, 1, 1, 0
        n, d = self._numerator, self._denominator
        while True:
            a = n // d
            q2 = q0 + a * q1
            if q2 > max_denominator:
                break
            p0, q0, p1, q1 = p1, q1, p0 + a * p1, q2
            n, d = d, n - a * d
        k = (max_denominator - q0) // q1
        bound1 = Fraction(p0 + k * p1, q0 + k * q1)
        bound2 = Fraction(p1, q1)
        if abs(bound2 - self) <= abs(bound1 - self):
            return bound2
        return bound1

    def __repr__(self):
        return "Fraction(%s, %s)" % (self._numerator, self._denominator)

    def __str__(self):
        if self._denominator == 1:
            return str(self._numerator)
        return "%s/%s" % (self._numerator, self._denominator)

    def __float__(self):
        return self._numerator / self._denominator

    def __int__(self):
        return self.__trunc__()

    def __index__(self):
        raise TypeError("'Fraction' object cannot be interpreted as an integer")

    def __trunc__(self):
        if self._numerator < 0:
            return -(-self._numerator // self._denominator)
        return self._numerator // self._denominator

    def __floor__(self):
        return self._numerator // self._denominator

    def __ceil__(self):
        return -(-self._numerator // self._denominator)

    def __round__(self, ndigits=None):
        if ndigits is None:
            floor, remainder = divmod(self._numerator, self._denominator)
            if remainder * 2 < self._denominator:
                return floor
            elif remainder * 2 > self._denominator:
                return floor + 1
            elif floor % 2 == 0:
                return floor
            return floor + 1
        shift = 10 ** abs(ndigits)
        if ndigits > 0:
            return Fraction((self * shift).__round__(), shift)
        return Fraction((self / shift).__round__() * shift)

    def __hash__(self):
        try:
            dinv = pow(self._denominator, _HASH_MOD - 2, _HASH_MOD)
        except ValueError:
            dinv = 0
        if self._denominator % _HASH_MOD == 0:
            h = _HASH_INF
        else:
            h = (abs(self._numerator) % _HASH_MOD) * dinv % _HASH_MOD
        if self._numerator < 0:
            h = -h
        if h == -1:
            h = -2
        return h

    def __bool__(self):
        return self._numerator != 0

    def __neg__(self):
        return Fraction._make(-self._numerator, self._denominator)

    def __pos__(self):
        return Fraction._make(self._numerator, self._denominator)

    def __abs__(self):
        return Fraction._make(abs(self._numerator), self._denominator)

    def __copy__(self):
        return self

    def __deepcopy__(self, memo):
        return self

    # --- arithmetic ---
    def __add__(self, other):
        if isinstance(other, Fraction):
            na, da, nb, db = self._numerator, self._denominator, other._numerator, other._denominator
            g = _gcd(da, db)
            if g == 1:
                return Fraction._make(na * db + da * nb, da * db)
            s = da // g
            t = na * (db // g) + nb * s
            g2 = _gcd(t, g)
            if g2 == 1:
                return Fraction._make(t, s * db)
            return Fraction._make(t // g2, s * (db // g2))
        if isinstance(other, int):
            return Fraction._make(self._numerator + other * self._denominator, self._denominator)
        if isinstance(other, float):
            return float(self) + other
        _unsup("+", self, other)

    def __radd__(self, other):
        if isinstance(other, int):
            return Fraction._make(self._numerator + other * self._denominator, self._denominator)
        if isinstance(other, float):
            return other + float(self)
        _unsup("+", other, self)

    def __sub__(self, other):
        if isinstance(other, Fraction):
            return self + Fraction._make(-other._numerator, other._denominator)
        if isinstance(other, int):
            return Fraction._make(self._numerator - other * self._denominator, self._denominator)
        if isinstance(other, float):
            return float(self) - other
        _unsup("-", self, other)

    def __rsub__(self, other):
        if isinstance(other, int):
            return Fraction._make(other * self._denominator - self._numerator, self._denominator)
        if isinstance(other, float):
            return other - float(self)
        _unsup("-", other, self)

    def __mul__(self, other):
        if isinstance(other, int):
            other = Fraction._make(other, 1)
        if isinstance(other, Fraction):
            na, da, nb, db = self._numerator, self._denominator, other._numerator, other._denominator
            g1 = _gcd(na, db)
            if g1 > 1:
                na //= g1
                db //= g1
            g2 = _gcd(nb, da)
            if g2 > 1:
                nb //= g2
                da //= g2
            return Fraction._make(na * nb, db * da)
        if isinstance(other, float):
            return float(self) * other
        _unsup("*", self, other)

    def __rmul__(self, other):
        if isinstance(other, int):
            return self * other
        if isinstance(other, float):
            return other * float(self)
        _unsup("*", other, self)

    def __truediv__(self, other):
        if isinstance(other, int):
            other = Fraction._make(other, 1)
        if isinstance(other, Fraction):
            na, da, nb, db = self._numerator, self._denominator, other._numerator, other._denominator
            if nb == 0:
                raise ZeroDivisionError("Fraction(%s, 0)" % na)
            g1 = _gcd(na, nb)
            if g1 > 1:
                na //= g1
                nb //= g1
            g2 = _gcd(db, da)
            if g2 > 1:
                da //= g2
                db //= g2
            n = na * db
            d = da * nb
            if d < 0:
                n = -n
                d = -d
            return Fraction._make(n, d)
        if isinstance(other, float):
            return float(self) / other
        _unsup("/", self, other)

    def __rtruediv__(self, other):
        if isinstance(other, int):
            return Fraction._make(other, 1) / self
        if isinstance(other, float):
            return other / float(self)
        _unsup("/", other, self)

    def __floordiv__(self, other):
        if isinstance(other, int):
            other = Fraction._make(other, 1)
        if isinstance(other, Fraction):
            return (self._numerator * other._denominator) // (self._denominator * other._numerator)
        if isinstance(other, float):
            return float(self) // other
        _unsup("//", self, other)

    def __rfloordiv__(self, other):
        if isinstance(other, int):
            return Fraction._make(other, 1) // self
        if isinstance(other, float):
            return other // float(self)
        _unsup("//", other, self)

    def __mod__(self, other):
        if isinstance(other, int):
            other = Fraction._make(other, 1)
        if isinstance(other, Fraction):
            da, db = self._denominator, other._denominator
            return Fraction((self._numerator * db) % (other._numerator * da), da * db)
        if isinstance(other, float):
            return float(self) % other
        _unsup("%", self, other)

    def __rmod__(self, other):
        if isinstance(other, int):
            return Fraction._make(other, 1) % self
        if isinstance(other, float):
            return other % float(self)
        _unsup("%", other, self)

    def __divmod__(self, other):
        if isinstance(other, int):
            other = Fraction._make(other, 1)
        if isinstance(other, Fraction):
            da, db = self._denominator, other._denominator
            div, n_mod = divmod(self._numerator * db, da * other._numerator)
            return div, Fraction(n_mod, da * db)
        if isinstance(other, float):
            return divmod(float(self), other)
        _unsup("divmod()", self, other)

    def __rdivmod__(self, other):
        if isinstance(other, int):
            return divmod(Fraction._make(other, 1), self)
        if isinstance(other, float):
            return divmod(other, float(self))
        _unsup("divmod()", other, self)

    def __pow__(self, b, mod=None):
        if isinstance(b, Fraction) and b._denominator == 1:
            b = b._numerator
        if isinstance(b, int):
            if b >= 0:
                return Fraction._make(self._numerator ** b, self._denominator ** b)
            if self._numerator == 0:
                raise ZeroDivisionError("Fraction(%s, 0)" % (self._denominator ** (-b)))
            if self._numerator > 0:
                return Fraction._make(self._denominator ** (-b), self._numerator ** (-b))
            return Fraction._make((-self._denominator) ** (-b), (-self._numerator) ** (-b))
        if isinstance(b, (Fraction, float)):
            return float(self) ** float(b)
        _unsup("** or pow()", self, b)

    def __rpow__(self, a):
        if self._denominator == 1 and self._numerator >= 0:
            return a ** self._numerator
        if isinstance(a, Fraction):
            return a ** self
        if isinstance(a, int) and self._denominator == 1:
            return Fraction(a) ** self._numerator
        if isinstance(a, (int, float)):
            return a ** float(self)
        _unsup("** or pow()", a, self)

    # --- comparison ---
    def _cmpv(self, other):
        # returns -1/0/1, or None if incomparable; floats handled exactly
        if isinstance(other, Fraction):
            a = self._numerator * other._denominator
            b = other._numerator * self._denominator
        elif isinstance(other, int):
            a = self._numerator
            b = other * self._denominator
        elif isinstance(other, float):
            if other != other:
                return 2
            if other == float("inf"):
                return -1
            if other == float("-inf"):
                return 1
            n, d = other.as_integer_ratio()
            a = self._numerator * d
            b = n * self._denominator
        else:
            return None
        return -1 if a < b else (1 if a > b else 0)

    def __eq__(self, other):
        c = self._cmpv(other)
        return c == 0

    def __ne__(self, other):
        return not self.__eq__(other)

    def _ord(self, other, op):
        c = self._cmpv(other)
        if c is None:
            raise TypeError("'%s' not supported between instances of 'Fraction' and '%s'" % (op, type(other).__name__))
        return c

    def __lt__(self, other):
        return self._ord(other, "<") == -1

    def __le__(self, other):
        c = self._ord(other, "<=")
        return c == -1 or c == 0

    def __gt__(self, other):
        return self._ord(other, ">") == 1

    def __ge__(self, other):
        c = self._ord(other, ">=")
        return c == 1 or c == 0


def _unsup(op, a, b):
    raise TypeError("unsupported operand type(s) for %s: '%s' and '%s'" % (op, type(a).__name__, type(b).__name__))
