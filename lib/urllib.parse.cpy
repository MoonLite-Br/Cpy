# lib/urllib.parse.cpy - pure-cpy urllib.parse (str only; no bytes support)
# NOTE: embedded under the dotted name "urllib.parse"; when loaded from a directory it
# must live at <dir>/urllib/parse.cpy (find_module_source maps dots to '/').
from collections import namedtuple

uses_relative = ["", "ftp", "http", "gopher", "nntp", "imap", "wais", "file", "https", "shttp", "mms", "prospero", "rtsp", "rtspu", "sftp", "svn", "svn+ssh", "ws", "wss"]
uses_netloc = ["", "ftp", "http", "gopher", "nntp", "telnet", "imap", "wais", "file", "mms", "https", "shttp", "snews", "prospero", "rtsp", "rtspu", "rsync", "svn", "svn+ssh", "sftp", "nfs", "git", "git+ssh", "ws", "wss"]
uses_params = ["", "ftp", "hdl", "prospero", "http", "imap", "https", "shttp", "rtsp", "rtspu", "sip", "sips", "mms", "sftp", "tel"]
non_hierarchical = ["gopher", "hdl", "mailto", "news", "telnet", "wais", "imap", "snews", "sip", "sips"]
uses_query = ["", "http", "wais", "imap", "https", "shttp", "mms", "gopher", "rtsp", "rtspu", "sip", "sips"]
uses_fragment = ["", "ftp", "hdl", "http", "gopher", "news", "nntp", "wais", "https", "shttp", "snews", "file", "prospero"]
scheme_chars = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789+-."
_WHATWG_C0 = "".join([chr(i) for i in range(0, 33)])
_UNSAFE_URL_BYTES_TO_REMOVE = ["\t", "\r", "\n"]
MAX_CACHE_SIZE = 20

_ALWAYS_SAFE = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_.-~"
_HEX = "0123456789ABCDEF"


def _utf8(s):
    out = []
    for ch in s:
        c = ord(ch)
        if c < 0x80:
            out.append(c)
        elif c < 0x800:
            out.append(0xC0 | (c >> 6))
            out.append(0x80 | (c & 0x3F))
        elif c < 0x10000:
            out.append(0xE0 | (c >> 12))
            out.append(0x80 | ((c >> 6) & 0x3F))
            out.append(0x80 | (c & 0x3F))
        else:
            out.append(0xF0 | (c >> 18))
            out.append(0x80 | ((c >> 12) & 0x3F))
            out.append(0x80 | ((c >> 6) & 0x3F))
            out.append(0x80 | (c & 0x3F))
    return out


def _from_utf8(bs, errors="replace"):
    out = []
    i = 0
    n = len(bs)
    while i < n:
        b = bs[i]
        if b < 0x80:
            out.append(chr(b))
            i += 1
            continue
        if 0xC2 <= b <= 0xDF:
            need = 1
            cp = b & 0x1F
        elif 0xE0 <= b <= 0xEF:
            need = 2
            cp = b & 0x0F
        elif 0xF0 <= b <= 0xF4:
            need = 3
            cp = b & 0x07
        else:
            need = -1
        if need < 0:
            out.append("\ufffd" if errors != "ignore" else "")
            i += 1
            continue
        j = 1
        ok = True
        while j <= need:
            if i + j >= n or not (0x80 <= bs[i + j] <= 0xBF):
                ok = False
                break
            cp = (cp << 6) | (bs[i + j] & 0x3F)
            j += 1
        if ok and ((need == 2 and (cp < 0x800 or 0xD800 <= cp <= 0xDFFF)) or (need == 3 and (cp < 0x10000 or cp > 0x10FFFF))):
            ok = False
            j = 1
        if ok:
            out.append(chr(cp))
            i += need + 1
        else:
            out.append("\ufffd" if errors != "ignore" else "")
            i += max(j, 1) if not (j > need) else 1
    return "".join(out)


def _isxdigit(c):
    return c in "0123456789abcdefABCDEF"


