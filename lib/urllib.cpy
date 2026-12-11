# lib/urllib.cpy - a minimal, dependency-free HTTP/1.1 client, in the spirit
# of Python's urllib.request but trimmed to what actually fits a scripting
# tool: GET/POST/PUT/DELETE with headers and a body, redirects, and chunked
# or Content-Length responses. https:// works when this cpy binary was
# built with OpenSSL (the default when it's available -- see docs/language.md);
# otherwise it raises ssl.SSLError with instructions to install it.
import socket
import ssl as _ssl


class URLError(Exception):
    pass


class HTTPError(URLError):
    def __init__(self, url, code, msg, headers, body):
        super().__init__(f"HTTP Error {code}: {msg}")
        self.url = url
        self.code = code
        self.msg = msg
        self.headers = headers
        self.body = body


class Response:
    def __init__(self, url, status, reason, headers, body):
        self.url = url
        self.status = status
        self.code = status
        self.reason = reason
        self.headers = headers
        self._raw = body            # latin-1 str: one code point per byte
        self._body = None

    def _text(self):
        if self._body is None:
            t = _l1_to_str(self._raw)
            self._body = t if t is not None else self._raw
        return self._body

    @property
    def content(self):
        return _mk_bytes(self._raw)

    def read(self):
        return self._text()

    def text(self):
        return self._text()

    def json(self):
        import json
        return json.loads(self._text())

    def header(self, name, default=None):
        n = name.lower()
        for k, v in self.headers:
            if k.lower() == n:
                return v
        return default

    def getheader(self, name, default=None):
        return self.header(name, default)

    def info(self):
        return dict(self.headers)

    def getcode(self):
        return self.status

    def geturl(self):
        return self.url

    def __enter__(self):
        return self

    def __exit__(self, *a):
        return False


def _split_url(url):
    if url.startswith("https://"):
        scheme, default_port, rest = "https", 443, url[len("https://"):]
    elif url.startswith("http://"):
        scheme, default_port, rest = "http", 80, url[len("http://"):]
    else:
        raise URLError(f"unsupported URL scheme: {url!r}")
    slash = rest.find("/")
    if slash < 0:
        hostport, path = rest, "/"
    else:
        hostport, path = rest[:slash], rest[slash:]
    if ":" in hostport:
        host, port = hostport.split(":", 1)
        port = int(port)
    else:
        host, port = hostport, default_port
    return scheme, host, port, path


def _recv(sock, n=65536):
    c = sock.recv(n)
    return _str_to_l1(c) if c else ''


def _read_head(sock):
    buf = ""
    while "\r\n\r\n" not in buf:
        chunk = _recv(sock)
        if not chunk:
            break
        buf = buf + chunk
    head, _, rest = buf.partition("\r\n\r\n")
    lines = head.split("\r\n")
    parts = lines[0].split(" ", 2)
    if len(parts) < 2 or not parts[0].startswith("HTTP/"):
        raise URLError("bad HTTP response: " + repr(lines[0][:60]))
    status = int(parts[1])
    reason = parts[2] if len(parts) > 2 else ""
    headers = []
    for line in lines[1:]:
        if not line:
            continue
        name, _, value = line.partition(":")
        headers.append((name.strip(), value.strip()))
    return status, reason, headers, rest


def _hget(headers, name):
    name = name.lower()
    for k, v in headers:
        if k.lower() == name:
            return v
    return None


