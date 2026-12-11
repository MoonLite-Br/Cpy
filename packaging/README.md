# Packaging cpy

## User install options (today)

| Method | Command |
|--------|---------|
| From source | `./install.sh` |
| GitHub Releases binary | see [Releases](https://github.com/MoonLite-Br/Cpy/releases) |
| Debian/Ubuntu `.deb` | `sudo dpkg -i cpy_*.deb` (from Releases) |
| Termux binary / `.deb` | `dpkg -i` or install `cpy-termux-arm64.bin` |
| Termux TUR | `pkg install cpy-lang` (package name; binary is `cpy`) |

There is **no** official `apt install cpy` in Debian/Ubuntu main yet. Termux support is via **TUR** ([PR #3228](https://github.com/termux-user-repository/tur/pull/3228)).

## Build a `.deb` locally

```bash
sudo apt install build-essential libssl-dev dpkg-dev   # Debian/Ubuntu
# Termux: pkg install clang make openssl dpkg

./scripts/build-deb.sh 1.13.7
sudo dpkg -i build/cpy_1.13.7-1_*.deb
```

## Publish via GitHub Releases

```bash
git tag v1.13.7
git push origin v1.13.7
```

Workflows `build.yml` + `package.yml` attach:

- `cpy-linux-x86_64.bin`, `cpy-linux-arm64.bin`, `cpy-termux-arm64.bin`
- `cpy_1.13.7-1_amd64.deb`, `cpy_1.13.7-1_arm64.deb`

## Path to `pkg install cpy-lang` (Termux User Repository)

1. Package recipe lives under TUR as **`tur/cpy-lang`** (name avoids clashing with other tools).
2. Upstream source: `https://github.com/MoonLite-Br/Cpy/archive/refs/tags/vVERSION.tar.gz`
3. After the TUR PR merges and packages are published:

```bash
# enable TUR once (see https://github.com/termux-user-repository/tur)
pkg install cpy-lang
cpy --version
```

4. Long-term: optional PR to [termux-packages](https://github.com/termux/termux-packages) for main Termux index.

## Path to `apt install cpy`

1. **GitHub Releases + `.deb`** (done by CI)
2. Own APT repo (GitHub Pages / R2) with `reprepro`
3. Debian mentors / experimental — ITP + sponsor
