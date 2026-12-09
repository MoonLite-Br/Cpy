# Synthetic base classes so that `class S(list)`, `class D(dict)`, `class I(int)` ... work.
# An instance is a normal cpy object holding the real value in `__value__`;
# everything not defined here is delegated to that value via __getattr__.

def _unwrap(o):
    if isinstance(o, _BuiltinBase):
        return o.__value__
    return o

class _BuiltinBase:
    _cpy_base = None
    _cpy_new = None
    def __init__(self, *a, **k):
        self.__value__ = type(self)._cpy_new(*[_unwrap(x) for x in a], **k)
    def __getattr__(self, name):
        if name == '__value__':
            v = type(self)._cpy_new()
            self.__value__ = v
            return v
        return getattr(self.__value__, name)
    def __repr__(self): return repr(self.__value__)
    def __str__(self): return str(self.__value__)
    def __eq__(self, o): return self.__value__ == _unwrap(o)
    def __ne__(self, o): return self.__value__ != _unwrap(o)
    def __lt__(self, o): return self.__value__ < _unwrap(o)
    def __le__(self, o): return self.__value__ <= _unwrap(o)
    def __gt__(self, o): return self.__value__ > _unwrap(o)
    def __ge__(self, o): return self.__value__ >= _unwrap(o)
    def __hash__(self): return hash(self.__value__)
    def __bool__(self): return bool(self.__value__)
    def __len__(self): return len(self.__value__)
    def __iter__(self): return iter(self.__value__)
    def __contains__(self, x): return _unwrap(x) in self.__value__
    def __format__(self, spec): return format(self.__value__, spec)
    def __reversed__(self): return reversed(self.__value__)
    def __getitem__(self, k):
        try:
            return self.__value__[_unwrap(k)]
        except KeyError:
            m = getattr(type(self), '__missing__', None)
            if m is not None:
                return m(self, k)
            raise
    def __setitem__(self, k, v): self.__value__[_unwrap(k)] = v
    def __delitem__(self, k): del self.__value__[_unwrap(k)]
    def __iadd__(self, o):
        v = self.__value__
        v += _unwrap(o)
        self.__value__ = v
        return self
    def __imul__(self, n):
        v = self.__value__
        v *= n
        self.__value__ = v
        return self
    def __ior__(self, o):
        v = self.__value__
        v |= _unwrap(o)
        self.__value__ = v
        return self
    def __int__(self): return int(self.__value__)
    def __float__(self): return float(self.__value__)
    def __index__(self): return int(self.__value__)
    def __abs__(self): return abs(self.__value__)
    def __neg__(self): return -self.__value__
    def __pos__(self): return +self.__value__
    def __invert__(self): return ~self.__value__
    def __round__(self, nd=None):
        return round(self.__value__) if nd is None else round(self.__value__, nd)
    def __divmod__(self, o): return divmod(self.__value__, _unwrap(o))
    def __rdivmod__(self, o): return divmod(_unwrap(o), self.__value__)

_ops = (('add', '+'), ('sub', '-'), ('mul', '*'), ('truediv', '/'), ('floordiv', '//'), ('mod', '%'),
        ('pow', '**'), ('and', '&'), ('or', '|'), ('xor', '^'), ('lshift', '<<'), ('rshift', '>>'))
for _n, _o in _ops:
    exec("def __%s__(self, o):\n    return self.__value__ %s _unwrap(o)\n_BuiltinBase.__%s__ = __%s__\n" % (_n, _o, _n, _n))
    exec("def __r%s__(self, o):\n    return _unwrap(o) %s self.__value__\n_BuiltinBase.__r%s__ = __r%s__\n" % (_n, _o, _n, _n))

def _make(name, ctor):
    c = type('_%s_base' % name, (_BuiltinBase,), {'_cpy_base': name, '_cpy_new': staticmethod(ctor)})
    return c

_list_base = _make('list', list)
_dict_base = _make('dict', dict)
_str_base = _make('str', str)
_int_base = _make('int', int)
_float_base = _make('float', float)
_tuple_base = _make('tuple', tuple)
_set_base = _make('set', set)
_frozenset_base = _make('frozenset', frozenset)
_bool_base = _make('bool', bool)

class _TypeBase:
    def __new__(mcs, name, bases, ns, **kw):
        return _make_class(mcs, name, bases, ns)
    def __init__(cls, name, bases, ns, **kw):
        pass
    def __call__(cls, *a, **k):
        return _instantiate(cls, a, k)
