# gc - cycle collector control (see src/gc.c)
_enabled = True
garbage = []
callbacks = []
_collections = 0
_collected = 0

def collect(generation=2):
    global _collections, _collected
    n = _gc_collect()
    _collections += 1
    _collected += n
    return n

def enable():
    global _enabled
    _enabled = True
    _gc_enable(True)

def disable():
    global _enabled
    _enabled = False
    _gc_enable(False)

def isenabled():
    return _enabled

def get_count():
    return (_gc_count(), 0, 0)

def get_threshold():
    return (_gc_threshold(), 10, 10)

def set_threshold(t0, t1=None, t2=None):
    _gc_threshold(int(t0))

def get_objects(generation=None):
    return []

def get_referrers(*objs):
    return []

def get_referents(*objs):
    return []

def is_tracked(obj):
    return isinstance(obj, (list, dict, set, tuple)) or hasattr(obj, '__dict__')

def freeze():
    pass

def unfreeze():
    pass

def get_freeze_count():
    return 0

def get_stats():
    return [{'collections': _collections, 'collected': _collected, 'uncollectable': 0}, {'collections': 0, 'collected': 0, 'uncollectable': 0}, {'collections': 0, 'collected': 0, 'uncollectable': 0}]

DEBUG_STATS = 1
DEBUG_COLLECTABLE = 2
DEBUG_UNCOLLECTABLE = 4
DEBUG_SAVEALL = 32
DEBUG_LEAK = 38

def set_debug(flags):
    pass

def get_debug():
    return 0
