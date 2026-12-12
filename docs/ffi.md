# ffi — gọi thư viện C từ cpy

```python
import ffi
libm = ffi.load('m')                          # tìm libm.so...; hoặc ffi.CDLL('/path/lib.so'); ffi.CDLL() = chính process
cos = libm.func('cos', 'f64', ['f64'])        # tên, kiểu trả về, kiểu tham số
print(cos(0.0))
libc = ffi.CDLL(); libc.strlen.argtypes = ['str']; libc.strlen.restype = 'u64'   # kiểu ctypes cũng được
with ffi.Buffer(16) as b: b.pack('<I', 7); print(b.unpack('<I'))                  # bộ nhớ native
```
Kiểu: `void i8 u8 i16 u16 i32 u32 i64 u64 f32 f64 ptr str bytes bool` (+ `int long size_t char float double`).
`str` = `char*` (UTF-8), `bytes` = vùng nhớ tạm từ bytes; trả về `ptr` là địa chỉ số nguyên (`ffi.cstring(addr)` để đọc).

Cách hoạt động: dlopen/dlsym + một prototype chung `f(6 int, 8 double)` — int và float dùng thanh ghi độc lập trên x86-64 và AArch64, nên không cần libffi.
Giới hạn: ≤6 tham số nguyên/con trỏ, ≤8 tham số float; không có struct truyền theo giá trị, hàm variadic (printf…), callback.
Ví dụ thật: `lib/sqlite3.cpi` — DB-API 2.0 đầy đủ viết 100% bằng ffi (output giống CPython trên `tests/t101_sqlite3.cpi`).