def unquote(string, encoding="utf-8", errors="replace"):
    if not isinstance(string, str):
        raise TypeError("unquote() argument must be str, not %s" % type(string).__name__)
    if "%" not in string:
        return string
    out = []
    pending = []
    i = 0
    n = len(string)
    while i < n:
        c = string[i]
        if c == "%" and i + 2 < n + 0 + 0 and False:
            pass
        if c == "%" and i + 2 <= n - 1 + 0 and _isxdigit(string[i + 1]) and _isxdigit(string[i + 2]):
            pending.append(int(string[i + 1:i + 3], 16))
            i += 3
            continue
        if pending:
            out.append(_from_utf8(pending, errors))
            pending = []
        out.append(c)
        i += 1
    if pending:
        out.append(_from_utf8(pending, errors))
    return "".join(out)


def unquote_plus(string, encoding="utf-8", errors="replace"):
    return unquote(string.replace("+", " "), encoding, errors)


def quote(string, safe="/", encoding=None, errors=None):
    if not isinstance(string, str):
        raise TypeError("quote_from_bytes() expected bytes")
    if not string:
        return string
    safe_set = _ALWAYS_SAFE + safe
    out = []
    for ch in string:
        if ch in safe_set:
            out.append(ch)
        else:
            for b in _utf8(ch):
                out.append("%" + _HEX[b >> 4] + _HEX[b & 15])
    return "".join(out)


def quote_plus(string, safe="", encoding=None, errors=None):
    if " " not in string:
        return quote(string, safe, encoding, errors)
    string = quote(string, safe + " ", encoding, errors)
    return string.replace(" ", "+")


def quote_from_bytes(bs, safe="/"):
    if isinstance(bs, str):
        return quote(bs, safe)
    safe_set = _ALWAYS_SAFE + safe
    out = []
    for b in bs:
        if chr(b) in safe_set:
            out.append(chr(b))
        else:
            out.append("%" + _HEX[b >> 4] + _HEX[b & 15])
    return "".join(out)


def unquote_to_bytes(string):
    out = []
    i = 0
    n = len(string)
    while i < n:
        c = string[i]
        if c == "%" and i + 2 < n + 0 and _isxdigit(string[i + 1]) and _isxdigit(string[i + 2]):
            out.append(int(string[i + 1:i + 3], 16))
            i += 3
        else:
            out.extend(_utf8(c))
            i += 1
    return out


def _splitnetloc(url, start=0):
    delim = len(url)
    for c in "/?#":
        wdelim = url.find(c, start)
        if wdelim >= 0:
            delim = min(delim, wdelim)
    return url[start:delim], url[delim:]


def _splitparams(url):
    if "/" in url:
        i = url.find(";", url.rfind("/"))
        if i < 0:
            return url, ""
    else:
        i = url.find(";")
    return url[:i], url[i + 1:]


def _hostinfo(netloc):
    _, _, hostinfo = netloc.rpartition("@")
    _, have_open_br, bracketed = hostinfo.partition("[")
    if have_open_br:
        hostname, _, port = bracketed.partition("]")
        _, _, port = port.partition(":")
    else:
        hostname, _, port = hostinfo.partition(":")
    if not port:
        port = None
    return hostname, port


class _NetlocMixin:
    @property
    def username(self):
        netloc = self.netloc
        userinfo, have_info, hostinfo = netloc.rpartition("@")
        if have_info:
            username, have_password, password = userinfo.partition(":")
            if not have_password:
                password = None
        else:
            username = password = None
        return username

    @property
    def password(self):
        netloc = self.netloc
        userinfo, have_info, hostinfo = netloc.rpartition("@")
        if have_info:
            username, have_password, password = userinfo.partition(":")
            if not have_password:
                password = None
        else:
            username = password = None
        return password

    @property
    def hostname(self):
        hostname = _hostinfo(self.netloc)[0]
        if not hostname:
            return None
        separator = "%" if "%" in hostname else ""
        hostname, percent, zone = hostname.partition("%")
        return hostname.lower() + percent + zone

    @property
    def port(self):
        port = _hostinfo(self.netloc)[1]
        if port is not None:
            if port.isdigit() and port.isascii():
                port = int(port)
            else:
                raise ValueError("Port could not be cast to integer value as %r" % port)
            if not (0 <= port <= 65535):
                raise ValueError("Port out of range 0-65535")
        return port

    def _replace(self, **kw):
        d = {}
        for f in self._fields:
            d[f] = kw[f] if f in kw else getattr(self, f)
        return type(self)(**d)


