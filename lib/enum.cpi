# enum - metaclass based implementation (Enum, IntEnum, StrEnum, Flag, IntFlag, auto, unique)

class auto:
    def __init__(self):
        self.value = None

def _is_dunder(n):
    return len(n) > 4 and n[:2] == '__' and n[-2:] == '__'

def _is_sunder(n):
    return len(n) > 2 and n[0] == '_' and n[-1] == '_' and n[1] != '_' and n[-2] != '_'

def _is_private(cls_name, n):
    return n.startswith('_' + cls_name + '__')

def _skip(name, v, cls_name):
    if _is_dunder(name) or _is_sunder(name) or _is_private(cls_name, name):
        return True
    if callable(v):
        return True
    return type(v).__name__ in ('property', 'function', 'staticmethod', 'classmethod')

class _EnumMeta(type):
    def __new__(mcs, name, bases, ns, **kw):
        items = []
        for k in list(ns.keys()):
            v = ns[k]
            if not _skip(k, v, name):
                items.append((k, v))
        for k, v in items:
            del ns[k]
        cls = type.__new__(mcs, name, bases, ns)
        cls._member_map_ = {}
        cls._member_names_ = []
        cls._value2member_map_ = {}
        cls._cpy_mixin_ = None
        cls._is_flag_ = False
        for b in cls.__mro__[1:]:
            if hasattr(b, '_cpy_base') and b.__dict__.get('_cpy_base') is not None:
                cls._cpy_mixin_ = b
                break
        for b in cls.__mro__[1:]:
            if getattr(b, '_is_flag_', False):
                cls._is_flag_ = True
        if cls._is_flag_ is False and name in ('Flag', 'IntFlag'):
            cls._is_flag_ = True
        gen = getattr(cls, '_generate_next_value_', None)
        last = []
        for k, v in items:
            if isinstance(v, auto):
                v = cls._generate_next_value_(k, 1, len(last), list(last))
            last.append(v)
            mcs._add_member(cls, k, v)
        return cls

    def _add_member(cls, name, value):
        args = value if isinstance(value, tuple) else (value,)
        mixin = cls._cpy_mixin_
        if mixin is not None:
            member = object.__new__(cls)
            member.__value__ = mixin._cpy_new(*args)
            raw = member.__value__
        else:
            member = object.__new__(cls)
            raw = value
        custom_new = cls.__dict__.get('__new_member__')
        member._name_ = name
        init = None
        for b in cls.__mro__:
            if '__init__' in b.__dict__:
                init = b.__dict__['__init__']
                break
        if mixin is None and isinstance(value, tuple) and init is not None and getattr(init, '__name__', '') != '__init__enum_base':
            member._value_ = value if len(value) != 1 else value[0]
        else:
            member._value_ = raw
        if init is not None and getattr(init, '_cpy_enum_base_init', False) is False and mixin is None:
            init(member, *args)
        try:
            existing = cls._value2member_map_.get(member._value_)
        except TypeError:
            existing = None
            for m in cls._member_map_.values():
                if m._value_ == member._value_:
                    existing = m
        if existing is not None:
            cls._member_map_[name] = existing
            setattr(cls, name, existing)
            return
        cls._member_map_[name] = member
        cls._member_names_.append(name)
        try:
            cls._value2member_map_[member._value_] = member
        except TypeError:
            pass
        setattr(cls, name, member)

    def __iter__(cls):
        return iter([cls._member_map_[n] for n in cls._member_names_])

    def __reversed__(cls):
        return iter([cls._member_map_[n] for n in reversed(cls._member_names_)])

    def __len__(cls):
        return len(cls._member_names_)

    def __contains__(cls, item):
        if isinstance(item, cls):
            return item._name_ in cls._member_map_
        raise TypeError("unsupported operand type(s) for 'in': '%s' and '%s'" % (type(item).__name__, cls.__name__))

    def __getitem__(cls, name):
        return cls._member_map_[name]

    def __repr__(cls):
        return "<enum '%s'>" % cls.__name__

    def __call__(cls, value=None, *rest, **kw):
        if len(cls._member_map_) == 0 and not cls._is_flag_ and (rest or isinstance(value, str)) and cls._cpy_proto_ok_():
            return cls._create_(value, *rest, **kw)
        return cls._lookup_(value)

    def _cpy_proto_ok_(cls):
        return True

    def _lookup_(cls, value):
        if isinstance(value, cls):
            return value
        try:
            return cls._value2member_map_[value]
        except (KeyError, TypeError):
            pass
        for m in cls._member_map_.values():
            if m._value_ == value:
                return m
        if cls._is_flag_ and isinstance(value, int):
            return _flag_pseudo(cls, value)
        missing = cls.__dict__.get('_missing_')
        for b in cls.__mro__:
            if '_missing_' in b.__dict__:
                r = b.__dict__['_missing_'].__func__(cls, value) if hasattr(b.__dict__['_missing_'], '__func__') else b.__dict__['_missing_'](cls, value)
                if r is not None:
                    return r
                break
        raise ValueError('%r is not a valid %s' % (value, cls.__name__))

    def _create_(cls, names, *rest, **kw):
        if isinstance(names, str):
            names = names.replace(',', ' ').split()
        ns = {}
        i = 1
        for item in names:
            if isinstance(item, tuple):
                ns[item[0]] = item[1]
            else:
                ns[item] = i
                i += 1
        clsname = kw.get('qualname')
        return None

    @property
    def __members__(cls):
        return dict(cls._member_map_)

