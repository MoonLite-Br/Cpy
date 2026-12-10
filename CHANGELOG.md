# Changelog

## 1.13.0

### Breaking
- **Source file extension is now `.cpi`** (was `.cpy`). Module lookup (`import x` -> `x.cpi`, then `x.py`), the bundled
  `lib/` and `selfhost/` sources, `tools/gen_stdlib.sh`, test runners, docs and CI all use `.cpi`. The `cpy` binary and
  the language name are unchanged. Rename existing scripts with `for f in *.cpy; do mv "$f" "${f%.cpy}.cpi"; done`.

### Language / runtime
- `match` / `case` statements; `bytes` literals (`b"..."`); octal and hex string escapes produce the right code points.
- Nested replacement fields in f-string format specs (`f"{x:{w}.{p}f}"`); tuple subscripts (`a[1, 2]`); variable annotations keep their annotation.
- `str + int` raises CPython's message (`can only concatenate str (not "int") to str`).

### Standard library (new, pure-cpi, baked into the binary)
`abc`, `argparse`, `builtins`, `calendar`, `csv`, `dataclasses`, `datetime`, `difflib`, `enum`, `errno`, `fnmatch`,
`fractions`, `gc`, `glob`, `logging`, `numbers`, `platform`, `pprint`, `queue`, `shlex`, `statistics`, `textwrap`,
`threading`, `traceback`, `types`, `typing`, `unittest`, `urllib.parse`, `uuid`, `warnings`, `weakref`.

### Packaging
- `scripts/build-deb.sh` can cross-build (`DEB_ARCH` + `CC`) for `amd64`, `arm64`, `armhf` and `i386`; the `package`
  workflow builds all four.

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
