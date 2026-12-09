# lib/statistics.cpy - pure-cpy statistics (exact via Fraction, CPython-compatible result types)
import math
from fractions import Fraction
from collections import namedtuple

__all__ = ["NormalDist", "StatisticsError", "correlation", "covariance", "fmean", "geometric_mean",
           "harmonic_mean", "linear_regression", "mean", "median", "median_grouped", "median_high",
           "median_low", "mode", "multimode", "pstdev", "pvariance", "quantiles", "stdev", "variance"]


_PREC = 200
_ONE = 1 << _PREC


def _fx_pi():
    # Machin: pi = 16 atan(1/5) - 4 atan(1/239), fixed point
    def atan_inv(k):
        x = _ONE // k
        t = x
        s = x
        n = 1
        k2 = k * k
        while t:
            t //= k2
            n += 2
            term = t // n
            if (n // 2) % 2:
                s -= term
            else:
                s += term
        return s
    return 16 * atan_inv(5) - 4 * atan_inv(239)


def _erf(x):
    if hasattr(math, "erf"):
        return math.erf(x)
    x = float(x)
    if x != x:
        return x
    sign = 1.0
    if x < 0:
        sign = -1.0
        x = -x
    if x >= 6.0:
        return sign
    n, d = x.as_integer_ratio()
    xf = (n << _PREC) // d
    x2 = (xf * xf) >> _PREC
    term = xf
    total = xf
    k = 0
    while term:
        k += 1
        term = -((term * x2) >> _PREC) // k
        total += term // (2 * k + 1)
    pi = _fx_pi()
    sq = _isqrt_fx(pi)
    res = (2 * total << _PREC) // sq
    return sign * (res / _ONE)


def _isqrt_fx(v):
    return math.isqrt(v << _PREC)


class StatisticsError(ValueError):
    pass


def _fsum(it):
    partials = []
    for x in it:
        x = float(x)
        i = 0
        for y in partials:
            if abs(x) < abs(y):
                x, y = y, x
            hi = x + y
            lo = y - (hi - x)
            if lo:
                partials[i] = lo
                i += 1
            x = hi
        partials[i:] = [x]
    if not partials:
        return 0.0
    n = len(partials) - 1
    hi = partials[n]
    lo = 0.0
    while n > 0:
        x = hi
        n -= 1
        y = partials[n]
        hi = x + y
        yr = hi - x
        lo = y - yr
        if lo:
            break
    if n > 0 and ((lo < 0.0 and partials[n - 1] < 0.0) or (lo > 0.0 and partials[n - 1] > 0.0)):
        y = lo * 2.0
        x = hi + y
        yr = x - hi
        if y == yr:
            hi = x
    return hi


def _ratio(x):
    # -> (numerator, denominator, kind) kind: 0 int, 1 Fraction, 2 float
    if isinstance(x, float):
        if x != x or x in (float("inf"), float("-inf")):
            return None
        n, d = x.as_integer_ratio()
        return n, d, 2
    if isinstance(x, int):
        return int(x), 1, 0
    if isinstance(x, Fraction):
        return x.numerator, x.denominator, 1
    if hasattr(x, "as_integer_ratio"):
        n, d = x.as_integer_ratio()
        return n, d, 1
    raise TypeError("can't convert type '%s' to numerator/denominator" % type(x).__name__)


def _sum(data):
    # returns (kind, Fraction total, count); non-finite floats are summed as floats
    kind = 0
    total = Fraction(0)
    count = 0
    special = None
    for x in data:
        r = _ratio(x)
        count += 1
        if r is None:
            special = x if special is None else special + x
            kind = 2
            continue
        n, d, k = r
        if k > kind:
            kind = k
        total += Fraction(n, d)
    if special is not None:
        return kind, special, count
    return kind, total, count


def _convert(value, kind):
    if kind == 2:
        return float(value)
    if kind == 1:
        return Fraction(value) if not isinstance(value, Fraction) else value
    if isinstance(value, Fraction) and value.denominator != 1:
        return float(value)
    if isinstance(value, Fraction):
        return int(value.numerator)
    return value


def _is_inf_special(x):
    return isinstance(x, float)


def mean(data):
    data = list(data) if not isinstance(data, (list, tuple)) else data
    n = len(data)
    if n < 1:
        raise StatisticsError("mean requires at least one data point")
    kind, total, count = _sum(data)
    if isinstance(total, float):
        return total / n
    return _convert(total / n, kind)


def fmean(data, weights=None):
    if weights is None:
        data = list(data) if not isinstance(data, (list, tuple)) else data
        n = len(data)
        if n < 1:
            raise StatisticsError("fmean requires at least one data point")
        return _fsum([float(x) for x in data]) / n
    data = list(data)
    weights = list(weights)
    n = len(data)
    if len(weights) != n:
        raise ValueError("Number of weights does not match data size")
    if n < 1:
        raise StatisticsError("fmean requires at least one data point")
    num = _fsum([float(a) * float(b) for a, b in zip(data, weights)])
    den = _fsum([float(w) for w in weights])
    if not den:
        raise ValueError("sum of weights must be non-zero")
    return num / den


def geometric_mean(data):
    data = list(data)
    try:
        if not data:
            raise ValueError
        for x in data:
            if x < 0:
                raise StatisticsError("No negative inputs allowed", x)
        for x in data:
            if x == 0:
                return 0.0
        return math.exp(fmean([math.log(float(x)) for x in data]))
    except ValueError as e:
        if isinstance(e, StatisticsError):
            raise
        raise StatisticsError("geometric mean requires a non-empty dataset containing positive numbers")


def harmonic_mean(data, weights=None):
    data = list(data)
    n = len(data)
    if n == 0:
        raise StatisticsError("harmonic_mean requires at least one data point")
    if weights is None:
        weights = [1] * n
        if n == 1:
            x = data[0]
            if x < 0:
                raise StatisticsError("harmonic mean does not support negative values")
            return x
    else:
        weights = list(weights)
        if len(weights) != n:
            raise StatisticsError("Number of weights does not match data size")
    for x in data:
        if x < 0:
            raise StatisticsError("harmonic mean does not support negative values")
    for x in data:
        if x == 0:
            return 0
    kind = 0
    total = Fraction(0)
    wsum = Fraction(0)
    for w, x in zip(weights, data):
        if not w:
            continue
        rx = _ratio(x)
        rw = _ratio(w)
        kind = max(kind, rx[2], rw[2])
        total += Fraction(rw[0], rw[1]) / Fraction(rx[0], rx[1])
        wsum += Fraction(rw[0], rw[1])
    if not total:
        raise StatisticsError("Weighted sum must be positive")
    return _convert(wsum / total, kind)


def median(data):
    data = sorted(data)
    n = len(data)
    if n == 0:
        raise StatisticsError("no median for empty data")
    if n % 2 == 1:
        return data[n // 2]
    i = n // 2
    return (data[i - 1] + data[i]) / 2


def median_low(data):
    data = sorted(data)
    n = len(data)
    if n == 0:
        raise StatisticsError("no median for empty data")
    if n % 2 == 1:
        return data[n // 2]
    return data[n // 2 - 1]


def median_high(data):
    data = sorted(data)
    n = len(data)
    if n == 0:
        raise StatisticsError("no median for empty data")
    return data[n // 2]


def median_grouped(data, interval=1):
    data = sorted(data)
    n = len(data)
    if not n:
        raise StatisticsError("no median for empty data")
    if n == 1:
        return float(data[0])
    x = data[n // 2]
    for obj in (x, interval):
        if isinstance(obj, str):
            raise TypeError("expected number but got %r" % (obj,))
    L = x - interval / 2
    l1 = 0
    while l1 < n and data[l1] < x:
        l1 += 1
    l2 = l1
    while l2 < n and data[l2] == x:
        l2 += 1
    cf = l1
    f = l2 - l1
    return L + interval * (n / 2 - cf) / f


def _counts(data):
    keys = []
    counts = {}
    for x in data:
        if x in counts:
            counts[x] += 1
        else:
            counts[x] = 1
            keys.append(x)
    return keys, counts


def mode(data):
    keys, counts = _counts(data)
    if not keys:
        raise StatisticsError("no mode for empty data")
    best = keys[0]
    for k in keys:
        if counts[k] > counts[best]:
            best = k
    return best


def multimode(data):
    keys, counts = _counts(data)
    if not keys:
        return []
    mx = max([counts[k] for k in keys])
    return [k for k in keys if counts[k] == mx]


def _isqrt_frac_rto(n, m):
    a = math.isqrt(n // m)
    return a | (1 if a * a * m != n else 0)


def _float_sqrt_of_frac(n, m):
    if n <= 0:
        if not n:
            return 0.0
        raise ValueError("math domain error")
    q = (n.bit_length() - m.bit_length() - 109) // 2
    if q >= 0:
        numerator = _isqrt_frac_rto(n, m << (2 * q)) << q
        denominator = 1
    else:
        numerator = _isqrt_frac_rto(n << (-2 * q), m)
        denominator = 1 << (-q)
    return numerator / denominator


def _ss(data, mu=None):
    kind, total, count = _sum(data)
    if isinstance(total, float):
        return kind, Fraction(0), None, count, True
    if mu is None:
        c = total / count if count else Fraction(0)
    else:
        rm = _ratio(mu)
        c = Fraction(rm[0], rm[1])
        if rm[2] > kind:
            kind = rm[2]
    ss = Fraction(0)
    for x in data:
        r = _ratio(x)
        d = Fraction(r[0], r[1]) - c
        ss += d * d
    return kind, ss, c, count, False


def variance(data, xbar=None):
    data = list(data)
    n = len(data)
    if n < 2:
        raise StatisticsError("variance requires at least two data points")
    kind, ss, c, count, nonfinite = _ss(data, xbar)
    if nonfinite:
        return float("nan")
    return _convert(ss / (n - 1), kind)


def pvariance(data, mu=None):
    data = list(data)
    n = len(data)
    if n < 1:
        raise StatisticsError("pvariance requires at least one data point")
    kind, ss, c, count, nonfinite = _ss(data, mu)
    if nonfinite:
        return float("nan")
    return _convert(ss / n, kind)


def stdev(data, xbar=None):
    data = list(data)
    n = len(data)
    if n < 2:
        raise StatisticsError("stdev requires at least two data points")
    kind, ss, c, count, nonfinite = _ss(data, xbar)
    if nonfinite:
        return float("nan")
    mss = ss / (n - 1)
    return _float_sqrt_of_frac(mss.numerator, mss.denominator)


def pstdev(data, mu=None):
    data = list(data)
    n = len(data)
    if n < 1:
        raise StatisticsError("pstdev requires at least one data point")
    kind, ss, c, count, nonfinite = _ss(data, mu)
    if nonfinite:
        return float("nan")
    mss = ss / n
    return _float_sqrt_of_frac(mss.numerator, mss.denominator)


def quantiles(data, n=4, method="exclusive"):
    if n < 1:
        raise StatisticsError("n must be at least 1")
    data = sorted(data)
    ld = len(data)
    if ld < 2:
        if ld == 1:
            return data * (n - 1)
        raise StatisticsError("must have at least two data points")
    if method == "inclusive":
        m = ld - 1
        result = []
        for i in range(1, n):
            j, delta = divmod(i * m, n)
            result.append((data[j] * (n - delta) + data[j + 1] * delta) / n)
        return result
    if method == "exclusive":
        m = ld + 1
        result = []
        for i in range(1, n):
            j = i * m // n
            j = 1 if j < 1 else ld - 1 if j > ld - 1 else j
            delta = i * m - j * n
            result.append((data[j - 1] * (n - delta) + data[j] * delta) / n)
        return result
    raise ValueError("Unknown method: %r" % (method,))


def covariance(x, y):
    x = list(x)
    y = list(y)
    n = len(x)
    if len(y) != n:
        raise StatisticsError("covariance requires that both inputs have same number of data points")
    if n < 2:
        raise StatisticsError("covariance requires at least two data points")
    xbar = _fsum([float(v) for v in x]) / n
    ybar = _fsum([float(v) for v in y]) / n
    sxy = _fsum([(float(xi) - xbar) * (float(yi) - ybar) for xi, yi in zip(x, y)])
    return sxy / (n - 1)


def correlation(x, y, method="linear"):
    x = list(x)
    y = list(y)
    n = len(x)
    if len(y) != n:
        raise StatisticsError("correlation requires that both inputs have same number of data points")
    if n < 2:
        raise StatisticsError("correlation requires at least two data points")
    if method not in ("linear", "ranked"):
        raise ValueError("Unknown method: %r" % (method,))
    if method == "ranked":
        x = _rank(x)
        y = _rank(y)
    xbar = _fsum([float(v) for v in x]) / n
    ybar = _fsum([float(v) for v in y]) / n
    sxy = _fsum([(float(xi) - xbar) * (float(yi) - ybar) for xi, yi in zip(x, y)])
    sxx = _fsum([(float(xi) - xbar) ** 2 for xi in x])
    syy = _fsum([(float(yi) - ybar) ** 2 for yi in y])
    if sxx == 0 or syy == 0:
        raise StatisticsError("at least one of the inputs is constant")
    return sxy / math.sqrt(sxx * syy)


def _rank(data):
    order = sorted(range(len(data)), key=lambda i: data[i])
    ranks = [0.0] * len(data)
    i = 0
    while i < len(order):
        j = i
        while j + 1 < len(order) and data[order[j + 1]] == data[order[i]]:
            j += 1
        r = (i + j) / 2 + 1
        for k in range(i, j + 1):
            ranks[order[k]] = r
        i = j + 1
    return ranks


LinearRegression = namedtuple("LinearRegression", ["slope", "intercept"])


def linear_regression(x, y, proportional=False):
    x = list(x)
    y = list(y)
    n = len(x)
    if len(y) != n:
        raise StatisticsError("linear regression requires that both inputs have same number of data points")
    if n < 2:
        raise StatisticsError("linear regression requires at least two data points")
    if proportional:
        sxy = _fsum([float(xi) * float(yi) for xi, yi in zip(x, y)])
        sxx = _fsum([float(xi) * float(xi) for xi in x])
        if sxx == 0:
            raise StatisticsError("x is constant")
        return LinearRegression(sxy / sxx, 0.0)
    xbar = _fsum([float(v) for v in x]) / n
    ybar = _fsum([float(v) for v in y]) / n
    sxy = _fsum([(float(xi) - xbar) * (float(yi) - ybar) for xi, yi in zip(x, y)])
    sxx = _fsum([(float(xi) - xbar) ** 2 for xi in x])
    if sxx == 0:
        raise StatisticsError("x is constant")
    slope = sxy / sxx
    return LinearRegression(slope, ybar - slope * xbar)


class NormalDist:
    def __init__(self, mu=0.0, sigma=1.0):
        if sigma < 0.0:
            raise StatisticsError("sigma must be non-negative")
        self._mu = float(mu)
        self._sigma = float(sigma)

    @property
    def mean(self):
        return self._mu

    @property
    def median(self):
        return self._mu

    @property
    def mode(self):
        return self._mu

    @property
    def stdev(self):
        return self._sigma

    @property
    def variance(self):
        return self._sigma * self._sigma

    @classmethod
    def from_samples(cls, data):
        data = list(data)
        return cls(fmean(data), stdev(data))

    def pdf(self, x):
        variance = self._sigma * self._sigma
        if not variance:
            raise StatisticsError("pdf() not defined when sigma is zero")
        diff = x - self._mu
        return math.exp(diff * diff / (-2.0 * variance)) / math.sqrt(2.0 * math.pi * variance)

    def cdf(self, x):
        if not self._sigma:
            raise StatisticsError("cdf() not defined when sigma is zero")
        return 0.5 * (1.0 + _erf((x - self._mu) / (self._sigma * math.sqrt(2.0))))

    def zscore(self, x):
        if not self._sigma:
            raise StatisticsError("zscore() not defined when sigma is zero")
        return (x - self._mu) / self._sigma

    def __add__(self, o):
        if isinstance(o, NormalDist):
            return NormalDist(self._mu + o._mu, math.hypot(self._sigma, o._sigma))
        return NormalDist(self._mu + o, self._sigma)

    def __sub__(self, o):
        if isinstance(o, NormalDist):
            return NormalDist(self._mu - o._mu, math.hypot(self._sigma, o._sigma))
        return NormalDist(self._mu - o, self._sigma)

    def __mul__(self, c):
        return NormalDist(self._mu * c, self._sigma * abs(c))

    def __truediv__(self, c):
        return NormalDist(self._mu / c, self._sigma / abs(c))

    def __eq__(self, o):
        return isinstance(o, NormalDist) and o._mu == self._mu and o._sigma == self._sigma

    def __hash__(self):
        return hash((self._mu, self._sigma))

    def __repr__(self):
        return "NormalDist(mu=%r, sigma=%r)" % (self._mu, self._sigma)
