# sqlite3 - DB-API 2.0 over the system libsqlite3, using ffi (no C glue).
# Termux: pkg install sqlite     Debian/Ubuntu: apt install libsqlite3-0
import ffi as _ffi
import struct as _struct

_lib = _ffi.load('sqlite3')

def _f(name, res, args):
    return _lib.func(name, res, args)

_open = _f('sqlite3_open_v2', 'i32', ['str', 'ptr', 'i32', 'ptr'])
_close = _f('sqlite3_close_v2', 'i32', ['ptr'])
_prepare = _f('sqlite3_prepare_v2', 'i32', ['ptr', 'ptr', 'i32', 'ptr', 'ptr'])
_step = _f('sqlite3_step', 'i32', ['ptr'])
_finalize = _f('sqlite3_finalize', 'i32', ['ptr'])
_reset = _f('sqlite3_reset', 'i32', ['ptr'])
_clear = _f('sqlite3_clear_bindings', 'i32', ['ptr'])
_ncol = _f('sqlite3_column_count', 'i32', ['ptr'])
_cname = _f('sqlite3_column_name', 'ptr', ['ptr', 'i32'])
_ctype = _f('sqlite3_column_type', 'i32', ['ptr', 'i32'])
_cint = _f('sqlite3_column_int64', 'i64', ['ptr', 'i32'])
_cdbl = _f('sqlite3_column_double', 'f64', ['ptr', 'i32'])
_ctext = _f('sqlite3_column_text', 'ptr', ['ptr', 'i32'])
_cblob = _f('sqlite3_column_blob', 'ptr', ['ptr', 'i32'])
_cbytes = _f('sqlite3_column_bytes', 'i32', ['ptr', 'i32'])
_bint = _f('sqlite3_bind_int64', 'i32', ['ptr', 'i32', 'i64'])
_bdbl = _f('sqlite3_bind_double', 'i32', ['ptr', 'i32', 'f64'])
_btext = _f('sqlite3_bind_text', 'i32', ['ptr', 'i32', 'ptr', 'i32', 'i64'])
_bblob = _f('sqlite3_bind_blob', 'i32', ['ptr', 'i32', 'ptr', 'i32', 'i64'])
_bnull = _f('sqlite3_bind_null', 'i32', ['ptr', 'i32'])
_bcount = _f('sqlite3_bind_parameter_count', 'i32', ['ptr'])
_bindex = _f('sqlite3_bind_parameter_index', 'i32', ['ptr', 'str'])
_errmsg = _f('sqlite3_errmsg', 'str', ['ptr'])
_errcode = _f('sqlite3_errcode', 'i32', ['ptr'])
_changes = _f('sqlite3_changes', 'i32', ['ptr'])
_total = _f('sqlite3_total_changes', 'i32', ['ptr'])
_lastrow = _f('sqlite3_last_insert_rowid', 'i64', ['ptr'])
_autocommit = _f('sqlite3_get_autocommit', 'i32', ['ptr'])
_stmt_ro = _f('sqlite3_stmt_readonly', 'i32', ['ptr'])
_version = _f('sqlite3_libversion', 'str', [])

sqlite_version = _version()
version = '2.6.0'
paramstyle = 'qmark'
apilevel = '2.0'
threadsafety = 1

SQLITE_OK = 0
SQLITE_ROW = 100
SQLITE_DONE = 101
_TRANSIENT = -1

class Warning(Exception):
    pass

class Error(Exception):
    pass

class InterfaceError(Error):
    pass

class DatabaseError(Error):
    pass

class DataError(DatabaseError):
    pass

class OperationalError(DatabaseError):
    pass

class IntegrityError(DatabaseError):
    pass

class InternalError(DatabaseError):
    pass

class ProgrammingError(DatabaseError):
    pass

class NotSupportedError(DatabaseError):
    pass

def _raise(db, code=None):
    c = _errcode(db) if code is None else code
    msg = _errmsg(db)
    base = c & 0xFF
    if base == 19:
        raise IntegrityError(msg)
    if base in (1, 5, 6, 8, 10, 13, 14):
        raise OperationalError(msg)
    if base == 21:
        raise ProgrammingError(msg)
    if base == 20:
        raise DataError(msg)
    raise DatabaseError(msg)

def _ptr_out(buf):
    return buf.unpack('<Q')[0]

class Row:
    def __init__(self, cursor, values):
        self._names = [d[0] for d in cursor.description]
        self._vals = tuple(values)

    def keys(self):
        return list(self._names)

    def __getitem__(self, k):
        if isinstance(k, str):
            lk = k.lower()
            for i, n in enumerate(self._names):
                if n.lower() == lk:
                    return self._vals[i]
            raise IndexError('No item with that key')
        return self._vals[k]

    def __len__(self):
        return len(self._vals)

    def __iter__(self):
        return iter(self._vals)

    def __eq__(self, o):
        return isinstance(o, Row) and self._vals == o._vals and self._names == o._names

    def __repr__(self):
        return 'Row(%r)' % (self._vals,)

