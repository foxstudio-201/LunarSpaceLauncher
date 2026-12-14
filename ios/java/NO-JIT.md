# Minecraft Java trên iPhone không dùng JIT

## Kiểm thử ngày 14/12/2026

Xyo chạy Minecraft 1.21.1 từ JAR do launcher tải. Phiên đo dùng iPhone 15,3, iOS 26.4.2, Apple A16, Zink qua MoltenVK, vùng vẽ 720 × 334, tầm nhìn 2 chunk và mô phỏng 5 chunk. Tài khoản chơi demo. Máy tính chỉ dùng để build, cài, gửi thao tác kiểm thử và thu số đo. Máy chủ chơi đơn chạy trên iPhone.

[Bản ghi từng khoảng](../../build/java-work/fps-demo-1.21.1.csv) gồm số lần hoàn tất khung hình trên giây, thời gian CPU của luồng render theo một lõi và số ms chờ glFinish. Trên HUD, phần trăm CPU tính trên toàn bộ các lõi, RAM đo theo phys_footprint và FPS đếm số khung hình mới đưa vào lượt làm mới màn hình. Thời gian glFinish chỉ phản ánh một lệnh, không bao quát toàn bộ chi phí đồ họa.

| Bản | Màn hình | Mẫu khoảng 5 giây | FPS trung bình | CPU luồng render | glFinish trung bình |
| --- | --- | ---: | ---: | ---: | ---: |
| 39 | Menu game | 4 | 13,96 | 46% | 1,03 ms |
| 43 | Menu game | 4 | 13,50 | 45% | 1,08 ms |
| 39 | Thế giới, gồm cả thao tác túi đồ | 7 | 1,19 | 79% | 1,01 ms |
| 44 | Thế giới sau khi vào map | 6 | 1,24 | 76% | 0,93 ms |
| 46 | Menu game | 3 | 24,14 | 39,5% | 1,00 ms |
| 46 | Thế giới, phút đầu tiên | 11 | 2,40 | 71,7% | 1,10 ms |
| 46 | Thế giới, hai phút sau | 22 | 1,73 | 69,9% | 1,12 ms |
| 46 | Thế giới, toàn bộ lượt đo | 33 | 1,95 | 70,5% | 1,11 ms |

Các lượt khác nhau về dữ liệu đã lưu, cài đặt, bộ nhớ và thao tác. Chưa đo nhiệt độ hoặc xung nhịp trong từng lượt. Không suy ra tốc độ tăng do một thay đổi riêng lẻ. Tốc độ ở màn hình tải không đại diện cho chơi game. [Ảnh thế giới bản 44](../../build/java-work/44-spawn.png) và [Menu Xyo trong game](../../build/java-work/39-menu.png).

- Bản 39 mất 546 giây từ khi máy chủ tích hợp khởi động đến lúc nhân vật vào thế giới mới. Xyo đo khoảng 90 giây từ khi mở launcher tới menu.
- Bản 43 dừng ở bước đọc PNG của thế giới cũ. Máy chủ đã ghi dữ liệu vùng. Bản 44 dùng ImageIO iOS cho biểu tượng 64 × 64 và mở lại thế giới đó. Từ 11 giờ 42 phút 56 giây đến 11 giờ 46 phút 07 giây là 191 giây, trong đó bước chuẩn bị vùng xuất hiện báo 6.496 ms. Tệp vùng có tổng dung lượng 3.944.448 byte. Xyo đã ghi lại level.dat và dữ liệu người chơi khi mở menu tạm dừng.
- Bản 44 đo được 36 lần tạm dừng thu hồi bộ nhớ đến khi game tạm dừng, tổng cộng 290 ms, dài nhất 23,7 ms. Số liệu không giải thích được nhiều phút tạo địa hình. Cần đo từng phương thức Java nếu muốn xác định phần tiêu tốn thời gian nhất.

## So sánh với Amethyst

