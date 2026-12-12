# cpm — trình quản lý package cho cpy (`.cpi`)

Chạy: `tools/cpm <lệnh>` (hoặc `cpy -m cpm.cli <lệnh>`). Chỉ dùng cho package viết cho cpy, không phải PyPI.

## Bắt đầu nhanh
```
cpm init --name app
cpm registry add https://example.com/my-registry     # hoặc thư mục local
cpm add greet            # ghi ^phiên-bản-mới-nhất vào cpi.json, cài vào cpi_modules/
cpm add -D tester@^1.2
cpm add github:owner/repo#v1.0.0
cpm add loc@path:../loc  # liên kết thư mục local (symlink)
cpy main.cpi             # import greet hoạt động luôn (cpi_modules/cpi.pth)
```

## cpi.json
`name, version, description, license, src (thư mục import, mặc định "."), dependencies, devDependencies, cpy (khoảng phiên bản), scripts, bin, files, registries`.
Dependency: khoảng semver (`^ ~ >= x-range ||`), `github:o/r[#ref | #semver:^1]`, `url:https://...tar.gz#sha256=...`, `path:../x`.

## Registry tĩnh
```
packages/<name>.json                    # {name, versions:{ver:{dependencies, cpy, dist:{url,sha256,size}, yanked}}, dist-tags}
packages/<name>/<name>-<ver>.tar.gz
index.json                              # cho `cpm search`
```
Tạo bằng `cpm publish --registry DIR` (trong thư mục package), rồi up cả DIR lên host tĩnh bất kỳ (GitHub Pages…). Version bất biến; `cpm yank name@ver --registry DIR` để ẩn.

## An toàn
- Mọi tarball được kiểm sha256 (registry/lock/`url:`); lệch là dừng.
- Giải nén an toàn (chặn `..`, symlink thoát ra ngoài, device file); không chạy script cài đặt.
- Mặc định chỉ HTTPS (localhost thì được; `CPI_ALLOW_HTTP=1` để ép).
- `cpi.lock` khoá chính xác phiên bản + sha256. `cpm install --frozen` cho CI.

## Lệnh
init, install [--frozen --prod], add [-D], remove, update [pkg], list, tree, why, outdated, search, run, pack, publish, yank, registry, cache, config.

Biến môi trường: `CPI_HOME` (mặc định ~/.cpi), `CPI_REGISTRY`, `GITHUB_TOKEN`, `CPI_OFFLINE=1`, `CPI_ALLOW_HTTP=1`, `CPI_META_TTL`.

## Bố cục cài đặt
`cpi_modules/.pkgs/<name>/` (+`.cpm.json`), `cpi_modules/cpi.pth`, `cpi_modules/bin/<lệnh>`.

## Dự án mới, test, build
```
cpm new mylib --template lib     # lib | app | cli  (có sẵn src/, tests/, cpi.json, README)
cd mylib && cpm test             # chạy tests/test*.cpi (src/ tự nằm trong đường dẫn import)
cpm build                        # test xong thì đóng gói dist/mylib-0.1.0.tar.gz (sha256 in ra)
cpm publish --registry ../reg    # đưa vào registry tĩnh
```
