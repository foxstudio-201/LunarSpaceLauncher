# Đo Xyo Java trên iPhone

Máy đo dùng D:\dev\XyoLaunche_Ios, nhánh XyoCraft-Ios, PowerShell và WSL Ubuntu-24.04. Điện thoại ghép đôi qua USB. Các lệnh thử nghiệm chỉ dùng cho bản của dự án với hồ sơ Offline hoặc Khách.

## Chuẩn bị

- Dùng `build/temp` làm thư mục tạm, `build/pycache` cho Python và `build/cargo-home` làm CARGO_HOME. Giữ nguyên cấu hình hệ thống. Trong WSL có thể dùng /dev/shm cho socket tạm nếu cần.
- Chạy `./build-ios.ps1 -Java`, `python -B ios/java/test_aot.py`, kiểm tra CRC và số build trong `build/XyoLauncher-Java-unsigned.ipa`. Chạy `python3 -B ios/java/test_runtime.py` và `clang -std=c11 -Wall -Wextra -Werror ios/java/test_play_mode.c -o build/java-work/test_play_mode && build/java-work/test_play_mode` từ WSL.
- Trước khi cập nhật, kiểm tra Xyo còn chạy hay không. Nếu có thế giới, lưu và thoát bằng menu của game. Đợi nhật ký xác nhận đã lưu đủ mọi chiều trước khi cập nhật. Giữ nguyên định danh ứng dụng, tài khoản, dữ liệu và bản sao lưu. Kiểm tra số build thực tế sau khi cài. Không chạy hai lượt truy vấn thiết bị cùng lúc nếu dùng chung tệp truy vấn cục bộ.

## Đo trong game

Khi mở Xyo qua công cụ phát triển, tham số `-javaRenderer zink -XyoPlayTest -XyoFrameTest -XyoTestButtons -XyoReviewPad -XyoMeasure` chọn Zink riêng cho lượt đo, chờ và bấm Chơi trên instance gần nhất khi không chọn hồ sơ. Từ bản 52, dùng `-javaRenderer zink -XyoPlayTest -XyoOfflineTest -XyoFrameTest -XyoReviewPad -XyoMeasure` để thử đúng đường Chơi của hồ sơ Offline. Đối chiếu tên người chơi trong bộ nhớ và chỉ ghi kết quả trùng hay không. Xác nhận menu có Singleplayer và không có Play Demo World. Không tự động chạy tài khoản Microsoft hoặc Ely.by. Các thao tác `demo-action.txt` chỉ hoạt động với khách. Chỉ yêu cầu ảnh khung hình của Xyo qua thư mục Documents/XyoUITest trong ứng dụng. Không chụp màn hình điện thoại ngoài Xyo hoặc thông tin đăng nhập.

- Đọc `Documents/Instances/1.21.1/logs/latest.log`, `java-console.log`, `xyo-render.txt`, `xyo-thermal.txt` của lần khởi động hiện tại. Tránh in đối số Java hoặc dữ liệu cá nhân. `-XyoProfile` chỉ dùng cho một lượt riêng lấy mẫu. Tắt khi đo tốc độ.
- Sau khi xác nhận menu Demo, chỉ gửi thao tác đã đặt tên trong `demo-action.txt` kèm PID của đúng phiên. Đợi nhân vật vào game, đóng hướng dẫn nếu thực sự có, xác nhận bằng khung hình. Đo tối thiểu các khoảng khung hình đủ dài để biết lúc máy chậm lại. Tách riêng FPS của menu, màn hình chờ và bản đồ. Ghi phiên bản, khoảng đo, cấu hình thực tế, cảnh và trạng thái nhiệt. Không dùng kết quả Demo để kết luận tài khoản Microsoft hoạt động.
- Chế độ thử bên ngoài dùng `-javaExternalJIT YES` và `-XyoDebugWindow`. Tùy chọn sau chờ 75 giây trước khi thử Chơi. Có thể dùng công cụ LLDB thông thường của Apple để gỡ lỗi ứng dụng đã ký phát triển. Nếu quyền JIT không được cấp, giữ đường chạy độc lập. XYO-J315 hoặc Zero đồng nghĩa chưa đo được JIT. Không dùng thủ thuật bỏ qua giới hạn hệ thống.
- Máy này có tệp trợ giúp riêng cho các lượt đo trong `build/java-work/xyo-local-tools.json`. Đây là bản ghi các lệnh cục bộ, không thuộc IPA. Kiểm tra nội dung từng hàm trước khi dùng lại. Nhóm hàm đọc gồm xpid, gcheck, optsPhone, hotInfo, fpsJ. Các thao tác khác gồm cap49, buttons43, backupD, fpsCsv, justBuild và installOnly. Các hàm có PID, tên tệp và số phiên bản phải được đối chiếu với phiên đang chạy.

## Đối chiếu toán học trên máy build

Chạy `python -B ios/java/test_perlin.py` từ thư mục gốc sau khi build. Cần JAR 1.21.1 trong build/java-work/check-client.jar, tệp 1.21.1.json cùng cấp, các JAR thư viện trong host21/math-libs và JRE 21 Linux x64 giải nén ở host21/usr/lib/jvm/java-21-openjdk-amd64. Bộ kiểm tra đối chiếu SHA-1 của JAR và SHA-256 của tệp mô tả trước khi chạy. Lệnh tạo một bản cầu nối dùng trên WSL, lần lượt chạy máy ảo mới với Java thuần, phiên bản xử lý từng tầng và phiên bản gộp tầng, kiểm tra dấu hiệu vào đúng hàm rồi so sánh từng byte đầu ra. Không đưa các tệp thử vào IPA.