Đã đọc [Amethyst-iOS-MyRemastered tại commit 76baae8](https://github.com/herbrine8403/Amethyst-iOS-MyRemastered/tree/76baae8bb3bd2bef1cd8a92428bfadd0ecfd0fca). Không cài Amethyst hoặc bật JIT. Xem [cấu hình bộ nhớ](https://github.com/herbrine8403/Amethyst-iOS-MyRemastered/blob/76baae8bb3bd2bef1cd8a92428bfadd0ecfd0fca/Natives/JavaLauncher.m#L2206-L2236), [cấu hình Zink](https://github.com/herbrine8403/Amethyst-iOS-MyRemastered/blob/76baae8bb3bd2bef1cd8a92428bfadd0ecfd0fca/Natives/ZinkConfig.m#L276-L338) và [đường xuất hình OSMesa](https://github.com/herbrine8403/Amethyst-iOS-MyRemastered/blob/76baae8bb3bd2bef1cd8a92428bfadd0ecfd0fca/Natives/ctxbridges/osm_bridge.m#L77-L94).

- Ưu tiên FPS trên 1.21.1 thử G1GC khi heap từ 1.024 MB, đặt mục tiêu tạm dừng 50 ms và gộp chuỗi trùng. Zink được yêu cầu dùng bộ đệm 128 MB và mesa_glthread. Đã xác minh G1 và Zink trên máy, chưa chứng minh Mesa thực sự chạy luồng riêng. Cấu hình độ phân giải và tốc độ khung hình không thay thế được tối ưu mã Java.
- Cài đặt gốc trên điện thoại dùng Softpipe trong lần đầu chạy bản 43. Những lần đo đã chọn Zink cho riêng phiên thử. Để dùng GPU khi mở bình thường, chọn Cài đặt › Bộ dựng hình Java › Vulkan · Zink. Có thể tắt Ưu tiên FPS để khôi phục những tùy chọn game đã lưu và chưa bị người chơi thay đổi.
- [Tài liệu OpenJDK Mobile](https://github.com/openjdk/mobile) mô tả Zero là máy ảo mặc định cho iOS. [Apple](https://support.apple.com/en-sg/guide/security/sec15bfe098e/web) giới hạn quyền tạo mã thực thi khi ứng dụng đang chạy. Xyo 44 dùng trình thông dịch Zero, không có công tắc JIT trong tiến trình này. [GraalVM Native Image](https://www.graalvm.org/jdk25/reference-manual/native-image/metadata/) yêu cầu biết trước các lớp để tạo ứng dụng gốc, gây khó khăn với JAR và mod tùy ý tải sau khi cài.

## Biên dịch trước một phần phép tính cho ARM64

- Bản 45 thêm `HotSampler.java` cho lượt đo riêng của tài khoản demo. Công cụ lấy mẫu các phương thức đang chạy, chỉ ghi tên phương thức và số dòng. Báo cáo bằng `read_profile.py` dùng tệp ánh xạ 1.21.1 có SHA-1 `2244b6f072256667bcd9a73df124d6c58de77992`. Từ 11 giờ 55 phút 20 giây đến 11 giờ 56 phút 53 giây, trong 1.590 mẫu luồng tạo địa hình, 17,6% ở SimplexNoise.dot và 16,7% ở ImprovedNoise.p. Đây là phép đếm mẫu, không đo trực tiếp thời gian CPU từng hàm.
- Trong 574 mẫu luồng vẽ từ 11 giờ 59 phút 04 đến 35 giây khi đã đóng hướng dẫn Demo, 32,8% đi qua ClientLevel.animateTick, 23,7% qua TextureAtlas.cycleAnimationFrames và 18,8% qua ClientLevel.tickEntities. Các hàm có thể lồng nhau. Không lấy FPS của lượt này làm đối chứng vì đang đo ngăn xếp.
- Từ bản 46, `kernel_aot.py` đọc bytecode của năm hàm số học tự viết trong `KernelMath.java`. Công cụ xuất các biểu thức C rồi Clang biên dịch cho ARM64 cùng `Arm64Kernels.h`. Xyo gọi phép lấy mẫu nhiễu ba chiều và tính khoảng cách chọn biome qua JNI. Mã còn lại của trò chơi vẫn dùng OpenJDK Zero với `-Xint`.
- Khi bật Ưu tiên FPS, `Arm64Bridge.c` dùng sự kiện nạp lớp của JVMTI trong JVM của Xyo. Chỉ áp dụng cho lớp do bộ nạp hệ thống đọc, đúng độ dài, tên và SHA-256 trong `AOTPlan.inc`. Chỉ thay đổi trong bộ nhớ. Không ghi lại JAR. Nếu lớp không khớp, dùng mã gốc. Có thể tắt Ưu tiên FPS trước khi mở lại game để so sánh.
- Chế độ này cũng giảm số vòng lấy mẫu hiệu ứng trang trí từ 667 xuống 32 cho mỗi lượt cập nhật đồ họa của ClientLevel. Ảnh động dùng khung gốc, bỏ bước trộn điểm ảnh trung gian. Tần số mô phỏng của máy chủ không đổi. Do các thay đổi triển khai cùng lúc, không tách riêng tỷ lệ tăng FPS của AOT từ phép so sánh này.
- Kiểm thử bằng `python -B ios/java/test_aot.py` sau khi build bản Java. Kiểm tra phát hiện lệnh Java chưa hỗ trợ và so kết quả của mã C với 10.000 cặp kết quả tham chiếu Java trên máy build. Có thể kiểm tra lại quy tắc nạp lớp bằng `python -B ios/java/aot_plan.py build/java-work/check-client.jar --check`. Tệp JAR chỉ cần khi kiểm tra lại quy tắc, SHA-1 `30c73b1c5da787909b2f73340419fdf13b9def88`. Bản IPA không kèm JAR game.

### Số đo bản 46 trên iPhone

[Ảnh khi chơi](../../build/java-work/46-playing.png) · [Ảnh sau khi di chuyển](../../build/java-work/46-steady.png) · [Nhật ký nạp và thời gian](../../build/java-work/46-aot-run.txt) · [Dữ liệu FPS](../../build/java-work/fps-demo-1.21.1.csv)

Máy chủ tích hợp khởi động lúc 12 giờ 05 phút 04 giây. Nhân vật vào thế giới lúc 12 giờ 06 phút 39 giây, sau 95 giây. Bản 44 mất 191 giây và bản 45 mất 189 giây. Sau khi lưu bản 45, tệp vùng đã tăng từ 3.944.448 lên 4.444.160 byte. Không thể quy toàn bộ chênh lệch thời gian cho ARM64.

Từ 12 giờ 07 phút 07 giây tới 12 giờ 10 phút 00 giây có 33 lần ghi. Trung bình cộng các khoảng là 1,95 FPS, trung vị 1,80 FPS, thấp nhất 0,79 và cao nhất 4,95. Lượt này gồm cả thời gian nhân vật đứng yên và di chuyển. Hai ảnh chụp theo yêu cầu có thể ảnh hưởng đến một số khung hình. Đã đóng hướng dẫn demo, không mở menu tạm dừng và không lấy mẫu ngăn xếp. Máy chủ báo chậm 491, 908 và 1.198 tick trong các lần cảnh báo. Trải nghiệm chưa mượt.

Đã kiểm tra Zink trên Apple A16, JVM Zero và bốn lớp được nhận diện. Nhật ký xác nhận ít nhất 67.108.864 lượt tính nhiễu cùng việc gọi hàm khoảng cách biome. Phiên kiểm thử dùng tham số chọn Zink riêng cho lần chạy. Phần tính ARM64 tự bật với Ưu tiên FPS ở bản 1.21.1 ngay cả khi mở Xyo bình thường.

### Thử nghiệm bản 47

Khi cần xử lý nhiều bước trước khung hình tiếp theo, Xyo cho từng sprite cập nhật đủ các bước và chỉ gửi ảnh cuối lên GPU. Giữ giới hạn gốc tối đa 10 bước mỗi khung hình. Thử 25 tình huống với bốn chu kỳ ảnh trên máy build. Bản này thêm nhật ký trạng thái nhiệt của iOS mỗi khi trạng thái thay đổi trong lượt đo. Tệp cài đặt ở [build/XyoLauncher-Java-unsigned.ipa](../../build/XyoLauncher-Java-unsigned.ipa).

### Các lượt đo tại máy sau bản 46

| Build | Từ máy chủ tới vào thế giới | Thời gian đo theo giờ Việt Nam | Khoảng đo | Trung bình | Thấp nhất – cao nhất |
| --- | ---: | --- | ---: | ---: | ---: |
| 47 | 96 giây | 12 giờ 20 phút 17 giây – 12 giờ 21 phút 31 giây | 15 | 3,70 FPS | 0,85 – 7,67 |
| 48 | 59 giây | 12 giờ 28 phút 58 giây – 12 giờ 30 phút 10 giây | 15 | 5,10 FPS | 0,94 – 9,32 |

[Ảnh bản 47](../../build/java-work/47-game.png) · [Ảnh bản 48](../../build/java-work/48-play.png) · [Tệp đo](../../build/java-work/fps-demo-1.21.1.csv)

Cả hai lượt dùng Zero và Zink. Bản 47 xác nhận gộp ảnh động đang hoạt động. Từ lúc cài đến khi đo, camera và nhân vật đã di chuyển. Sau lượt đo đầu, cài đặt được đổi sang tầm nhìn 10 chunk, mô phỏng 5 chunk, đồ họa Fancy, hòa màu biome bán kính 2 và bật làm tối môi trường. Xyo giữ các lựa chọn mới cho lượt 48. Cả hai lần iOS báo trạng thái nhiệt 2. Khác biệt về tầm nhìn, bản lưu, thời gian chơi, vị trí và tải máy khiến các kết quả không phải phép so sánh trực tiếp.

Bản 48 xác nhận có lượt gọi ARM64 cho hai công việc mới, gồm kiểm tra giao của hai hộp va chạm AABB và tính khoảng cách từ một điểm đến bảy khoảng khí hậu trên cây tìm kiếm biome. Mô phỏng thực thể, truy vấn chất lỏng, AI và xử lý chunk vẫn còn nhiều đoạn Java thông dịch. Máy chủ mất từ 12 giờ 31 phút 01 giây đến 12 giờ 34 phút 13 giây để lưu và thoát. Nhật ký đã xác nhận lưu xong mọi chiều. Lần này có cảnh báo trùng định danh một xe mỏ trong thế giới. Chưa xác định nguyên nhân. Không chỉnh sửa bất kỳ tệp vùng nào.

### Chế độ thử HotSpot

Bản 48 trở đi có `Thử JIT bên ngoài` ở Cài đặt Java. Mặc định tắt. Ảnh JRE 21 cho iOS được lấy từ gói đã chốt SHA-256. Nếu chọn phiên bản 1.21.1, Java 21 và bật tùy chọn, Xyo kiểm tra khả năng cấp phát trang JIT trước khi nạp máy ảo. Nếu không có quyền, Console ghi XYO-J315 rồi tiếp tục bằng Zero. Khi bản đóng gói thiếu thư viện hoặc không nạp được, có thể thấy XYO-J316. Chỉ kết luận JIT đã hoạt động khi chính phiên đó báo HotSpot, có bằng chứng biên dịch và chạy thực tế. Bản 48 có XYO-J315 và chưa ghi được hoạt động biên dịch JIT.

[TrollStore](https://github.com/opa334/TrollStore) chưa hỗ trợ iOS 26.4.2. Xyo không cài TrollStore hoặc thay đổi bảo vệ của hệ điều hành. Không có cách tự cấp quyền JIT trong Xyo bằng tùy chọn giao diện. Xem [quyền thực thi của iOS](https://support.apple.com/en-sg/guide/security/sec15bfe098e/web) và [gỡ lỗi ứng dụng của Apple](https://developer.apple.com/documentation/xcode/diagnosing-and-resolving-bugs-in-your-running-app).

### Bản 49 và tài khoản

Đã cài bản 49 qua USB, kiểm tra mã nhận dạng và 335 mục trong IPA. Lúc 12 giờ 41 phút 51 giây, LLDB gắn vào Xyo trước khi tạo JVM. Xyo khởi động Java lúc 12 giờ 42 phút 40 giây và báo XYO-J315. Phiên chạy bằng Zero 27, không có tệp đo biên dịch JIT. LLDB đã tách khỏi Xyo. Chưa có mẫu FPS JIT để so sánh.

Hồ sơ đang chọn trên máy là Offline. Dòng Setting user của Minecraft trong chính lượt thử này khớp tên hồ sơ. Menu hiển thị Demo. Xyo đã được mở lại bình thường sau khi đo. Hồ sơ Microsoft đã xác minh quyền Java mới được khởi động bản đầy đủ. Nếu tài khoản đổi trong khi tải, Xyo yêu cầu bấm Chơi lại bằng mã XYO-A406. Cần người dùng đăng nhập trên chính iPhone để kiểm thử đường Microsoft.

### Bản 50 và thời gian tính địa hình

Đã gộp các tầng nhiễu Perlin trong cùng một mẫu để giảm số lần chuyển giữa Java và mã máy. Bản này chỉ kích hoạt với lớp có dấu vân tay đúng của 1.21.1 khi bật cấu hình tăng FPS. Có thể đối chứng bằng `-XyoDisableOctaves`. Không thay đổi số tầng, seed, thiết lập thế giới hoặc độ xa khi vẽ.

Đối chiếu Java 21 trên máy build x86-64 với `-Xint`. Cả ba cách cho kết quả khớp từng bit trên 17.024 mẫu có kiểm tra JNI. Trong [ba lượt 68.096 mẫu](../../build/java-work/host21/timings-50.txt), trung vị là 1.020 ms khi chỉ dùng Java, 545 ms khi gọi mã gốc mỗi tầng và 373 ms sau khi gộp. Các khoảng thời gian bao gồm lệnh gọi phản chiếu và ghi ra tệp. Kết quả này dùng để đánh giá phép tính riêng trên máy build. FPS trong game phải đo trên iPhone.

Bốn lượt gọi thử lớp XyoEntry trích từ IPA đã giữ nguyên tên, UUID, loại người dùng, cờ Demo và che dữ liệu phiên giả lập trong lỗi. Kiểm tra này chưa xác minh đăng nhập Microsoft hay quyền chơi trên thiết bị.

#### Kết quả đo bản 50 trên iPhone

[Khung hình khi vào thế giới](../../build/java-work/50-play.png) · [Góc nhìn sau khi di chuyển](../../build/java-work/50-steady.png) · [Mốc thời gian](../../build/java-work/50-aot-run.txt) · [Từng khoảng FPS](../../build/java-work/fps-demo-1.21.1.csv)

Xyo 50 mở lúc 14 giờ 54 phút 58 giây, chạy Zero 27 với Zink, tầm nhìn 10 chunk, mô phỏng 5, Fancy và AO bật. Menu đạt 24,71 FPS qua ba khoảng. Máy chủ khởi động lúc 14 giờ 57 phút 06 giây. Nhân vật vào thế giới sau 49 giây. Nhật ký xác nhận `Perlin batch active`, climate, AABB, biome và xử lý khung hoạt ảnh. Khi vào game, iOS báo nhiệt độ ở mức 0, lên 1 lúc 15 giờ 00 phút 51 giây.

Trong 27 khoảng đo từ 14 giờ 58 phút 03 đến 15 giờ 00 phút 20, FPS trung bình 3,88, trung vị 2,94, thấp nhất 0,78 và cao nhất 16,08. CPU của luồng render trung bình 68,8%, thời gian glFinish 1,09 ms. Máy chủ có lúc báo chậm 881 tick. Không kết luận gộp Perlin làm tăng FPS. Dữ liệu thế giới, trạng thái nhiệt, góc nhìn và thời lượng đo khác lượt trước. Đã chọn lưu và thoát, nhận `All dimensions are saved` lúc 15 giờ 01 phút 12 giây.

### Bản 51 trước khi thay đổi cách chọn chế độ

Tên và UUID cục bộ được tạo theo `OfflinePlayer:<tên>`. UUID này định danh nhân vật, không tự xác minh quyền sử dụng Java. Trên hồ sơ Offline, nút Chơi kiểm tra xác nhận ngoại tuyến được cấp khi người dùng tự xác minh quyền Java qua Microsoft. Chỉ lưu thông tin ràng buộc hồ sơ và thời hạn kiểm tra trong Keychain. Tên, UUID và tài khoản được chọn vẫn là Offline. Không gửi phiên Microsoft cho game ở chế độ này. Có thể chơi với tài nguyên đã tải sẵn trong thời hạn xác minh. Hết hạn thì yêu cầu xác minh lại và cho phép người dùng chọn Demo riêng. [Hướng dẫn bản dùng thử của Minecraft](https://www.minecraft.net/en-us/free-trial).

Năm lượt dùng dữ liệu giả qua XyoEntry trong IPA, bao gồm trường hợp tên cục bộ không có cờ Demo, đã qua. Đã kiểm tra riêng logic chọn chế độ với `test_play_mode.c`. Chưa có lượt xác nhận quyền chơi thật với tài khoản Microsoft trên iPhone.

### Xyo 52 dùng hồ sơ đang chọn

Từ bản 52, **Thêm tài khoản** là nơi duy nhất để chọn nhà cung cấp đăng nhập. Khi có hồ sơ Offline, nút Chơi chuyển thẳng tên và UUID cục bộ sang Java. Xyo giữ tên và UUID của Ely.by khi chơi cục bộ. Khi không chọn hồ sơ, nút Chơi demo mở chế độ khách. Với Microsoft, launcher kiểm tra phiên và quyền Java qua Minecraft Services. Nếu hồ sơ bị đổi trong lúc tải, launcher yêu cầu chọn lại. Hồ sơ Offline không có phiên trực tuyến của Microsoft.

[Nhật ký đã ẩn thông tin cá nhân](../../build/java-work/52-launch.txt) xác nhận Xyo mở Minecraft 1.21.1 bằng Zero và dòng Setting user trùng với tên đã chọn. [Ảnh trên iPhone](../../build/java-work/52-offline-multiplayer.png) ghi nhận game đã mở màn hình cảnh báo của mục Multiplayer. Đây chưa phải bằng chứng đăng nhập được máy chủ trực tuyến.

[Nhật ký vào thế giới](../../build/java-work/52-local-world.txt) ghi máy chủ chơi đơn bắt đầu lúc 15 giờ 12 phút 10 giây và nhân vật tham gia với đúng tên lúc 15 giờ 13 phút 03 giây, sau 53 giây. [Ảnh trong thế giới Offline](../../build/java-work/52-offline-world.png) chụp lúc 15 giờ 13 phút 17 giây. Không có bộ đếm Demo. Bộ đếm tại thời điểm chụp hiện 0 FPS, cảnh vừa tải vẫn khựng. [Sáu khoảng đầu](../../build/java-work/fps-offline-1.21.1.csv) đạt trung bình 5,46 FPS. Chưa đo được độ mượt khi chơi lâu. Bản này không thay đổi thuật toán dựng hình.
