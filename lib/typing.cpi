# typing - runtime no-op implementation
TYPE_CHECKING = False

class _Alias:
    def __init__(self, name, args=None, origin=None, module='typing'):
        self._name = name
        self.__args__ = args if args is not None else ()
        self.__origin__ = origin
        self._module = module

    def __getitem__(self, params):
        if isinstance(params, tuple):
            args = params
        else:
            args = (params,)
        if self._name == 'Union' and len(args) == 1:
            return args[0]
        return _Alias(self._name, args, self, self._module)

    def __call__(self, *a, **k):
        raise TypeError("Type %s cannot be instantiated" % self._name)

    def __or__(self, other):
        return _Alias('Union', (self, other), None)

    def __ror__(self, other):
        return _Alias('Union', (other, self), None)

    def __eq__(self, other):
        return isinstance(other, _Alias) and self._name == other._name and self.__args__ == other.__args__

    def __ne__(self, other):
        return not self.__eq__(other)

    def __hash__(self):
        return hash((self._name, self.__args__))

    def _argrepr(self, a):
        if a is Ellipsis:
            return '...'
        if isinstance(a, list):
            return '[' + ', '.join([self._argrepr(x) for x in a]) + ']'
        if isinstance(a, _Alias) or isinstance(a, TypeVar):
            return repr(a)
        r = repr(a)
        if r[:8] == "<class '" and r[-2:] == "'>":
            n = r[8:-2]
            if n == 'NoneType':
                return 'None'
            if n[:9] == 'builtins.':
                n = n[9:]
            return n
        if a is None:
            return 'None'
        return repr(a)

    def __repr__(self):
        base = self._module + '.' + self._name
        if self.__args__:
            return base + '[' + ', '.join([self._argrepr(a) for a in self.__args__]) + ']'
        return base

    @property
    def __name__(self):
        return self._name

class _Special(_Alias):
    pass

Any = _Alias('Any')
NoReturn = _Alias('NoReturn')
Never = _Alias('Never')
Self = _Alias('Self')
LiteralString = _Alias('LiteralString')
TypeAlias = _Alias('TypeAlias')
Union = _Alias('Union')
Optional = _Alias('Optional')
Callable = _Alias('Callable')
ClassVar = _Alias('ClassVar')
Final = _Alias('Final')
Literal = _Alias('Literal')
Annotated = _Alias('Annotated')
Concatenate = _Alias('Concatenate')
TypeGuard = _Alias('TypeGuard')
TypeIs = _Alias('TypeIs')
Required = _Alias('Required')
NotRequired = _Alias('NotRequired')
Unpack = _Alias('Unpack')

List = _Alias('List')
Dict = _Alias('Dict')
Set = _Alias('Set')
FrozenSet = _Alias('FrozenSet')
Tuple = _Alias('Tuple')
Type = _Alias('Type')
Deque = _Alias('Deque')
DefaultDict = _Alias('DefaultDict')
OrderedDict = _Alias('OrderedDict')
Counter = _Alias('Counter')
ChainMap = _Alias('ChainMap')
Iterable = _Alias('Iterable')
Iterator = _Alias('Iterator')
Generator = _Alias('Generator')
AsyncIterable = _Alias('AsyncIterable')
AsyncIterator = _Alias('AsyncIterator')
AsyncGenerator = _Alias('AsyncGenerator')
Awaitable = _Alias('Awaitable')
Coroutine = _Alias('Coroutine')
Sequence = _Alias('Sequence')
MutableSequence = _Alias('MutableSequence')
Mapping = _Alias('Mapping')
MutableMapping = _Alias('MutableMapping')
AbstractSet = _Alias('AbstractSet')
MutableSet = _Alias('MutableSet')
MappingView = _Alias('MappingView')
KeysView = _Alias('KeysView')
ItemsView = _Alias('ItemsView')
ValuesView = _Alias('ValuesView')
Collection = _Alias('Collection')
Container = _Alias('Container')
Reversible = _Alias('Reversible')
Hashable = _Alias('Hashable')
Sized = _Alias('Sized')
Pattern = _Alias('Pattern')
Match = _Alias('Match')
IO = _Alias('IO')
TextIO = _Alias('TextIO')
BinaryIO = _Alias('BinaryIO')
ContextManager = _Alias('ContextManager')
AsyncContextManager = _Alias('AsyncContextManager')
SupportsInt = _Alias('SupportsInt')
SupportsFloat = _Alias('SupportsFloat')
SupportsAbs = _Alias('SupportsAbs')
SupportsIndex = _Alias('SupportsIndex')
ByteString = _Alias('ByteString')

Text = str

class TypeVar:
    def __init__(self, name, *constraints, bound=None, covariant=False, contravariant=False):
        self.__name__ = name
        self.__constraints__ = constraints
        self.__bound__ = bound
        self.__covariant__ = covariant
        self.__contravariant__ = contravariant

    def __repr__(self):
        if self.__covariant__:
            p = '+'
        elif self.__contravariant__:
            p = '-'
        else:
            p = '~'
        return p + self.__name__

    def __or__(self, other):
        return _Alias('Union', (self, other), None)

    def __ror__(self, other):
        return _Alias('Union', (other, self), None)

class ParamSpec(TypeVar):
    pass

