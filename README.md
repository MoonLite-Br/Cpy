<p align="center">
  <img src="assets/banner.svg" alt="cpy — Python syntax, C speed" width="100%"/>
</p>

<p align="center">
  <strong>Python-compatible syntax. From-scratch C interpreter. One binary.</strong><br/>
  Classes, generators, async, networking — no CPython, no GC pauses, Termux-ready.
</p>

<p align="center">
  <a href="https://github.com/MoonLite-Br/Cpy/actions"><img src="https://img.shields.io/github/actions/workflow/status/MoonLite-Br/Cpy/build.yml?style=flat-square&label=CI" alt="CI"/></a>
  <img src="https://img.shields.io/badge/version-1.13.7-4B8BBE?style=flat-square" alt="version"/>
  <img src="https://img.shields.io/badge/license-MIT-7BC4A0?style=flat-square" alt="license"/>
  <img src="https://img.shields.io/badge/language-C-555555?style=flat-square" alt="language"/>
  <img src="https://img.shields.io/badge/platform-Linux%20%7C%20Termux%20%7C%20macOS-5B9FD4?style=flat-square" alt="platform"/>
</p>

---

## Why cpy?

| | CPython | **cpy** |
|---|---|---|
| Implementation | Large C + huge stdlib | ~10k lines of portable C |
| Dependencies | Build toolchain + many libs | `cc` + `make` (OpenSSL optional) |
| Binary | System install | **Single static-friendly binary** |
| Local variables | Dict lookup | **Resolved to array slots at parse time** |
| Method calls | Dict lookup each time | **Inline method-dispatch cache** (1.11+) |
| Generators | Frame objects | **Userspace stack switch** (ucontext / sigaltstack) |
| Target | Desktops & servers | **PC, server, and phone (Termux)** |

On the benchmarks in `bench/` and `tests/`, tight loops, string building, list/dict work and attribute access are typically **1.2×–50× faster** than CPython 3.12. Call-heavy recursion (`fib(30)`) is about on par. cpy is not a JIT — it will not beat PyPy — but for scripts, glue, and small tools it is fast, small, and simple to ship.

## Quick start

```bash
# Debian/Ubuntu
sudo apt install build-essential libssl-dev   # libssl-dev optional (HTTPS)

# Termux
pkg install clang make openssl

git clone https://github.com/MoonLite-Br/Cpy.git
cd Cpy
./install.sh          # → cpy on your PATH
# or just: make && ./bin/cpy
```

```bash
cpy                     # interactive REPL
cpy script.cpi          # run a file (.cpi or .py)
cpy -c 'print(1 + 2)'
cpy --version
```

### Prebuilt binaries & packages (GitHub Releases)