class _Stmt:
    """A prepared statement living in native memory."""
    def __init__(self, conn, sql_buf, offset):
        self.conn = conn
        self.h = 0
        out = _ffi.Buffer(16)
        try:
            rc = _prepare(conn._db, sql_buf.addr + offset, -1, out.addr, out.addr + 8)
            if rc != SQLITE_OK:
                _raise(conn._db, rc)
            self.h = out.unpack('<Q')[0]
            tail = out.unpack('<Q', 8)[0]
        finally:
            out.free()
        self.next_offset = tail - sql_buf.addr

    def close(self):
        if self.h:
            _finalize(self.h)
            self.h = 0

def _bind(stmt, params):
    h = stmt.h
    n = _bcount(h)
    if isinstance(params, dict):
        items = []
        for k, v in params.items():
            idx = _bindex(h, ':' + k) or _bindex(h, '@' + k) or _bindex(h, '$' + k)
            if idx:
                items.append((idx, v))
    else:
        params = list(params)
        if len(params) != n:
            raise ProgrammingError("Incorrect number of bindings supplied. The current statement uses %d, and there are %d supplied." % (n, len(params)))
        items = [(i + 1, v) for i, v in enumerate(params)]
    keep = []
    for idx, v in items:
        if v is None:
            rc = _bnull(h, idx)
        elif isinstance(v, bool):
            rc = _bint(h, idx, 1 if v else 0)
        elif isinstance(v, int):
            if v > 9223372036854775807 or v < -9223372036854775808:
                raise OverflowError('Python int too large to convert to SQLite INTEGER')
            rc = _bint(h, idx, v)
        elif isinstance(v, float):
            rc = _bdbl(h, idx, v)
        elif isinstance(v, str):
            b = _ffi.Buffer(v)
            keep.append(b)
            rc = _btext(h, idx, b.addr, b.size, _TRANSIENT)
        elif isinstance(v, (bytes, bytearray)):
            b = _ffi.Buffer(bytes(v))
            keep.append(b)
            rc = _bblob(h, idx, b.addr, b.size, _TRANSIENT)
        else:
            raise InterfaceError("Error binding parameter %d: type '%s' is not supported" % (idx - 1, type(v).__name__))
        if rc != SQLITE_OK:
            for b in keep:
                b.free()
            _raise(stmt.conn._db, rc)
    for b in keep:
        b.free()      # SQLITE_TRANSIENT: sqlite copied the data

def _txt(l1):
    r = _l1_to_str(l1)
    return r if r is not None else l1

def _col_text(h, i):
    p = _ctext(h, i)
    n = _cbytes(h, i)
    if n == 0:
        return ''
    return _txt(_ffi._ffi.cstring(p, n))

def _col_value(h, i):
    t = _ctype(h, i)
    if t == 1:
        return _cint(h, i)
    if t == 2:
        return _cdbl(h, i)
    if t == 3:
        return _col_text(h, i)
    if t == 4:
        n = _cbytes(h, i)
        return b'' if n == 0 else _mk_bytes(_ffi._ffi.peek(_cblob(h, i), n))
    return None

_DML = ('insert', 'update', 'delete', 'replace')

