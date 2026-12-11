# fnmatch - pure cpy (no regex)
def _normcase(s):
    return s

def _parse_class(pat, i):
    # pat[i] is just after '['; return (set_items, negate, next_index) or None
    n = len(pat)
    j = i
    neg = False
    if j < n and pat[j] == '!':
        neg = True
        j += 1
    start = j
    if j < n and pat[j] == ']':
        j += 1
    while j < n and pat[j] != ']':
        j += 1
    if j >= n:
        return None
    body = pat[start:j]
    items = []
    k = 0
    while k < len(body):
        if k + 2 < len(body) and body[k + 1] == '-':
            items.append((body[k], body[k + 2]))
            k += 3
        else:
            items.append((body[k], body[k]))
            k += 1
    return (items, neg, j + 1)

def _compile(pat):
    toks = []
    i = 0
    n = len(pat)
    while i < n:
        c = pat[i]
        i += 1
        if c == '*':
            if not toks or toks[-1][0] != '*':
                toks.append(('*',))
        elif c == '?':
            toks.append(('?',))
        elif c == '[':
            r = _parse_class(pat, i)
            if r is None:
                toks.append(('c', '['))
            else:
                toks.append(('[', r[0], r[1]))
                i = r[2]
        else:
            toks.append(('c', c))
    return toks

def _match(toks, name):
    n = len(name)
    m = len(toks)
    ti = 0
    ni = 0
    star_t = -1
    star_n = 0
    while ni < n:
        ok = False
        if ti < m:
            t = toks[ti]
            k = t[0]
            if k == '*':
                star_t = ti
                star_n = ni
                ti += 1
                continue
            if k == '?':
                ok = True
            elif k == 'c':
                ok = name[ni] == t[1]
            else:
                ch = name[ni]
                hit = False
                for lo, hi in t[1]:
                    if lo <= ch <= hi:
                        hit = True
                        break
                ok = hit != t[2]
        if ok:
            ti += 1
            ni += 1
        elif star_t >= 0:
            star_n += 1
            ni = star_n
            ti = star_t + 1
        else:
            return False
    while ti < m and toks[ti][0] == '*':
        ti += 1
    return ti == m

def fnmatchcase(name, pat):
    return _match(_compile(pat), name)

def fnmatch(name, pat):
    return fnmatchcase(_normcase(name), _normcase(pat))

def filter(names, pat):
    toks = _compile(_normcase(pat))
    result = []
    for name in names:
        if _match(toks, _normcase(name)):
            result.append(name)
    return result

def translate(pat):
    out = []
    for t in _compile(pat):
        k = t[0]
        if k == '*':
            out.append('.*')
        elif k == '?':
            out.append('.')
        elif k == 'c':
            c = t[1]
            out.append('\\' + c if not c.isalnum() and c != '_' else c)
        else:
            s = ''
            for lo, hi in t[1]:
                s += (lo if lo == hi else lo + '-' + hi)
            out.append('[' + ('^' if t[2] else '') + s + ']')
    return '(?s:' + ''.join(out) + ')\\Z'
