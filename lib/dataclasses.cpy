# dataclasses - decorator generating __init__/__repr__/__eq__/order methods via exec
class FrozenInstanceError(AttributeError):
    pass

class _MISSING_TYPE:
    def __repr__(self):
        return 'MISSING'
MISSING = _MISSING_TYPE()

class _KW_ONLY_TYPE:
    pass
KW_ONLY = _KW_ONLY_TYPE()

class InitVar:
    def __init__(self, type=None):
        self.type = type
    def __class_getitem__(cls, t):
        return InitVar(t)

class Field:
    def __init__(self, default, default_factory, init, repr, hash, compare, metadata, kw_only):
        self.name = None
        self.type = None
        self.default = default
        self.default_factory = default_factory
        self.init = init
        self.repr = repr
        self.hash = hash
        self.compare = compare
        self.metadata = metadata if metadata is not None else {}
        self.kw_only = kw_only
        self._ft = 'field'
    def __repr__(self):
        return 'Field(name=%r,type=%r,default=%r,default_factory=%r,init=%r,repr=%r,hash=%r,compare=%r,metadata=%r,kw_only=%r,_field_type=%s)' % (
            self.name, self.type, self.default, self.default_factory, self.init, self.repr, self.hash, self.compare, self.metadata, self.kw_only, self._ft)

def field(*, default=MISSING, default_factory=MISSING, init=True, repr=True, hash=None, compare=True, metadata=None, kw_only=MISSING):
    if default is not MISSING and default_factory is not MISSING:
        raise ValueError('cannot specify both default and default_factory')
    return Field(default, default_factory, init, repr, hash, compare, metadata, kw_only)

def _is_classvar(t):
    if t is None:
        return False
    s = t if isinstance(t, str) else repr(t)
    return s.startswith('typing.ClassVar') or s.startswith('ClassVar') or s == 'ClassVar'

def _is_initvar(t):
    return isinstance(t, InitVar) or (isinstance(t, type) and t is InitVar)

def fields(obj):
    try:
        fs = obj.__dataclass_fields__
    except AttributeError:
        raise TypeError('must be called with a dataclass type or instance')
    return tuple([f for f in fs.values() if f._ft == 'field'])

def is_dataclass(obj):
    cls = obj if isinstance(obj, type) else type(obj)
    return hasattr(cls, '__dataclass_fields__')

def asdict(obj, *, dict_factory=dict):
    if not is_dataclass(obj) or isinstance(obj, type):
        raise TypeError('asdict() should be called on dataclass instances')
    return _asdict_inner(obj, dict_factory)

def _asdict_inner(obj, df):
    if is_dataclass(obj) and not isinstance(obj, type):
        return df([(f.name, _asdict_inner(getattr(obj, f.name), df)) for f in fields(obj)])
    if isinstance(obj, (list, tuple)):
        return type(obj)([_asdict_inner(v, df) for v in obj])
    if isinstance(obj, dict):
        return type(obj)([(_asdict_inner(k, df), _asdict_inner(v, df)) for k, v in obj.items()])
    import copy
    return copy.deepcopy(obj)

def astuple(obj, *, tuple_factory=tuple):
    if not is_dataclass(obj) or isinstance(obj, type):
        raise TypeError('astuple() should be called on dataclass instances')
    return _astuple_inner(obj, tuple_factory)

def _astuple_inner(obj, tf):
    if is_dataclass(obj) and not isinstance(obj, type):
        return tf([_astuple_inner(getattr(obj, f.name), tf) for f in fields(obj)])
    if isinstance(obj, (list, tuple)):
        return type(obj)([_astuple_inner(v, tf) for v in obj])
    if isinstance(obj, dict):
        return type(obj)([(_astuple_inner(k, tf), _astuple_inner(v, tf)) for k, v in obj.items()])
    import copy
    return copy.deepcopy(obj)

def replace(obj, **changes):
    if not is_dataclass(obj) or isinstance(obj, type):
        raise TypeError('replace() should be called on dataclass instances')
    for f in obj.__dataclass_fields__.values():
        if f._ft != 'field':
            continue
        if not f.init:
            if f.name in changes:
                raise ValueError('field %s is declared with init=False, it cannot be specified with replace()' % f.name)
            continue
        if f.name not in changes:
            changes[f.name] = getattr(obj, f.name)
    return type(obj)(**changes)

def make_dataclass(cls_name, fields, *, bases=(), namespace=None, **kw):
    ns = dict(namespace) if namespace else {}
    ann = {}
    for item in fields:
        if isinstance(item, str):
            ann[item] = 'typing.Any'
        elif len(item) == 2:
            ann[item[0]] = item[1]
        else:
            ann[item[0]] = item[1]
            ns[item[0]] = item[2]
    ns['__annotations__'] = ann
    cls = type(cls_name, tuple(bases), ns)
    return dataclass(cls, **kw)