_DefragBase = namedtuple("DefragResult", "url fragment")
_SplitBase = namedtuple("SplitResult", "scheme netloc path query fragment")
_ParseBase = namedtuple("ParseResult", "scheme netloc path params query fragment")


class DefragResult(_DefragBase):
    def geturl(self):
        if self.fragment:
            return self.url + "#" + self.fragment
        return self.url

    def _replace(self, **kw):
        return DefragResult(kw["url"] if "url" in kw else self.url, kw["fragment"] if "fragment" in kw else self.fragment)


class SplitResult(_NetlocMixin, _SplitBase):
    def geturl(self):
        return urlunsplit(self)


class ParseResult(_NetlocMixin, _ParseBase):
    def geturl(self):
        return urlunparse(self)


def urlparse(url, scheme="", allow_fragments=True):
    if not isinstance(url, str):
        raise TypeError("Cannot mix str and non-str arguments")
    scheme_, netloc, url, query, fragment = _urlsplit_t(url, scheme, allow_fragments)
    if scheme_ in uses_params and ";" in url:
        url, params = _splitparams(url)
    else:
        params = ""
    return ParseResult(scheme_, netloc, url, params, query, fragment)


def _urlsplit_t(url, scheme="", allow_fragments=True):
    url = url.lstrip(_WHATWG_C0)
    scheme = scheme.strip(_WHATWG_C0)
    for b in _UNSAFE_URL_BYTES_TO_REMOVE:
        url = url.replace(b, "")
        scheme = scheme.replace(b, "")
    netloc = query = fragment = ""
    i = url.find(":")
    if i > 0 and url[0].isascii() and url[0].isalpha():
        ok = True
        for c in url[:i]:
            if c not in scheme_chars:
                ok = False
                break
        if ok:
            scheme, url = url[:i].lower(), url[i + 1:]
    if url[:2] == "//":
        netloc, url = _splitnetloc(url, 2)
        if ("[" in netloc and "]" not in netloc) or ("]" in netloc and "[" not in netloc):
            raise ValueError("Invalid IPv6 URL")
        if "[" in netloc and "]" in netloc:
            bracketed_host = netloc.partition("[")[2].partition("]")[0]
            if ":" in bracketed_host and False:
                pass
    if allow_fragments and "#" in url:
        url, fragment = url.split("#", 1)
    if "?" in url:
        url, query = url.split("?", 1)
    return scheme, netloc, url, query, fragment


def urlsplit(url, scheme="", allow_fragments=True):
    if not isinstance(url, str):
        raise TypeError("Cannot mix str and non-str arguments")
    s, n, u, q, f = _urlsplit_t(url, scheme, allow_fragments)
    return SplitResult(s, n, u, q, f)


def urlunparse(components):
    scheme, netloc, url, params, query, fragment = tuple(components)
    if params:
        url = "%s;%s" % (url, params)
    return urlunsplit((scheme, netloc, url, query, fragment))


def urlunsplit(components):
    scheme, netloc, url, query, fragment = tuple(components)
    if netloc:
        if url and url[:1] != "/":
            url = "/" + url
        url = "//" + netloc + url
    elif url[:2] == "//":
        url = "//" + url
    elif scheme and scheme in uses_netloc and (not url or url[:1] == "/"):
        url = "//" + url
    if scheme:
        url = scheme + ":" + url
    if query:
        url = url + "?" + query
    if fragment:
        url = url + "#" + fragment
    return url