class TypeVarTuple(TypeVar):
    pass

AnyStr = TypeVar('AnyStr', str, bytes) if False else TypeVar('AnyStr', str)
T = TypeVar('T')
KT = TypeVar('KT')
VT = TypeVar('VT')
T_co = TypeVar('T_co', covariant=True)
V_co = TypeVar('V_co', covariant=True)
VT_co = TypeVar('VT_co', covariant=True)
T_contra = TypeVar('T_contra', contravariant=True)
CT_co = TypeVar('CT_co', covariant=True)

class Generic:
    def __class_getitem__(cls, params):
        return cls

class Protocol:
    def __class_getitem__(cls, params):
        return cls

def runtime_checkable(cls):
    return cls

def final(f):
    return f

def overload(f):
    def _overload_dummy(*args, **kwds):
        raise NotImplementedError("You should not call an overloaded function. A series of @overload-decorated functions outside a stub module should always be followed by an implementation that is not @overload-ed.")
    return _overload_dummy

def get_overloads(func):
    return []

def clear_overloads():
    pass

def no_type_check(arg):
    return arg

def no_type_check_decorator(decorator):
    return decorator

def type_check_only(f):
    return f

def override(f):
    return f

def dataclass_transform(**kw):
    def deco(f):
        return f
    return deco

def cast(typ, val):
    return val

def assert_type(val, typ):
    return val

def assert_never(arg):
    raise AssertionError("Expected code to be unreachable, but got: %r" % (arg,))

def reveal_type(obj):
    return obj

def get_type_hints(obj, globalns=None, localns=None, include_extras=False):
    h = getattr(obj, '__annotations__', None)
    if h is None:
        return {}
    return dict(h)

def get_origin(tp):
    if isinstance(tp, _Alias):
        o = tp.__origin__
        if o is not None:
            return o
    return None

def get_args(tp):
    if isinstance(tp, _Alias):
        return tuple(tp.__args__)
    return ()

def is_typeddict(tp):
    return False

class _NewType:
    def __init__(self, name, tp):
        self.__name__ = name
        self.__supertype__ = tp

    def __call__(self, x):
        return x

    def __repr__(self):
        return 'typing.' + self.__name__

def NewType(name, tp):
    return _NewType(name, tp)

class NamedTuple:
    _fields = ()
    _field_defaults = {}

    def __init_subclass__(cls, **kwargs):
        names = []
        defaults = {}
        ann = cls.__dict__.get('__annotations__', None) or {}
        for n in ann:
            names.append(n)
            if n in cls.__dict__:
                defaults[n] = cls.__dict__[n]
        cls._fields = tuple(names)
        cls._field_defaults = defaults

    def __init__(self, *args, **kwargs):
        fields = type(self)._fields
        defaults = type(self)._field_defaults
        if len(args) > len(fields):
            raise TypeError("%s.__new__() takes %d positional arguments but %d were given" % (type(self).__name__, len(fields) + 1, len(args) + 1))
        vals = {}
        for i in range(len(args)):
            vals[fields[i]] = args[i]
        for k in kwargs:
            if k not in fields:
                raise TypeError("%s.__new__() got an unexpected keyword argument '%s'" % (type(self).__name__, k))
            if k in vals:
                raise TypeError("%s.__new__() got multiple values for argument '%s'" % (type(self).__name__, k))
            vals[k] = kwargs[k]
        missing = []
        for f in fields:
            if f not in vals:
                if f in defaults:
                    vals[f] = defaults[f]
                else:
                    missing.append(f)
        if missing:
            if len(missing) == 1:
                raise TypeError("%s.__new__() missing 1 required positional argument: '%s'" % (type(self).__name__, missing[0]))
            raise TypeError("%s.__new__() missing %d required positional arguments: %s" % (type(self).__name__, len(missing), ' and '.join(["'" + m + "'" if False else "'" + m + "'" for m in missing]) if len(missing) == 2 else ', '.join(["'" + m + "'" for m in missing[:-1]]) + ', and ' + "'" + missing[-1] + "'"))
        self._vals = tuple([vals[f] for f in fields])
        for f in fields:
            self.__dict__[f] = vals[f]

    def _asdict(self):
        return dict(zip(type(self)._fields, self._vals))

    def _replace(self, **kw):
        d = self._asdict()
        for k in kw:
            d[k] = kw[k]
        return type(self)(**d)

    def __iter__(self):
        return iter(self._vals)

    def __len__(self):
        return len(self._vals)

    def __getitem__(self, i):
        return self._vals[i]

    def __eq__(self, other):
        if isinstance(other, NamedTuple):
            return self._vals == other._vals
        if isinstance(other, tuple):
            return self._vals == other
        return False

    def __ne__(self, other):
        return not self.__eq__(other)

    def __lt__(self, other):
        return self._vals < tuple(other)

    def __hash__(self):
        return hash(self._vals)

    def __repr__(self):
        return type(self).__name__ + '(' + ', '.join([f + '=' + repr(v) for f, v in zip(type(self)._fields, self._vals)]) + ')'

class TypedDict:
    def __new__(cls, *args, **kwargs):
        return dict(*args, **kwargs)

class ParamSpecArgs:
    pass

class ParamSpecKwargs:
    pass
