# abc - metaclass-free ABC: abstract checking via __init_subclass__ + __new__
def abstractmethod(funcobj):
    funcobj.__isabstractmethod__ = True
    return funcobj

def abstractclassmethod(f):
    f.__isabstractmethod__ = True
    return classmethod(f)

def abstractstaticmethod(f):
    f.__isabstractmethod__ = True
    return staticmethod(f)

def abstractproperty(f):
    f.__isabstractmethod__ = True
    return property(f)

def _is_abs(v):
    try:
        if getattr(v, '__isabstractmethod__', False) is True:
            return True
    except Exception:
        pass
    # property / classmethod / staticmethod wrappers
    for attr in ('fget', 'fset', 'fdel', '__func__'):
        try:
            f = getattr(v, attr, None)
        except Exception:
            f = None
        if f is not None and getattr(f, '__isabstractmethod__', False) is True:
            return True
    return False

def _compute_abstracts(cls):
    abstracts = []
    seen = []
    for klass in cls.__mro__:
        for name in list(klass.__dict__.keys()):
            if name in seen:
                continue
            seen.append(name)
            v = klass.__dict__[name]
            if _is_abs(v):
                abstracts.append(name)
    return abstracts

class ABC:
    __abstractmethods__ = ()

    def __init_subclass__(cls, **kwargs):
        cls.__abstractmethods__ = tuple(sorted(_compute_abstracts(cls)))

    def __new__(cls, *args, **kwargs):
        ab = cls.__abstractmethods__
        if ab:
            names = sorted(ab)
            if len(names) == 1:
                raise TypeError("Can't instantiate abstract class %s without an implementation for abstract method '%s'" % (cls.__name__, names[0]))
            raise TypeError("Can't instantiate abstract class %s without an implementation for abstract methods %s" % (cls.__name__, ', '.join(["'" + n + "'" for n in names])))
        return object.__new__(cls)

    @classmethod
    def register(cls, subclass):
        if not hasattr(cls, '_abc_registry'):
            pass
        reg = cls.__dict__.get('_abc_registry')
        if reg is None:
            reg = []
            cls._abc_registry = reg
        reg.append(subclass)
        return subclass

ABCMeta = type

def get_cache_token():
    return 0
