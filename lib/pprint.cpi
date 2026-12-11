# pprint - pure cpy port of CPython's pprint (core container types)
import sys

def _safe_key_lt(a, b):
    try:
        return a < b
    except Exception:
        return (type(a).__name__, str(id(a))) < (type(b).__name__, str(id(b)))

def _sorted_items(items):
    # try natural ordering, fall back to a type-name/repr ordering
    try:
        return sorted(items, key=lambda kv: kv[0])
    except Exception:
        return sorted(items, key=lambda kv: (type(kv[0]).__name__, repr(kv[0])))

def _sorted_vals(vals):
    try:
        return sorted(vals)
    except Exception:
        return sorted(vals, key=lambda v: (type(v).__name__, repr(v)))

def pformat(object, indent=1, width=80, depth=None, compact=False,
            sort_dicts=True, underscore_numbers=False):
    return PrettyPrinter(indent=indent, width=width, depth=depth,
                         compact=compact, sort_dicts=sort_dicts,
                         underscore_numbers=underscore_numbers).pformat(object)

def pprint(object, stream=None, indent=1, width=80, depth=None, compact=False,
           sort_dicts=True, underscore_numbers=False):
    PrettyPrinter(stream=stream, indent=indent, width=width, depth=depth,
                  compact=compact, sort_dicts=sort_dicts,
                  underscore_numbers=underscore_numbers).pprint(object)

def pp(object, *args, sort_dicts=False, **kwargs):
    pprint(object, *args, sort_dicts=sort_dicts, **kwargs)

def saferepr(object):
    return PrettyPrinter()._safe_repr(object, {}, None, 0)[0]

def isreadable(object):
    return PrettyPrinter()._safe_repr(object, {}, None, 0)[1]

def isrecursive(object):
    return PrettyPrinter()._safe_repr(object, {}, None, 0)[2]

class _safe_key:
    __slots__ = ['obj']
    def __init__(self, obj):
        self.obj = obj
    def __lt__(self, other):
        return _safe_key_lt(self.obj, other.obj)

def _tname(o):
    return type(o).__name__

def _kind(o):
    # exact-type dispatch (subclasses with custom __repr__ keep their own repr)
    t = type(o)
    if t is dict: return 'dict'
    if t is list: return 'list'
    if t is tuple: return 'tuple'
    if t is set: return 'set'
    if t is frozenset: return 'frozenset'
    if t is str: return 'str'
    return None

