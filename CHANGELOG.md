# Changelog

## 1.14.1

- **Binary multi-call `cpm`:** when the executable is named/linked as `cpm`, it runs `cpm.cli` (same as `cpy -m cpm.cli`). Prebuilt Termux/Linux binaries can expose `cpm` via `ln -sf cpy $PREFIX/bin/cpm` without a separate script.

## 1.14.0

- **Only `.cpi` is loaded now.** `import foo` ignores `foo.py`/`foo.cpy`, and the ModuleNotFoundError tells you to rename the file. Running a `.py`/`.cpy` script prints a warning.
- **Coloured diagnostics** (like Python 3.13 / Node): tracebacks with source lines, `[Previous line repeated N more times]`, and
  SyntaxError with the offending line and a caret (`^`) at the column. Honours `NO_COLOR`, `FORCE_COLOR`, `--color[=always|never|auto]`, `--no-color`.
- **CLI:** `-v` is now an alias of `-V`/`--version`; `-vv`/`--info` prints build info (compiler, OpenSSL, zlib, VM, licence). Richer `-h` (usage, options, examples, environment); REPL banner and coloured prompts; clear errors for missing files / directories.
- `urllib`: connection errors are `URLError` (`.reason`, `<urlopen error ...>`), `HTTPError` message matches CPython. `t13_net` is hermetic (no dependence on OpenSSL or the network).
- `cpm` is installed by `install.sh`, the .deb and the Termux package (wrapper scripts); `python -m cpm.cli` works (`__main__` block added).
- Silenced audited `-Wclobbered` false positives (longjmp) in interp/evalx/gen/builtins/main.
- Sanitizer build (`make debug`, ASan+UBSan) is clean on the whole suite: fixed a signed-shift UB in `<<`, regex depth probe under ASan, crash handler no longer installed under ASan, zlib enabled in the debug target.
- String performance re-measured against CPython: `s = s + x`, `s += x`, f-strings and `find` are at parity or faster; no change needed.

## 1.13.0

cpy is now its own language with Python-*inspired* syntax: **`.cpi`** is the source extension (`.cpi`/`.py` still load),
and 100 % CPython compatibility is no longer a goal (see `docs/cpi.md`).

### New
- **`cpm`** package manager (`tools/cpm`, `docs/CPM.md`): `cpi.json` manifests, semver ranges, `github:` / `url:` / `path:`
  dependencies, static JSON registries (local dir or https), backtracking resolver, `cpi.lock`, sha256-verified downloads,
  safe extraction, `new` / `test` / `build` / `pack` / `publish` / `yank`, offline cache.
- **Cycle collector** (`src/gc.c`): reference cycles of lists, dicts, sets, instances, functions, bound methods and closure
  environments are reclaimed; `gc.collect()` is real. `CPY_GC_STRESS=N` for testing.
- **`ffi`**: call C shared libraries (`dlopen`/`dlsym`) without libffi; `sqlite3` is implemented on top of it (DB-API 2.0).
- **Diagnostics**: tracebacks show source lines, collapse repeated frames, use colour on a tty; CPython-style `SyntaxError`;
  a segfault prints where in the script it happened.
- **Language**: `complex` and `4j` literals, `cmath`; `hash()` honours `__hash__`; `math` raises `OverflowError` like CPython.
- **Stdlib** (written in cpy): `re` (own regex engine), `hashlib`, `hmac`, `zlib`, `gzip`, `zipfile`, `tarfile`, `struct`,
  `base64`, `binascii`, `os`, `subprocess`, `shutil`, `tempfile`, `pathlib`, `io.BytesIO`, `socket` additions, `urllib`
  (binary-safe HTTP(S) client with proxies, redirects, gzip, `download()`), `datetime`, `calendar`, `fractions`,
  `statistics`, `csv`, `logging`, `uuid`, `argparse`, `unittest`, `textwrap`, `pprint`, `shlex`, `fnmatch`, `glob`,
  `secrets`, `timeit`, `sqlite3`, `gc`, `ffi`, and more. Native helpers: OpenSSL digests/HMAC/PBKDF2, zlib.
- Interpreter: `cpi_modules/cpi.pth` import paths, `-m MODULE`, `-c CODE args`, real `sys.executable`, binary file I/O.
- Conformance suite (`tools/run_conf.py`, 189 probes vs CPython): 78 % -> 90.5 %.

## 1.12.0

### Language / runtime
- **Arbitrary-precision integers.** `int` no longer raises `OverflowError` at 2**63: results are promoted to a
  big int (`src/bigint.c`) and demoted back when they fit. Supported everywhere an int is: `+ - * // % ** << >> & | ^ ~`,
  `/` (correctly rounded), `divmod`, 3-arg `pow`, comparisons/equality/hash against ints and floats, `int()`/`float()`/
  `round()`/`abs()`, `hex/bin/oct`, `%d`/`%x`/`format()`, literals of any length, `math.gcd/lcm/factorial/comb/perm/isqrt/
  floor/ceil/trunc`, `sum`, `sorted`, dict/set keys. CPython-identical results (differentially fuzzed).
- **`MemoryError`** is now a real, catchable exception. Allocation failure inside `try` raises it instead of aborting;
  oversized `list * n`, string concat and buffer growth are bounds-checked (`int` length overflows fixed).
- Number literals of any length (the lexer silently truncated literals longer than 120 digits).
- `float` repr now picks the shortest round-tripping digits exactly like CPython (e.g. `2.0**-97`).
- `sum()` of floats uses compensated summation like CPython 3.12 (`sum([0.1]*10) == 1.0`).
- `%x` / `%o` / `format(x, "x")` of negative ints print `-ff` (they printed two's complement); `%`-format and `format` no
  longer truncate at a fixed buffer; `int/int` true division is correctly rounded beyond 2**53.
- `x, y = obj` on a non-iterable raises CPython's `cannot unpack non-iterable int object`.
- `math.gcd(INT64_MIN, x)`, `math.isqrt` near 2**63 and `math.floor/ceil/trunc` of huge floats no longer overflow.
- New: `math.lcm`, `math.comb`, `math.perm`.

### Performance
- `sorted`/`list.sort`: stable LSD radix sort for int/float keys, memcmp merge sort for strings, run-aware generic
  merge sort; exception-safe (a failing `key=`/`<` frees all temporaries). 3-5x faster, faster than CPython.
- VM: `a, b = b, a+b` and `for k, v in ...` compile to native `UNPACK`/`TAKE` instructions (3x on swaps/unpacking).
- `enumerate`/`zip` reuse the result tuple when the previous one is unreferenced (CPython's trick): 2-3x.
- `sum()` fast int/float phases, bulk `list * n`, ASCII fast paths for `str.upper/lower/swapcase` and string creation,
  set `& | - ^` reuse stored hashes and pre-size the result.

### Notes
- The AOT unboxed tier (`aotc`) is int64-only by design and still raises `OverflowError` where the interpreter promotes.
- `range(2**70)` and indexing with a big int raise `OverflowError` / `IndexError` (as for any value outside a machine int).