def _process(cls, init, repr_, eq, order, unsafe_hash, frozen, match_args, kw_only, slots):
    fs = {}
    for b in reversed(cls.__mro__[1:]):
        bf = b.__dict__.get('__dataclass_fields__')
        if bf:
            for k in bf:
                fs[k] = bf[k]
    ann = cls.__dict__.get('__annotations__', {})
    kw_flag = kw_only
    for name in ann:
        t = ann[name]
        if t is KW_ONLY or (isinstance(t, str) and t.endswith('KW_ONLY')):
            kw_flag = True
            continue
        default = cls.__dict__.get(name, MISSING)
        if isinstance(default, Field):
            f = default
        else:
            f = Field(default, MISSING, True, True, None, True, None, MISSING)
        f.name = name
        f.type = t
        if f.kw_only is MISSING:
            f.kw_only = kw_flag
        if _is_classvar(t):
            f._ft = 'classvar'
        elif _is_initvar(t):
            f._ft = 'initvar'
        if f._ft == 'field' and f.default is not MISSING and type(f.default).__name__ in ('list', 'dict', 'set'):
            raise ValueError("mutable default %s for field %s is not allowed: use default_factory" % (type(f.default), name))
        if isinstance(default, Field):
            if f.default is MISSING:
                try:
                    delattr(cls, name)
                except AttributeError:
                    pass
            else:
                setattr(cls, name, f.default)
        fs[name] = f
    cls.__dataclass_fields__ = fs
    cls.__dataclass_params__ = (init, repr_, eq, order, unsafe_hash, frozen)
    flist = [f for f in fs.values() if f._ft != 'classvar']
    g = {'MISSING': MISSING, 'FrozenInstanceError': FrozenInstanceError, '_cls': cls}
    if init:
        pos = [f for f in flist if f.init and not f.kw_only]
        kwo = [f for f in flist if f.init and f.kw_only]
        seen_default = False
        for f in pos:
            has = f.default is not MISSING or f.default_factory is not MISSING
            if has:
                seen_default = True
            elif seen_default:
                raise TypeError('non-default argument %r follows default argument' % f.name)
        params = ['self']
        body = []
        def param(f):
            if f.default is not MISSING:
                g['_d_' + f.name] = f.default
                return '%s=_d_%s' % (f.name, f.name)
            if f.default_factory is not MISSING:
                g['_f_' + f.name] = f.default_factory
                return '%s=MISSING' % f.name
            return f.name
        for f in pos:
            params.append(param(f))
        if kwo:
            params.append('*')
            for f in kwo:
                params.append(param(f))
        for f in flist:
            if f._ft == 'initvar':
                continue
            if f.init:
                if f.default_factory is not MISSING:
                    val = '_f_%s() if %s is MISSING else %s' % (f.name, f.name, f.name)
                else:
                    val = f.name
            elif f.default_factory is not MISSING:
                g['_f_' + f.name] = f.default_factory
                val = '_f_%s()' % f.name
            elif f.default is not MISSING:
                g['_d_' + f.name] = f.default
                val = '_d_%s' % f.name
            else:
                continue
            if frozen:
                body.append('    object.__setattr__(self, %r, %s)' % (f.name, val))
            else:
                body.append('    self.%s = %s' % (f.name, val))
        if hasattr(cls, '__post_init__'):
            iv = [f.name for f in flist if f._ft == 'initvar']
            body.append('    self.__post_init__(%s)' % ', '.join(iv))
        if not body:
            body.append('    pass')
        src = 'def __init__(%s):\n%s\n' % (', '.join(params), '\n'.join(body))
        exec(src, g)
        cls.__init__ = g['__init__']
    real = [f for f in flist if f._ft == 'field']
    if repr_:
        rf = [f for f in real if f.repr]
        def __repr__(self):
            return '%s(%s)' % (type(self).__qualname__ if hasattr(type(self), '__qualname__') else type(self).__name__, ', '.join(['%s=%r' % (f.name, getattr(self, f.name)) for f in rf]))
        if '__repr__' not in cls.__dict__:
            cls.__repr__ = __repr__
    cf = [f for f in real if f.compare]
    if eq:
        def __eq__(self, other):
            if other.__class__ is self.__class__:
                for f in cf:
                    if getattr(self, f.name) != getattr(other, f.name):
                        return False
                return True
            return NotImplemented if False else False
        if '__eq__' not in cls.__dict__:
            cls.__eq__ = __eq__
    if order:
        def _tup(o):
            return tuple([getattr(o, f.name) for f in cf])
        def __lt__(self, other):
            if other.__class__ is not self.__class__: raise TypeError("'<' not supported between instances of '%s' and '%s'" % (type(self).__name__, type(other).__name__))
            return _tup(self) < _tup(other)
        def __le__(self, other):
            if other.__class__ is not self.__class__: raise TypeError("'<=' not supported between instances of '%s' and '%s'" % (type(self).__name__, type(other).__name__))
            return _tup(self) <= _tup(other)
        def __gt__(self, other):
            if other.__class__ is not self.__class__: raise TypeError("'>' not supported between instances of '%s' and '%s'" % (type(self).__name__, type(other).__name__))
            return _tup(self) > _tup(other)
        def __ge__(self, other):
            if other.__class__ is not self.__class__: raise TypeError("'>=' not supported between instances of '%s' and '%s'" % (type(self).__name__, type(other).__name__))
            return _tup(self) >= _tup(other)
        cls.__lt__ = __lt__
        cls.__le__ = __le__
        cls.__gt__ = __gt__
        cls.__ge__ = __ge__
    if frozen:
        def __setattr__(self, name, value):
            raise FrozenInstanceError("cannot assign to field '%s'" % name)
        def __delattr__(self, name):
            raise FrozenInstanceError("cannot delete field '%s'" % name)
        cls.__setattr__ = __setattr__
    if (eq and frozen) or unsafe_hash:
        def __hash__(self):
            return hash(tuple([getattr(self, f.name) for f in cf]))
        cls.__hash__ = __hash__
    elif eq and not frozen and '__hash__' not in cls.__dict__:
        cls.__hash__ = None
    if match_args:
        cls.__match_args__ = tuple([f.name for f in flist if f.init and not f.kw_only and f._ft == 'field'])
    return cls

def dataclass(cls=None, *, init=True, repr=True, eq=True, order=False, unsafe_hash=False, frozen=False, match_args=True, kw_only=False, slots=False, weakref_slot=False):
    def wrap(c):
        return _process(c, init, repr, eq, order, unsafe_hash, frozen, match_args, kw_only, slots)
    if cls is None:
        return wrap
    return wrap(cls)
