# AGENTS.md — XyoLaunche_Ios

Hướng dẫn bàn giao cho các AI làm việc trong `D:\dev\XyoLaunche_Ios`. Đọc tệp này trước khi sửa mã hoặc build. Khi chủ dự án thay đổi yêu cầu, cập nhật mục tương ứng để lần bàn giao sau dùng đúng quyết định mới nhất.

## 1. Mục tiêu đã chốt

Mã nguồn iOS nằm ở thư mục gốc của nhánh `XyoCraft-Ios` trong kho `foxstudio-201/LunarSpaceLauncher`. Khi bàn giao bản cập nhật iOS, kiểm tra nhánh hiện hành bằng `git branch --show-current`.

- Xây dựng launcher iOS có thể khởi chạy **Minecraft Java Edition trực tiếp trên iPhone**.
- Mốc giao diện đầu tiên dùng Rust cho cấu trúc màn hình, điều hướng, chọn và lưu phiên bản. UIKit hiển thị các điều khiển gốc của iOS. Chỉ triển khai tải tài nguyên hoặc chạy Java khi chủ dự án yêu cầu mốc đó.
- Launcher chỉ hoạt động ở hai hướng ngang. Khi khởi động mới, phát chuỗi khung splash LunarSpaceLauncher ngoại tuyến, sau đó vào trang chính. Khi quay lại từ nền, tiếp tục trạng thái hiện tại.
- Thanh điều hướng dọc bên trái theo mẫu Lucian 041. Dùng một hõm và một nút nổi chuyển màu cho cả năm mục, gồm cả Trang chủ. Mỗi mục chỉ hiện biểu tượng căn giữa; tên mục dùng cho VoiceOver. Mọi biểu tượng chức năng trong launcher phải dùng SVG duotone, không dùng emoji hoặc SF Symbols. Logo thương hiệu dùng nguyên tệp `mobile-app/assets/xyostudio.png` từ màn hình thông tin nhà phát triển Tín Nghĩa.
- Luồng chính cần kiểm chứng là người dùng mở launcher, chọn một phiên bản Minecraft Java và khởi chạy được phiên bản đó trên thiết bị.
- Chủ dự án muốn duy trì hướng dẫn và nhật ký ngay trong dự án, tương tự cách bàn giao của Tín Nghĩa Delivery. Hai ứng dụng có mã nguồn, định danh và số build riêng.

## 2. Hiện trạng và bản đồ mã nguồn

