# gc - stub
_enabled = True
garbage = []
callbacks = []

def collect(generation=2):
    return 0

def enable():
    global _enabled
    _enabled = True

def disable():
    global _enabled
    _enabled = False

def isenabled():
    return _enabled

def get_count():
    return (0, 0, 0)

def get_threshold():
    return (700, 10, 10)

def set_threshold(t0, t1=None, t2=None):
    pass

def get_objects(generation=None):
    return []

def get_referrers(*objs):
    return []

def get_referents(*objs):
    return []

def is_tracked(obj):
    return False

def freeze():
    pass

def unfreeze():
    pass

def get_freeze_count():
    return 0

def get_stats():
    return [{'collections': 0, 'collected': 0, 'uncollectable': 0} for i in range(3)]

DEBUG_STATS = 1
DEBUG_COLLECTABLE = 2
DEBUG_UNCOLLECTABLE = 4
DEBUG_SAVEALL = 32
DEBUG_LEAK = 38

def set_debug(flags):
    pass

def get_debug():
    return 0
