# threading - cooperative emulation: Thread.start() runs the target to completion
# immediately. A thread that would block forever (get() on an empty queue, waiting
# on an unset Event, ...) is silently terminated.
import queue as _queue

TIMEOUT_MAX = 9223372036.0

class ThreadError(Exception):
    pass

class _Stop(BaseException):
    pass

_counter = [0]
_active = []
_lock_depth = [0]

class Thread:
    def __init__(self, group=None, target=None, name=None, args=(), kwargs=None, *, daemon=None):
        _counter[0] += 1
        self._target = target
        self._args = args
        self._kwargs = kwargs if kwargs is not None else {}
        if name is None:
            name = 'Thread-%d' % _counter[0]
            if target is not None:
                name += ' (%s)' % getattr(target, '__name__', 'target')
        self._name = name
        self._daemon = bool(daemon) if daemon is not None else False
        self._started = False
        self._done = False
        self._ident = None
        self.native_id = None

    @property
    def name(self):
        return self._name

    @name.setter
    def name(self, v):
        self._name = str(v)

    @property
    def ident(self):
        return self._ident

    @property
    def daemon(self):
        return self._daemon

    @daemon.setter
    def daemon(self, v):
        self._daemon = bool(v)

    def getName(self):
        return self._name

    def setName(self, n):
        self._name = n

    def isDaemon(self):
        return self._daemon

    def setDaemon(self, d):
        self._daemon = d

    def run(self):
        if self._target is not None:
            self._target(*self._args, **self._kwargs)

    def start(self):
        global _current
        if self._started:
            raise RuntimeError("threads can only be started once")
        self._started = True
        self._ident = 140000000000000 + _counter[0] * 4096
        self.native_id = self._ident // 4096
        prev = _current[0]
        _current[0] = self
        _active.append(self)
        try:
            try:
                self.run()
            except (_Stop, _queue._Blocked):
                pass
            except SystemExit:
                pass
            except Exception as e:
                import sys
                try:
                    sys.stderr.write("Exception in thread %s:\n%s: %s\n" % (self._name, type(e).__name__, e))
                except Exception:
                    pass
        finally:
            _current[0] = prev
            self._done = True
            if self in _active:
                _active.remove(self)

    def join(self, timeout=None):
        if not self._started:
            raise RuntimeError("cannot join thread before it is started")
        if self is _current[0]:
            raise RuntimeError("cannot join current thread")

    def is_alive(self):
        return self._started and not self._done

    isAlive = is_alive

class _MainThread(Thread):
    def __init__(self):
        Thread.__init__(self, name='MainThread')
        self._started = True
        self._ident = 140000000000000
        self.native_id = 1

_main = _MainThread()
_current = [_main]

def current_thread():
    return _current[0]

currentThread = current_thread

def main_thread():
    return _main

def active_count():
    return 1 + len(_active)

activeCount = active_count

def enumerate():
    return [_main] + list(_active)

def get_ident():
    t = _current[0]
    return t._ident

def get_native_id():
    return _current[0].native_id

def settrace(f):
    pass

def setprofile(f):
    pass

def stack_size(size=0):
    return 0

class Lock:
    def __init__(self):
        self._locked = False

    def acquire(self, blocking=True, timeout=-1):
        if self._locked:
            if not blocking or timeout >= 0:
                return False
            raise _Stop()
        self._locked = True
        return True

    def release(self):
        if not self._locked:
            raise RuntimeError("release unlocked lock")
        self._locked = False

    def locked(self):
        return self._locked

    def __enter__(self):
        self.acquire()
        return True

    def __exit__(self, *a):
        self.release()

    def __repr__(self):
        return "<%s _thread.lock object at 0x7f0000000000>" % ('locked' if self._locked else 'unlocked')

def allocate_lock():
    return Lock()

class RLock:
    def __init__(self):
        self._owner = None
        self._count = 0

    def acquire(self, blocking=True, timeout=-1):
        me = _current[0]
        if self._count and self._owner is not me:
            if not blocking or timeout >= 0:
                return False
            raise _Stop()
        self._owner = me
        self._count += 1
        return True

    def release(self):
        if self._count == 0 or self._owner is not _current[0]:
            raise RuntimeError("cannot release un-acquired lock")
        self._count -= 1
        if self._count == 0:
            self._owner = None

    def _is_owned(self):
        return self._count > 0 and self._owner is _current[0]

    def __enter__(self):
        self.acquire()
        return True

    def __exit__(self, *a):
        self.release()

class Event:
    def __init__(self):
        self._flag = False

    def is_set(self):
        return self._flag

    isSet = is_set

    def set(self):
        self._flag = True

    def clear(self):
        self._flag = False

    def wait(self, timeout=None):
        if self._flag:
            return True
        if timeout is not None:
            return False
        if _current[0] is _main:
            return False
        raise _Stop()

class Condition:
    def __init__(self, lock=None):
        if lock is None:
            lock = RLock()
        self._lock = lock
        self._waiters = 0
        self._notified = 0

    def acquire(self, *a, **k):
        return self._lock.acquire(*a, **k)

    def release(self):
        self._lock.release()

    def __enter__(self):
        return self._lock.__enter__()

    def __exit__(self, *a):
        return self._lock.__exit__(*a)

    def wait(self, timeout=None):
        if timeout is not None:
            return False
        if _current[0] is _main:
            return False
        raise _Stop()

    def wait_for(self, predicate, timeout=None):
        result = predicate()
        if result:
            return result
        if timeout is None and _current[0] is not _main:
            raise _Stop()
        return predicate()

    def notify(self, n=1):
        pass

    def notify_all(self):
        pass

    notifyAll = notify_all

class Semaphore:
    def __init__(self, value=1):
        if value < 0:
            raise ValueError("semaphore initial value must be >= 0")
        self._value = value

    def acquire(self, blocking=True, timeout=None):
        if self._value > 0:
            self._value -= 1
            return True
        if not blocking or timeout is not None:
            return False
        raise _Stop()

    def release(self, n=1):
        if n < 1:
            raise ValueError('n must be one or more')
        self._value += n

    def __enter__(self):
        self.acquire()
        return True

    def __exit__(self, *a):
        self.release()

class BoundedSemaphore(Semaphore):
    def __init__(self, value=1):
        Semaphore.__init__(self, value)
        self._initial_value = value

    def release(self, n=1):
        if self._value + n > self._initial_value:
            raise ValueError("Semaphore released too many times")
        Semaphore.release(self, n)

class Barrier:
    def __init__(self, parties, action=None, timeout=None):
        self._parties = parties
        self._action = action
        self._count = 0
        self.broken = False

    @property
    def parties(self):
        return self._parties

    @property
    def n_waiting(self):
        return self._count

    def wait(self, timeout=None):
        idx = self._count
        self._count += 1
        if self._count >= self._parties:
            if self._action:
                self._action()
            self._count = 0
        return idx

    def reset(self):
        self._count = 0

    def abort(self):
        self.broken = True

class local:
    def __init__(self):
        pass

class Timer(Thread):
    def __init__(self, interval, function, args=None, kwargs=None):
        Thread.__init__(self)
        self.interval = interval
        self.function = function
        self.args = args if args is not None else []
        self.kwargs = kwargs if kwargs is not None else {}
        self.finished = Event()

    def cancel(self):
        self.finished.set()

    def run(self):
        if not self.finished.is_set():
            self.function(*self.args, **self.kwargs)
        self.finished.set()
