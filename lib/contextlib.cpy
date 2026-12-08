import sys

class _GeneratorContextManager:
    def __init__(self, func, args, kwds):
        self.gen = func(*args, **kwds)
    def __enter__(self):
        try:
            return next(self.gen)
        except StopIteration:
            raise RuntimeError("generator didn't yield")
    def __exit__(self, typ, value, tb):
        if typ is None:
            try:
                next(self.gen)
            except StopIteration:
                return False
            raise RuntimeError("generator didn't stop")
        try:
            self.gen.throw(value)
        except StopIteration as e:
            return e is not value
        except BaseException as e:
            if e is value:
                return False
            raise
        raise RuntimeError("generator didn't stop after throw()")

def contextmanager(func):
    def helper(*args, **kwds):
        return _GeneratorContextManager(func, args, kwds)
    helper.__name__ = func.__name__
    return helper

class closing:
    def __init__(self, thing):
        self.thing = thing
    def __enter__(self):
        return self.thing
    def __exit__(self, *a):
        self.thing.close()
        return False

class suppress:
    def __init__(self, *exceptions):
        self._ex = exceptions
    def __enter__(self):
        return None
    def __exit__(self, typ, value, tb):
        return typ is not None and issubclass(typ, self._ex)

class nullcontext:
    def __init__(self, enter_result=None):
        self.enter_result = enter_result
    def __enter__(self):
        return self.enter_result
    def __exit__(self, *a):
        return False

class redirect_stdout:
    _name = 'stdout'
    def __init__(self, new_target):
        self._new = new_target
        self._old = []
    def __enter__(self):
        self._old.append(getattr(sys, self._name))
        setattr(sys, self._name, self._new)
        return self._new
    def __exit__(self, *a):
        setattr(sys, self._name, self._old.pop())
        return False

class redirect_stderr(redirect_stdout):
    _name = 'stderr'

class ExitStack:
    def __init__(self):
        self._cbs = []
    def __enter__(self):
        return self
    def enter_context(self, cm):
        r = cm.__enter__()
        self._cbs.append(cm.__exit__)
        return r
    def push(self, exit):
        self._cbs.append(exit)
        return exit
    def callback(self, fn, *args, **kw):
        self._cbs.append(lambda *a: fn(*args, **kw))
        return fn
    def close(self):
        self.__exit__(None, None, None)
    def __exit__(self, typ, value, tb):
        suppressed = False
        while self._cbs:
            cb = self._cbs.pop()
            try:
                if cb(typ, value, tb):
                    suppressed = True
                    typ = value = tb = None
            except BaseException as e:
                typ, value, tb = type(e), e, None
                suppressed = False
        if value is not None and not suppressed:
            raise value
        return suppressed
