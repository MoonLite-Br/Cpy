# types - best-effort
import sys

def _f(): pass
def _g():
    yield 1
class _C:
    def _m(self): pass

FunctionType = type(_f)
LambdaType = FunctionType
CodeType = type(_f)
MethodType = type(_C()._m)
BuiltinFunctionType = type(len)
BuiltinMethodType = BuiltinFunctionType
GeneratorType = type(_g())
ModuleType = type(sys)
NoneType = type(None)
EllipsisType = type(...)
NotImplementedType = type(None)
MappingProxyType = dict
CellType = type(None)
TracebackType = type(None)
FrameType = type(None)
GetSetDescriptorType = type(None)
MemberDescriptorType = type(None)
WrapperDescriptorType = type(None)
MethodWrapperType = type(None)
MethodDescriptorType = type(None)
ClassMethodDescriptorType = type(None)

class SimpleNamespace:
    def __init__(self, mapping_or_iterable=(), /, **kwargs):
        if mapping_or_iterable:
            self.__dict__.update(dict(mapping_or_iterable))
        self.__dict__.update(kwargs)

    def __repr__(self):
        items = ["%s=%r" % (k, v) for k, v in self.__dict__.items()]
        return "namespace(" + ", ".join(items) + ")"

    def __eq__(self, other):
        if isinstance(other, SimpleNamespace):
            return self.__dict__ == other.__dict__
        return NotImplemented

    def __ne__(self, other):
        return not self.__eq__(other)

def new_class(name, bases=(), kwds=None, exec_body=None):
    ns = {}
    if exec_body is not None:
        exec_body(ns)
    if not bases:
        bases = (object,)
    return type(name, tuple(bases), ns)

def coroutine(func):
    return func

def resolve_bases(bases):
    return tuple(bases)

def prepare_class(name, bases=(), kwds=None):
    return type, {}, kwds or {}

class DynamicClassAttribute:
    def __init__(self, fget=None, fset=None, fdel=None, doc=None):
        self.fget = fget