def _body_chunks(sock, headers, rest, method):
    """Yield the (decoded-transfer, still content-encoded) body as latin-1 str pieces."""
    te = _hget(headers, "transfer-encoding")
    cl = _hget(headers, "content-length")
    if method == "HEAD":
        return
    buf = rest
    if te and "chunked" in te.lower():
        while True:
            while "\r\n" not in buf:
                chunk = _recv(sock)
                if not chunk:
                    return
                buf = buf + chunk
            size_line, _, buf = buf.partition("\r\n")
            size = int(size_line.split(";")[0].strip() or "0", 16)
            if size == 0:
                return
            while len(buf) < size + 2:
                chunk = _recv(sock)
                if not chunk:
                    if buf:
                        yield buf[0:size]
                    return
                buf = buf + chunk
            yield buf[0:size]
            buf = buf[size + 2:]
    elif cl is not None:
        remaining = int(cl)
        if buf:
            piece = buf[0:remaining]
            remaining -= len(piece)
            yield piece
        while remaining > 0:
            chunk = _recv(sock)
            if not chunk:
                raise URLError("incomplete read (%d bytes missing)" % remaining)
            piece = chunk[0:remaining]
            remaining -= len(piece)
            yield piece
    else:
        if buf:
            yield buf
        while True:
            chunk = _recv(sock)
            if not chunk:
                return
            yield chunk


def _decode_encoding(body, headers):
    ce = _hget(headers, "content-encoding")
    if not ce or not body:
        return body
    ce = ce.lower().strip()
    import zlib
    if ce in ("gzip", "x-gzip"):
        return zlib.decompress(_mk_bytes(body), 31)._s
    if ce == "deflate":
        try:
            return zlib.decompress(_mk_bytes(body), 15)._s
        except Exception:
            return zlib.decompress(_mk_bytes(body), -15)._s
    return body


def _no_proxy(host):
    import os
    np = os.environ.get("no_proxy") or os.environ.get("NO_PROXY") or ""
    for ent in np.split(","):
        ent = ent.strip()
        if not ent:
            continue
        if ent == "*" or host == ent:
            return True
        if ent.startswith("*."):
            ent = ent[1:]
        if ent.startswith(".") and (host.endswith(ent) or host == ent[1:]):
            return True
    return False


def _proxy_url(scheme, host):
    import os
    env = os.environ
    p = env.get(scheme + "_proxy") or env.get(scheme.upper() + "_PROXY") or env.get("all_proxy") or env.get("ALL_PROXY")
    if not p or _no_proxy(host):
        return None
    return p


def _tunnel(proxy, host, port, timeout):
    rest = proxy.split("://", 1)[-1].rstrip("/")
    auth = None
    if "@" in rest:
        auth, rest = rest.rsplit("@", 1)
    ph, _, pp = rest.partition(":")
    raw = socket.create_connection((ph, int(pp or 8080)), timeout=timeout)
    lines = ["CONNECT %s:%d HTTP/1.1" % (host, port), "Host: %s:%d" % (host, port)]
    if auth:
        import base64
        from urllib.parse import unquote
        lines.append("Proxy-Authorization: Basic " + base64.b64encode(unquote(auth).encode("utf-8")).decode("ascii"))
    raw.sendall("\r\n".join(lines) + "\r\n\r\n")
    status, reason, hdrs, rest_ = _read_head(raw)
    if status != 200:
        raw.close()
        raise URLError("proxy CONNECT failed: %d %s" % (status, reason))
    return raw


def _connect(scheme, host, port, timeout):
    proxy = _proxy_url(scheme, host)
    if proxy:
        raw = _tunnel(proxy, host, port, timeout)
    else:
        raw = socket.create_connection((host, port), timeout=timeout)
    if scheme == "https":
        try:
            return _ssl.wrap_socket(raw, server_hostname=host)
        except _ssl.SSLError as e:
            raw.close()
            raise URLError(str(e))
    return raw


def _to_l1_body(data):
    if data is None:
        return ""
    if isinstance(data, str):
        return _str_to_l1(data)
    return data._s


