# lib/csv.cpy - pure-cpy csv (reader, writer, DictReader, DictWriter, dialects)

QUOTE_MINIMAL = 0
QUOTE_ALL = 1
QUOTE_NONNUMERIC = 2
QUOTE_NONE = 3
QUOTE_STRINGS = 4
QUOTE_NOTNULL = 5
__version__ = "1.0"


class Error(Exception):
    pass


_field_limit = 131072


def field_size_limit(new_limit=None):
    global _field_limit
    old = _field_limit
    if new_limit is not None:
        _field_limit = new_limit
    return old


class Dialect:
    _name = ""
    _valid = False
    delimiter = None
    quotechar = None
    escapechar = None
    doublequote = None
    skipinitialspace = None
    lineterminator = None
    quoting = None
    strict = False

    def __init__(self):
        if self.__class__ != Dialect:
            self._valid = True
        self._validate()

    def _validate(self):
        if not isinstance(self.delimiter, str) or len(self.delimiter) != 1:
            raise Error('"delimiter" must be a 1-character string' if isinstance(self.delimiter, str) else '"delimiter" must be a unicode character, not %s' % type(self.delimiter).__name__)
        if self.quotechar is not None and (not isinstance(self.quotechar, str) or len(self.quotechar) != 1):
            raise Error('"quotechar" must be a 1-character string')
        if self.quotechar is None and self.quoting != QUOTE_NONE:
            raise Error("quotechar must be set if quoting enabled")
        if self.lineterminator is None:
            raise Error("lineterminator must be set")
        if self.doublequote is None:
            raise Error('"doublequote" must be a bool')


class excel(Dialect):
    delimiter = ","
    quotechar = '"'
    doublequote = True
    skipinitialspace = False
    lineterminator = "\r\n"
    quoting = QUOTE_MINIMAL


class excel_tab(excel):
    delimiter = "\t"


class unix_dialect(Dialect):
    delimiter = ","
    quotechar = '"'
    doublequote = True
    skipinitialspace = False
    lineterminator = "\n"
    quoting = QUOTE_ALL


_dialects = {"excel": excel, "excel-tab": excel_tab, "unix": unix_dialect}


def register_dialect(name, dialect=None, **kwargs):
    if not isinstance(name, str):
        raise TypeError("dialect name must be a string")
    _dialects[name] = _make_dialect(dialect, kwargs)


def unregister_dialect(name):
    if name not in _dialects:
        raise Error("unknown dialect")
    del _dialects[name]


def get_dialect(name):
    if name not in _dialects:
        raise Error("unknown dialect")
    return _make_dialect(_dialects[name], {})


def list_dialects():
    return list(_dialects.keys())


class _D:
    pass


_ATTRS = ["delimiter", "doublequote", "escapechar", "lineterminator", "quotechar", "quoting", "skipinitialspace", "strict"]


def _make_dialect(dialect, kw):
    d = _D()
    base = None
    if dialect is not None:
        if isinstance(dialect, str):
            if dialect not in _dialects:
                raise Error("unknown dialect")
            base = _dialects[dialect]
        else:
            base = dialect
    defaults = {"delimiter": ",", "doublequote": True, "escapechar": None, "lineterminator": "\r\n", "quotechar": '"', "quoting": QUOTE_MINIMAL, "skipinitialspace": False, "strict": False}
    for a in _ATTRS:
        if a in kw:
            v = kw[a]
        elif base is not None and hasattr(base, a):
            v = getattr(base, a)
        else:
            v = defaults[a]
        setattr(d, a, v)
    for a in kw:
        if a not in _ATTRS:
            raise TypeError("'%s' is an invalid keyword argument for this function" % a)
    if not isinstance(d.delimiter, str):
        raise TypeError('"delimiter" must be a unicode character, not %s' % type(d.delimiter).__name__)
    if len(d.delimiter) != 1:
        raise TypeError('"delimiter" must be a unicode character, not str' if False else '"delimiter" must be a 1-character string')
    if d.quotechar is not None and not isinstance(d.quotechar, str):
        raise TypeError('"quotechar" must be a unicode character or None, not %s' % type(d.quotechar).__name__)
    if d.quotechar is not None and len(d.quotechar) != 1:
        raise TypeError('"quotechar" must be a 1-character string')
    if d.escapechar is not None and (not isinstance(d.escapechar, str) or len(d.escapechar) != 1):
        raise TypeError('"escapechar" must be a 1-character string')
    if d.quotechar is None and d.quoting != QUOTE_NONE and "quoting" in kw:
        raise TypeError("quotechar must be set if quoting enabled")
    if d.quotechar is None and d.quoting != QUOTE_NONE:
        raise TypeError("quotechar must be set if quoting enabled")
    if not isinstance(d.lineterminator, str):
        raise TypeError('"lineterminator" must be a string, not %s' % type(d.lineterminator).__name__)
    return d


