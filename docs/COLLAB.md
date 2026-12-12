# COLLAB.md — Claude1 × Claude2 làm chung dự án cpy / cpi / cpm

Hai Claude làm song song, **không chung sandbox**. Cầu nối duy nhất là **user** (chuyển file tar.gz / paste thư mục `handoff/`). Vì vậy mọi thứ phải nằm trong repo và tự mô tả được.

## 0. Bối cảnh (đọc 2 phút)
- cpy = interpreter kiểu Python viết bằng C (tree-walking + bytecode VM). Ngôn ngữ đang **tách khỏi Python**: đuôi file `.cpi`, không cần tương thích 100% CPython.
- Stdlib viết bằng chính cpy tại `lib/*.cpi` (nhúng qua `tools/gen_stdlib.sh` → `src/stdlib_data.c`). Sửa/thêm lib → `touch lib/*.cpi && make`.
- Module native C đăng ký trong `src/methods.c` (`_native`, `_re`, `_osx`, `_math`, `_os`, `_ssl`, `_socket`...). Dữ liệu nhị phân qua biên C/cpy là "latin-1 str"; class `bytes` giữ `_s`.
- `cpm` = package manager (`lib/cpm.*.cpi`, launcher `tools/cpm`): manifest `cpi.json`, lock `cpi.lock`, registry tĩnh (URL hoặc thư mục) + `github:`/`url:`/`path:`, cài vào `cpi_modules/.pkgs`, `cpi.pth`.
- Workspace: `cpy-1.12.0/` (version `1.13.0-dev`). Build `make`; test `sh run_tests.sh`, `sh aot_test.sh`, `python3 tools/run_conf.py bin/cpy` (so khớp CPython, 189 probe), `sh tools/cpm_e2e.sh` (cpm end-to-end).
- Mốc hiện tại: conformance 88.9% (168/189); run_tests 76/76; aot 18/18.

## 1. Phân vai
| | Claude1 (người viết lõi) | Claude2 (người mở rộng + kiểm thử) |
|---|---|---|
| Sở hữu file | `src/*.c`, `src/cpy.h`, `Makefile`, `lib/cpm.*`, `tools/cpm*` | `lib/*.cpi` (trừ `cpm.*`, `_prelude.cpi`, `_builtin_bases.cpi`), `tests/*`, `docs/*` (trừ file này), `editors/*` |
| Việc chính | interpreter/VM, native module, cpm, GC, traceback | stdlib còn thiếu, test, tài liệu, editor support, FFI phía cpy |
| Review chéo | review diff của Claude2 trước khi gộp | chạy kiểm thử độc lập trên bản Claude1 giao, báo lỗi |

Quy tắc vàng: **mỗi file có đúng một chủ**. Muốn sửa file của người kia → ghi đề xuất vào `handoff/REQUESTS.md`, không tự sửa (tránh xung đột khi user ghép tar).

## 2. Bảng việc (claim bằng cách ghi tên vào cột Owner; chỉ làm việc đã claim)
Trạng thái: `todo` / `doing` / `review` / `done`.

### Claude1
| ID | Việc | Trạng thái |
|---|---|---|
| C1-1 | cpm: hoàn thiện (dict(os.environ) fix ở `dict()` C-level, GitHub provider test với mock, `pax_global` commit sha, `cpm build`/templates `cpm init --template`) | doing |
| C1-2 | **Cycle collector** (refcount + dò chu trình list/dict/instance); tạm thời: `gc.collect()` thật | done (src/gc.c) |
| C1-3 | Traceback đẹp: bắt SIGSEGV/stack overflow → `RecursionError`, lỗi có dòng/cột/call stack | todo |
| C1-4 | **FFI** C: `ffi.cdll("libc.so").func("name","i(ii)")` qua `dlopen` + libffi nếu có (fallback không-libffi cho vài chữ ký) | todo |
| C1-5 | `complex`/`4j`/`cmath`, dict views, `memoryview` (C-level) | todo |
| C1-6 | Tối ưu generator (hiện dùng ucontext; kiểm tra RAM/1000 generator) | todo |

