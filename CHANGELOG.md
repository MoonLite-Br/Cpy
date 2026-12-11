# Changelog

## 1.13.7

### Release
- Version bump for a clean, full CI artifact set (Linux x86_64 / arm64, Termux aarch64, `.deb` amd64 / arm64).
- README + packaging docs updated for GitHub Releases assets and TUR (`pkg install cpy-lang`).
- Continues 1.13.1 fixes: **aotc** links `-lz` when zlib is enabled; shell scripts stay executable in git.

### Notes
- Source extension remains **.cpi** (`.cpy` still accepted). Binary name remains `cpy`.
- Termux User Repository package name is **`cpy-lang`** (avoids name clash); binary is still `cpy`.

## 1.13.1

### Fixes
- **aotc**: link `-lz` when the runtime was built with zlib (fixes AOT CI `inflateEnd` / `crc32` undefined refs).
- Shell scripts marked executable in git (`run_tests.sh`, `install.sh`, …).

### Packaging
- Clean release tag with Linux x86_64, Termux aarch64 binaries and `.deb` amd64/arm64.
- Source extension remains **.cpi** (`.cpy` still accepted).

## 1.13.0-dev (M7)


### Packaging / naming
- Source file extension renamed **.cpy → .cpi** (avoids name collision with other tools).
- Binary name remains `cpy`. Both `.cpi` and legacy `.cpy` are accepted by the interpreter.
- No package manager named "cpm" is present in this tree.

### Other
- See prior 1.12.0 notes for arbitrary-precision ints and performance work.
- CI builds Linux x86_64, arm64, Termux aarch64, and produces `.deb` packages on tags.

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