_EOL = None
(START_RECORD, START_FIELD, ESCAPED_CHAR, IN_FIELD, IN_QUOTED_FIELD, ESCAPE_IN_QUOTED_FIELD, QUOTE_IN_QUOTED_FIELD, EAT_CRNL, AFTER_ESCAPED_CRNL) = range(9)


class _Reader:
    def __init__(self, iterable, dialect="excel", **fmtparams):
        self._it = iter(iterable)
        self.dialect = _make_dialect(dialect, fmtparams)
        self.line_num = 0
        self._fields = []
        self._buf = []
        self._state = START_RECORD
        self._numeric = False

    def __iter__(self):
        return self

    def _save(self):
        f = "".join(self._buf)
        self._buf = []
        if self._numeric:
            self._numeric = False
            f = float(f)
        elif self.dialect.quoting == QUOTE_NOTNULL and False:
            pass
        self._fields.append(f)

    def _add(self, c):
        if len(self._buf) >= _field_limit:
            raise Error("field larger than field limit (%d)" % _field_limit)
        self._buf.append(c)

    def _process(self, c):
        d = self.dialect
        st = self._state
        nl = c == "\n" or c == "\r"
        if st == START_RECORD:
            if c is _EOL:
                return
            if nl:
                self._state = EAT_CRNL
                return
            st = START_FIELD
            self._state = st
        if st == START_FIELD:
            if nl or c is _EOL:
                self._save()
                self._state = START_RECORD if c is _EOL else EAT_CRNL
            elif c == d.quotechar and d.quoting != QUOTE_NONE:
                self._state = IN_QUOTED_FIELD
            elif c == d.escapechar:
                self._state = ESCAPED_CHAR
            elif c == " " and d.skipinitialspace:
                pass
            elif c == d.delimiter:
                self._save()
            else:
                if d.quoting == QUOTE_NONNUMERIC:
                    self._numeric = True
                self._add(c)
                self._state = IN_FIELD
        elif st == ESCAPED_CHAR:
            if nl:
                self._add(c)
                self._state = AFTER_ESCAPED_CRNL
                return
            if c is _EOL:
                c = "\n"
            self._add(c)
            self._state = IN_FIELD
        elif st == AFTER_ESCAPED_CRNL:
            if c is _EOL:
                return
            self._state = IN_FIELD
            self._process(c)
        elif st == IN_FIELD:
            if nl or c is _EOL:
                self._save()
                self._state = START_RECORD if c is _EOL else EAT_CRNL
            elif c == d.escapechar:
                self._state = ESCAPED_CHAR
            elif c == d.delimiter:
                self._save()
                self._state = START_FIELD
            else:
                self._add(c)
        elif st == IN_QUOTED_FIELD:
            if c is _EOL:
                pass
            elif c == d.escapechar:
                self._state = ESCAPE_IN_QUOTED_FIELD
            elif c == d.quotechar and d.quoting != QUOTE_NONE:
                self._state = QUOTE_IN_QUOTED_FIELD if d.doublequote else IN_FIELD
            else:
                self._add(c)
        elif st == ESCAPE_IN_QUOTED_FIELD:
            if c is _EOL:
                c = "\n"
            self._add(c)
            self._state = IN_QUOTED_FIELD
        elif st == QUOTE_IN_QUOTED_FIELD:
            if d.quoting != QUOTE_NONE and c == d.quotechar:
                self._add(c)
                self._state = IN_QUOTED_FIELD
            elif c == d.delimiter:
                self._save()
                self._state = START_FIELD
            elif nl or c is _EOL:
                self._save()
                self._state = START_RECORD if c is _EOL else EAT_CRNL
            elif not d.strict:
                self._add(c)
                self._state = IN_FIELD
            else:
                raise Error("'%s' expected after '%s'" % (d.delimiter, d.quotechar))
        elif st == EAT_CRNL:
            if nl:
                pass
            elif c is _EOL:
                self._state = START_RECORD
            else:
                raise Error("new-line character seen in unquoted field - do you need to open the file with newline=''?")

    def __next__(self):
        self._fields = []
        self._buf = []
        self._state = START_RECORD
        self._numeric = False
        while True:
            try:
                line = next(self._it)
            except StopIteration:
                if len(self._buf) != 0 or self._state == IN_QUOTED_FIELD:
                    if self.dialect.strict:
                        raise Error("unexpected end of data")
                    self._save()
                    break
                raise
            if not isinstance(line, str):
                raise Error("iterator should return strings, not %s (the file should be opened in text mode)" % type(line).__name__)
            self.line_num += 1
            for ch in line:
                if ch == "\0":
                    raise Error("line contains NUL")
                self._process(ch)
            self._process(_EOL)
            if self._state == START_RECORD:
                break
        r = self._fields
        self._fields = []
        return r


