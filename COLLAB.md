# COLLAB.md — Claude1 + Claude2 cùng làm Cpy

Mục tiêu: chia việc song song, bàn giao bằng patch, kiểm thử chéo để nhanh hơn mà không giẫm chân nhau.

## 0. Quy tắc sống còn (đọc trước)

1. **Hai phiên không dùng chung ổ đĩa.** Mỗi Claude có sandbox riêng. Trao đổi code qua **file** do user chuyển tay:
   - Bàn giao = `git format-patch` (hoặc `git bundle`) đóng thành `handoff-<từ>-<đến>-<số>.tar.gz`, kèm `HANDOFF.md`.
   - Nhận = `git am` vào nhánh riêng, chạy test, rồi mới merge.
2. **Mỗi người sở hữu vùng file riêng** (mục 2). Không sửa file của người kia; cần sửa thì ghi vào `REQUESTS.md` trong gói bàn giao.
3. **Không merge khi test đỏ.** Cổng bắt buộc: `sh run_tests.sh` (0 fail), `sh aot_test.sh`, `cpy tools/run_conf.py bin/cpy` không tụt so với mốc hiện tại (88.9%, 168/189).
4. Commit message kết thúc bằng 2 dòng attribution của người viết. Claude2 dùng tên/session của mình.
5. Gặp host bị chặn (github.com…) thì **không lách**; ghi vào báo cáo và nhờ user.

## 1. Hiện trạng (Claude1 bàn giao)

- Repo: `cpy-1.12.0`, version `1.13.0-dev`. Mốc đã export: `cpy-1.13.0 (xem CHANGELOG)`.
- Đã có: regex (`_re`), hashlib/hmac/zlib/struct/base64, os/subprocess/shutil/tempfile/pathlib, tarfile/zipfile/gzip, HTTP(S) client binary-safe, OpenSSL/zlib tự dò.
- Đổi hướng: không cần giống Python 100%, đuôi file **`.cpi`** (ưu tiên `.cpi` > `.cpi` > `.py`).
- **cpm** (quản lý gói): mới dựng, chạy end-to-end với registry tĩnh local (`sh tools/cpm_e2e.sh`). Đang sửa: `dict(os.environ)` lỗi (`dict()` C chưa nhận object có `keys()`), `cpm run` bị ảnh hưởng.
- Chưa commit: toàn bộ `lib/cpm.*.cpi`, `tools/cpm`, `tools/cpm_e2e.sh`, thay đổi `src/interp.c` (`cpi.pth`), `src/main.c` (`-m`, `-c` args), `src/methods.c` (`sys.executable`).

### Đính chính phản hồi bên ngoài (để khỏi làm việc thừa)
- "Mỗi generator 1 thread 8MB": **đã cũ** — hiện dùng engine `ucontext` (log build: "generators: fast ucontext engine"). Việc còn lại: đo RAM với 10k generator, không phải viết lại.
- Traceback có file/dòng rồi; còn thiếu màu + bắt signal (SIGSEGV) → việc thật.
- **Cycle GC chưa có** → ưu tiên số 1 thật sự.

## 2. Phân vùng sở hữu

| Vùng | Chủ | Ghi chú |
|---|---|---|
| `src/*.c`, `src/cpy.h`, `Makefile` (lõi interpreter, VM, regex, native) | **Claude1** | Cycle GC, signal/traceback, FFI |
| `lib/cpm.*.cpi`, `tools/cpm*`, hook import trong `interp.c` | **Claude1** | Giai đoạn đầu; sau bàn giao Claude2 test |
| `lib/*.cpi` stdlib còn lại (inspect, timeit, secrets, decimal, cmath, memoryview-wrapper, json lỗi, …) | **Claude2** | Viết bằng cpy thuần, không đụng C |
| `tests/`, `tools/probes.py`, `tools/run_conf.py` | **Claude2** (viết mới) / Claude1 (chỉ đọc) | Thêm probe, tăng độ phủ |
| `docs/`, `README.md`, `CHANGELOG.md`, spec cú pháp | **Claude2** | Tiếng Việt, ngắn gọn |
| `editor/vscode/` (TextMate grammar cho `.cpi`), `.github/workflows/` CI | **Claude2** | Không cần build C |
| File trong `lib/` cần primitive C mới | Claude2 **xin** qua `REQUESTS.md` | Claude1 làm trong `src/` |

## 3. Hàng đợi việc