From [Releases](https://github.com/MoonLite-Br/Cpy/releases/tag/v1.13.7):

| Asset | Platform |
|-------|----------|
| `cpy-linux-x86_64.bin` | Linux x86_64 |
| `cpy-linux-arm64.bin` | Linux aarch64 |
| `cpy-termux-arm64.bin` | Termux Android aarch64 (NDK) |
| `cpy_1.13.7-1_amd64.deb` | Debian/Ubuntu amd64 |
| `cpy_1.13.7-1_arm64.deb` | Debian/Ubuntu arm64 |

```bash
# Termux (recommended binary)
curl -LO https://github.com/MoonLite-Br/Cpy/releases/download/v1.13.7/cpy-termux-arm64.bin
chmod 700 cpy-termux-arm64.bin
mv cpy-termux-arm64.bin $PREFIX/bin/cpy
cpy --version

# Debian/Ubuntu
curl -LO https://github.com/MoonLite-Br/Cpy/releases/download/v1.13.7/cpy_1.13.7-1_amd64.deb
sudo dpkg -i cpy_1.13.7-1_amd64.deb
```

### Termux: `pkg install cpy-lang` (TUR)

Package name is **`cpy-lang`** (binary remains `cpy`) via the [Termux User Repository](https://github.com/termux-user-repository/tur). After TUR is configured:

```bash
pkg install cpy-lang
cpy --version
```

See [packaging/README.md](packaging/README.md) and [TUR PR #3228](https://github.com/termux-user-repository/tur/pull/3228).

## Example

```python
from collections import Counter

class Greeter:
    def __init__(self, name):
        self.name = name
    def greet(self):
        return f"Hello, {self.name}!"

for who in ["world", "cpy"]:
    print(Greeter(who).greet())

def fib():
    a, b = 0, 1
    while True:
        yield a
        a, b = b, a + b

print([n for _, n in zip(range(10), fib())])
print(Counter("mississippi").most_common(2))
```

More samples in [`examples/`](examples/): algorithms, classes, word count, fib.

## Architecture

<p align="center">
  <img src="assets/architecture.svg" alt="cpy pipeline: source → parse → resolve → tree-walk / VM → runtime" width="100%"/>
</p>

1. **Lexer / parser** — builds an AST from Python-like source  
2. **Resolver** — binds locals to fixed slots (no per-access dict lookup)  
3. **Execution** — tree-walker by default; optional register bytecode VM on hot functions  
4. **Runtime** — refcounted values, generators via userspace stack switch, method-call cache, built-in modules embedded in the binary  

## Features

**Language**
- Classes with multiple inheritance and C3 MRO  
- `@decorator`, `@property` / `@staticmethod` / `@classmethod`  
- `*args` / `**kwargs` / keyword-only parameters  
- Generators: `yield`, `yield from`, `.send` / `.throw` / `.close`  
- List / set / dict / generator comprehensions  
- f-strings (including `f"{x=}"`), walrus `:=`, star-unpacking  
- `with` (multiple managers), `try` / `except` / `else` / `finally`  
- Packages and relative imports  
- `async` / `await` with a cooperative asyncio-style event loop  

**Types**
- `int` (arbitrary precision) · `float` · `str` (UTF-8) · `bool`  
- `list` · `tuple` · `dict` · `set` · `frozenset` · `range`  

**Batteries (in-binary)**  
`math` · `random` · `time` · `sys` · `os` / `os.path` · `pathlib` · `collections` · `itertools` · `functools` · `operator` · `heapq` · `bisect` · `string` · `json` · `re` · `hashlib` · `hmac` · `zlib` · `gzip` · `tarfile` · `zipfile` · `subprocess` · `shutil` · `socket` · `urllib` · `ssl` (when OpenSSL is present) · `asyncio`

**Extras**
- REPL with multi-line blocks and persistent state  
- Tracebacks with file / line / function  
- `read("file")` / `write("file", text)` conveniences  
- Optional AOT path under [`selfhost/`](selfhost/) (compile numeric cpy → native via generated C)  
- Benchmarks in [`bench/`](bench/)  

## What's new in 1.13.7

- Clean release tag with full CI artifact matrix (Linux x86_64/arm64, Termux aarch64, `.deb` amd64/arm64).  
- Docs for TUR package **`cpy-lang`** (`pkg install cpy-lang`).  
- Includes 1.13.1 fixes: **aotc** links `-lz`; scripts executable in git.  

Full list: [CHANGELOG.md](CHANGELOG.md).

## Install options

```bash
./build.sh              # build only → bin/cpy
./install.sh            # build + install to $PREFIX/bin, /usr/local/bin, or ~/bin
make                    # same as build
make debug              # AddressSanitizer + UBSan binary → bin/cpy-asan
make test               # full test suite
```

### Debian / Ubuntu / Termux package (`.deb`)

```bash
# build package
./scripts/build-deb.sh 1.13.7

# install
sudo dpkg -i build/cpy_1.13.7-1_*.deb    # Debian/Ubuntu
# Termux:
dpkg -i build/cpy_1.13.7-1_*.deb
```

Tagged releases (`git tag v1.13.7 && git push --tags`) publish `.deb` and binaries via GitHub Actions. See [`packaging/README.md`](packaging/README.md).

HTTPS: if OpenSSL headers/libs are installed, `make` enables them automatically. Without them, cpy still builds; `http://` works, `https://` reports a clear error.

## CLI

```
cpy [options] [script.cpi [args...]]
cpy -c "code"

  -c CODE       run CODE and exit
  -i            force REPL
  --no-vm       tree-walker only (or CPY_NOVM=1)
  -h, --help
  -V, --version

Module search path: CPY_PATH=dir1:dir2
```

## Differences from CPython

| Area | cpy behavior |
|------|----------------|
| `int` | arbitrary precision: int64 fast path, transparently promoted to a big int on overflow (`range()`, indexing and `chr()` still need machine-sized ints → `OverflowError`/`IndexError`). The AOT unboxed tier stays int64-only and raises `OverflowError` |
| Bytes | no `bytes` / `bytearray` |
| Numbers | no `complex` |
| Syntax | no `match` / `case` |
| Objects | no `__slots__`; metaclasses limited to 3-arg `type(...)` |
| Concurrency | cooperative `async` only (no OS threads for user code) |

Syntax that *is* shared is exercised against CPython 3.12 in the test suite (`tests/compare_python.sh`). Full notes: [docs/language.md](docs/language.md).

## Project layout

```
src/              interpreter (C)
lib/              stdlib modules (.cpi), baked into the binary
docs/             language, builtins, internals, VM
examples/         sample programs
tests/            conformance + VM + net + async suites
bench/            microbenchmarks
selfhost/         cpy-in-cpy interpreter + AOT compiler sketch
tools/            gen_stdlib.sh
assets/           logos / diagrams (banner.svg, logo.svg, architecture.svg)
.github/          CI (Linux x86_64/arm64, Termux NDK, .deb packaging)
```

## Tests

```bash
make test
make debug && CPY=./bin/cpy-asan ASAN_OPTIONS=detect_leaks=0 ./run_tests.sh
./selfhost_test.sh          # native vs self-hosted interpreter
./aot_test.sh               # AOT smoke tests
./parser_test.sh            # parser edge cases
```

## License

[MIT](LICENSE) © 2026 moonlite-admin

---

<p align="center">
  <img src="assets/logo.svg" alt="cpy" width="72"/>
</p>