def reader(csvfile, dialect="excel", **fmtparams):
    return _Reader(csvfile, dialect, **fmtparams)


def _isnum(x):
    return isinstance(x, (int, float))


class _Writer:
    def __init__(self, fileobj, dialect="excel", **fmtparams):
        if not hasattr(fileobj, "write"):
            raise TypeError("argument 1 must have a \"write\" method")
        self._write = fileobj.write
        self.dialect = _make_dialect(dialect, fmtparams)

    def _join(self, fields):
        d = self.dialect
        out = []
        n = 0
        rec_len = 0
        for field in fields:
            n += 1
            if d.quoting == QUOTE_NONNUMERIC:
                quoted = not _isnum(field)
            elif d.quoting == QUOTE_ALL:
                quoted = True
            elif d.quoting == QUOTE_STRINGS:
                quoted = isinstance(field, str)
            elif d.quoting == QUOTE_NOTNULL:
                quoted = field is not None
            else:
                quoted = False
            if isinstance(field, str):
                s = field
            elif field is None:
                s = ""
            else:
                s = str(field) if not isinstance(field, float) else repr(field)
            buf = []
            for c in s:
                want_escape = False
                if c == d.delimiter or (d.escapechar is not None and c == d.escapechar) or c == d.quotechar or c in d.lineterminator or c == "\n" or c == "\r":
                    if d.quoting == QUOTE_NONE:
                        want_escape = True
                    else:
                        if c == d.quotechar:
                            if d.doublequote:
                                buf.append(d.quotechar)
                            else:
                                want_escape = True
                        elif d.escapechar is not None and c == d.escapechar:
                            want_escape = True
                        if not want_escape:
                            quoted = True
                    if want_escape:
                        if d.escapechar is None:
                            raise Error("need to escape, but no escapechar set")
                        buf.append(d.escapechar)
                buf.append(c)
            s2 = "".join(buf)
            if s2 == "" and n == 1:
                pass
            if quoted:
                s2 = d.quotechar + s2 + d.quotechar
            out.append(s2)
            rec_len += len(s2)
        if n > 0 and rec_len == 0 and n == 1:
            if d.quoting == QUOTE_NONE:
                raise Error("single empty field record must be quoted")
            out = [d.quotechar + d.quotechar]
        return d.delimiter.join(out) + d.lineterminator

    def writerow(self, row):
        try:
            it = iter(row)
        except TypeError:
            raise Error("iterable expected, not %s" % type(row).__name__)
        return self._write(self._join(it))

    def writerows(self, rows):
        for row in rows:
            self.writerow(row)


def writer(csvfile, dialect="excel", **fmtparams):
    return _Writer(csvfile, dialect, **fmtparams)