class Cursor:
    def __init__(self, conn):
        self.connection = conn
        self.arraysize = 1
        self.description = None
        self.rowcount = -1
        self.lastrowid = None
        self.row_factory = None
        self._stmt = None
        self._buf = None
        self._rows = None
        self._closed = False

    def _check(self):
        if self._closed or self.connection._db == 0:
            raise ProgrammingError('Cannot operate on a closed database.')

    def _finish(self):
        if self._stmt is not None:
            self._stmt.close()
            self._stmt = None
        if self._buf is not None:
            self._buf.free()
            self._buf = None

    def _begin_if_needed(self, sql):
        conn = self.connection
        if conn.isolation_level is None:
            return
        word = sql.lstrip().split(None, 1)[0].lower() if sql.strip() else ''
        if word in _DML and _autocommit(conn._db):
            conn._exec_simple('BEGIN ' + conn.isolation_level if conn.isolation_level else 'BEGIN')

    def execute(self, sql, params=()):
        self._check()
        self._finish()
        self._rows = None
        self.description = None
        if not isinstance(sql, str):
            raise ProgrammingError('SQL must be a string')
        self._begin_if_needed(sql)
        buf = _ffi.Buffer(sql)
        self._buf = buf
        st = _Stmt(self.connection, buf, 0)
        if not st.h:
            self._finish()
            self.rowcount = -1
            return self
        self._stmt = st
        try:
            _bind(st, params)
        except Exception:
            self._finish()
            raise
        self._run_first()
        return self

    def _run_first(self):
        h = self._stmt.h
        db = self.connection._db
        before = _total(db)
        rc = _step(h)
        if rc == SQLITE_ROW:
            self._pending = True
        elif rc == SQLITE_DONE:
            self._pending = False
        else:
            err = (rc, _errmsg(db))
            self._finish()
            _raise(db, rc)
        nc = _ncol(h)
        if nc > 0:
            self.description = tuple((_txt(_ffi._ffi.cstring(_cname(h, i))), None, None, None, None, None, None) for i in range(nc))
            self.rowcount = -1
        else:
            self.description = None
            self.rowcount = _total(db) - before
            self.lastrowid = _lastrow(db)
        if not self._pending:
            self._after_done()

    def _after_done(self):
        # finalize as soon as statement completes, keep no native state
        self._finish()

    def _fetch_row(self):
        if self._stmt is None or not self._pending:
            return None
        h = self._stmt.h
        vals = [_col_value(h, i) for i in range(_ncol(h))]
        rc = _step(h)
        if rc == SQLITE_ROW:
            self._pending = True
        elif rc == SQLITE_DONE:
            self._pending = False
            self._after_done()
        else:
            db = self.connection._db
            self._finish()
            _raise(db, rc)
        rf = self.row_factory or self.connection.row_factory
        if rf is not None:
            return rf(self, tuple(vals))
        return tuple(vals)

    def executemany(self, sql, seq):
        self._check()
        total = 0
        for params in seq:
            self.execute(sql, params)
            if self.rowcount > 0:
                total += self.rowcount
        self.rowcount = total
        return self

    def executescript(self, script):
        self._check()
        self._finish()
        conn = self.connection
        if not _autocommit(conn._db):
            conn._exec_simple('COMMIT')
        buf = _ffi.Buffer(script)
        off = 0
        try:
            while off < buf.size:
                st = _Stmt(conn, buf, off)
                off = st.next_offset
                if not st.h:
                    continue
                try:
                    while True:
                        rc = _step(st.h)
                        if rc == SQLITE_ROW:
                            continue
                        if rc == SQLITE_DONE:
                            break
                        _raise(conn._db, rc)
                finally:
                    st.close()
        finally:
            buf.free()
        return self

    def fetchone(self):
        self._check()
        return self._fetch_row()

    def fetchmany(self, size=None):
        n = self.arraysize if size is None else size
        out = []
        while len(out) < n:
            r = self._fetch_row()
            if r is None:
                break
            out.append(r)
        return out

    def fetchall(self):
        out = []
        while True:
            r = self._fetch_row()
            if r is None:
                break
            out.append(r)
        return out

    def __iter__(self):
        return self

    def __next__(self):
        r = self._fetch_row()
        if r is None:
            raise StopIteration
        return r

    def close(self):
        self._finish()
        self._closed = True

    def setinputsizes(self, sizes):
        pass

    def setoutputsize(self, size, column=None):
        pass

class Connection:
    Error = Error
    DatabaseError = DatabaseError
    OperationalError = OperationalError
    IntegrityError = IntegrityError
    ProgrammingError = ProgrammingError

    def __init__(self, database, timeout=5.0, isolation_level='', check_same_thread=True, uri=False, **kw):
        if hasattr(database, '__fspath__'):
            database = database.__fspath__()
        self.database = database
        self.isolation_level = isolation_level
        self.row_factory = None
        self.text_factory = str
        self._db = 0
        out = _ffi.Buffer(8)
        try:
            flags = 2 | 4 | (0x40 if uri else 0)       # READWRITE | CREATE | URI
            rc = _open(str(database), out.addr, flags, 0)
            h = out.unpack('<Q')[0]
        finally:
            out.free()
        if rc != SQLITE_OK:
            msg = _errmsg(h) if h else 'unable to open database file'
            if h:
                _close(h)
            raise OperationalError(msg)
        self._db = h
        _f('sqlite3_busy_timeout', 'i32', ['ptr', 'i32'])(h, int(timeout * 1000))

    def _check(self):
        if self._db == 0:
            raise ProgrammingError('Cannot operate on a closed database.')

    def _exec_simple(self, sql):
        c = Cursor(self)
        c.execute(sql)
        c.close()

    @property
    def in_transaction(self):
        self._check()
        return not _autocommit(self._db)

    @property
    def total_changes(self):
        return _total(self._db)

    def cursor(self, factory=None):
        self._check()
        return Cursor(self) if factory is None else factory(self)

    def execute(self, sql, params=()):
        return self.cursor().execute(sql, params)

    def executemany(self, sql, seq):
        return self.cursor().executemany(sql, seq)

    def executescript(self, script):
        return self.cursor().executescript(script)

    def commit(self):
        self._check()
        if not _autocommit(self._db):
            self._exec_simple('COMMIT')

    def rollback(self):
        self._check()
        if not _autocommit(self._db):
            self._exec_simple('ROLLBACK')

    def close(self):
        if self._db:
            if not _autocommit(self._db):
                try:
                    self._exec_simple('ROLLBACK')
                except Error:
                    pass
            _close(self._db)
            self._db = 0

    def __enter__(self):
        return self

    def __exit__(self, et, ev, tb):
        if et is None:
            self.commit()
        else:
            self.rollback()
        return False

def connect(database, timeout=5.0, isolation_level='', check_same_thread=True, factory=None, cached_statements=128, uri=False, **kw):
    cls = factory or Connection
    return cls(database, timeout, isolation_level, check_same_thread, uri)

def complete_statement(sql):
    return sql.rstrip().endswith(';')
