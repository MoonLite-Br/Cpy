# lib/datetime.cpy - pure-cpy datetime (date, time, datetime, timedelta, tzinfo, timezone)
import time as _time

MINYEAR = 1
MAXYEAR = 9999
_DIM = [-1, 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
_DBM = [0]
_s = 0
for _d in _DIM[1:]:
    _s += _d
    _DBM.append(_s)
_MONTHNAMES = [None, "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
_FULLMONTHS = [None, "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
_DAYNAMES = [None, "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
_FULLDAYS = [None, "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]


def _is_leap(y):
    return y % 4 == 0 and (y % 100 != 0 or y % 400 == 0)


def _days_before_year(y):
    y = y - 1
    return y * 365 + y // 4 - y // 100 + y // 400


def _days_in_month(y, m):
    if m == 2 and _is_leap(y):
        return 29
    return _DIM[m]


def _days_before_month(y, m):
    return _DBM[m - 1] + (1 if m > 2 and _is_leap(y) else 0)


def _ymd2ord(y, m, d):
    return _days_before_year(y) + _days_before_month(y, m) + d


def _ord2ymd(n):
    n -= 1
    n400 = n // 146097
    n = n % 146097
    year = n400 * 400 + 1
    n100 = n // 36524
    n = n % 36524
    n4 = n // 1461
    n = n % 1461
    n1 = n // 365
    n = n % 365
    year += n100 * 100 + n4 * 4 + n1
    if n1 == 4 or n100 == 4:
        return year - 1, 12, 31
    leap = n1 == 3 and (n4 != 24 or n100 == 3)
    month = (n + 50) >> 5
    pre = _DBM[month - 1] + (1 if month > 2 and leap else 0)
    if pre > n:
        month -= 1
        pre -= _DIM[month] + (1 if month == 2 and leap else 0)
    n -= pre
    return year, month, n + 1


def _check_date(y, m, d):
    if not isinstance(y, int) or not isinstance(m, int) or not isinstance(d, int):
        raise TypeError("'%s' object cannot be interpreted as an integer" % type(y if not isinstance(y, int) else (m if not isinstance(m, int) else d)).__name__)
    if not 1 <= y <= 9999:
        raise ValueError("year %d is out of range" % y)
    if not 1 <= m <= 12:
        raise ValueError("month must be in 1..12")
    if not 1 <= d <= _days_in_month(y, m):
        raise ValueError("day is out of range for month")


def _check_time(h, mi, s, us, fold=0):
    if not 0 <= h <= 23:
        raise ValueError("hour must be in 0..23")
    if not 0 <= mi <= 59:
        raise ValueError("minute must be in 0..59")
    if not 0 <= s <= 59:
        raise ValueError("second must be in 0..59")
    if not 0 <= us <= 999999:
        raise ValueError("microsecond must be in 0..999999")
    if fold not in (0, 1):
        raise ValueError("fold must be either 0 or 1")


def _divround(a, b):
    # round-half-even a / b
    q, r = divmod(a, b)
    r2 = r * 2
    if r2 > b or (r2 == b and q % 2 == 1):
        q += 1
    return q


def _cmp(a, b):
    return 0 if a == b else (1 if a > b else -1)


def _fmt_td_repr_parts(d, s, us):
    parts = []
    if d:
        parts.append("days=%d" % d)
    if s:
        parts.append("seconds=%d" % s)
    if us:
        parts.append("microseconds=%d" % us)
    if not parts:
        parts.append("0")
    return ", ".join(parts)


class timedelta:
    def __init__(self, days=0, seconds=0, microseconds=0, milliseconds=0, minutes=0, hours=0, weeks=0):
        d = 0
        s = 0
        us = 0
        days += weeks * 7
        seconds += minutes * 60 + hours * 3600
        microseconds += milliseconds * 1000
        # floats: split fractional parts
        if isinstance(days, float):
            dd = int(days // 1)
            frac = days - dd
            d += dd
            seconds += frac * 86400
        else:
            d += days
        if isinstance(seconds, float):
            ss = int(seconds // 1)
            frac = seconds - ss
            s += ss
            microseconds += frac * 1000000
        else:
            s += seconds
        if isinstance(microseconds, float):
            us += int(_divround(int(round(microseconds * 1000)), 1000)) if False else int(round(microseconds))
        else:
            us += microseconds
        carry, us = divmod(us, 1000000)
        s += carry
        carry, s = divmod(s, 86400)
        d += carry
        if abs(d) > 999999999:
            raise OverflowError("days=%d; must have magnitude <= 999999999" % d)
        self._days = d
        self._seconds = s
        self._microseconds = us

    @property
    def days(self):
        return self._days

    @property
    def seconds(self):
        return self._seconds

    @property
    def microseconds(self):
        return self._microseconds

    def __repr__(self):
        return "datetime.timedelta(" + _fmt_td_repr_parts(self._days, self._seconds, self._microseconds) + ")"

    def __str__(self):
        mm, ss = divmod(self._seconds, 60)
        hh, mm = divmod(mm, 60)
        s = "%d:%02d:%02d" % (hh, mm, ss)
        if self._days:
            s = ("%d day%s, " % (self._days, "" if abs(self._days) == 1 else "s")) + s
        if self._microseconds:
            s = s + (".%06d" % self._microseconds)
        return s

    def total_seconds(self):
        return ((self._days * 86400 + self._seconds) * 10**6 + self._microseconds) / 10**6

    def _us(self):
        return (self._days * 86400 + self._seconds) * 1000000 + self._microseconds

    @classmethod
    def _from_us(cls, us):
        return cls(0, 0, us)

    def __add__(self, other):
        if isinstance(other, timedelta):
            return timedelta(self._days + other._days, self._seconds + other._seconds, self._microseconds + other._microseconds)
        return _unsup("+", self, other)

    __radd__ = __add__

    def __sub__(self, other):
        if isinstance(other, timedelta):
            return timedelta(self._days - other._days, self._seconds - other._seconds, self._microseconds - other._microseconds)
        return _unsup("-", self, other)

    def __rsub__(self, other):
        if isinstance(other, timedelta):
            return -self + other
        return _unsup("-", self, other, True)

    def __neg__(self):
        return timedelta(-self._days, -self._seconds, -self._microseconds)

    def __pos__(self):
        return self

    def __abs__(self):
        if self._days < 0:
            return -self
        return self

    def __mul__(self, other):
        if isinstance(other, int):
            return timedelta(0, 0, self._us() * other)
        if isinstance(other, float):
            n, d = other.as_integer_ratio()
            return timedelta(0, 0, _divround(self._us() * n, d))
        return _unsup("*", self, other)

    __rmul__ = __mul__

    def __floordiv__(self, other):
        if isinstance(other, timedelta):
            return self._us() // other._us()
        if isinstance(other, int):
            return timedelta(0, 0, self._us() // other)
        return _unsup("//", self, other)

    def __truediv__(self, other):
        if isinstance(other, timedelta):
            return self._us() / other._us()
        if isinstance(other, int):
            return timedelta(0, 0, _divround(self._us(), other))
        if isinstance(other, float):
            n, d = other.as_integer_ratio()
            return timedelta(0, 0, _divround(d * self._us(), n))
        return _unsup("/", self, other)

    def __mod__(self, other):
        if isinstance(other, timedelta):
            return timedelta(0, 0, self._us() % other._us())
        return _unsup("%", self, other)

    def __divmod__(self, other):
        if isinstance(other, timedelta):
            q, r = divmod(self._us(), other._us())
            return q, timedelta(0, 0, r)
        return _unsup("divmod()", self, other)

    def __eq__(self, other):
        if isinstance(other, timedelta):
            return self._us() == other._us()
        return False

    def __ne__(self, other):
        return not self.__eq__(other)

    def __lt__(self, other):
        if not isinstance(other, timedelta):
            raise TypeError("'<' not supported between instances of 'datetime.timedelta' and '%s'" % type(other).__name__)
        return self._us() < other._us()

    def __le__(self, other):
        if not isinstance(other, timedelta):
            raise TypeError("'<=' not supported between instances of 'datetime.timedelta' and '%s'" % type(other).__name__)
        return self._us() <= other._us()

    def __gt__(self, other):
        if not isinstance(other, timedelta):
            raise TypeError("'>' not supported between instances of 'datetime.timedelta' and '%s'" % type(other).__name__)
        return self._us() > other._us()

    def __ge__(self, other):
        if not isinstance(other, timedelta):
            raise TypeError("'>=' not supported between instances of 'datetime.timedelta' and '%s'" % type(other).__name__)
        return self._us() >= other._us()

    def __hash__(self):
        return hash(("td", self._days, self._seconds, self._microseconds))

    def __bool__(self):
        return self._days != 0 or self._seconds != 0 or self._microseconds != 0


timedelta.min = timedelta(-999999999)
timedelta.max = timedelta(days=999999999, hours=23, minutes=59, seconds=59, microseconds=999999)
timedelta.resolution = timedelta(microseconds=1)


class tzinfo:
    def tzname(self, dt):
        raise NotImplementedError("tzinfo subclass must override tzname()")

    def utcoffset(self, dt):
        raise NotImplementedError("tzinfo subclass must override utcoffset()")

    def dst(self, dt):
        raise NotImplementedError("tzinfo subclass must override dst()")

    def fromutc(self, dt):
        dtoff = dt.utcoffset()
        dtdst = dt.dst()
        delta = dtoff - dtdst
        if delta:
            dt = dt + delta
            dtdst = dt.dst()
        if dtdst:
            return dt + dtdst
        return dt


def _offset_str(off, sep=":"):
    if off is None:
        return ""
    sign = "+"
    if off._days < 0:
        sign = "-"
        off = -off
    hh, mm = divmod(off._days * 86400 + off._seconds, 3600)
    mm, ss = divmod(mm, 60)
    s = "%s%02d%s%02d" % (sign, hh, sep, mm)
    if ss or off._microseconds:
        s += "%s%02d" % (sep, ss)
        if off._microseconds:
            s += ".%06d" % off._microseconds
    return s


class timezone(tzinfo):
    def __init__(self, offset, name=None):
        if not isinstance(offset, timedelta):
            raise TypeError("timezone() argument 1 must be datetime.timedelta, not %s" % type(offset).__name__)
        if name is None and offset._us() == 0:
            pass
        if not (timedelta(hours=-24) < offset < timedelta(hours=24)):
            raise ValueError("offset must be a timedelta strictly between -timedelta(hours=24) and timedelta(hours=24), not %s." % repr(offset))
        self._offset = offset
        self._name = name

    def utcoffset(self, dt):
        return self._offset

    def tzname(self, dt):
        if self._name is not None:
            return self._name
        if self._offset._us() == 0:
            return "UTC"
        return "UTC" + _offset_str(self._offset)

    def dst(self, dt):
        return None

    def fromutc(self, dt):
        return dt + self._offset

    def __repr__(self):
        if self is timezone.utc:
            return "datetime.timezone.utc"
        if self._name is None:
            return "datetime.timezone(%s)" % repr(self._offset)
        return "datetime.timezone(%s, %s)" % (repr(self._offset), repr(self._name))

    def __str__(self):
        return self.tzname(None)

    def __eq__(self, other):
        if isinstance(other, timezone):
            return self._offset == other._offset
        return False

    def __ne__(self, other):
        return not self.__eq__(other)

    def __hash__(self):
        return hash(self._offset)


timezone.utc = timezone(timedelta(0))
timezone.min = timezone(timedelta(hours=-23, minutes=-59))
timezone.max = timezone(timedelta(hours=23, minutes=59))
UTC = timezone.utc


def _call_off(tz, dt):
    if tz is None:
        return None
    off = tz.utcoffset(dt)
    if off is not None and not isinstance(off, timedelta):
        raise TypeError("tzinfo.utcoffset() must return None or timedelta")
    return off


def _wrap_strftime(obj, fmt, tt):
    # tt = (year, month, day, hour, minute, second, microsecond, weekday(Mon=0), yday)
    out = []
    i = 0
    n = len(fmt)
    year, month, day, hour, minute, second, us, wd, yday = tt
    while i < n:
        c = fmt[i]
        if c != "%":
            out.append(c)
            i += 1
            continue
        i += 1
        if i >= n:
            out.append("%")
            break
        c = fmt[i]
        i += 1
        flag = ""
        if c == "-" and i < n:
            flag = "-"
            c = fmt[i]
            i += 1
        if c == "%":
            out.append("%")
        elif c == "Y":
            out.append(str(year))
        elif c == "y":
            out.append(str(year % 100) if flag else "%02d" % (year % 100))
        elif c == "C":
            out.append("%02d" % (year // 100))
        elif c == "m":
            out.append(str(month) if flag else "%02d" % month)
        elif c == "d":
            out.append(str(day) if flag else "%02d" % day)
        elif c == "e":
            out.append("%2d" % day)
        elif c == "H":
            out.append(str(hour) if flag else "%02d" % hour)
        elif c == "I":
            h12 = hour % 12
            if h12 == 0:
                h12 = 12
            out.append(str(h12) if flag else "%02d" % h12)
        elif c == "M":
            out.append(str(minute) if flag else "%02d" % minute)
        elif c == "S":
            out.append(str(second) if flag else "%02d" % second)
        elif c == "f":
            out.append("%06d" % us)
        elif c == "p":
            out.append("AM" if hour < 12 else "PM")
        elif c == "A":
            out.append(_FULLDAYS[wd + 1])
        elif c == "a":
            out.append(_DAYNAMES[wd + 1])
        elif c == "B":
            out.append(_FULLMONTHS[month])
        elif c == "b" or c == "h":
            out.append(_MONTHNAMES[month])
        elif c == "j":
            out.append(str(yday) if flag else "%03d" % yday)
        elif c == "w":
            out.append(str((wd + 1) % 7))
        elif c == "u":
            out.append(str(wd + 1))
        elif c == "U":
            out.append("%02d" % ((yday - 1 + 7 - ((wd + 1) % 7)) // 7))
        elif c == "W":
            out.append("%02d" % ((yday - 1 + 7 - wd) // 7))
        elif c == "G" or c == "V":
            iy, iw, idd = _isocal(year, month, day)
            out.append("%04d" % iy if c == "G" else "%02d" % iw)
        elif c == "z" or c == "Z":
            tz = getattr(obj, "tzinfo", None)
            if c == "z":
                off = obj.utcoffset()
                if off is not None:
                    out.append(_offset_str(off, ""))
            else:
                if tz is not None:
                    nm = obj.tzname()
                    if nm is not None:
                        out.append(nm.replace("%", "%%"))
        elif c == "c":
            out.append(_wrap_strftime(obj, "%a %b %e %H:%M:%S %Y", tt))
        elif c == "x":
            out.append(_wrap_strftime(obj, "%m/%d/%y", tt))
        elif c == "X":
            out.append(_wrap_strftime(obj, "%H:%M:%S", tt))
        elif c == "D":
            out.append(_wrap_strftime(obj, "%m/%d/%y", tt))
        elif c == "F":
            out.append(_wrap_strftime(obj, "%Y-%m-%d", tt))
        elif c == "T":
            out.append(_wrap_strftime(obj, "%H:%M:%S", tt))
        elif c == "R":
            out.append(_wrap_strftime(obj, "%H:%M", tt))
        elif c == "r":
            out.append(_wrap_strftime(obj, "%I:%M:%S %p", tt))
        elif c == "n":
            out.append("\n")
        elif c == "t":
            out.append("\t")
        elif c == "s":
            out.append(str(int(obj.timestamp())) if hasattr(obj, "timestamp") else "0")
        else:
            out.append("%" + flag + c)
    return "".join(out)


def _isocal(year, month, day):
    # returns ISO (year, week, weekday)
    ordn = _ymd2ord(year, month, day)
    wd = (ordn + 6) % 7  # Mon=0
    y = year
    week1monday = _iso_week1_monday(y)
    today = ordn
    week, d = divmod(today - week1monday, 7)
    if week < 0:
        y -= 1
        week1monday = _iso_week1_monday(y)
        week, d = divmod(today - week1monday, 7)
    elif week >= 52:
        if today >= _iso_week1_monday(y + 1):
            y += 1
            week = 0
    return y, week + 1, d + 1


def _iso_week1_monday(year):
    THURSDAY = 3
    firstday = _ymd2ord(year, 1, 1)
    firstweekday = (firstday + 6) % 7
    week1monday = firstday - firstweekday
    if firstweekday > THURSDAY:
        week1monday += 7
    return week1monday


class _IsoCal:
    def __init__(self, y, w, d):
        self.year = y
        self.week = w
        self.weekday = d
        self._t = (y, w, d)

    def __getitem__(self, i):
        return self._t[i]

    def __len__(self):
        return 3

    def __iter__(self):
        return iter(self._t)

    def __eq__(self, o):
        return tuple(self._t) == tuple(o)

    def __lt__(self, o):
        return self._t < tuple(o)

    def __hash__(self):
        return hash(self._t)

    def __repr__(self):
        return "datetime.IsoCalendarDate(year=%d, week=%d, weekday=%d)" % self._t


IsoCalendarDate = _IsoCal


class date:
    def __init__(self, year, month, day):
        _check_date(year, month, day)
        self._year = year
        self._month = month
        self._day = day

    @property
    def year(self):
        return self._year

    @property
    def month(self):
        return self._month

    @property
    def day(self):
        return self._day

    @classmethod
    def fromtimestamp(cls, t):
        lt = tuple(_time.localtime(t))
        y, m, d = lt[0], lt[1], lt[2]
        return cls(y, m, d)

    @classmethod
    def today(cls):
        return cls.fromtimestamp(_time.time())

    @classmethod
    def fromordinal(cls, n):
        if not 1 <= n <= 3652059:
            raise ValueError("ordinal must be >= 1")
        y, m, d = _ord2ymd(n)
        return cls(y, m, d)

    @classmethod
    def fromisoformat(cls, s):
        if not isinstance(s, str):
            raise TypeError("fromisoformat: argument must be str")
        try:
            if len(s) == 10 and s[4] == "-" and s[7] == "-":
                return cls(int(s[0:4]), int(s[5:7]), int(s[8:10]))
            if len(s) == 8 and s.isdigit():
                return cls(int(s[0:4]), int(s[4:6]), int(s[6:8]))
            if len(s) == 10 and s[4:7] == "-W" or (len(s) == 8 and s[4] == "W") or (len(s) == 7 and s[4:6] == "W"):
                pass
        except ValueError as e:
            if "out of range" in str(e) or "must be in" in str(e):
                raise
        raise ValueError("Invalid isoformat string: %s" % repr(s))

    @classmethod
    def fromisocalendar(cls, year, week, day):
        if not 1 <= week <= 53 or not 1 <= day <= 7:
            raise ValueError("Invalid week: %d" % week if not 1 <= week <= 53 else "Invalid weekday: %d (range is [1, 7])" % day)
        if week == 53:
            if _isocal(year, 12, 28)[1] != 53 and _iso_week1_monday(year + 1) - _iso_week1_monday(year) != 371:
                raise ValueError("Invalid week: %d" % week)
        o = _iso_week1_monday(year) + (week - 1) * 7 + day - 1
        y, m, d = _ord2ymd(o)
        return cls(y, m, d)

    def __repr__(self):
        return "datetime.date(%d, %d, %d)" % (self._year, self._month, self._day)

    def ctime(self):
        return "%s %s %2d 00:00:00 %04d" % (_DAYNAMES[self.isoweekday()], _MONTHNAMES[self._month], self._day, self._year)

    def strftime(self, fmt):
        if not isinstance(fmt, str):
            raise TypeError("strftime() argument 1 must be str, not %s" % type(fmt).__name__)
        return _wrap_strftime(self, fmt, (self._year, self._month, self._day, 0, 0, 0, 0, self.weekday(), self._yday()))

    def __format__(self, fmt):
        if not isinstance(fmt, str):
            raise TypeError("must be str, not %s" % type(fmt).__name__)
        if len(fmt) != 0:
            return self.strftime(fmt)
        return str(self)

    def isoformat(self):
        return "%04d-%02d-%02d" % (self._year, self._month, self._day)

    __str__ = isoformat

    def timetuple(self):
        return _time.struct_time((self._year, self._month, self._day, 0, 0, 0, self.weekday(), self._yday(), -1))

    def _yday(self):
        return _days_before_month(self._year, self._month) + self._day

    def toordinal(self):
        return _ymd2ord(self._year, self._month, self._day)

    def replace(self, year=None, month=None, day=None):
        return type(self)(self._year if year is None else year, self._month if month is None else month, self._day if day is None else day)

    def __eq__(self, other):
        if isinstance(other, date) and not isinstance(other, datetime):
            return self._cmp(other) == 0
        return False

    def __ne__(self, other):
        return not self.__eq__(other)

    def _cmp(self, other):
        return _cmp((self._year, self._month, self._day), (other._year, other._month, other._day))

    def _chk(self, other, op):
        if not isinstance(other, date) or isinstance(other, datetime) != isinstance(self, datetime):
            raise TypeError("'%s' not supported between instances of '%s' and '%s'" % (op, "datetime." + type(self).__name__, _tn(other)))

    def __lt__(self, other):
        self._chk(other, "<")
        return self._cmp(other) < 0

    def __le__(self, other):
        self._chk(other, "<=")
        return self._cmp(other) <= 0

    def __gt__(self, other):
        self._chk(other, ">")
        return self._cmp(other) > 0

    def __ge__(self, other):
        self._chk(other, ">=")
        return self._cmp(other) >= 0

    def __hash__(self):
        return hash((self._year, self._month, self._day))

    def __add__(self, other):
        if isinstance(other, timedelta):
            o = self.toordinal() + other._days
            if 0 < o <= 3652059:
                return type(self).fromordinal(o)
            raise OverflowError("result out of range")
        return _unsup("+", self, other)

    __radd__ = __add__

    def __sub__(self, other):
        if isinstance(other, timedelta):
            return self + timedelta(-other._days)
        if isinstance(other, date):
            return timedelta(self.toordinal() - other.toordinal())
        return _unsup("-", self, other)

    def weekday(self):
        return (self.toordinal() + 6) % 7

    def isoweekday(self):
        return self.toordinal() % 7 or 7

    def isocalendar(self):
        y, w, d = _isocal(self._year, self._month, self._day)
        return IsoCalendarDate(y, w, d)


def _unsup(op, a, b, rev=False):
    if rev:
        a, b = b, a
    raise TypeError("unsupported operand type(s) for %s: '%s' and '%s'" % (op, _tn(a), _tn(b)))


def _tn(o):
    t = type(o)
    n = t.__name__
    if n in ("date", "time", "datetime", "timedelta", "timezone", "tzinfo"):
        return "datetime." + n
    return n


date.min = date(1, 1, 1)
date.max = date(9999, 12, 31)
date.resolution = timedelta(days=1)


class time:
    def __init__(self, hour=0, minute=0, second=0, microsecond=0, tzinfo=None, fold=0):
        _check_time(hour, minute, second, microsecond, fold)
        if tzinfo is not None and not isinstance(tzinfo, _tzinfo_base):
            raise TypeError("tzinfo argument must be None or of a tzinfo subclass, not type '%s'" % type(tzinfo).__name__)
        self._hour = hour
        self._minute = minute
        self._second = second
        self._microsecond = microsecond
        self._tzinfo = tzinfo
        self._fold = fold

    @property
    def hour(self):
        return self._hour

    @property
    def minute(self):
        return self._minute

    @property
    def second(self):
        return self._second

    @property
    def microsecond(self):
        return self._microsecond

    @property
    def tzinfo(self):
        return self._tzinfo

    @property
    def fold(self):
        return self._fold

    def utcoffset(self):
        return _call_off(self._tzinfo, None)

    def tzname(self):
        if self._tzinfo is None:
            return None
        return self._tzinfo.tzname(None)

    def dst(self):
        if self._tzinfo is None:
            return None
        return self._tzinfo.dst(None)

    def _key(self):
        off = self.utcoffset()
        base = ((self._hour * 60 + self._minute) * 60 + self._second) * 1000000 + self._microsecond
        if off is not None:
            base -= off._us()
        return base

    def __eq__(self, other):
        if isinstance(other, time):
            if (self._tzinfo is None) != (other._tzinfo is None) and (self.utcoffset() is None) != (other.utcoffset() is None):
                return False
            return self._key() == other._key()
        return False

    def __ne__(self, other):
        return not self.__eq__(other)

    def _chk(self, other, op):
        if not isinstance(other, time):
            raise TypeError("'%s' not supported between instances of 'datetime.time' and '%s'" % (op, _tn(other)))
        if (self.utcoffset() is None) != (other.utcoffset() is None):
            raise TypeError("can't compare offset-naive and offset-aware times")

    def __lt__(self, other):
        self._chk(other, "<")
        return self._key() < other._key()

    def __le__(self, other):
        self._chk(other, "<=")
        return self._key() <= other._key()

    def __gt__(self, other):
        self._chk(other, ">")
        return self._key() > other._key()

    def __ge__(self, other):
        self._chk(other, ">=")
        return self._key() >= other._key()

    def __hash__(self):
        return hash(("t", self._key()))

    def __bool__(self):
        return True

    def isoformat(self, timespec="auto"):
        s = _fmt_time(self._hour, self._minute, self._second, self._microsecond, timespec)
        off = self.utcoffset()
        if off is not None:
            s += _offset_str(off)
        return s

    __str__ = isoformat

    def __repr__(self):
        if self._microsecond:
            s = ", %d, %d" % (self._second, self._microsecond)
        elif self._second:
            s = ", %d" % self._second
        else:
            s = ""
        s = "datetime.time(%d, %d%s)" % (self._hour, self._minute, s)
        if self._tzinfo is not None:
            s = s[:-1] + ", tzinfo=%s)" % repr(self._tzinfo)
        if self._fold:
            s = s[:-1] + ", fold=1)"
        return s

    @classmethod
    def fromisoformat(cls, s):
        if not isinstance(s, str):
            raise TypeError("fromisoformat: argument must be str")
        try:
            h, mi, sec, us, tz = _parse_iso_time(s)
        except ValueError as e:
            if "Invalid isoformat" in str(e):
                raise ValueError("Invalid isoformat string: %s" % repr(s))
            raise
        return cls(h, mi, sec, us, tz)

    def strftime(self, fmt):
        return _wrap_strftime(self, fmt, (1900, 1, 1, self._hour, self._minute, self._second, self._microsecond, 0, 1))

    def __format__(self, fmt):
        if len(fmt) != 0:
            return self.strftime(fmt)
        return str(self)

    def replace(self, hour=None, minute=None, second=None, microsecond=None, tzinfo=True, fold=None):
        return type(self)(self._hour if hour is None else hour, self._minute if minute is None else minute,
                          self._second if second is None else second, self._microsecond if microsecond is None else microsecond,
                          self._tzinfo if tzinfo is True else tzinfo, self._fold if fold is None else fold)


def _fmt_time(h, m, s, us, timespec="auto"):
    if timespec == "auto":
        timespec = "microseconds" if us else "seconds"
    if timespec == "hours":
        return "%02d" % h
    if timespec == "minutes":
        return "%02d:%02d" % (h, m)
    if timespec == "seconds":
        return "%02d:%02d:%02d" % (h, m, s)
    if timespec == "milliseconds":
        return "%02d:%02d:%02d.%03d" % (h, m, s, us // 1000)
    if timespec == "microseconds":
        return "%02d:%02d:%02d.%06d" % (h, m, s, us)
    raise ValueError("Unknown timespec value")


def _parse_iso_time(s):
    tz = None
    bad = ValueError("Invalid isoformat string")
    if s.endswith("Z") or s.endswith("z"):
        tz = timezone.utc
        s = s[:-1]
    else:
        for k in range(len(s)):
            if s[k] == "+" or s[k] == "-":
                body = s[k + 1:]
                sign = -1 if s[k] == "-" else 1
                s = s[:k]
                b = body.replace(":", "")
                if len(b) not in (4, 6, 2) and not (len(b) > 6 and b[6] == "."):
                    raise bad
                hh = int(b[0:2])
                mm = int(b[2:4]) if len(b) >= 4 else 0
                ss = 0
                uu = 0
                if len(b) >= 6:
                    ss = int(b[4:6])
                    if len(b) > 6:
                        uu = int((b[7:] + "000000")[:6])
                delta = timedelta(hours=hh, minutes=mm, seconds=ss, microseconds=uu)
                tz = timezone(sign * delta) if sign == -1 else timezone(delta)
                break
    us = 0
    if "." in s or "," in s:
        s = s.replace(",", ".")
        s, frac = s.split(".", 1)
        if not frac.isdigit() or len(frac) == 0:
            raise bad
        us = int((frac + "000000")[:6])
    c = s.replace(":", "")
    if not c.isdigit() or len(c) not in (2, 4, 6):
        raise bad
    if ":" in s and len(s) != {2: 2, 4: 5, 6: 8}[len(c)]:
        raise bad
    h = int(c[0:2])
    mi = int(c[2:4]) if len(c) >= 4 else 0
    sec = int(c[4:6]) if len(c) >= 6 else 0
    return h, mi, sec, us, tz


_tzinfo_base = tzinfo
time.min = time(0, 0, 0)
time.max = time(23, 59, 59, 999999)
time.resolution = timedelta(microseconds=1)


class datetime(date):
    def __init__(self, year, month, day, hour=0, minute=0, second=0, microsecond=0, tzinfo=None, fold=0):
        _check_date(year, month, day)
        _check_time(hour, minute, second, microsecond, fold)
        if tzinfo is not None and not isinstance(tzinfo, _tzinfo_base):
            raise TypeError("tzinfo argument must be None or of a tzinfo subclass, not type '%s'" % type(tzinfo).__name__)
        self._year = year
        self._month = month
        self._day = day
        self._hour = hour
        self._minute = minute
        self._second = second
        self._microsecond = microsecond
        self._tzinfo = tzinfo
        self._fold = fold

    @property
    def hour(self):
        return self._hour

    @property
    def minute(self):
        return self._minute

    @property
    def second(self):
        return self._second

    @property
    def microsecond(self):
        return self._microsecond

    @property
    def tzinfo(self):
        return self._tzinfo

    @property
    def fold(self):
        return self._fold

    @classmethod
    def _fromts(cls, t, utc, tz=None):
        frac, t = _math_modf(t)
        us = int(round(frac * 1e6))
        if us >= 1000000:
            t += 1
            us -= 1000000
        elif us < 0:
            t -= 1
            us += 1000000
        t = int(t)
        if utc:
            y, m, d, hh, mm, ss = _gm(t)
        else:
            lt = tuple(_time.localtime(t))
            y, m, d, hh, mm, ss = lt[0], lt[1], lt[2], lt[3], lt[4], lt[5]
        if ss > 59:
            ss = 59
        return cls(y, m, d, hh, mm, ss, us)

    @classmethod
    def fromtimestamp(cls, t, tz=None):
        if tz is None:
            return cls._fromts(t, False)
        r = cls._fromts(t, True)
        r = r.replace(tzinfo=tz)
        return tz.fromutc(r)

    @classmethod
    def utcfromtimestamp(cls, t):
        return cls._fromts(t, True)

    @classmethod
    def now(cls, tz=None):
        return cls.fromtimestamp(_time.time(), tz)

    @classmethod
    def utcnow(cls):
        return cls.utcfromtimestamp(_time.time())

    @classmethod
    def today(cls):
        return cls.fromtimestamp(_time.time())

    @classmethod
    def combine(cls, d, t, tzinfo=True):
        if not isinstance(d, date):
            raise TypeError("combine() argument 1 must be datetime.date, not %s" % type(d).__name__)
        if not isinstance(t, time):
            raise TypeError("combine() argument 2 must be datetime.time, not %s" % type(t).__name__)
        if tzinfo is True:
            tzinfo = t._tzinfo
        return cls(d._year, d._month, d._day, t._hour, t._minute, t._second, t._microsecond, tzinfo, t._fold)

    @classmethod
    def fromordinal(cls, n):
        y, m, d = _ord2ymd(n) if 1 <= n <= 3652059 else _bad_ord()
        return cls(y, m, d)

    @classmethod
    def fromisoformat(cls, s):
        if not isinstance(s, str):
            raise TypeError("fromisoformat: argument must be str")
        bad = ValueError("Invalid isoformat string: %s" % repr(s))
        if len(s) < 8:
            raise bad
        # split date / time
        if len(s) >= 10 and s[4] == "-":
            dpart = s[:10]
            rest = s[10:]
        else:
            dpart = s[:8]
            rest = s[8:]
        d = date.fromisoformat(dpart)
        if rest == "":
            return cls(d._year, d._month, d._day)
        if len(rest) < 2:
            raise bad
        rest = rest[1:]
        try:
            h, mi, sec, us, tz = _parse_iso_time(rest)
        except ValueError as e:
            if "Invalid isoformat" in str(e):
                raise bad
            raise
        return cls(d._year, d._month, d._day, h, mi, sec, us, tz)

    @classmethod
    def strptime(cls, s, fmt):
        return _strptime_dt(cls, s, fmt)

    def timetuple(self):
        dst = self.dst()
        if dst is None:
            dst = -1
        elif dst:
            dst = 1
        else:
            dst = 0
        return _time.struct_time((self._year, self._month, self._day, self._hour, self._minute, self._second, self.weekday(), self._yday(), dst))

    def utctimetuple(self):
        off = self.utcoffset()
        self2 = self
        if off:
            self2 = self - off
        return _time.struct_time((self2._year, self2._month, self2._day, self2._hour, self2._minute, self2._second, self2.weekday(), self2._yday(), 0))

    def _naive_secs(self):
        days = self.toordinal() - 719163  # days since 1970-01-01
        return days * 86400 + self._hour * 3600 + self._minute * 60 + self._second

    def timestamp(self):
        if self._tzinfo is None:
            # local time -> epoch
            t = self._naive_secs() + _time.timezone
            return t + self._microsecond / 1e6
        return (self - _EPOCH).total_seconds()

    def date(self):
        return date(self._year, self._month, self._day)

    def time(self):
        return time(self._hour, self._minute, self._second, self._microsecond, None, self._fold)

    def timetz(self):
        return time(self._hour, self._minute, self._second, self._microsecond, self._tzinfo, self._fold)

    def replace(self, year=None, month=None, day=None, hour=None, minute=None, second=None, microsecond=None, tzinfo=True, fold=None):
        return type(self)(self._year if year is None else year, self._month if month is None else month, self._day if day is None else day,
                          self._hour if hour is None else hour, self._minute if minute is None else minute,
                          self._second if second is None else second, self._microsecond if microsecond is None else microsecond,
                          self._tzinfo if tzinfo is True else tzinfo, self._fold if fold is None else fold)

    def astimezone(self, tz=None):
        if tz is None:
            tz = _local_tz(self)
        if self._tzinfo is tz:
            return self
        off = self.utcoffset()
        if off is None:
            # naive: assume system local time
            off = _local_tz(self).utcoffset(self)
        utc = (self - off).replace(tzinfo=tz)
        return tz.fromutc(utc)

    def utcoffset(self):
        return _call_off(self._tzinfo, self)

    def tzname(self):
        if self._tzinfo is None:
            return None
        return self._tzinfo.tzname(self)

    def dst(self):
        if self._tzinfo is None:
            return None
        return self._tzinfo.dst(self)

    def ctime(self):
        return "%s %s %2d %02d:%02d:%02d %04d" % (_DAYNAMES[self.isoweekday()], _MONTHNAMES[self._month], self._day, self._hour, self._minute, self._second, self._year)

    def isoformat(self, sep="T", timespec="auto"):
        s = "%04d-%02d-%02d%s" % (self._year, self._month, self._day, sep) + _fmt_time(self._hour, self._minute, self._second, self._microsecond, timespec)
        off = self.utcoffset()
        if off is not None:
            s += _offset_str(off)
        return s

    def __str__(self):
        return self.isoformat(" ")

    def __repr__(self):
        L = [self._year, self._month, self._day, self._hour, self._minute, self._second, self._microsecond]
        if L[-1] == 0:
            del L[-1]
        if L[-1] == 0:
            del L[-1]
        s = "datetime.datetime(%s)" % ", ".join([str(x) for x in L])
        if self._tzinfo is not None:
            s = s[:-1] + ", tzinfo=%s)" % repr(self._tzinfo)
        if self._fold:
            s = s[:-1] + ", fold=1)"
        return s

    def strftime(self, fmt):
        if not isinstance(fmt, str):
            raise TypeError("strftime() argument 1 must be str, not %s" % type(fmt).__name__)
        return _wrap_strftime(self, fmt, (self._year, self._month, self._day, self._hour, self._minute, self._second, self._microsecond, self.weekday(), self._yday()))

    def __format__(self, fmt):
        if len(fmt) != 0:
            return self.strftime(fmt)
        return str(self)

    def _us_key(self):
        return (self.toordinal() * 86400 + self._hour * 3600 + self._minute * 60 + self._second) * 1000000 + self._microsecond

    def _cmp_dt(self, other, op):
        if not isinstance(other, datetime):
            raise TypeError("'%s' not supported between instances of 'datetime.datetime' and '%s'" % (op, _tn(other)))
        mo = self.utcoffset()
        oo = other.utcoffset()
        if (mo is None) != (oo is None):
            raise TypeError("can't compare offset-naive and offset-aware datetimes")
        a = self._us_key() - (mo._us() if mo is not None else 0)
        b = other._us_key() - (oo._us() if oo is not None else 0)
        return a, b

    def __eq__(self, other):
        if not isinstance(other, datetime):
            return False
        mo = self.utcoffset()
        oo = other.utcoffset()
        if (mo is None) != (oo is None):
            return False
        a = self._us_key() - (mo._us() if mo is not None else 0)
        b = other._us_key() - (oo._us() if oo is not None else 0)
        return a == b

    def __ne__(self, other):
        return not self.__eq__(other)

    def __lt__(self, other):
        a, b = self._cmp_dt(other, "<")
        return a < b

    def __le__(self, other):
        a, b = self._cmp_dt(other, "<=")
        return a <= b

    def __gt__(self, other):
        a, b = self._cmp_dt(other, ">")
        return a > b

    def __ge__(self, other):
        a, b = self._cmp_dt(other, ">=")
        return a >= b

    def __hash__(self):
        off = self.utcoffset()
        k = self._us_key() - (off._us() if off is not None else 0)
        return hash(("dt", k))

    def __add__(self, other):
        if not isinstance(other, timedelta):
            return _unsup("+", self, other)
        us = self._us_key() + other._us()
        days, rem = divmod(us, 86400 * 1000000)
        if not 1 <= days <= 3652059:
            raise OverflowError("date value out of range")
        secs, micro = divmod(rem, 1000000)
        hh, secs = divmod(secs, 3600)
        mm, ss = divmod(secs, 60)
        y, m, d = _ord2ymd(days)
        return type(self)(y, m, d, hh, mm, ss, micro, self._tzinfo)

    __radd__ = __add__

    def __sub__(self, other):
        if isinstance(other, timedelta):
            return self + (-other)
        if isinstance(other, datetime):
            mo = self.utcoffset()
            oo = other.utcoffset()
            if (mo is None) != (oo is None):
                raise TypeError("can't subtract offset-naive and offset-aware datetimes")
            a = self._us_key() - (mo._us() if mo is not None else 0)
            b = other._us_key() - (oo._us() if oo is not None else 0)
            return timedelta(0, 0, a - b)
        return _unsup("-", self, other)


def _bad_ord():
    raise ValueError("ordinal must be >= 1")


def _math_modf(x):
    i = float(int(x))
    return x - i, i


def _gm(t):
    days, rem = divmod(t, 86400)
    y, m, d = _ord2ymd(days + 719163)
    hh, rem = divmod(rem, 3600)
    mm, ss = divmod(rem, 60)
    return y, m, d, hh, mm, ss


def _local_tz(dt):
    off = timedelta(seconds=-_time.timezone)
    if off._us() == 0:
        return timezone.utc
    return timezone(off, _time.tzname[0])


datetime.min = datetime(1, 1, 1)
datetime.max = datetime(9999, 12, 31, 23, 59, 59, 999999)
datetime.resolution = timedelta(microseconds=1)
_EPOCH = datetime(1970, 1, 1, tzinfo=timezone.utc)


def _read_rng(s, i, lo, hi):
    v, j = _read_int(s, i, 2)
    if v is not None and not lo <= v <= hi and j - i == 2:
        v, j = _read_int(s, i, 1)
    if v is None or not lo <= v <= hi:
        return None, i
    return v, j


def _read_int(s, i, maxw, minw=1):
    j = i
    while j < len(s) and j - i < maxw and s[j].isdigit():
        j += 1
    if j - i < minw:
        return None, i
    return int(s[i:j]), j


def _strptime_dt(cls, s, fmt):
    if not isinstance(s, str) or not isinstance(fmt, str):
        raise TypeError("strptime() argument 1 must be str, not %s" % type(s if not isinstance(s, str) else fmt).__name__)
    year = 1900
    month = 1
    day = 1
    hour = 0
    minute = 0
    sec = 0
    us = 0
    pm = None
    tz = None
    yday = None
    wday = None
    got_month = False
    got_day = False
    i = 0
    n = len(fmt)
    p = 0
    err = ValueError("time data %s does not match format %s" % (repr(s), repr(fmt)))
    while i < n:
        c = fmt[i]
        if c.isspace():
            while p < len(s) and s[p].isspace():
                p += 1
            i += 1
            continue
        if c != "%":
            if p >= len(s) or s[p] != c:
                raise err
            p += 1
            i += 1
            continue
        i += 1
        if i >= n:
            raise ValueError("stray %% in format %s" % repr(fmt))
        d = fmt[i]
        i += 1
        if d == "%":
            if p >= len(s) or s[p] != "%":
                raise err
            p += 1
        elif d == "Y":
            v, p2 = _read_int(s, p, 4, 4)
            if v is None:
                raise err
            year = v
            p = p2
        elif d == "y":
            v, p2 = _read_int(s, p, 2, 2)
            if v is None:
                raise err
            year = 2000 + v if v < 69 else 1900 + v
            p = p2
        elif d == "m":
            v, p2 = _read_rng(s, p, 1, 12)
            if v is None:
                raise err
            month = v
            got_month = True
            p = p2
        elif d == "d":
            v, p2 = _read_rng(s, p, 1, 31)
            if v is None:
                raise err
            day = v
            got_day = True
            p = p2
        elif d == "H":
            v, p2 = _read_rng(s, p, 0, 23)
            if v is None:
                raise err
            hour = v
            p = p2
        elif d == "I":
            v, p2 = _read_rng(s, p, 1, 12)
            if v is None:
                raise err
            hour = v
            p = p2
        elif d == "M":
            v, p2 = _read_rng(s, p, 0, 59)
            if v is None:
                raise err
            minute = v
            p = p2
        elif d == "S":
            v, p2 = _read_rng(s, p, 0, 61)
            if v is None:
                raise err
            sec = v
            p = p2
        elif d == "f":
            v, p2 = _read_int(s, p, 6)
            if v is None:
                raise err
            us = int((s[p:p2] + "000000")[:6])
            p = p2
        elif d == "j":
            v, p2 = _read_int(s, p, 3)
            if v is None or not 1 <= v <= 366:
                raise err
            yday = v
            p = p2
        elif d == "p":
            u = s[p:p + 2].upper()
            if u == "AM":
                pm = False
            elif u == "PM":
                pm = True
            else:
                raise err
            p += 2
        elif d in "AaBb":
            names = _FULLDAYS if d == "A" else _DAYNAMES if d == "a" else _FULLMONTHS if d == "B" else _MONTHNAMES
            best = -1
            bl = 0
            for k in range(1, len(names)):
                nm = names[k]
                if s[p:p + len(nm)].lower() == nm.lower() and len(nm) > bl:
                    best = k
                    bl = len(nm)
            if best < 0:
                raise err
            if d in "Bb":
                month = best
                got_month = True
            else:
                wday = best - 1
            p += bl
        elif d == "z":
            m2 = p
            if m2 < len(s) and s[m2] in "Zz":
                tz = timezone.utc
                p += 1
            elif m2 < len(s) and s[m2] in "+-":
                sign = -1 if s[m2] == "-" else 1
                q = m2 + 1
                hh, q = _read_int(s, q, 2, 2)
                if hh is None:
                    raise err
                if q < len(s) and s[q] == ":":
                    q += 1
                mm, q = _read_int(s, q, 2, 2)
                if mm is None:
                    raise err
                ss = 0
                if q < len(s) and (s[q].isdigit() or s[q] == ":"):
                    if s[q] == ":":
                        q += 1
                    v, q2 = _read_int(s, q, 2, 2)
                    if v is not None:
                        ss = v
                        q = q2
                delta = timedelta(hours=hh, minutes=mm, seconds=ss)
                tz = timezone(delta if sign == 1 else -delta)
                p = q
            else:
                raise err
        elif d == "Z":
            q = p
            while q < len(s) and (s[q].isalpha()):
                q += 1
            nm = s[p:q]
            if nm == "":
                raise err
            p = q
        elif d == "w" or d == "u":
            v, p2 = _read_int(s, p, 1)
            if v is None:
                raise err
            p = p2
        elif d == "U" or d == "W":
            v, p2 = _read_int(s, p, 2)
            if v is None:
                raise err
            p = p2
        elif d == "c":
            raise ValueError("'c' directive not supported by this strptime")
        elif d == "x":
            sub = _strptime_dt(cls, s[p:], "%m/%d/%y") if False else None
            raise ValueError("'x' directive not supported by this strptime")
        else:
            raise ValueError("'%s' is a bad directive in format '%s'" % (d, fmt))
    if p != len(s):
        raise ValueError("unconverted data remains: %s" % s[p:])
    if pm is not None:
        if pm and hour != 12:
            hour += 12
        elif not pm and hour == 12:
            hour = 0
    if yday is not None and not got_month and not got_day:
        o = _ymd2ord(year, 1, 1) + yday - 1
        year, month, day = _ord2ymd(o)
    if not 1 <= day <= _days_in_month(year, month):
        raise ValueError("day is out of range for month")
    return cls(year, month, day, hour, minute, sec, us, tz)


datetime_CAPI = None