def _open(method, url, data, headers, timeout, max_redirects):
    """Send a request, follow redirects, return (url, status, reason, headers, sock, rest)."""
    method = method.upper()
    hdrs = dict(headers) if headers else {}
    lower = {k.lower() for k in hdrs}
    for _ in range(max_redirects + 1):
        scheme, host, port, path = _split_url(url)
        body = _to_l1_body(data)
        lines = [method + " " + path + " HTTP/1.1", "Host: " + (host if port in (80, 443) else host + ":" + str(port))]
        if "connection" not in lower:
            lines.append("Connection: close")
        if body and "content-length" not in lower:
            lines.append("Content-Length: " + str(len(body)))
        if "user-agent" not in lower:
            lines.append("User-Agent: cpy-urllib/1.1")
        if "accept-encoding" not in lower:
            lines.append("Accept-Encoding: gzip, deflate")
        for k, v in hdrs.items():
            lines.append(k + ": " + str(v))
        req = _l1_to_raw("\r\n".join(lines) + "\r\n\r\n" + body)
        s = _connect(scheme, host, port, timeout)
        try:
            s.sendall(req)
            status, reason, resp_headers, rest = _read_head(s)
        except BaseException:
            s.close()
            raise
        if status in (301, 302, 303, 307, 308):
            location = _hget(resp_headers, "location")
            if location:
                s.close()
                if location.startswith("http://") or location.startswith("https://"):
                    url = location
                elif location.startswith("//"):
                    url = scheme + ":" + location
                else:
                    base = scheme + "://" + host + ("" if port in (80, 443) else ":" + str(port))
                    if location.startswith("/"):
                        url = base + location
                    else:
                        url = base + path.rsplit("/", 1)[0] + "/" + location
                if status == 303 or (status in (301, 302) and method == "POST"):
                    method = "GET"
                    data = None
                continue
        return url, status, reason, resp_headers, s, rest, method
    raise URLError("too many redirects")


def request(method, url, data=None, headers=None, timeout=10, max_redirects=5):
    url, status, reason, resp_headers, s, rest, method = _open(method, url, data, headers, timeout, max_redirects)
    try:
        body = "".join(list(_body_chunks(s, resp_headers, rest, method)))
    finally:
        s.close()
    body = _decode_encoding(body, resp_headers)
    resp = Response(url, status, reason, resp_headers, body)
    if status >= 400:
        err = HTTPError(url, status, reason, resp_headers, resp._text())
        err.content = resp.content
        raise err
    return resp


def download(url, path, headers=None, timeout=30, max_redirects=8, progress=None, sha256=None):
    """Stream url to a file; returns the number of bytes written. Writes to path+'.part' then renames."""
    url, status, reason, resp_headers, s, rest, method = _open("GET", url, None, headers, timeout, max_redirects)
    if status >= 400:
        try:
            body = "".join(list(_body_chunks(s, resp_headers, rest, method)))
        finally:
            s.close()
        raise HTTPError(url, status, reason, resp_headers, _l1_to_str(body) or body)
    total = _hget(resp_headers, "content-length")
    total = int(total) if total else None
    enc = _hget(resp_headers, "content-encoding")
    tmp = path + ".part"
    written = 0
    h = None
    if sha256 is not None:
        import hashlib
        h = hashlib.sha256()
    try:
        with open(tmp, "wb") as f:
            if enc:
                body = _decode_encoding("".join(list(_body_chunks(s, resp_headers, rest, method))), resp_headers)
                pieces = [body]
            else:
                pieces = _body_chunks(s, resp_headers, rest, method)
            for piece in pieces:
                b = _mk_bytes(piece)
                f.write(b)
                if h is not None:
                    h.update(b)
                written += len(piece)
                if progress is not None:
                    progress(written, total)
    finally:
        s.close()
    if h is not None and h.hexdigest() != sha256.lower():
        import os
        os.unlink(tmp)
        raise URLError("sha256 mismatch for %s: expected %s, got %s" % (url, sha256, h.hexdigest()))
    import os
    os.rename(tmp, path)
    return written


def get(url, headers=None, timeout=10):
    return request("GET", url, headers=headers, timeout=timeout)


def post(url, data="", headers=None, timeout=10):
    return request("POST", url, data=data, headers=headers, timeout=timeout)


def urlopen(url, data=None, timeout=10):
    method = "POST" if data is not None else "GET"
    return request(method, url, data=data, timeout=timeout)