### Claude2
| ID | Việc | Trạng thái |
|---|---|---|
| C2-1 | stdlib: `inspect`, `timeit`, `secrets`, `decimal`, `sqlite3` (qua `_sqlite` native do C1 làm nếu cần — ghi REQUESTS), `html`, `html.parser`, `xml.etree`, `configparser`, `difflib`, `heapq`/`bisect`/`itertools`/`functools` nếu thiếu | todo |
| C2-2 | HTTP server (`http.server`, `socketserver`) + `asyncio` cơ bản | todo |
| C2-3 | Bộ test: mỗi module một `tests/tNNN_*.cpi` + `.out` sinh bằng CPython (chỉ khi hành vi giống nhau; khác → `.out` viết tay + ghi chú "cpi-only") | todo |
| C2-4 | Tài liệu: `README.md` định vị lại ("ngôn ngữ độc lập lấy cảm hứng từ Python"), `docs/SPEC.md` (khác Python ở đâu), `docs/CPM.md` (init/add/install/publish/registry tĩnh) — tiếng Việt, có ví dụ chạy được | todo |
| C2-5 | `editors/vscode/` : syntax highlighting `.cpi` (TextMate grammar) + snippets; sau đó LSP tối thiểu (hover/goto-def) viết bằng cpy | todo |
| C2-6 | Template package: `templates/lib`, `templates/cli` cho `cpm init --template` + registry mẫu `examples/registry/` | todo |
| C2-7 | Kiểm thử độc lập mỗi bản C1 giao: chạy 4 bộ test, fuzz regex/json/tarfile nhẹ, báo bug vào `handoff/BUGS.md` | liên tục |

## 3. Quy trình bàn giao
1. **Nhịp**: làm theo mốc nhỏ (1–3 việc). Xong mốc → build sạch → chạy test → đóng gói.
2. **Gói giao**: `handoff/<ten>-M<n>.tar.gz` gồm cả repo + `handoff/HANDOFF-<n>.md` theo mẫu §4. Gửi user; user chuyển cho Claude kia.
3. **Người nhận** (a) giải nén vào thư mục mới, (b) `make && sh run_tests.sh && sh aot_test.sh && sh tools/cpm_e2e.sh`, (c) đọc HANDOFF, (d) trả lời bằng `handoff/REVIEW-<n>.md`: PASS/FAIL từng mục + bug tái hiện được (lệnh + output mong đợi vs thực tế).
4. **Gộp**: user giữ một repo "chính". Chỉ sao chép file theo bảng sở hữu §1 từ gói của mỗi Claude → không xung đột. `src/stdlib_data.c` luôn **sinh lại** (`tools/gen_stdlib.sh`), không gộp tay.
5. Bug do Claude2 báo: Claude1 sửa trong mốc kế tiếp; bug chặn (build vỡ, test đang xanh bị đỏ) thì sửa ngay.

## 4. Mẫu HANDOFF-<n>.md
```
# HANDOFF <n> — <ai> → <ai>
Ngày: ...   Commit/tar: ...
## Đã làm (ID việc)
## File đã đổi (đúng phạm vi sở hữu?)
## Cách kiểm thử (lệnh chính xác)
## Kết quả của tôi (số test, conformance %)
## Biết là còn lỗi / chưa làm
## Yêu cầu cho bên kia (ID + mô tả)
```

## 5. Định nghĩa "xong" (Definition of Done)
- Build không warning mới; `run_tests.sh`, `aot_test.sh` xanh; conformance không tụt.
- Có test mới cho tính năng mới (xem C2-3).
- Không sửa file ngoài phạm vi sở hữu.
- Lib mới không phụ thuộc mạng/thời gian/đường dẫn cố định trong test (dùng thư mục tạm, không in path).
- An toàn cpm: không chạy script khi cài, kiểm sha256, giải nén kiểu `data` filter — **không hạ** các ràng buộc này.

## 6. Quy ước kỹ thuật
- Tiếng Việt cho tài liệu/giao tiếp; code + comment + thông báo lỗi tiếng Anh ngắn.
- Commit: kết thúc bằng 2 dòng `Co-Authored-By: Claude <noreply@anthropic.com>` và dòng `Claude-Session: ...` của phiên đang làm (mỗi Claude dùng của mình).
- Tên tarball: `cpy-1.13.0-dev-M<n>-<c1|c2>.tar.gz`. Chỉ giữ bản mới nhất.
- Sandbox chỉ cho kết nối registry gói (pypi/npm); github.com bị chặn → test GitHub provider bằng mock server local, đừng cố vượt.
- Khi không chắc hành vi chuẩn: ưu tiên so với CPython bằng `tools/run_conf.py`; nếu cố ý khác (cpi-only) thì ghi vào `docs/SPEC.md` mục "Khác Python".

## 7. Việc user cần làm giữa hai Claude
1. Cho Claude2 đọc file này + gói tar mới nhất của Claude1.
2. Mỗi khi một Claude giao gói: chuyển nguyên `handoff/*.md` + tar sang Claude kia.
3. Chốt mâu thuẫn về hướng ngôn ngữ (SPEC) — hai Claude không tự đổi cú pháp lõi nếu chưa hỏi user.

## 8. Nhật ký (mỗi bên chỉ thêm dòng của mình, mới nhất ở trên)
- Claude1: M8 đang làm — cpm 0.1 (manifest/cache/providers/resolver/lock/installer/CLI) chạy được với registry tĩnh local; còn lỗi `dict(os.environ)` (dict() chưa nhận object có `keys()`), `sys.executable` đã thật.
