# traceback - minimal. Frames are unavailable in cpy, so only the exception line(s) are produced.
import sys

def _exc_info():
    f = getattr(sys, 'exc_info', None)
    if f is None:
        return (None, None, None)
    return f()

def _exc_line(etype, value):
    name = etype.__name__
    mod = getattr(etype, '__module__', None)
    if mod and mod != 'builtins' and mod != '__main__':
        name = mod + '.' + name
    if value is None:
        return name + '\n'
    try:
        s = str(value)
    except Exception:
        s = '<exception str() failed>'
    if s == '':
        return name + '\n'
    return name + ': ' + s + '\n'

def _only(etype, value):
    return [_exc_line(etype, value)]

def format_exception_only(exc, value=None, **kwargs):
    if value is None and not isinstance(exc, type):
        etype = type(exc)
        value = exc
    elif value is None:
        etype = exc
    else:
        etype = exc
    if etype is None:
        return ['NoneType: None\n']
    return _only(etype, value)

def _chain(value, seen):
    out = []
    cause = getattr(value, '__cause__', None)
    ctx = getattr(value, '__context__', None)
    if cause is not None and id(cause) not in seen:
        seen.append(id(cause))
        out.extend(_chain(cause, seen))
        out.append('\nThe above exception was the direct cause of the following exception:\n\n')
    elif ctx is not None and not getattr(value, '__suppress_context__', False) and id(ctx) not in seen:
        seen.append(id(ctx))
        out.extend(_chain(ctx, seen))
        out.append('\nDuring handling of the above exception, another exception occurred:\n\n')
    if getattr(value, '__traceback__', None) is not None:
        out.append('Traceback (most recent call last):\n')
    out.extend(_only(type(value), value))
    return out

def format_exception(exc, value=None, tb=None, limit=None, chain=True):
    if value is None and not isinstance(exc, type):
        value = exc
        exc = type(exc)
    if exc is None or value is None:
        return ['NoneType: None\n']
    if chain:
        return _chain(value, [id(value)])
    out = []
    if getattr(value, '__traceback__', None) is not None or tb is not None:
        out.append('Traceback (most recent call last):\n')
    out.extend(_only(exc, value))
    return out

def format_exc(limit=None, chain=True):
    et, ev, tb = _exc_info()
    if ev is None:
        return 'NoneType: None\n'
    return ''.join(format_exception(et, ev, tb, limit, chain))

def print_exception(exc, value=None, tb=None, limit=None, file=None, chain=True):
    if file is None:
        file = sys.stderr
    for l in format_exception(exc, value, tb, limit, chain):
        file.write(l)

def print_exc(limit=None, file=None, chain=True):
    if file is None:
        file = sys.stderr
    file.write(format_exc(limit, chain))

def print_last(limit=None, file=None, chain=True):
    pass

def format_tb(tb, limit=None):
    return []

def print_tb(tb, limit=None, file=None):
    pass

def extract_tb(tb, limit=None):
    return StackSummary()

def extract_stack(f=None, limit=None):
    return StackSummary()

def format_stack(f=None, limit=None):
    return []

def print_stack(f=None, limit=None, file=None):
    pass

def format_list(extracted_list):
    return []

def print_list(extracted_list, file=None):
    pass

def clear_frames(tb):
    pass

def walk_stack(f):
    return iter([])

def walk_tb(tb):
    return iter([])

def StackSummary():
    return []

class FrameSummary:
    def __init__(self, filename, lineno, name, *, lookup_line=True, locals=None, line=None):
        self.filename = filename
        self.lineno = lineno
        self.name = name
        self.line = line

class TracebackException:
    def __init__(self, exc_type, exc_value, exc_traceback=None, **kwargs):
        self.exc_type = exc_type
        self._value = exc_value
        self.stack = StackSummary()

    @classmethod
    def from_exception(cls, exc, **kwargs):
        return cls(type(exc), exc, None)

    def format_exception_only(self):
        for l in _only(self.exc_type, self._value):
            yield l

    def format(self, chain=True):
        for l in format_exception(self.exc_type, self._value, None, None, chain):
            yield l

    def __str__(self):
        return str(self._value)