def urljoin(base, url, allow_fragments=True):
    if not base:
        return url
    if not url:
        return base
    bscheme, bnetloc, bpath, bparams, bquery, bfragment = urlparse(base, "", allow_fragments)
    scheme, netloc, path, params, query, fragment = urlparse(url, bscheme, allow_fragments)
    if scheme != bscheme or scheme not in uses_relative:
        return url
    if scheme in uses_netloc:
        if netloc:
            return urlunparse((scheme, netloc, path, params, query, fragment))
        netloc = bnetloc
    if not path and not params:
        path = bpath
        params = bparams
        if not query:
            query = bquery
        return urlunparse((scheme, netloc, path, params, query, fragment))
    base_parts = bpath.split("/")
    if base_parts[-1] != "":
        del base_parts[-1]
    if path[:1] == "/":
        segments = path.split("/")
    else:
        segments = base_parts + path.split("/")
        mid = [x for x in segments[1:-1] if x]
        segments = segments[:1] + mid + segments[-1:] if len(segments) > 1 else segments
    resolved_path = []
    for seg in segments:
        if seg == "..":
            if resolved_path:
                resolved_path.pop()
        elif seg == ".":
            continue
        else:
            resolved_path.append(seg)
    if segments[-1] in (".", ".."):
        resolved_path.append("")
    return urlunparse((scheme, netloc, "/".join(resolved_path) or "/", params, query, fragment))


def urldefrag(url):
    if "#" in url:
        s, n, p, a, q, frag = urlparse(url)
        defrag = urlunparse((s, n, p, a, q, ""))
    else:
        frag = ""
        defrag = url
    return DefragResult(defrag, frag)


def parse_qsl(qs, keep_blank_values=False, strict_parsing=False, encoding="utf-8", errors="replace", max_num_fields=None, separator="&"):
    if not separator or not isinstance(separator, str):
        raise ValueError("Separator must be of type string or bytes.")
    if not qs:
        return []
    if max_num_fields is not None:
        num_fields = 1 + qs.count(separator)
        if max_num_fields < num_fields:
            raise ValueError("Max number of fields exceeded")
    r = []
    for name_value in qs.split(separator):
        if not name_value and not strict_parsing:
            continue
        nv = name_value.split("=", 1)
        if len(nv) != 2:
            if strict_parsing:
                raise ValueError("bad query field: %r" % (name_value,))
            if keep_blank_values:
                nv.append("")
            else:
                continue
        if len(nv[1]) or keep_blank_values:
            name = unquote(nv[0].replace("+", " "), encoding, errors)
            value = unquote(nv[1].replace("+", " "), encoding, errors)
            r.append((name, value))
    return r


def parse_qs(qs, keep_blank_values=False, strict_parsing=False, encoding="utf-8", errors="replace", max_num_fields=None, separator="&"):
    parsed_result = {}
    pairs = parse_qsl(qs, keep_blank_values, strict_parsing, encoding, errors, max_num_fields, separator)
    for name, value in pairs:
        if name in parsed_result:
            parsed_result[name].append(value)
        else:
            parsed_result[name] = [value]
    return parsed_result


def urlencode(query, doseq=False, safe="", encoding=None, errors=None, quote_via=quote_plus):
    if hasattr(query, "items"):
        query = query.items()
    else:
        try:
            if len(query) and not isinstance(query[0], tuple):
                raise TypeError
        except TypeError as err:
            raise TypeError("not a valid non-string sequence or mapping object")
    l = []
    if not doseq:
        for k, v in query:
            k = quote_via(k if isinstance(k, str) else str(k), safe)
            v = quote_via(v if isinstance(v, str) else str(v), safe)
            l.append(k + "=" + v)
    else:
        for k, v in query:
            k = quote_via(k if isinstance(k, str) else str(k), safe)
            if isinstance(v, str):
                l.append(k + "=" + quote_via(v, safe))
            else:
                try:
                    x = len(v)
                except TypeError:
                    l.append(k + "=" + quote_via(str(v), safe))
                else:
                    for elt in v:
                        l.append(k + "=" + quote_via(elt if isinstance(elt, str) else str(elt), safe))
    return "&".join(l)


def splitquery(url):
    path, delim, query = url.rpartition("?")
    if delim:
        return path, query
    return url, None


def splittype(url):
    i = url.find(":")
    if i > 0 and all([c in scheme_chars for c in url[:i]]):
        return url[:i].lower(), url[i + 1:]
    return None, url
