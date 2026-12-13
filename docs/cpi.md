# cpy là ngôn ngữ độc lập (`.cpi`)

Từ 1.13, cpy **không** hứa chạy được mã CPython bất kỳ. Cú pháp lấy cảm hứng từ Python, nhưng ngôn ngữ, thư viện chuẩn
và hệ package (`cpm`) là của riêng cpy. File nguồn dùng đuôi **`.cpi`** (`.cpi` và `.py` vẫn được nạp để chuyển đổi dần).

## Khác Python ở đâu
| Chủ đề | cpy |
|---|---|
| Bộ nhớ | đếm tham chiếu + bộ thu gom chu trình (`gc.collect()`, `src/gc.c`); không có GIL |
| Generator / async | coroutine userspace (ucontext/sigaltstack), không tốn thread |
| Package | `cpm` + `cpi.json`, chỉ package viết cho cpy; không dùng PyPI/pip |
| Thư viện chuẩn | viết bằng cpy, tập con có chủ đích (`docs/builtins.md`); thêm `ffi`, `cpm` |
| C interop | `ffi` (dlopen) — bọc libcurl, sqlite3, openssl…; ≤6 tham số int + ≤8 float, không callback/struct-by-value |
| Mã C-extension của CPython | không hỗ trợ |
| Chưa có | `decimal`, `memoryview`, dict view sống (`d.keys()` là snapshot), `inspect` đầy đủ, `__traceback__`, `sys._getframe` |

## Còn giống Python
Cú pháp (def/class/lambda/comprehension/f-string/match/walrus/decorator/with/async), số nguyên lớn tùy ý, `complex`,
hầu hết kiểu dựng sẵn và phương thức của chúng. Bộ test đối chiếu `tools/run_conf.py` so với CPython (hiện 90.5%).

## Chuyển từ Python
Đổi đuôi `.py` → `.cpi`; chạy thử, lỗi `ModuleNotFoundError` nghĩa là module đó chưa có trong cpy (xem `docs/builtins.md`
hoặc viết lại bằng `cpm`/`ffi`).
