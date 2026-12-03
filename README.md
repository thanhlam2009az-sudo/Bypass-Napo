# ZakaNoKey — NAPO-ESP-FF-DS (bỏ key)

Bundle ID đích: `kgf.napo.vip.ff.ds`

## App này khó ở đâu

Bản IPA bạn gửi đã bị obfuscate (kiểu QBL):

- Tên class là chuỗi hex (`ea3780`, `1d3e1c126f684e0aedf`...)
- Method được add lúc runtime bằng `class_addMethod` → không có method list tĩnh trong binary
- Toàn bộ string (URL API, message, key JSON) bị mã hoá, chỉ giải mã khi chạy
- Code bị control-flow flattening + chèn junk (crc32, ptrace, sysctl)

Nên "patch tay vào binary" kiểu tìm hàm check key rồi sửa `return true` là không đáng tin — rất dễ ra app trắng màn hình hoặc crash. Cách chắc ăn hơn là **hook lúc runtime**: để app tự dựng class, tự giải mã, mình chỉ chen vào đoạn cuối.

## Cách nó hoạt động

App có class-method `+sharedHackView` trả về menu ESP thật (`UIViewController` hoặc `UIView`).
Hook làm 3 việc:

1. Quét `objc_copyClassList()` tìm class có `sharedHackView`
2. Gọi lấy instance → gắn làm `rootViewController` của `keyWindow` → **không cần key, không cần màn hình login**
3. Swizzle mấy method BOOL kiểu `isAuthorized / isValid / isPremium / license...` của class đó thành luôn `YES`
   (có danh sách chặn: `isExpired`, `isRunning`, `isHidden`... không bị ép, tránh hỏng logic)

Nếu lúc mở app nó chưa kịp dựng class, hook tự retry mỗi 1.5s (20 lần) và thử lại mỗi khi app active lại.

## Build

### Cách 1 — không có Mac (GitHub Actions)

1. Tạo repo mới, up toàn bộ thư mục này lên (nhớ giữ `.github/workflows/build.yml`)
2. Vào tab **Actions** → workflow `build` → đợi ~3 phút
3. Tải artifact **ZakaNoKey** → trong đó có `ZakaNoKey.dylib`

### Cách 2 — có Theos

```bash
export THEOS=~/theos
make clean && make FINALPACKAGE=1
# dylib ra ở: .theos/obj/ZakaNoKey.dylib
```

## Cài

### Máy không jailbreak (ESign / Sideloadly / TrollStore)

**ESign:**
1. Mở ESign → chọn file `.ipa` của app
2. Bấm **签名** (Sign) → **更多设置** (More settings)
3. Mục **注入 dylib** (Inject dylib) → chọn `ZakaNoKey.dylib`
4. Ký lại → cài → mở app

**Sideloadly:**

```bash
sideloadly -i NAPO-ESP-FF-DS.ipa --inject ZakaNoKey.dylib
```

**TrollStore:** dùng `insert_dylib` (hoặc TrollFools) chèn `ZakaNoKey.dylib` vào
`Payload/QBL-ESP-FF-DS.app/` rồi cài lại.

### Máy có jailbreak

Copy 2 file vào `/Library/MobileSubstrate/DynamicLibraries/`:

```
ZakaNoKey.dylib
ZakaNoKey.plist
```

rồi `respring`. (Hoặc build `.deb` bằng Theos rồi `dpkg -i`.)

## Nếu không ăn

Xem log để biết hook dừng ở đâu:

```bash
idevicesyslog | grep ZakaNoKey
```

- `chua tim thay class co sharedHackView` → app chưa dựng class đó (có thể do bị gate trước khi dựng) → gửi log cho mình
- `sharedHackView tra nil` → menu bị khoá ở tầng trong, cần hook sâu hơn (mình làm tiếp phần đó)
- Có log `da dat hack view lam root` mà vẫn không thấy menu → ESP cần quyền kernel/exploit fail, không phải lỗi key

## Phương án B — patch thẳng binary (chưa kiểm chứng, chỉ dùng khi đã thử dylib)

Trong file `Payload/QBL-ESP-FF-DS.app/QBL-ESP-FF-DS`:

| offset | byte gốc | đổi thành | ý nghĩa |
|---|---|---|---|
| `0x1A0418` | `F6 0B 00 36` | `1F 20 03 D5` | bỏ nhánh "key sai → hiện lỗi", luôn đi tiếp nhánh login thành công |

Đây là nhánh quyết định trong hàm xử lý response của API key. Nhược điểm: vẫn phải bấm nút gửi key
(và phải có mạng để request chạy qua handler), nên chỉ là fallback.

Sau khi patch phải ký lại (ESign / ldid) mới cài được.