class Enum(metaclass=_EnumMeta):
    def _generate_next_value_(name, start, count, last_values):
        for v in reversed(last_values):
            try:
                return v + 1
            except TypeError:
                pass
        return start

    @property
    def name(self):
        return self._name_

    @property
    def value(self):
        return self._value_

    def __repr__(self):
        return '<%s.%s: %r>' % (type(self).__name__, self._name_, self._value_)

    def __str__(self):
        return '%s.%s' % (type(self).__name__, self._name_)

    def __format__(self, spec):
        return format(str(self), spec)

    def __hash__(self):
        return hash(self._name_)

    def __eq__(self, other):
        return self is other

    def __ne__(self, other):
        return self is not other

    def __reduce_ex__(self, proto):
        return (type(self), (self._value_,))

class IntEnum(int, Enum):
    def __repr__(self):
        return Enum.__repr__(self)
    def __str__(self):
        return str(self._value_)
    def __format__(self, spec):
        return format(self._value_, spec)
    def __eq__(self, other):
        return self._value_ == (other._value_ if isinstance(other, Enum) else other)
    def __ne__(self, other):
        return not self.__eq__(other)
    def __hash__(self):
        return hash(self._value_)

class StrEnum(str, Enum):
    def __repr__(self):
        return Enum.__repr__(self)
    def _generate_next_value_(name, start, count, last_values):
        return name.lower()
    def __str__(self):
        return str(self._value_)
    def __format__(self, spec):
        return format(self._value_, spec)
    def __eq__(self, other):
        return self._value_ == (other._value_ if isinstance(other, Enum) else other)
    def __ne__(self, other):
        return not self.__eq__(other)
    def __hash__(self):
        return hash(self._value_)

def _flag_next(name, start, count, last_values):
    if not last_values:
        return 1
    high = max(last_values)
    n = 1
    while n <= high:
        n <<= 1
    return n

def _decompose(cls, value):
    members = []
    for n in cls._member_names_:
        m = cls._member_map_[n]
        v = m._value_
        if v and (value & v) == v and (v & (v - 1)) == 0:
            members.append(m)
    return members

class Flag(Enum):
    _generate_next_value_ = staticmethod(_flag_next)

    def __repr__(self):
        names = self._flag_names()
        if self._name_ is not None and self._name_ in type(self)._member_map_:
            return '<%s.%s: %r>' % (type(self).__name__, self._name_, self._value_)
        if not names:
            return '<%s: %r>' % (type(self).__name__, self._value_)
        return '<%s.%s: %r>' % (type(self).__name__, '|'.join(names), self._value_)

    def _flag_names(self):
        return [m._name_ for m in _decompose(type(self), self._value_)][::-1] if False else [m._name_ for m in _decompose(type(self), self._value_)]

    def __str__(self):
        if self._name_ is not None and self._name_ in type(self)._member_map_:
            return '%s.%s' % (type(self).__name__, self._name_)
        names = self._flag_names()
        if not names:
            return '%s(%r)' % (type(self).__name__, self._value_)
        return '%s.%s' % (type(self).__name__, '|'.join(names))

    def __contains__(self, other):
        return (self._value_ & other._value_) == other._value_

    def __bool__(self):
        return bool(self._value_)

    def __or__(self, other):
        return type(self)._lookup_(self._value_ | other._value_)

    def __and__(self, other):
        return type(self)._lookup_(self._value_ & other._value_)

    def __xor__(self, other):
        return type(self)._lookup_(self._value_ ^ other._value_)

    def __invert__(self):
        cls = type(self)
        allv = 0
        for n in cls._member_names_:
            allv |= cls._member_map_[n]._value_
        return cls._lookup_(allv & ~self._value_)

    def __iter__(self):
        return iter(_decompose(type(self), self._value_))

    def __hash__(self):
        return hash(self._value_)

    def __eq__(self, other):
        return isinstance(other, Flag) and self._value_ == other._value_

def _flag_pseudo(cls, value):
    if value in cls._value2member_map_:
        return cls._value2member_map_[value]
    allv = 0
    for n in cls._member_names_:
        allv |= cls._member_map_[n]._value_
    if value & ~allv and not issubclass(cls, int):
        raise ValueError('%r is not a valid %s' % (value, cls.__name__))
    m = object.__new__(cls)
    m._name_ = None
    m._value_ = value
    if cls._cpy_mixin_ is not None:
        m.__value__ = cls._cpy_mixin_._cpy_new(value)
    return m


class IntFlag(int, Flag):
    def __repr__(self):
        return Flag.__repr__(self)
    def __str__(self):
        return Flag.__str__(self)

def unique(enumeration):
    dup = []
    for name, member in enumeration._member_map_.items():
        if name != member._name_:
            dup.append('%s -> %s' % (name, member._name_))
    if dup:
        raise ValueError('duplicate values found in %r: %s' % (enumeration, ', '.join(dup)))
    return enumeration
