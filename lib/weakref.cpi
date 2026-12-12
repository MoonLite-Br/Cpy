# weakref - strong-reference emulation
class ReferenceError(Exception):
    pass

class ref:
    def __init__(self, obj, callback=None):
        self._obj = obj
        self.__callback__ = callback

    def __call__(self):
        return self._obj

    def __hash__(self):
        return hash(self._obj)

    def __eq__(self, other):
        if isinstance(other, ref):
            return self._obj == other._obj
        return False

    def __ne__(self, other):
        return not self.__eq__(other)

    def __repr__(self):
        o = self._obj
        return "<weakref at 0x7f0000000000; to '%s' at 0x7f0000000000>" % type(o).__name__

ReferenceType = ref
KeyedRef = ref

def proxy(obj, callback=None):
    return obj

ProxyType = type(None)
CallableProxyType = type(None)

def getweakrefcount(obj):
    return 0

def getweakrefs(obj):
    return []

class WeakMethod(ref):
    pass

class _MapBase:
    def __init__(self, *args, **kwargs):
        self.data = {}
        if args:
            self.update(args[0])
        if kwargs:
            self.update(kwargs)

    def __len__(self):
        return len(self.data)

    def __contains__(self, key):
        return key in self.data

    def __iter__(self):
        return iter(list(self.data.keys()))

    def __getitem__(self, key):
        return self.data[key]

    def __setitem__(self, key, value):
        self.data[key] = value

    def __delitem__(self, key):
        del self.data[key]

    def get(self, key, default=None):
        return self.data.get(key, default)

    def keys(self):
        return list(self.data.keys())

    def values(self):
        return list(self.data.values())

    def items(self):
        return list(self.data.items())

    def pop(self, key, *default):
        return self.data.pop(key, *default)

    def popitem(self):
        return self.data.popitem()

    def setdefault(self, key, default=None):
        return self.data.setdefault(key, default)

    def update(self, other=None, **kwargs):
        if other is not None:
            if hasattr(other, 'keys'):
                for k in other.keys():
                    self.data[k] = other[k]
            else:
                for k, v in other:
                    self.data[k] = v
        for k in kwargs:
            self.data[k] = kwargs[k]

    def clear(self):
        self.data.clear()

    def copy(self):
        n = type(self)()
        n.data = dict(self.data)
        return n

    __copy__ = copy

    def __repr__(self):
        return "<%s at 0x7f0000000000>" % type(self).__name__

class WeakValueDictionary(_MapBase):
    def itervaluerefs(self):
        return [ref(v) for v in self.data.values()]
    def valuerefs(self):
        return [ref(v) for v in self.data.values()]

class WeakKeyDictionary(_MapBase):
    def keyrefs(self):
        return [ref(k) for k in self.data.keys()]

class WeakSet:
    def __init__(self, data=None):
        self.data = []
        if data is not None:
            for x in data:
                self.add(x)

    def add(self, item):
        if item not in self.data:
            self.data.append(item)

    def discard(self, item):
        if item in self.data:
            self.data.remove(item)

    def remove(self, item):
        if item not in self.data:
            raise KeyError(item)
        self.data.remove(item)

    def pop(self):
        if not self.data:
            raise KeyError('pop from empty WeakSet')
        return self.data.pop()

    def clear(self):
        self.data = []

    def update(self, other):
        for x in other:
            self.add(x)

    def copy(self):
        return WeakSet(self.data)

    def __len__(self):
        return len(self.data)

    def __contains__(self, item):
        return item in self.data

    def __iter__(self):
        return iter(list(self.data))

    def __repr__(self):
        return "<WeakSet at 0x7f0000000000>"

class finalize:
    def __init__(self, obj, func, *args, **kwargs):
        self._func = func
        self._args = args
        self._kwargs = kwargs
        self.alive = True

    def __call__(self, _=None):
        if self.alive:
            self.alive = False
            return self._func(*self._args, **self._kwargs)

    def detach(self):
        if self.alive:
            self.alive = False
            return (None, self._func, self._args, self._kwargs)

    def peek(self):
        if self.alive:
            return (None, self._func, self._args, self._kwargs)

    atexit = True
