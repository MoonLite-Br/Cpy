from _math import *
import _math

def fsum(it):
    # Shewchuk exact summation (matches CPython's math.fsum)
    partials = []
    special = 0.0
    for x in it:
        x = float(x)
        if x != x or x in (inf, -inf):
            special += x
            continue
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
    if special != 0.0 or (special != special):
        return special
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
        if lo != 0.0:
            break
    if n > 0 and ((lo < 0.0 and partials[n - 1] < 0.0) or (lo > 0.0 and partials[n - 1] > 0.0)):
        y = lo * 2.0
        x = hi + y
        yr = x - hi
        if y == yr:
            hi = x
    return hi

def prod(it, start=1):
    r = start
    for x in it:
        r = r * x
    return r

def dist(p, q):
    p = list(p); q = list(q)
    if len(p) != len(q):
        raise ValueError("both points must have the same number of dimensions")
    return sqrt(fsum([(a - b) * (a - b) for a, b in zip(p, q)]))

def sumprod(p, q):
    p = list(p); q = list(q)
    if len(p) != len(q):
        raise ValueError("Inputs are not the same length")
    return sum([a * b for a, b in zip(p, q)])

def hypot(*xs):
    if len(xs) == 2:
        return _math.hypot(xs[0], xs[1])
    return sqrt(fsum([x * x for x in xs]))

def fabs_(x):
    return abs(x)

def trunc(x):
    if hasattr(x, '__trunc__'):
        return x.__trunc__()
    return _math.trunc(x)

def floor(x):
    if hasattr(x, '__floor__'):
        return x.__floor__()
    return _math.floor(x)

def ceil(x):
    if hasattr(x, '__ceil__'):
        return x.__ceil__()
    return _math.ceil(x)

def fma(x, y, z):
    return x * y + z