class PrettyPrinter:
    def __init__(self, indent=1, width=80, depth=None, stream=None, *,
                 compact=False, sort_dicts=True, underscore_numbers=False):
        indent = int(indent)
        width = int(width)
        if indent < 0:
            raise ValueError('indent must be >= 0')
        if depth is not None and depth <= 0:
            raise ValueError('depth must be > 0')
        if not width:
            raise ValueError('width must be != 0')
        self._depth = depth
        self._indent_per_level = indent
        self._width = width
        if stream is not None:
            self._stream = stream
        else:
            self._stream = sys.stdout
        self._compact = bool(compact)
        self._sort_dicts = sort_dicts
        self._underscore_numbers = underscore_numbers

    def pprint(self, object):
        self._stream.write(self.pformat(object) + "\n")

    def pformat(self, object):
        parts = []
        self._format(object, parts, 0, 0, {}, 0)
        return ''.join(parts)

    def isrecursive(self, object):
        return self.format(object, {}, 0, 0)[2]

    def isreadable(self, object):
        s, readable, recursive = self.format(object, {}, 0, 0)
        return readable and not recursive

    def format(self, object, context, maxlevels, level):
        return self._safe_repr(object, context, maxlevels, level)

    def _format(self, object, stream, indent, allowance, context, level):
        objid = id(object)
        if objid in context:
            stream.append(_recursion(object))
            self._recursive = True
            self._readable = False
            return
        rep = self._repr(object, context, level)
        max_width = self._width - indent - allowance
        if len(rep) > max_width:
            k = _kind(object)
            if k is not None:
                context[objid] = 1
                if k == 'dict':
                    self._pprint_dict(object, stream, indent, allowance, context, level + 1)
                elif k == 'list':
                    stream.append('[')
                    self._format_items(object, stream, indent, allowance + 1, context, level + 1)
                    stream.append(']')
                elif k == 'tuple':
                    self._pprint_tuple(object, stream, indent, allowance, context, level + 1)
                elif k == 'set':
                    self._pprint_set(object, stream, indent, allowance, context, level + 1)
                elif k == 'frozenset':
                    self._pprint_set(object, stream, indent, allowance, context, level + 1)
                else:
                    self._pprint_str(object, stream, indent, allowance, context, level + 1)
                del context[objid]
                return
        stream.append(rep)

    def _pprint_dict(self, object, stream, indent, allowance, context, level):
        stream.append('{')
        if self._indent_per_level > 1:
            stream.append((self._indent_per_level - 1) * ' ')
        length = len(object)
        if length:
            if self._sort_dicts:
                items = _sorted_items(list(object.items()))
            else:
                items = list(object.items())
            self._format_dict_items(items, stream, indent, allowance + 1, context, level)
        stream.append('}')

    def _pprint_str(self, object, stream, indent, allowance, context, level):
        write = stream.append
        if not len(object):
            write(repr(object))
            return
        if level == 1:
            indent += 1
            allowance += 1
        chunks = []
        lines = _splitkeep(object)
        max_width1 = max_width = self._width - indent
        for i in range(len(lines)):
            rep = repr(lines[i])
            if i == len(lines) - 1:
                max_width1 -= allowance
            if len(rep) <= max_width1:
                chunks.append(rep)
            else:
                parts = _split_ws(lines[i])
                max_width2 = max_width
                current = ''
                for j in range(len(parts)):
                    part = parts[j]
                    candidate = current + part
                    if j == len(parts) - 1 and i == len(lines) - 1:
                        max_width2 -= allowance
                    if len(repr(candidate)) > max_width2:
                        if current:
                            chunks.append(repr(current))
                        current = part
                    else:
                        current = candidate
                if current:
                    chunks.append(repr(current))
        if len(chunks) == 1:
            write(rep)
            return
        if level == 1:
            write('(')
        for i in range(len(chunks)):
            if i > 0:
                write('\n' + ' ' * indent)
            write(chunks[i])
        if level == 1:
            write(')')

    def _pprint_tuple(self, object, stream, indent, allowance, context, level):
        stream.append('(')
        endchar = ',)' if len(object) == 1 else ')'
        self._format_items(object, stream, indent, allowance + len(endchar), context, level)
        stream.append(endchar)

    def _pprint_set(self, object, stream, indent, allowance, context, level):
        if not len(object):
            stream.append(repr(object))
            return
        typ = type(object)
        if typ is set:
            stream.append('{')
            endchar = '}'
        else:
            clsname = typ.__name__
            stream.append(clsname + '({')
            endchar = '})'
            indent += len(clsname) + 1
        object = _sorted_vals(list(object))
        self._format_items(object, stream, indent, allowance + len(endchar), context, level)
        stream.append(endchar)

    def _format_dict_items(self, items, stream, indent, allowance, context, level):
        write = stream.append
        indent += self._indent_per_level
        delimnl = ',\n' + ' ' * indent
        last_index = len(items) - 1
        for i in range(len(items)):
            key, ent = items[i]
            last = i == last_index
            rep = self._repr(key, context, level)
            write(rep)
            write(': ')
            self._format(ent, stream, indent + len(rep) + 2,
                         allowance if last else 1, context, level)
            if not last:
                write(delimnl)

    def _format_items(self, items, stream, indent, allowance, context, level):
        write = stream.append
        indent += self._indent_per_level
        if self._indent_per_level > 1:
            write((self._indent_per_level - 1) * ' ')
        items = list(items)
        delimnl = ',\n' + ' ' * indent
        delim = ''
        width = max_width = self._width - indent + 1
        n = len(items)
        for i in range(n):
            ent = items[i]
            last = i == n - 1
            if last:
                max_width -= allowance
                width -= allowance
            if self._compact:
                rep = self._repr(ent, context, level)
                w = len(rep) + 2
                if width < w:
                    width = max_width
                    if delim:
                        delim = delimnl
                if width >= w:
                    width -= w
                    write(delim)
                    delim = ', '
                    write(rep)
                    continue
            write(delim)
            delim = delimnl
            self._format(ent, stream, indent, allowance if last else 1, context, level)

    def _repr(self, object, context, level):
        repr, readable, recursive = self.format(object, context, self._depth, level)
        if not readable:
            self._readable = False
        if recursive:
            self._recursive = True
        return repr

    def _safe_repr(self, object, context, maxlevels, level):
        k = _kind(object)
        if k is None:
            if type(object) is int or type(object) is float or object is None or type(object) is bool:
                pass
            r = repr(object)
            return r, (r[:1] != '<'), False
        if k == 'str':
            return repr(object), True, False
        if k == 'dict':
            if not object:
                return '{}', True, False
            objid = id(object)
            if maxlevels and level >= maxlevels:
                return '{...}', False, objid in context
            if objid in context:
                return _recursion(object), False, True
            context[objid] = 1
            readable = True
            recursive = False
            components = []
            level += 1
            if self._sort_dicts:
                items = _sorted_items(list(object.items()))
            else:
                items = list(object.items())
            for kk, v in items:
                krepr, kreadable, krecur = self.format(kk, context, maxlevels, level)
                vrepr, vreadable, vrecur = self.format(v, context, maxlevels, level)
                components.append(krepr + ': ' + vrepr)
                readable = readable and kreadable and vreadable
                if krecur or vrecur:
                    recursive = True
            del context[objid]
            return '{' + ', '.join(components) + '}', readable, recursive
        if k == 'list' or k == 'tuple':
            if k == 'list':
                if not object:
                    return '[]', True, False
                fmt = '[%s]'
            else:
                if len(object) == 1:
                    fmt = '(%s,)'
                else:
                    if not object:
                        return '()', True, False
                    fmt = '(%s)'
            objid = id(object)
            if maxlevels and level >= maxlevels:
                return fmt % '...', False, objid in context
            if objid in context:
                return _recursion(object), False, True
            context[objid] = 1
            readable = True
            recursive = False
            components = []
            level += 1
            for o in object:
                orepr, oreadable, orecur = self.format(o, context, maxlevels, level)
                components.append(orepr)
                if not oreadable:
                    readable = False
                if orecur:
                    recursive = True
            del context[objid]
            return fmt % ', '.join(components), readable, recursive
        # set / frozenset: repr is sorted-insensitive in cpy; format ourselves
        if not object:
            return repr(object), True, False
        vals = _sorted_vals(list(object))
        comps = [self.format(v, context, maxlevels, level + 1)[0] for v in vals]
        if k == 'set':
            return '{' + ', '.join(comps) + '}', True, False
        return 'frozenset({' + ', '.join(comps) + '})', True, False

def _recursion(object):
    return "<Recursion on %s with id=%s>" % (type(object).__name__, id(object))

def _split_ws(s):
    # re.findall(r'\S*\s*', s) minus empty match
    out = []
    n = len(s)
    i = 0
    while i < n:
        j = i
        while j < n and not s[j].isspace():
            j += 1
        while j < n and s[j].isspace():
            j += 1
        out.append(s[i:j])
        i = j
    return out

def _splitkeep(text):
    out = []
    cur = []
    i = 0
    n = len(text)
    while i < n:
        c = text[i]
        cur.append(c)
        if c == '\r' and i + 1 < n and text[i + 1] == '\n':
            cur.append('\n')
            i += 1
            c = '\n'
        if c in '\n\r\x0b\x0c\x1c\x1d\x1e\x85  ':
            out.append(''.join(cur))
            cur = []
        i += 1
    if cur:
        out.append(''.join(cur))
    return out
