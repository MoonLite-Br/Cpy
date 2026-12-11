# textwrap - pure cpy port (no regex)
_whitespace = '\t\n\x0b\x0c\r '

def _isws(c):
    return c in _whitespace

def _split_word(w, break_on_hyphens):
    # split a non-space word into chunks after hyphens that sit between letters
    if not break_on_hyphens or '-' not in w:
        return [w]
    out = []
    start = 0
    n = len(w)
    i = 0
    while i < n:
        if w[i] == '-' and i > 0 and i + 1 < n:
            # need letters before (>=2 letters run) and a letter after
            j = i
            k = i
            while k > start and w[k - 1].isalpha():
                k -= 1
            if i - k >= 2 and w[i + 1].isalpha():
                out.append(w[start:i + 1])
                start = i + 1
        i += 1
    if start < n:
        out.append(w[start:])
    return out


class TextWrapper:
    unicode_whitespace_trans = {}
    sentence_end_re = None

    def __init__(self, width=70, initial_indent='', subsequent_indent='',
                 expand_tabs=True, replace_whitespace=True,
                 fix_sentence_endings=False, break_long_words=True,
                 drop_whitespace=True, break_on_hyphens=True, tabsize=8,
                 max_lines=None, placeholder=' [...]'):
        self.width = width
        self.initial_indent = initial_indent
        self.subsequent_indent = subsequent_indent
        self.expand_tabs = expand_tabs
        self.replace_whitespace = replace_whitespace
        self.fix_sentence_endings = fix_sentence_endings
        self.break_long_words = break_long_words
        self.drop_whitespace = drop_whitespace
        self.break_on_hyphens = break_on_hyphens
        self.tabsize = tabsize
        self.max_lines = max_lines
        self.placeholder = placeholder

    def _munge_whitespace(self, text):
        if self.expand_tabs:
            text = text.expandtabs(self.tabsize)
        if self.replace_whitespace:
            out = []
            for c in text:
                if c in _whitespace:
                    out.append(' ')
                else:
                    out.append(c)
            text = ''.join(out)
        return text

    def _split(self, text):
        chunks = []
        n = len(text)
        i = 0
        while i < n:
            j = i
            if _isws(text[i]):
                while j < n and _isws(text[j]):
                    j += 1
                chunks.append(text[i:j])
            else:
                while j < n and not _isws(text[j]):
                    j += 1
                for p in _split_word(text[i:j], self.break_on_hyphens):
                    chunks.append(p)
            i = j
        return chunks

    def _fix_sentence_endings(self, chunks):
        i = 0
        patsearch = self._is_sentence_end
        while i < len(chunks) - 1:
            if chunks[i + 1] == ' ' and patsearch(chunks[i]):
                chunks[i + 1] = '  '
                i += 2
            else:
                i += 1

    def _is_sentence_end(self, c):
        # [a-z][\.\!\?][\"\']?\Z
        if len(c) < 2:
            return False
        if c[-1] in '"\'':
            c = c[:-1]
            if len(c) < 2:
                return False
        return c[-1] in '.!?' and 'a' <= c[-2] <= 'z'

    def _handle_long_word(self, reversed_chunks, cur_line, cur_len, width):
        if width < 1:
            space_left = 1
        else:
            space_left = width - cur_len
        if self.break_long_words:
            end = space_left
            chunk = reversed_chunks[-1]
            if self.break_on_hyphens and len(chunk) > space_left:
                hyphen = chunk.rfind('-', 0, space_left)
                if hyphen > 0:
                    k = hyphen
                    ok = False
                    while k > 0:
                        if chunk[k - 1] != '-':
                            ok = True
                            break
                        k -= 1
                    if ok:
                        end = hyphen + 1
            if end > 0:
                cur_line.append(chunk[:end])
            reversed_chunks[-1] = chunk[end:]
        elif not cur_line:
            cur_line.append(reversed_chunks.pop())

    def _wrap_chunks(self, chunks):
        lines = []
        if self.width <= 0:
            raise ValueError("invalid width %r (must be > 0)" % self.width)
        if self.max_lines is not None:
            if self.max_lines > 1:
                indent = self.subsequent_indent
            else:
                indent = self.initial_indent
            if len(indent) + len(self.placeholder.lstrip()) > self.width:
                raise ValueError("placeholder too large for max width")
        chunks.reverse()
        while chunks:
            cur_line = []
            cur_len = 0
            if lines:
                indent = self.subsequent_indent
            else:
                indent = self.initial_indent
            width = self.width - len(indent)
            if self.drop_whitespace and chunks[-1].strip() == '' and lines:
                del chunks[-1]
            while chunks:
                l = len(chunks[-1])
                if cur_len + l <= width:
                    cur_line.append(chunks.pop())
                    cur_len += l
                else:
                    break
            if chunks and len(chunks[-1]) > width:
                self._handle_long_word(chunks, cur_line, cur_len, width)
                cur_len = 0
                for c in cur_line:
                    cur_len += len(c)
            if self.drop_whitespace and cur_line and cur_line[-1].strip() == '':
                cur_len -= len(cur_line[-1])
                del cur_line[-1]
            if cur_line:
                if (self.max_lines is None or
                    len(lines) + 1 < self.max_lines or
                    (not chunks or
                     self.drop_whitespace and
                     len(chunks) == 1 and
                     not chunks[0].strip()) and cur_len <= width):
                    lines.append(indent + ''.join(cur_line))
                else:
                    while cur_line:
                        if (cur_line[-1].strip() and
                            cur_len + len(self.placeholder) <= width):
                            cur_line.append(self.placeholder)
                            lines.append(indent + ''.join(cur_line))
                            break
                        cur_len -= len(cur_line[-1])
                        del cur_line[-1]
                    else:
                        if lines:
                            prev_line = lines[-1].rstrip()
                            if (len(prev_line) + len(self.placeholder) <=
                                    self.width):
                                lines[-1] = prev_line + self.placeholder
                                break
                        lines.append(indent + self.placeholder.lstrip())
                    break
        return lines

    def _split_chunks(self, text):
        text = self._munge_whitespace(text)
        return self._split(text)

    def wrap(self, text):
        chunks = self._split_chunks(text)
        if self.fix_sentence_endings:
            self._fix_sentence_endings(chunks)
        return self._wrap_chunks(chunks)

    def fill(self, text):
        return "\n".join(self.wrap(text))


