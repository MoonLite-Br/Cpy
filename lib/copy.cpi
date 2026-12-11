class Error(Exception):
    pass

def copy(x):
    c = type(x)
    if c in (int, float, str, bool, tuple, type(None), range, frozenset):
        return x
    if c is list:
        return list(x)
    if c is dict:
        return dict(x)
    if c is set:
        return set(x)
    if hasattr(x, '__copy__'):
        return x.__copy__()
    if isinstance(x, type):
        return x
    n = c.__new__(c) if hasattr(c, '__new__') else c()
    try:
        n.__dict__.update(x.__dict__)
    except AttributeError:
        return x
    return n

def deepcopy(x, memo=None):
    if memo is None:
        memo = {}
    i = id(x)
    if i in memo:
        return memo[i]
    c = type(x)
    if c in (int, float, str, bool, type(None), range):
        return x
    if c is list:
        r = []
        memo[i] = r
        for v in x:
            r.append(deepcopy(v, memo))
        return r
    if c is tuple:
        r = tuple([deepcopy(v, memo) for v in x])
        memo[i] = r
        return r
    if c is dict:
        r = {}
        memo[i] = r
        for k in x:
            r[deepcopy(k, memo)] = deepcopy(x[k], memo)
        return r
    if c is set or c is frozenset:
        r = c([deepcopy(v, memo) for v in x])
        memo[i] = r
        return r
    if hasattr(x, '__deepcopy__'):
        r = x.__deepcopy__(memo)
        memo[i] = r
        return r
    if isinstance(x, type):
        return x
    try:
        d = x.__dict__
    except AttributeError:
        return x
    r = c.__new__(c)
    memo[i] = r
    for k in d:
        r.__dict__[k] = deepcopy(d[k], memo)
    return r