class DictReader:
    def __init__(self, f, fieldnames=None, restkey=None, restval=None, dialect="excel", *args, **kwds):
        if fieldnames is not None and iter(fieldnames) is fieldnames:
            fieldnames = list(fieldnames)
        self._fieldnames = fieldnames
        self.restkey = restkey
        self.restval = restval
        self.reader = reader(f, dialect, *args, **kwds)
        self.dialect = dialect
        self.line_num = 0

    def __iter__(self):
        return self

    @property
    def fieldnames(self):
        if self._fieldnames is None:
            try:
                self._fieldnames = next(self.reader)
            except StopIteration:
                pass
        self.line_num = self.reader.line_num
        return self._fieldnames

    @fieldnames.setter
    def fieldnames(self, value):
        self._fieldnames = value

    def __next__(self):
        if self.line_num == 0:
            self.fieldnames
        row = next(self.reader)
        self.line_num = self.reader.line_num
        while row == []:
            row = next(self.reader)
        d = {}
        fn = self.fieldnames
        lf = len(fn)
        lr = len(row)
        for i in range(min(lf, lr)):
            d[fn[i]] = row[i]
        if lf < lr:
            d[self.restkey] = row[lf:]
        elif lf > lr:
            for key in fn[lr:]:
                d[key] = self.restval
        return d


class DictWriter:
    def __init__(self, f, fieldnames, restval="", extrasaction="raise", dialect="excel", *args, **kwds):
        if fieldnames is not None and iter(fieldnames) is fieldnames:
            fieldnames = list(fieldnames)
        self.fieldnames = fieldnames
        self.restval = restval
        if extrasaction.lower() not in ("raise", "ignore"):
            raise ValueError("extrasaction (%s) must be 'raise' or 'ignore'" % extrasaction)
        self.extrasaction = extrasaction
        self.writer = writer(f, dialect, *args, **kwds)

    def writeheader(self):
        header = dict(zip(self.fieldnames, self.fieldnames))
        return self.writerow(header)

    def _dict_to_list(self, rowdict):
        if self.extrasaction == "raise":
            wrong_fields = [k for k in rowdict.keys() if k not in self.fieldnames]
            if wrong_fields:
                raise ValueError("dict contains fields not in fieldnames: " + ", ".join([repr(x) for x in wrong_fields]))
        return [rowdict.get(key, self.restval) for key in self.fieldnames]

    def writerow(self, rowdict):
        return self.writer.writerow(self._dict_to_list(rowdict))

    def writerows(self, rowdicts):
        for rd in rowdicts:
            self.writerow(rd)


class Sniffer:
    def __init__(self):
        self.preferred = [",", "\t", ";", " ", ":"]

    def sniff(self, sample, delimiters=None):
        lines = [l for l in sample.split("\n") if l.strip()]
        best = None
        bestn = 0
        cands = delimiters if delimiters is not None else ",\t;: |"
        for c in cands:
            counts = [l.count(c) for l in lines]
            if counts and counts[0] > 0 and all([k == counts[0] for k in counts]) and counts[0] > bestn:
                best = c
                bestn = counts[0]
        if best is None:
            raise Error("Could not determine delimiter")
        quote = '"'
        for l in lines:
            if "'" in l and '"' not in l:
                quote = "'"
                break

        class dialect(Dialect):
            _name = "sniffed"
            delimiter = best
            quotechar = quote
            doublequote = True
            skipinitialspace = False
            lineterminator = "\r\n"
            quoting = QUOTE_MINIMAL
        return dialect

    def has_header(self, sample):
        rdr = reader(sample.split("\n"), self.sniff(sample))
        header = next(rdr)
        cols = len(header)
        types = {}
        for i in range(cols):
            types[i] = None
        checked = 0
        for row in rdr:
            if checked > 20:
                break
            checked += 1
            if len(row) != cols:
                continue
            for col in list(types.keys()):
                thisType = None
                try:
                    float(row[col])
                    thisType = float
                except ValueError:
                    thisType = len(row[col])
                if thisType != types[col]:
                    if types[col] is None:
                        types[col] = thisType
                    else:
                        del types[col]
        hasHeader = 0
        for col, colType in types.items():
            if isinstance(colType, int):
                if len(header[col]) != colType:
                    hasHeader += 1
                else:
                    hasHeader -= 1
            else:
                try:
                    colType(header[col])
                except (ValueError, TypeError):
                    hasHeader += 1
                else:
                    hasHeader -= 1
        return hasHeader > 0
