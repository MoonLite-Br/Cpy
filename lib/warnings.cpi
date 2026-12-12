# warnings - simplified port
import sys

filters = []
defaultaction = 'default'
onceregistry = {}
_seen = {}

class WarningMessage:
    def __init__(self, message, category, filename, lineno, file=None, line=None, source=None):
        self.message = message
        self.category = category
        self.filename = filename
        self.lineno = lineno
        self.file = file
        self.line = line
        self.source = source
        self._category_name = category.__name__ if category else None

    def __str__(self):
        return "{message : %r, category : %r, filename : %r, lineno : %s, line : %r}" % (
            self.message, self._category_name, self.filename, self.lineno, self.line)

def formatwarning(message, category, filename, lineno, line=None):
    s = "%s:%s: %s: %s\n" % (filename, lineno, category.__name__, message)
    if line:
        line = line.strip()
        s += "  %s\n" % line
    return s

def _showwarnmsg_impl(msg):
    f = msg.file
    if f is None:
        f = sys.stderr
        if f is None:
            return
    text = formatwarning(msg.message, msg.category, msg.filename, msg.lineno, msg.line)
    try:
        f.write(text)
    except Exception:
        pass

def showwarning(message, category, filename, lineno, file=None, line=None):
    msg = WarningMessage(message, category, filename, lineno, file, line)
    _showwarnmsg_impl(msg)

_showwarning_orig = showwarning
_showwarnmsg_hook = None   # set by catch_warnings(record=True)

def _showwarnmsg(msg):
    if _showwarnmsg_hook is not None:
        _showwarnmsg_hook(msg)
        return
    sw = globals()['showwarning']
    if sw is not _showwarning_orig:
        sw(msg.message, msg.category, msg.filename, msg.lineno, msg.file, msg.line)
        return
    _showwarnmsg_impl(msg)

def _formatwarnmsg(msg):
    return formatwarning(msg.message, msg.category, msg.filename, msg.lineno, msg.line)

def _is_name_match(pat, text):
    return pat is None or pat == text

def _match_msg(pat, text):
    # pat: None or str (literal prefix, case-insensitive) -- regex unsupported
    if pat is None:
        return True
    if hasattr(pat, 'match'):
        return pat.match(text) is not None
    return text.lower().startswith(pat.lower())

def _add_filter(item, append):
    global filters
    if item in filters:
        filters.remove(item)
    if append:
        filters.append(item)
    else:
        filters.insert(0, item)

def filterwarnings(action, message="", category=Warning, module="", lineno=0, append=False):
    if action not in ("error", "ignore", "always", "default", "module", "once"):
        raise AssertionError("invalid action: %r" % (action,))
    if not isinstance(message, str) and not hasattr(message, 'match'):
        raise TypeError("message must be a string")
    if not isinstance(module, str) and not hasattr(module, 'match'):
        raise TypeError("module must be a string")
    if not isinstance(lineno, int):
        raise TypeError("lineno must be an int")
    if lineno < 0:
        raise ValueError("lineno must be an int >= 0")
    if message == "":
        message = None
    if module == "":
        module = None
    _add_filter((action, message, category, module, lineno), append)

def simplefilter(action, category=Warning, lineno=0, append=False):
    if action not in ("error", "ignore", "always", "default", "module", "once"):
        raise AssertionError("invalid action: %r" % (action,))
    if not isinstance(lineno, int):
        raise TypeError("lineno must be an int")
    if lineno < 0:
        raise ValueError("lineno must be an int >= 0")
    _add_filter((action, None, category, None, lineno), append)

def resetwarnings():
    del filters[:]

def _category_ok(category, fcat):
    try:
        return issubclass(category, fcat)
    except Exception:
        return category is fcat

def warn(message, category=None, stacklevel=1, source=None, skip_file_prefixes=()):
    if isinstance(message, Warning):
        category = message.__class__
        text = str(message)
    else:
        if category is None:
            category = UserWarning
        text = message
        message = category(message)
    filename = '<string>'
    lineno = 1
    module = '__main__'
    key = (text, category, lineno)
    action = None
    for item in filters:
        a, msg, cat, mod, ln = item
        if _match_msg(msg, text) and _category_ok(category, cat) and (mod is None or mod == module or (hasattr(mod, 'match') and mod.match(module))) and (ln == 0 or ln == lineno):
            action = a
            break
    if action is None:
        action = defaultaction
    if action == 'ignore':
        return
    if action == 'error':
        raise message
    if action == 'once':
        okey = (text, category)
        if okey in onceregistry:
            return
        onceregistry[okey] = True
    elif action == 'default' or action == 'module':
        if action == 'module':
            rkey = (text, category)
        else:
            rkey = key
        if rkey in _seen:
            return
        _seen[rkey] = True
    msg = WarningMessage(message, category, filename, lineno, None, None, source)
    _showwarnmsg(msg)

def warn_explicit(message, category, filename, lineno, module=None, registry=None, module_globals=None, source=None):
    if isinstance(message, Warning):
        text = str(message)
        category = message.__class__
    else:
        text = message
        message = category(message)
    action = None
    for item in filters:
        a, msg, cat, mod, ln = item
        if _match_msg(msg, text) and _category_ok(category, cat) and (mod is None or mod == module) and (ln == 0 or ln == lineno):
            action = a
            break
    if action is None:
        action = defaultaction
    if action == 'ignore':
        return
    if action == 'error':
        raise message
    msgobj = WarningMessage(message, category, filename, lineno, None, None, source)
    _showwarnmsg(msgobj)

class catch_warnings:
    def __init__(self, *, record=False, module=None, action=None, category=Warning, lineno=0, append=False):
        self._record = record
        self._entered = False
        self._action = action
        self._category = category
        self._lineno = lineno
        self._append = append

    def __repr__(self):
        return "catch_warnings(record=%s)" % self._record

    def __enter__(self):
        global filters, _showwarnmsg_hook, onceregistry
        if self._entered:
            raise RuntimeError("Cannot enter %r twice" % self)
        self._entered = True
        self._filters = filters
        filters = list(filters)
        self._oldhook = _showwarnmsg_hook
        self._oldseen = dict(_seen)
        _seen.clear()
        if self._record:
            log = []
            def hook(msg):
                log.append(msg)
            _showwarnmsg_hook = hook
            if self._action is not None:
                simplefilter(self._action, self._category, self._lineno, self._append)
            return log
        if self._action is not None:
            simplefilter(self._action, self._category, self._lineno, self._append)
        return None

    def __exit__(self, *exc_info):
        global filters, _showwarnmsg_hook
        if not self._entered:
            raise RuntimeError("Cannot exit %r without entering first" % self)
        filters = self._filters
        _showwarnmsg_hook = self._oldhook
        _seen.clear()
        _seen.update(self._oldseen)
        return False

def _setup():
    for action, cat in (('default', DeprecationWarning), ):
        pass
    filters.append(('default', None, DeprecationWarning, '__main__', 0))
    filters.append(('ignore', None, DeprecationWarning, None, 0))
    filters.append(('ignore', None, PendingDeprecationWarning, None, 0))
    filters.append(('ignore', None, ImportWarning, None, 0))
    filters.append(('ignore', None, ResourceWarning, None, 0))

_setup()

def deprecated(msg, *, category=DeprecationWarning, stacklevel=1):
    def deco(f):
        return f
    return deco