| Đường dẫn | Nội dung đã có |
| --- | --- |
| `AGENTS.md` | Yêu cầu đã xác nhận, hướng dẫn làm việc và nhật ký bàn giao |
| `Cargo.toml`, `Cargo.lock`, `src/lib.rs` | Thư viện Rust, nội dung năm trang, hành động và kiểm thử trạng thái. Các phiên bản liệt kê là mẫu ngoại tuyến. |
| `ios/XyoUI.h`, `ios/Launcher.m` | Giao diện gọi hàm Rust, điểm khởi động UIKit, hiển thị và lưu lựa chọn vào UserDefaults. |
| `ios/Rail.m` | Thanh điều hướng dọc chỉ hiện icon, hõm và vòng tròn di chuyển, tên VoiceOver và Giảm chuyển động. |
| `assets/icons/*.svg`, `assets/icons/LICENSE`, `src/icons.rs`, `ios/Icons.m` | Bộ [Phosphor Duotone](https://github.com/phosphor-icons/core/tree/2b75f3ad12b420c9504ef05df8d2564a28f8500e/assets/duotone), giấy phép MIT. Rust dùng resvg vẽ từ SVG trong IPA theo mật độ màn hình. UIKit lưu đệm ảnh và đổi màu theo trạng thái. |
| `ios/Splash.m`, `assets/splash/frame_001.jpg` … `frame_156.jpg` | Phát 156 ảnh JPEG ở 30 hình/giây, giữ ít khung đã giải mã trong bộ nhớ. Nguồn ảnh là [public/splash của LunarSpaceLauncher](https://github.com/foxstudio-201/LunarSpaceLauncher/tree/0f427d15695d0a817e1003d08765dac33258144a/public/splash). |
| `assets/xyostudio.png`, `assets/sakura-valley.jpg` | Logo gốc XyoStudio và ảnh nền trang chủ tạo riêng cho launcher. |
| `ios/Info.plist`, `ios/package.sh`, `build-ios.ps1` | Định danh, hạ tầng build và đóng gói IPA. Phiên bản ứng dụng trong Cargo và plist cần khớp khi phát hành. |

## 3. Các quyết định còn mở

| Nội dung | Điều cần làm rõ khi triển khai |
| --- | --- |
| Phiên bản mục tiêu | Chọn một phiên bản Minecraft Java đầu tiên để kiểm thử, cùng mẫu iPhone và phiên bản iOS dùng thử. |
| Cách chạy game | Xác định Java runtime và cách dựng hình phù hợp với phiên bản game. Kiểm chứng trên iPhone xem cách chạy đã chọn có cần JIT hay không, rồi ghi lại điều kiện thực tế. |
| Tài khoản và tính năng | Cách đăng nhập, hỗ trợ mod, nhiều phiên bản và điều khiển cảm ứng chưa được chốt. |
| Phân phối | Bản thử cài trực tiếp bằng xtool. Kênh phân phối chính thức chưa được chốt. |

## 4. Build và kiểm thử trên iPhone

- Trong PowerShell tại thư mục dự án, chạy `cargo test --locked` và `cargo clippy --locked --all-targets -- -D warnings`. Trên máy build hiện tại Rust 1.100.1 dùng target `aarch64-apple-ios` (cài bằng `rustup target add aarch64-apple-ios`).
- Chạy `.\build-ios.ps1` để xuất `build/XyoLauncher-unsigned.ipa`. PowerShell build Rust, WSL Ubuntu-24.04 biên dịch UIKit bằng clang, SDK iPhoneOS của xcross và linker LLVM 19. Bản thử nhắm iOS 16 trở lên, bundle ID gốc `studio.xyo.launcher`.
- Khi iPhone đã ghép đôi và xtool đã đăng nhập, dùng `xtool install --udid "$id" --all build/XyoLauncher-unsigned.ipa` trong WSL, với `id` lấy từ `idevice_id -l`. Trên máy hiện tại USB đi qua dịch vụ Apple trên Windows và biến `USBMUXD_SOCKET_ADDRESS` trỏ tới cầu nối cục bộ. Bản đã ký của lần cài đầu lưu tại `build/XyoLauncher.ipa`.
- Khi báo kết quả, ghi mốc xa nhất đã quan sát được trên iPhone. Các mốc cần phân biệt gồm **mở được launcher**, **Minecraft Java vào menu chính** và **vào được thế giới chơi**. Kèm phiên bản game, phiên bản iOS và lỗi cụ thể nếu còn vướng.

## 5. Nhật ký bàn giao

Sau mỗi thay đổi đáng kể, thêm mục mới nhất lên đầu phần này. Ghi ngày giờ, tệp đã thay đổi, kết quả đã kiểm tra và việc còn dang dở. Cập nhật bản đồ mã nguồn khi thêm, đổi tên hoặc di chuyển tệp chính.

### 10/12/2026 23:51 — SVG duotone và menu chỉ có biểu tượng, build 3

- Thêm 12 SVG Phosphor và giấy phép vào `assets/icons/`, thêm phần vẽ trong `src/icons.rs`, bộ đệm UIKit trong `ios/Icons.m` và phụ thuộc resvg trong `Cargo.toml`, `Cargo.lock`.
- Cập nhật `src/lib.rs`, `ios/XyoUI.h`, `ios/Rail.m`, `ios/Launcher.m`, `ios/Info.plist` và `ios/package.sh`. Thanh menu chỉ hiện biểu tượng căn giữa, với tên truy cập và trạng thái chọn cho VoiceOver. Nút và danh sách dùng cùng bộ duotone.
- Cả ba kiểm thử Rust và Clippy đã đạt. Kiểm tra 12 hình có hai mức sắc độ và nền trong suốt tại hai kích cỡ, xác minh từng SVG và 156 khung splash trong bản đã ký. Đã cài, mở và quan sát splash, trang chính và menu trên iPhone ở hướng ngang. Ảnh ở `build/splash-iphone.png` và `build/home-iphone.png`.

### 10/12/2026 23:46 — Splash và điều hướng 041, build 2

- Thêm `ios/Splash.m` và 156 JPEG trong `assets/splash/`. Cập nhật `ios/Info.plist`, `ios/Launcher.m`, `ios/XyoUI.h`, `ios/Rail.m`, `ios/package.sh` và biểu tượng Trang chủ trong `src/lib.rs`.
- Đã ký và cài trên iPhone, kiểm tra đủ 156 tệp gốc trong IPA. Khi mở mới, splash phát theo chiều ngang rồi chuyển đến trang chủ. Khi thử với tùy chọn giảm chuyển động, launcher vào thẳng trang chủ.

### 10/12/2026 23:39 — Giao diện iOS 0.1.0, build 1

- Thêm thư viện Rust và cầu nối UIKit, thanh điều hướng dọc năm mục, tài nguyên hình ảnh và các tệp build liệt kê ở mục 2. `.gitignore` loại trừ thư mục biên dịch.
- Đã kiểm thử bằng Rust luồng chọn, lưu, mở lại, bỏ lưu và cấu trúc năm màn hình. Clippy đã đạt. Tệp logo trong IPA khớp với logo gốc.
- Đã ký, cài rồi mở ứng dụng trên iPhone. Đã quan sát màn hình chính ở cả hai hướng trong quá trình dựng bản. Ảnh chụp bản cuối ở tư thế ngang nằm tại `build/home-iphone.png`. Mốc này mới kiểm tra giao diện launcher.

### 10/12/2026 — Khởi tạo hướng dẫn dự án

- Tạo `AGENTS.md` và ghi nhận lựa chọn của chủ dự án là chạy **Minecraft Java Edition trên iPhone**. Công việc ở mốc này là lập tài liệu bàn giao.