def wrap(text, width=70, **kwargs):
    w = TextWrapper(width=width, **kwargs)
    return w.wrap(text)

def fill(text, width=70, **kwargs):
    w = TextWrapper(width=width, **kwargs)
    return w.fill(text)

def shorten(text, width, **kwargs):
    w = TextWrapper(width=width, max_lines=1, **kwargs)
    return w.fill(' '.join(text.strip().split()))

def dedent(text):
    lines = text.split('\n')
    out = []
    for l in lines:
        if l.strip() == '':
            out.append(l.lstrip(' \t') if l.strip(' \t') == '' else l)
        else:
            out.append(l)
    # whitespace-only lines are normalized to '' (keeping any trailing \r etc.)
    margin = None
    for l in out:
        if l.strip(' \t') == '':
            continue
        k = 0
        while k < len(l) and l[k] in ' \t':
            k += 1
        ind = l[:k]
        if margin is None:
            margin = ind
        elif ind.startswith(margin):
            pass
        elif margin.startswith(ind):
            margin = ind
        else:
            m = 0
            while m < len(margin) and m < len(ind) and margin[m] == ind[m]:
                m += 1
            margin = margin[:m]
    if margin:
        n = len(margin)
        res = []
        for l in out:
            if l.strip(' \t') == '':
                res.append(l)
            else:
                res.append(l[n:])
        out = res
    return '\n'.join(out)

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
        if c in '\n\r\x0b\x0c\x1c\x1d\x1e\x85\u2028\u2029':
            out.append(''.join(cur))
            cur = []
        i += 1
    if cur:
        out.append(''.join(cur))
    return out

def indent(text, prefix, predicate=None):
    if predicate is None:
        def predicate(line):
            return line.strip() != ''
    out = []
    for line in _splitkeep(text):
        if predicate(line):
            out.append(prefix + line)
        else:
            out.append(line)
    return ''.join(out)