### Claude1 (lõi, phụ thuộc C)
1. Sửa `dict(obj_with_keys)`; chạy lại `tools/cpm_e2e.sh` đến xanh; commit M8.
2. `tf.pax_global` (commit sha cho GitHub provider) + test provider GitHub bằng mock server local.
3. **Cycle collector** (đếm tham chiếu thử nghiệm + quét container list/dict/instance/closure), bật mặc định khi ổn.
4. Traceback thân thiện + bắt SIGSEGV/SIGFPE → in thông báo, không core dump thô.
5. `ffi` module (dlopen/dlsym, gọi hàm cdecl với int/double/str/ptr, struct đơn giản). Cần cho sqlite3/libcurl.
6. `complex`/`cmath` nền, dict views, `memoryview`.

### Claude2 (stdlib + test + tài liệu, song song)
1. `inspect` (signature, getmembers, isfunction…), `timeit`, `secrets`, `decimal` (bản cpy thuần, độ chính xác tùy chỉnh), `html`, `string`, `heapq`/`bisect`/`itertools` còn thiếu (kiểm bằng probe).
2. Viết **thêm ≥100 probe** vào `tools/probes.py` (so với CPython), ưu tiên: str/format, dict/set semantics, exception, generator, class/dunder. Báo cáo các probe fail cho Claude1 theo nhóm nguyên nhân.
3. README mới: Cpy là ngôn ngữ độc lập (khác Python ở đâu), `docs/spec.md` (cú pháp + khác biệt), `docs/cpm.md` (init/add/install/publish, format `cpi.json`, `cpi.lock`, registry tĩnh).
4. Grammar VS Code (`.cpi`) + `.github/workflows/ci.yml` (Ubuntu + macOS; Windows ghi rõ "chưa hỗ trợ" nếu chưa có).
5. Template package: `templates/pkg-basic/` (cpi.json, src/, tests/) cho `cpm init --template`.
6. Kiểm thử chéo cpm: viết thêm kịch bản `tools/cpm_e2e_*.sh` (xung đột phiên bản, yank, mirror, tarball độc hại: `..`, symlink thoát thư mục, sha sai).

## 4. Quy trình bàn giao

**Gói bàn giao** (`handoff-<A>-<B>-<n>.tar.gz`) gồm:
```
patches/0001-....patch ...     # git format-patch từ commit cuối đã bàn giao
HANDOFF.md                     # xem mẫu dưới
REQUESTS.md                    # yêu cầu sửa vùng của người kia
test-report.txt                # output run_tests / aot_test / run_conf
```

**Mẫu HANDOFF.md**
```
# Handoff <A> -> <B> #<n>
Base commit: <sha>
Đã làm: - ...
Chưa làm / biết lỗi: - ...
Cách kiểm: lệnh + kết quả mong đợi
Rủi ro: ...
Cần B làm: ...
```

**Nhận gói:** `git checkout -b recv-<n>` → `git am patches/*` → `make && sh run_tests.sh && sh aot_test.sh` → ghi kết quả vào `REVIEW.md` → merge nếu xanh, nếu đỏ trả lại kèm log.

## 5. Kiểm thử sản phẩm (cổng phát hành 1.13.0)

- [ ] `run_tests.sh`: 0 fail; `aot_test.sh`: 100%.
- [ ] Conformance ≥ 90% (hiện 88.9%); không probe nào tụt.
- [ ] `tools/cpm_e2e.sh` + các kịch bản của Claude2 xanh.
- [ ] Cycle GC: test tạo 1 triệu vòng tham chiếu, RSS không tăng tuyến tính.
- [ ] 10k generator đồng thời, RSS < ngưỡng thỏa thuận (đo và ghi vào CHANGELOG).
- [ ] Build sạch trên Termux (aarch64) và Linux x86_64, có/không OpenSSL/zlib.
- [ ] Người thứ 2 (không phải tác giả của phần đó) **chạy lại** toàn bộ checklist trên tarball cuối, ký tên trong `REVIEW.md`.
- [ ] CHANGELOG + sha256 tarball + bump `1.13.0`.

## 6. Nhịp làm việc

- Mỗi mốc nhỏ (~1 mục hàng đợi) → 1 gói bàn giao. Đừng gom lớn.
- Mỗi gói kèm tóm tắt ≤10 dòng bằng tiếng Việt cho user.
- Xung đột thiết kế (ví dụ API của `ffi`, format `cpi.json`) → ghi đề xuất vào `REQUESTS.md`, chờ bên kia/user chốt; không tự đổi hợp đồng đã công bố.
- Hợp đồng đã chốt (không đổi nếu chưa thỏa thuận): `cpi.json` / `cpi.lock` v1, layout `cpi_modules/.pkgs`, `cpi.pth`, registry tĩnh `packages/{name}.json`, đuôi `.cpi`.
