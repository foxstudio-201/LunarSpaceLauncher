# AGENTS.md — XyoLaunche_Ios

Hướng dẫn bàn giao cho các AI làm việc trong `D:\dev\XyoLaunche_Ios`. Đọc tệp này trước khi sửa mã hoặc build. Khi chủ dự án thay đổi yêu cầu, cập nhật mục tương ứng để lần bàn giao sau dùng đúng quyết định mới nhất.

## 1. Mục tiêu đã chốt

- Từ 14/12/2026, dùng ổ D cho mã, dữ liệu gốc, phân tích, tệp tạm và đầu ra của dự án này. IPA mặc định là `D:\irioptic ios\original\Minecraft_1.26.52_pbixa2nn.ipa`. Chạy `.\build-ios.ps1 -GameHost` ở gốc dự án để biên dịch thư viện. Biến môi trường chỉ thay đổi trong lúc chạy lệnh. Giữ nguyên thiết lập chung của Windows.

Mã nguồn iOS nằm ở thư mục gốc của nhánh `XyoCraft-Ios` trong kho `foxstudio-201/LunarSpaceLauncher`. Khi bàn giao bản cập nhật iOS, kiểm tra nhánh hiện hành bằng `git branch --show-current`.

- Hướng chính từ tối 13/12/2026 là giữ Minecraft làm chương trình khởi động, nhúng giao diện Xyo vào màn hình của game. Xyo mở mục Bedrock trước. Người dùng chọn ZIP và bấm Chơi để chuyển sang game trong cùng một ứng dụng. Giữ nguyên bản IriOptic đã cài và thế giới của người dùng.
- Phiên đêm 14/12/2026 đến 05:00 giờ Việt Nam. Người dùng cho phép kiểm thử tự động trên điện thoại khi có bản tích hợp đạt yêu cầu. Phân biệt mã giả Ghidra, phần nguồn thực sự biên dịch lại được, các thư viện Xyo, bản game chạy được và kết quả quan sát trên máy.
- Xây dựng một ứng dụng Xyo trên iPhone cho Minecraft Java Edition và Minecraft Bedrock iOS. Bedrock có mục độc lập trên thanh bên. Người dùng chọn ZIP shader rồi khởi chạy thế giới ngay trong Xyo. Giữ riêng thư viện Bedrock, không tạo instance Java cho Bedrock, không chuyển sang ứng dụng IriOptic hay Minecraft khác. Chỉ cài bản tích hợp khi có thể chọn ZIP trực tiếp và vẽ trong game với Vibrant Visuals tắt. Không thay bằng bản BSL biên dịch sẵn trên PC.
- Từ sáng 14/12/2026 ưu tiên Java trên iPhone, tự tải theo phiên bản và chơi độc lập với PC. Dùng nền toàn màn hình ở Trang chủ và tên Xyo Launcher ở mép trái an toàn. Danh sách instance có Xóa cạnh từng bản. Menu dọc là điều hướng duy nhất cho Console Log, Mod, Shader Pack, Resource Pack, Cài đặt. Hiện nội dung ngay bên cạnh. Khi chọn hoặc tạo, thanh tải ở cạnh dưới tách từng giai đoạn 0–100%, giữ cố định thanh, số và phần trăm, làm mờ đuôi tên dài. Hiện mã lỗi khi gặp sự cố.
- Trong Cài đặt launcher, chọn bộ dựng hình cho Minecraft Java. Ưu tiên Vulkan qua Zink và MoltenVK trên Metal. Chỉ công bố tùy chọn dự phòng khi đường vẽ thực sự hoạt động. Nút ảo và bàn phím Bluetooth phải hoạt động khi chơi. Console trống ở phiên mở mới và chỉ lấy các dòng phát sinh kể từ khi bấm Chơi. Dùng thanh kéo RAM theo cấu hình iPhone ở cả mặc định, tạo và sửa instance.
- Khi chơi, Menu Xyo phải có tùy chọn hiển thị RAM, CPU, FPS, con trỏ và điều khiển. Phím mũi tên hoặc cần analog. Cho thêm nút, kéo vị trí, gán lại phím, chỉnh kích thước, lưu bố cục. Đo khởi động, tạo thế giới và tải chunk riêng.
- Thử AOT cho các phần tốn CPU trong Minecraft Java, đưa phép tính sang ARM64 biên dịch sẵn. Mở Xyo và bấm Chơi độc lập, không yêu cầu JIT bên ngoài. Đo trong thế giới thật trên iPhone sau khi cài, tách số đo khi bật công cụ phân tích.
- Sau bản 46, chủ dự án yêu cầu lưu và thoát thế giới trước khi cài bản 47, đo FPS rồi chuyển các phép tính trong mô phỏng và xử lý thực thể sang ARM64. Cho phép thử JIT ngoài bằng công cụ phát triển và so với chế độ độc lập. Không tự thay mặc định khi chưa đo được hiệu quả.
- Tài khoản được chọn trên launcher phải đi theo lượt Chơi. Phân biệt hồ sơ chỉ đặt tên với tài khoản Microsoft có quyền Java. Phải báo lỗi khi hồ sơ mất hoặc thay đổi giữa lúc tải, không tự chuyển sang khách. Người dùng muốn chơi không cần PC. Từ 15 giờ 14 ngày 14/12/2026, dự án iOS tạm dừng ở bản thử 52 theo yêu cầu chủ dự án. Đã hủy lịch thử nghiệm và báo cáo 17 giờ.
- Bố cục điều khiển phải chỉnh được trong launcher lẫn khi chơi. Tạo, đặt tên, nhân bản, chọn, nhập và xuất tệp JSON. Con trỏ có chế độ theo vị trí chạm và chế độ rê tương đối như bàn di chuột. Từ bản 52, chỉ khi ở chế độ khách mới chơi Demo. Khi bấm Chơi với hồ sơ Offline hoặc Ely.by, chuyển đúng tên và UUID vào Java cục bộ. Offline không hỏi đăng nhập Microsoft. Microsoft vẫn có luồng riêng kiểm tra quyền chơi qua Minecraft Services. Chỉ để một lựa chọn Microsoft trong Thêm tài khoản.
- Launcher chỉ hoạt động ở hai hướng ngang. Khi khởi động mới, phát chuỗi khung splash LunarSpaceLauncher ngoại tuyến, sau đó vào trang chính. Khi quay lại từ nền, tiếp tục trạng thái hiện tại.
- Thanh điều hướng dọc bên trái theo mẫu Lucian 041. Dùng một hõm và một nút nổi chuyển màu cho cả năm mục, gồm cả Trang chủ. Mỗi mục chỉ hiện biểu tượng căn giữa; tên mục dùng cho VoiceOver. Mọi biểu tượng chức năng trong launcher phải dùng SVG duotone, không dùng emoji hoặc SF Symbols. Logo thương hiệu dùng nguyên tệp `mobile-app/assets/xyostudio.png` từ màn hình thông tin nhà phát triển Tín Nghĩa.
- Luồng chính cần kiểm chứng là người dùng mở launcher, chọn một phiên bản Minecraft Java và khởi chạy được phiên bản đó trên thiết bị.
- Chủ dự án muốn duy trì hướng dẫn và nhật ký ngay trong dự án, tương tự cách bàn giao của Tín Nghĩa Delivery. Hai ứng dụng có mã nguồn, định danh và số build riêng.

## 2. Hiện trạng và bản đồ mã nguồn

| Đường dẫn | Nội dung đã có |
| --- | --- |
| `AGENTS.md` | Yêu cầu đã xác nhận, hướng dẫn làm việc và nhật ký bàn giao |
| `ios/java/PlayMode.h`, `test_play_mode.c`, `ios/Accounts.m` | Chọn chế độ theo hồ sơ. Microsoft dùng phiên đã xác thực, Offline và Ely.by giữ danh tính cục bộ, Khách chơi Demo. |
| `ios/java/Arm64Bridge.c`, `Arm64Math.java`, `aot_plan.py`, `Arm64Kernels.h`, `OctaveBatch.h` | Các phép tính gốc và cầu nối vào máy ảo cho 1.21.1. Kiểm tra từng lớp bằng SHA-256. Tạo AOTPlan.inc từ JAR đã đối chiếu. |
| `ios/java/test_perlin.py`, `TestPerlin.java`, `test_bridge.c`, `TestAccountEntry.java` | So sánh kết quả Perlin qua JNI, kiểm tra tham số tài khoản giả lập qua xyo-entry.jar. Chỉ chạy trên máy build. |
| `ios/java/imageio/` và `ios/java/LwjglBindings.m` | Các hàm đọc PNG biểu tượng 64×64 của máy chủ tích hợp qua ImageIO của iOS. Không hỗ trợ đầy đủ java.desktop và các mod dùng AWT. |
| `ios/java/Layouts.m` và `ios/java/Performance.h` | Quản lý danh sách bố cục, kiểm tra JSON và mở cùng trình chỉnh nút từ launcher. Lưu và khôi phục cấu hình tối ưu riêng của Java 1.21.1. |
| `ios/java/GameOverlay.h` và `GameOverlay.m` | Menu Xyo, chỉnh bố cục, thêm và gán phím, analog chuyển hướng thành tổ hợp WASD, con trỏ, bộ đếm khung hình hiển thị và thống kê tiến trình. |
| `ios/java/GameKeys.h`, `ios/java/test_keys.c` | Bảng chuyển mã USB HID sang GLFW, kiểm thử độc lập. `GameSurface.m` nhận UIPress, phím ảo, nhập chữ và chuyển thao tác qua hàng đợi sang luồng render. |
| `ios/java/bindings.py`, `ios/java/LwjglBindings.m` | Tạo danh sách JNI theo chữ ký lớp LWJGL 3.3.3 cho iOS và đăng ký khi chọn bản game phù hợp. |
| `ios/java/ios_glfw.py`, `ios/java/glfw.sh`, `ios/java/GameSurface.m` | Biên dịch GLFW 3.4 từ mã nguồn có phiên bản cố định. Nối chức năng hoán đổi bộ đệm OSMesa vào lớp hiển thị UIKit, nhận vị trí chạm và phím Esc. |
| `ios/java/openjdk-verify.json`, `ios/java/test_runtime.py` | Mã kiểm tra tệp nguồn OpenJDK dùng cho máy ảo, bộ kiểm thử gói lớp và đối chiếu JNI trong WSL. |
| `ios/java/runtime.py`, `ios/java/JavaVM.m`, `ios/java/XyoEntry.java` | Máy ảo thông dịch OpenJDK Mobile được ký trong IPA, gọi JNI, chọn tài khoản, gọi lớp Main và đưa nhật ký vào console. |
| `ios/java/JavaAssets.m`, `ios/java/JavaRuntime.m`, `ios/java/ClassImage.c` | Tải và kiểm tra SHA của tài nguyên Mojang và thư viện lớp Java. Chỉ lấy dữ liệu lớp từ ZIP Amethyst. Tạo JAR bổ sung, không nạp mã máy từ gói tải xuống. |
| `ios/inspect_china_mobile.py` | [Đối chiếu sảnh NetEase](build/china-edition/README.md) và [kết quả dạng JSON](build/china-edition/comparison.json). Chỉ kiểm tra tệp, không tham gia build hoặc cài game. |
| `build-ios.ps1`, `ios/analysis-storage.ps1` | Build dùng `build/temp`, `build/cargo-home` và `target`. Mười lệnh đọc trong `build/game-host/analysis/full/work` chạy với hồ sơ, bộ nhớ đệm và thư mục tạm Java trong `build/analysis-local`. |
| `ios/check_source_kit.py --drive-d` | So sánh hai bản build trên D với kết quả thử ZIP của dự án. [Bộ nguồn hiện hành](build/XyoRebuild-D.zip) và [biên bản](build/source-build-check-D.json) được lưu riêng với bản trước khi chuyển. |
| `Cargo.toml`, `Cargo.lock`, `src/lib.rs`, `src/catalog.rs` | Rust quản lý điều hướng, hợp nhất danh mục theo ID, sắp xếp theo ngày phát hành và tính UUID offline tương thích Java. |
| `ios/XyoUI.h`, `ios/Launcher.m` | Giao diện gọi hàm Rust, điểm khởi động UIKit, hiển thị và lưu lựa chọn vào UserDefaults. |
| `src/bedrock.rs`, `ios/Bedrock.h`, `ios/Bedrock.m` | Mục Bedrock độc lập, đọc và ghi lựa chọn theo SHA-256, chọn tệp bằng Files, gửi yêu cầu tới trình dịch Metal và kiểm tra điều kiện chơi. Chế độ nhúng nhận phiên từ game. Chế độ độc lập tìm thành phần chạy game đã liên kết. |
| `ios/XyoLauncherKit.h`, `ios/XyoLauncherKit.m` | Giao diện để chương trình sở hữu màn hình game thêm Xyo làm màn hình con, nhận yêu cầu Chơi và gửi từng khung hình sang Metal. Thực thi phía Xyo của `XyoBedrockRuntime`. |
| `ios/game/XyoBedrockHost.h`, `ios/game/XyoBedrockHost.mm`, `ios/game/XyoWorldData.h` | Mã Objective-C++ dành cho dự án game. XyoBedrockHost thực thi XyoGameHost, gọi giao diện Xyo, gắn màn hình game khi Chơi và chuyển dữ liệu khung hình. XyoChunkGeometry chuẩn bị đỉnh cho RenderChunk thường. Chưa tích hợp với tệp thực thi của Minecraft. |
| `ios/game/test_world.cpp`, `ios/test_game_world.py` | Kiểm thử trên PC bằng camera giả lập, chạy mã chuyển dữ liệu của phía game và đối chiếu tham số của hai ZIP thật qua bộ ghi Rust. |
| `ios/build_game_host.py`, `ios/test_game_host.m` | Đóng gói framework kèm tài nguyên, thử liên kết bằng Objective-C và Objective-C++, kiểm tra các thư viện mà IPA gốc khai báo. Mã kiểm thử chỉ dùng lúc liên kết. |
| `ios/inspect_game_ui.py` | Đọc hai tệp giao diện UIKit trong IPA gốc, dựng lại quan hệ giữa các đối tượng, kiểm tra tệp đầu vào để build và sự hiện diện của phần LLVM trong tệp thực thi. Chỉ đọc và ghi báo cáo vào build/game-host/analysis. |
| `ios/index_game_archive.py`, `ios/read_game_resources.py`, `ios/recover_game_materials.py`, `ios/check_mcb_output.py` | Kiểm tra toàn IPA gốc, giải nén BRArchive, tách mã Metal và đối chiếu đầu ra JSON. Giữ bản nhị phân trong ZIP tài nguyên. Các công cụ chỉ nhập liệu và không chạy mã trong IPA. |
| `ios/game_recovery_progress.py` | Tổng hợp [tiến độ dịch ngược](build/game-host/analysis/full/PROGRESS.md) và [số liệu](build/game-host/analysis/full/progress.json) từ các lô hoàn tất. Tham số `--watch` cập nhật tệp mỗi 30 giây trong lúc xử lý. |
| `ios/verify_game_recovery.py` | Kiểm tra lại SHA-256, CRC, thứ tự bản ghi và đoạn mã giả theo từng lô. Dùng `--snapshot` khi đang chạy hoặc bỏ tham số để yêu cầu hoàn tất toàn bộ. |
| `ios/check_classic_materials.py` | Đối chiếu đầu vào và ma trận đỉnh của 36 biến thể RenderChunk dùng để vẽ màu với mã Metal gốc trích từ IPA. |
| `ios/assess_game_code.py` | Sau khi kiểm tra xong cả hai lượt, đếm số đoạn có kiểu chưa rõ, nhãn tự sinh và cảnh báo. Báo cáo theo từng kiến trúc, không thực thi mã trong IPA. |
| `ios/check_game_syntax.py` | Dùng Clang trong WSL kiểm tra từng tệp đầu ra bằng chế độ phân tích cú pháp Objective-C++ nhắm iOS 16 arm64. Cảnh báo dây chuyền không thay thế phép đếm số hàm có lỗi. |
| `ios/recover_independent.py` | Tìm các đoạn độc lập chỉ dùng kiểu cơ bản. Biên dịch riêng C++ bằng Clang. Chỉ xuất đoạn có mã lệnh trùng từng byte với vùng giữa hai đầu hàm. Biên dịch lại một lần nữa để kiểm tra và đóng thành thư viện tĩnh riêng. Không liên kết vào game. |
| `ios/export_rebuild_sources.py`, `ios/rebuild-kit.ps1` | Tạo thư mục nguồn độc lập cho Xyo và shader Metal cùng các gói Cargo có khóa phiên bản. Build ngoại tuyến trong thư mục mới. Không kèm Minecraft hoặc khóa ký. |
| `ios/check_source_kit.py` | Kiểm tra bộ nguồn đã nén, nhật ký, SHA-256 của đầu ra và so kết quả của hai lần build ngoại tuyến ở hai thư mục khác nhau. |
| `ios/package_recovered.py` | Kiểm tra chéo các khoảng mã gốc với từng SHA-256 do Clang tạo. Chỉ đóng ZIP chứa các đoạn C++ khớp, tệp đối chiếu và công cụ build độc lập. Không chứa IPA hay tệp thực thi. |
| `ios/restore_camera_asset.py` | Đọc riêng death.json.mcb theo 13 thành phần camera, xác nhận thứ tự và kiểu rồi tái mã hóa để so sánh. Chưa có lược đồ gốc cho khung JSON ngoài. |
| `ios/report_rebuild.py` | Tổng hợp [báo cáo build](build/game-host/analysis/REBUILD.md) từ các tệp kiểm tra. Kiểm tra hai ZIP theo SHA-256 trước khi ghi báo cáo. |
| `ios/check_recovered_link.py` | Thử liên kết riêng từng nhóm hàm tái tạo bằng ld64.lld, so danh sách tên định nghĩa và số ký hiệu ngoài bằng llvm-nm-19. Tệp thử tạm thời, không chạy hoặc cài. |
| `ios/check_recovery_assets.py` | Kiểm tra SHA-256 của từng tệp IPA và tài nguyên, đối chiếu chỉ mục mã Metal với dữ liệu trích xuất. |
| `ios/test_classic_transforms.py` | Thử các thứ tự hàng, khoảng đệm, chỉ số, độ dài và dữ liệu không hợp lệ của ma trận địa hình bằng Clang trên WSL. |
| `ios/bedrock_build.py`, `ios/test_bedrock.py` | Xác nhận bản nguồn 1.26.52.03, đóng gói framework Metal và kiểm tra các nhánh chọn gói bằng ZIP gốc. [Mã nguồn bộ dịch](<D:/irioptic ios/ios/Shaders/README.md>) nằm ngoài kho. |
| `ios/check_bedrock_link.py`, `ios/bedrock_resources.py`, `ios/test_bedrock_runtime.py` | Thử liên kết arm64 bằng LLVM, kiểm tra giao diện mở game và dữ liệu gốc. Thử chép tài nguyên vào đường dẫn data của Xyo trong tệp tạm rồi đối chiếu nội dung. |
| `ios/Catalog.m`, `assets/launcher/` | Lưới Vanilla dùng toàn bộ danh mục [Mojang](https://piston-meta.mojang.com/mc/game/version_manifest_v2.json) và [Prism](https://meta.prismlauncher.org/v1/net.minecraft/index.json). Khi mở có danh mục đóng gói, sau đó cập nhật từ mạng. Ảnh Vanilla và ba nhà cung cấp tài khoản lấy từ nhánh PC. |
| `ios/Workspace.h`, `ios/Workspace.m` | Cài đặt cảm ứng, Java, thư mục tài nguyên, tài khoản, trình duyệt thư mục và các bước tạo instance. Mỗi instance có `Documents/Instances/<tên>/instance.json`. |
| `ios/Accounts.m` | Luồng đăng nhập tương ứng bản PC cho Microsoft và Ely.by. Token nằm trong Keychain. Tên và UUID tài khoản đang chọn nằm trong tùy chọn của ứng dụng. |
| `ios/Rail.m`, `ios/AccountMenu.m`, `ios/InstanceDock.m` | Thanh điều hướng dọc động (chế độ Launcher và chế độ Instance theo mẫu Lucian 041), menu tài khoản góc trên phải theo mẫu Lucian 408 và thanh ngang danh sách instance góc dưới phải tự thu gọn khi mở instance. |
| `assets/icons/*.svg`, `assets/icons/LICENSE`, `src/icons.rs`, `ios/Icons.m` | Bộ [Phosphor Duotone](https://github.com/phosphor-icons/core/tree/2b75f3ad12b420c9504ef05df8d2564a28f8500e/assets/duotone), giấy phép MIT. Rust dùng resvg vẽ từ SVG trong IPA theo mật độ màn hình. UIKit lưu đệm ảnh và đổi màu theo trạng thái. |
| `ios/Splash.m`, `assets/splash/frame_001.jpg` … `frame_156.jpg` | Phát 156 ảnh JPEG ở 30 hình/giây, giữ ít khung đã giải mã trong bộ nhớ. Nguồn ảnh là [public/splash của LunarSpaceLauncher](https://github.com/foxstudio-201/LunarSpaceLauncher/tree/0f427d15695d0a817e1003d08765dac33258144a/public/splash). |
| `assets/xyostudio.png`, `assets/sakura-valley.jpg` | Logo gốc XyoStudio và ảnh nền trang chủ tạo riêng cho launcher. |
| `ios/Info.plist`, `ios/package.sh`, `build-ios.ps1` | Định danh, hạ tầng build và đóng gói IPA. Phiên bản ứng dụng trong Cargo và plist cần khớp khi phát hành. |

## 3. Các quyết định còn mở

| Nội dung | Điều cần làm rõ khi triển khai |
| --- | --- |
| Phiên bản mục tiêu | Kiểm thử đầu tiên với Java Edition 1.21.1 trên iPhone15,3 iOS 26.4.2. Cần kiểm tra nhiều phiên bản khác. |
| Cách chạy game | Xác định Java runtime và cách dựng hình phù hợp với phiên bản game. Kiểm chứng trên iPhone xem cách chạy đã chọn có cần JIT hay không, rồi ghi lại điều kiện thực tế. |
| Tài khoản và tính năng | Đã chốt Offline, Microsoft tương tác như bản PC và Ely.by. Khi tích hợp Java, dùng đúng tài khoản và instance đang chọn, xác thực lại phiên trực tuyến nếu cần, rồi gọi `recordSuccessfulPlay:` sau khi game khởi chạy thành công. Hỗ trợ mod còn để ngỏ. |
| Phân phối | Bản thử cài trực tiếp bằng xtool. Kênh phân phối chính thức chưa được chốt. |

## 4. Build và kiểm thử trên iPhone

- Trong PowerShell tại thư mục dự án, chạy `cargo test --locked` và `cargo clippy --locked --all-targets -- -D warnings`. Trên máy build hiện tại Rust 1.100.1 dùng target `aarch64-apple-ios` (cài bằng `rustup target add aarch64-apple-ios`).
- Chạy `.\build-ios.ps1 -Java` để xuất `build/XyoLauncher-Java-unsigned.ipa`. Cấu hình mặc định ở kho đầy đủ cũng chọn Java. Dùng JDK trong `D:\dev-tools\jdk-17` để biên dịch lớp khởi động. PowerShell build Rust, WSL Ubuntu-24.04 biên dịch UIKit bằng clang, SDK iPhoneOS của xcross và linker LLVM 19. Bản Java nhắm iOS 17.5 trở lên, bundle ID gốc `studio.xyo.launcher`.
- Khi iPhone đã ghép đôi và xtool đã đăng nhập, dùng `xtool install --udid "$id" --all build/XyoLauncher-Java-unsigned.ipa` trong WSL, với `id` lấy từ `idevice_id -l`. Trên máy hiện tại USB đi qua dịch vụ Apple trên Windows và biến `USBMUXD_SOCKET_ADDRESS` trỏ tới cầu nối cục bộ. Bản đã ký của lần cài đầu lưu tại `build/XyoLauncher.ipa`.
- Khi báo kết quả, ghi mốc xa nhất đã quan sát được trên iPhone. Các mốc cần phân biệt gồm **mở được launcher**, **Minecraft Java vào menu chính** và **vào được thế giới chơi**. Kèm phiên bản game, phiên bản iOS và lỗi cụ thể nếu còn vướng.

## 5. Nhật ký bàn giao

Sau mỗi thay đổi đáng kể, thêm mục mới nhất lên đầu phần này. Ghi ngày giờ, tệp đã thay đổi, kết quả đã kiểm tra và việc còn dang dở. Cập nhật bản đồ mã nguồn khi thêm, đổi tên hoặc di chuyển tệp chính.

### 14/12/2026 15:14 — Tạm dừng ở bản thử Xyo iOS 52

- Chủ dự án yêu cầu dừng phát triển và lưu trạng thái hiện tại lên nhánh `XyoCraft-Ios`. Đã hủy các lượt kiểm thử tự động và lịch báo cáo lúc 17 giờ. Giữ nguyên phiên iPhone. Không khởi động lại công việc theo các ghi chú cũ khi chưa có yêu cầu mới.
- Bản 52 đã vào được thế giới Java 1.21.1 trên iPhone với hồ sơ Offline. Hiệu năng khi chơi và phần tích hợp Bedrock vẫn đang thử nghiệm. Kho lưu mã nguồn, tài nguyên giao diện và các phép thử. Các đường dẫn tới bằng chứng ở `build/` chỉ có trên máy phát triển. Không đưa gói cài đặt, kho lưu thế giới, dữ liệu tài khoản hay khóa ký lên Git.

### 14/12/2026 15:13 — Đã cài bản 52, hồ sơ Offline bấm Chơi trực tiếp

- Chủ máy yêu cầu bỏ xác minh Microsoft khi chọn Offline, chỉ dùng Demo cho khách, tránh thêm nút đăng nhập trùng. Đã gỡ hai nút phụ và hộp thoại xác minh trong Workspace.m, Workspace.h, bỏ lưu và tra xác nhận Offline trong Accounts.m. Giữ đúng một lựa chọn Microsoft trong Thêm tài khoản. PlayMode.h và JavaVM.m phân biệt luồng khách, cục bộ và Microsoft. Chỉ khách có tham số Demo. Ely.by dùng danh tính cục bộ, không chuyển thông tin phiên Microsoft. Lỗi hồ sơ hoặc tài khoản thay đổi khi tải vẫn dừng và báo mã.
- Đã kiểm tra 6 phép thử test_aot.py, gồm test_play_mode.c và kiểm tra XyoEntry từ IPA, 3 phép thử test_runtime.py, 4 kiểm thử Rust và CRC đủ 335 mục. IPA build 52 có SHA-256 c3d3fca23d388e0ca5e61f9d5e755f43f3dd797f6fbe039f330108967924eaca. Ứng dụng cũ đã thoát trước khi cài. Đã xác nhận số bản 52 trên iPhone, mở PID 32174 lúc 15 giờ 09 phút 55 và gọi đường Chơi thông thường của Offline. Dòng Setting user trùng tên đang chọn và UUID cục bộ khớp thuật toán. Không đăng nhập Microsoft hay chuyển hồ sơ. Máy đã hiện màn hình Multiplayer và bắt đầu chạy máy chủ chơi đơn lúc 15 giờ 12 phút 10. Để chủ máy điều khiển, không gửi phím trong phiên Offline.
- Bổ sung lúc 15 giờ 13 phút. Đã vào thế giới cục bộ. Từ khi bắt đầu máy chủ đến khi tham gia mất 53 giây. Tên trùng hồ sơ đang chọn. [Ảnh](build/java-work/52-offline-world.png) và [nhật ký](build/java-work/52-local-world.txt). Người dùng đang chơi nên ưu tiên giữ nguyên phiên này. Dùng fps-offline-1.21.1.csv riêng với dữ liệu Demo. Sáu khoảng đầu trung bình 5,46 FPS, có lúc khựng khi tải cảnh.
- Hướng dẫn [DEVICE-TESTS.md](ios/java/DEVICE-TESTS.md) dùng cờ thử bổ sung -XyoOfflineTest để đi đúng đường Chơi của hồ sơ Offline. Launcher.m gọi cùng phương thức play: với người chơi. GameSurface.m chỉ nhận các thao tác Demo trên phiên khách. Không dùng lại lệnh của Demo khi người dùng đang chơi bằng hồ sơ thật. Chỉ thử đổi bản khi đã bảo đảm an toàn cho thế giới.

### 14/12/2026 15:05 — Đã cài Xyo 51. Tách hồ sơ Offline và Demo, đo bản 50 trong game

- Xyo 51 đã sửa Accounts.m, Workspace.h và Workspace.m, Launcher.m, JavaVM.h và JavaVM.m, JavaAssets.h và JavaAssets.m, bổ sung PlayMode.h và test_play_mode.c. Trang tài khoản hiển thị tên và loại hồ sơ, không gắn nhãn Demo cho tài khoản Offline. Nút Chơi với hồ sơ Offline dùng quyền đã xác minh còn hạn. Khi chưa có quyền, người chơi chọn tự xác minh bằng Microsoft và giữ danh tính Offline, hoặc chủ động thử Demo. Máy ảo dùng tên và UUID cục bộ, không chuyển mã đăng nhập Microsoft vào phiên Offline. Không tự chuyển loại hồ sơ. Quyền có hạn theo phiên xác minh trên thiết bị. Có thể dùng lại danh mục của phiên bản đã tải. Tài nguyên vẫn được kiểm tra SHA. Không tự đăng nhập, lưu hoặc đọc thông tin đăng nhập của chủ máy. Không tự bấm xác minh. Tách riêng thử nghiệm -XyoPlayTest chỉ áp dụng cho lượt đo Demo đã được cho phép, không chạy khi phiên đã xác minh.
- Đã kiểm tra script chọn chế độ bằng Clang trên WSL, 5 kiểm thử test_aot.py gồm 5 trường hợp giả lập với XyoEntry trong chính IPA. Chưa kiểm thử thật quyền Microsoft và chơi ngoại tuyến đã xác minh. IPA 51 có 335 mục, CRC đạt, SHA-256 a1548d279d15696fbd4fb8adbc316bf1edd0984dc05a376953284263920ae84c. Sau khi Xyo 50 lưu đủ các chiều lúc 15 giờ 01 phút 12 và tiến trình thoát, đã sao lưu Demo_World-before-51.zip gồm 23 tệp. Đã kiểm tra build 51 cài thành công và mở bình thường PID 32134 lúc 15 giờ 05 phút 27 để chủ máy sử dụng. Tránh ngắt việc kiểm thử tài khoản của người dùng.
- Bản 50 trên iPhone có dấu hiệu Perlin batch active. Từ khởi động máy chủ đến lúc nhân vật vào thế giới mất 49 giây. Chơi thực tế trung bình 3,88 FPS qua 27 khoảng, không chứng minh được cải thiện FPS. Xem [báo cáo](ios/java/NO-JIT.md). Không lặp lại LLDB nếu chưa có cách hợp lệ mới. Trong mẫu cũ 45, dùng entitysummary trên 45-stacks.txt thấy 35/110 ngăn xếp tick thực thể có Entity.updateFluidHeightAndDoFluidPushing và 16/110 có EntitySectionStorage.forEachAccessibleNonEmptySection. Nên tiếp tục thử tối ưu xử lý thể tích AABB và truy vấn chất lỏng khi không ảnh hưởng hành vi gốc. Nên tạo thử nghiệm đối chiếu trước khi đưa lên iPhone. Công cụ cục bộ xyo-local-tools.json đã ghi thêm hàm đọc và tổng hợp kết quả bản 50.

### 14/12/2026 14:55 — Xyo Java 50 đã cài, thử gộp các tầng Perlin

- Mã thay đổi gồm Arm64Bridge.c, Arm64Math.java, OctaveBatch.h, JavaVM.m, AOTPlan.inc, aot_plan.py và số bản trong ios/package.sh. Giữ đường đối chứng -XyoDisableOctaves. Chi tiết thử trong ios/java/NO-JIT.md và DEVICE-TESTS.md. Bộ test_perlin.py đã kiểm tra mã JNI dưới OpenJDK 21 x86-64 với 17.024 mẫu. Kết quả khớp từng bit, ba lần đo 68.096 mẫu cũng vậy. Tốc độ trên máy build chưa đại diện cho iPhone.
- Đã đạt 5 phép thử test_aot.py, gồm chuyển tham số hồ sơ giả lập qua XyoEntry trong IPA, 3 phép thử test_runtime.py, test_keys.c, cargo test và clippy. IPA có 335 mục, đã kiểm CRC và SHA-256 là 56a6e45f0e81192e346ecc0c0fb5ce30cfe3a4dd5590f5605aea100a1f0f3c50.
- Trước cập nhật, phiên Xyo 49 vẫn ở launcher, hồ sơ Offline, không chạy Java. Không có thay đổi cài đặt từ 12 giờ 44. Đã lưu Demo_World-before-50.zip trên ổ D gồm 23 tệp. Đã xác nhận PID về 0 trước khi cài. Thiết bị báo build 50. Mở bản đo lúc 14 giờ 54 phút 58 giây, PID 31979. Chỉ thử Demo và không chạm vào tài khoản. Chờ xác nhận nhiệt độ, menu và kết quả trong thế giới trước khi kết luận.

### 14/12/2026 12:45 — Kết quả thử JIT và tài khoản trên bản 49

- Đã xác nhận LLDB gắn vào Xyo 49 và tiếp tục luồng chính trước khi Java khởi động. Vẫn nhận XYO-J315 trong lúc LLDB đang kết nối, máy ảo báo Zero. LLDB và cầu nối đã kết thúc. Không có bằng chứng JIT hoạt động, không cần thử lặp cách này. Không phân phối hồ sơ ký hoặc tệp nhật ký của công cụ gỡ lỗi.
- Đối chiếu tại máy, tên trong hồ sơ Offline trùng tên mà Minecraft đã nhận. Đã mở lại Xyo bình thường để chủ máy đăng nhập nếu có hồ sơ Microsoft. Chưa kiểm chứng tài khoản có quyền Java. Tránh đóng launcher khi người dùng đang đăng nhập, không tự động bấm Chơi với hồ sơ Microsoft.
- Các lượt sau tập trung vào giảm chi phí mô phỏng và tốc độ tạo chunk. Gợi ý thử gộp các octave của Perlin thành một lần qua JNI sau khi đối chiếu bytecode và kiểm tra kết quả. Kiểm tra csdl, cấu hình và trạng thái nhiệt, so cùng góc nhìn khi được. Đừng dùng thời gian lưu ba phút hoặc một mẫu FPS ngắn để suy luận về toàn bộ trải nghiệm. Cập nhật NO-JIT.md, AGENTS.md và dữ liệu đo.
- Chạy các lệnh bằng PowerShell trực tiếp từ D:\dev\XyoLaunche_Ios. Bản ghi cục bộ build/java-work/xyo-local-tools.json gồm các hàm trợ giúp trong phiên này. Không công bố tệp đó. Nếu cần dùng lại, xem các chuỗi lệnh tương ứng và kiểm tra đường dẫn trước. Có thể dùng build-ios.ps1 -Java theo mục 4.

### 14/12/2026 12:37 — Đã cài thử lần lượt 47, 48, 49 và lưu bản đồ

- Nhánh XyoCraft-Ios. Dự án và mọi đầu ra ở ổ D. Bản 47 đạt 3,70 FPS trên 15 khoảng trong thế giới, máy chủ đến lúc vào thế giới mất 96 giây. Bản 48 đo 5,10 FPS qua 15 khoảng và 59 giây. Người dùng đã đổi cài đặt đồ họa lên 10 chunk, Fancy và bật AO, không tự hạ các lựa chọn đó. Cả hai lượt iOS báo thermalState 2 và dùng Zink theo tham số cho từng lượt. Cấu hình lưu của người dùng vẫn là Softpipe. Báo cáo ở [ios/java/NO-JIT.md](ios/java/NO-JIT.md).
- Bản 48 thêm ARM64 cho AABB và khoảng cách của cây khí hậu. Có bằng chứng cả hai đã gọi trên máy. Thêm lựa chọn thử HotSpot 21 cho Java 1.21.1 khi có quyền JIT qua gỡ lỗi. Không có quyền thì XYO-J315 rồi dùng Zero. Đã xác minh bản 48 vẫn chạy Zero. TrollStore không hỗ trợ iOS 26.4.2. Không can thiệp cơ chế bảo vệ.
- Trước khi cài 47 và 48 tiến trình trước đã thoát. Khi dùng 48 đã bấm Save and Quit to Title lúc 12 giờ 31 và chờ tới thông báo All dimensions are saved lúc 12 giờ 34 phút 13 giây. Đã kiểm tra CRC ba bản sao trong build/java-work/Demo_World-before-{47,48,49}.zip. Nếu phải cập nhật khi đang chơi, lưu trong game và chờ hoàn tất. Đừng lấy riêng dòng Saving worlds làm bằng chứng đã ghi xong.
- Cài 49 thành công. Người chơi chỉ có hồ sơ Offline đang chọn trong Xyo. Bản 49 sửa nhãn và liên kết Microsoft trong Tài khoản, kiểm tra lại lựa chọn sau tải và ngay trước khi khởi tạo Java. Hủy đăng nhập trả về bình thường. Chưa có hồ sơ Microsoft được xác minh để thử bản đầy đủ. Không chụp màn hình đăng nhập, không xem token hoặc đăng nhập thay người dùng.
- Lịch tiếp tục và báo cáo lúc 17 giờ Việt Nam đã bật trong chat. Dùng thử nghiệm Apple debugger giới hạn cho Xyo của người dùng. Khi không đo game, để máy nghỉ nếu có dấu hiệu nóng. Trợ giúp kỹ thuật trong [ios/java/DEVICE-TESTS.md](ios/java/DEVICE-TESTS.md).

### 14/12/2026 12:11 — Đo Java trong thế giới và biên dịch trước phần tính toán

- Đã cài bản 45 để lấy mẫu luồng vẽ và luồng tạo địa hình trên iPhone. Dùng Demo World có sẵn, lưu và về menu. Bản 46 cài cùng định danh qua USB, không bật JIT. Ảnh, dữ liệu, cách kiểm tra và giới hạn ở [ios/java/NO-JIT.md](ios/java/NO-JIT.md).
- Thêm HotSampler.java, read_profile.py, KernelMath.java, kernel_aot.py, Arm64Kernels.h, Arm64Math.java, Arm64Bridge.c và các quy tắc đã kiểm tra SHA-256 trong AOTPlan.inc. Không sửa JAR đã tải. Chỉ bật với Ưu tiên FPS của 1.21.1. Ảnh động dùng khung gốc, giảm lấy mẫu hiệu ứng quanh người chơi. Bản 46 đã chạy cả hai hàm ARM64 khi mở lại thế giới. Từ lúc khởi động máy chủ tới khi vào thế giới mất 95 giây. Trung bình 1,95 FPS trong 33 khoảng đo. Máy chủ vẫn chậm.
- Build 47 thêm gộp ảnh động khi một lượt vẽ có nhiều bước. Đã kiểm tra CRC toàn bộ 226 mục trong IPA, chạy được 4 test AOT, 3 test runtime, test phím, 4 test Rust và clippy. Tiếp tục đo khi phiên đang chơi đã lưu và thoát. Lưu ý Zink chỉ được chọn bằng tham số trong lượt đo, không ghi đè cài đặt bộ dựng hình của người dùng.

### 14/12/2026 11:48 — Mở lại thế giới thành công trên bản 44

- [Báo cáo không JIT](ios/java/NO-JIT.md) kèm [số đo](build/java-work/fps-demo-1.21.1.csv) và [ảnh](build/java-work/44-spawn.png). Đã vào thế giới cũ qua Zink sau 191 giây kể từ lúc khởi động máy chủ, dùng analog và có nút ảo. Tạm dừng đã ghi level.dat, entities và playerdata. Chưa xác minh thoát về menu bằng Save and Quit. Kiểm tra riêng quyền chơi bằng tài khoản Microsoft, bàn phím vật lý, xuất và nhập qua Tệp vẫn còn.
- Duy trì điều kiện mở Xyo là chơi, không bật JIT từ máy tính hoặc ứng dụng khác. Chưa đạt FPS chơi mượt. Không đưa FPS màn hình chờ làm kết quả khi chơi.

### 14/12/2026 11:41 — Mở thế giới cũ và biểu tượng PNG

- Bản 43 chạy chế độ thông dịch. Menu có 4 mẫu 15,24, 13,08, 13,18 và 12,49 FPS. Máy chủ mở lại lúc 11 giờ 29 phút 05. Gặp lỗi JavaAWTAccess khi MinecraftServer.j mở icon.png lúc 11 giờ 37 phút 38. Tới đó G1 ghi 56 lần dừng tổng cộng 356 ms, lần dài nhất 20,94 ms. Tệp vùng đã ghi tổng 3.944.448 byte ở lần đo kế tiếp.
- Bản 44 đã cài và chạy kiểm thử giải mã, ghi lại biểu tượng 64 × 64 của chính Demo_World vào bộ nhớ bằng Apple ImageIO thành công. Không sửa tệp biểu tượng gốc, không sửa JAR Minecraft. Đây là tương thích hẹp với API trong máy chủ 1.21.1. Các lớp java.awt.image và javax.imageio đặt trước phần tùy chọn của gói Java trong boot classpath. Việc hỗ trợ plugin dùng đầy đủ java.desktop còn để ngỏ.

### 14/12/2026 11:27 — Bố cục, thử hiệu năng không JIT

- Phiên 39 đã kết thúc khi chưa thấy xác nhận lưu toàn bộ thế giới, bốn tệp .mca khu vực vẫn rỗng. Bản 41 đã cài, cho mở danh sách từ launcher. [Bố cục analog](build/java-work/41-layout-editor.png). Bài thử đọc lại tệp [JSON mẫu](build/java-work/41-sample-layout.json) và từ chối 6 trường hợp sai trả về OK. Chưa thử giao diện trình chọn tệp iOS. Bản 42 điều chỉnh thanh công cụ tránh che nút, cho kéo bằng nhãn.
- Đối chiếu Amethyst-iOS-MyRemastered ở commit 76baae8bb3bd2bef1cd8a92428bfadd0ecfd0fca tại build/java-work/Amethyst-Remastered-review. Đọc riêng các nguồn kiểm tra bằng Git blob ID. Không chạy dự án đó. Xem Natives/JavaLauncher.m dòng 2206–2236, Natives/ZinkConfig.m dòng 276–338 và 492–512, Natives/ctxbridges/osm_bridge.m, JavaApp/src/launcher/net/kdt/pojavlaunch/PojavLauncher.java.
- Bản 43 dùng Zero -Xint, không có JIT. Khi bật Ưu tiên FPS và heap ít nhất 1.024 MB, thử G1GC, mục tiêu tạm dừng 50 ms, gộp chuỗi trùng. Yêu cầu mesa_glthread và cache 128M, chưa xác minh driver đã nhận glthread. Đã xác nhận khi thử lần đầu bộ dựng hình lưu trên máy là Softpipe. Thử lần hai dùng -javaRenderer zink chỉ trong phiên đo. G1, A16 và thử vẽ đều được xác nhận trên iPhone. Không sửa lựa chọn renderer của người dùng.

### 14/12/2026 11:07 — Đã chạy thế giới trên máy, đo hiệu năng, bổ sung tài khoản và bố cục

- Bản 39 cài qua USB. Đang thử Minecraft 1.21.1 demo trên máy 15,3. Đã vào [thế giới](build/java-work/39-world.png) và mở [túi đồ](build/java-work/39-world-input.png). Chạy máy chủ tích hợp lúc 10 giờ 53 phút 59, chuẩn bị vùng xuất hiện lúc 10 giờ 58 phút 40, vào game lúc 11 giờ 03 phút 05. Giai đoạn chuẩn bị vùng xuất hiện 259.423 ms. FPS ở menu từ 12,8 đến 15,1 trong các khoảng 5 giây ổn định, trong thế giới khi thao tác có lúc chỉ 1 FPS. Khi đó luồng render dùng 76–82% một lõi, glFinish khoảng 1 ms. CPU tổng trên bảng là % toàn máy. Chưa đạt hiệu năng chơi mượt.
- Bản 40 và 41 có chế độ chạm trực tiếp hoặc rê tương đối. Giữ ngón tay 350 ms để kéo, thả để nhả chuột. Thêm Cài đặt › Bố cục điều khiển, danh sách, tạo/đổi tên/nhân bản/xóa, nhập và xuất JSON xyo.controls.v1 tối đa 64 KiB. Dùng chung bộ điều khiển trong libglfw.dylib khi chỉ chỉnh nút, không nạp Java.
- Tài khoản không đăng nhập có thể chơi demo, tài khoản Microsoft kiểm tra quyền Java và khớp UUID với hồ sơ trước khi chạy, làm mới phiên qua Keychain nếu cần. Chưa kiểm chứng bằng tài khoản Microsoft sở hữu Java trên thiết bị. Không ghi phiên xác thực vào tệp. Kiểm tra CRC IPA bản 41 đạt. Chờ thế giới phiên 39 lưu xong để cài.

### 14/12/2026 10:51 — Cài đặt lớp điều khiển và đo hiệu năng

- Bản 37 lại dừng ở 18%. Bản 38 cài với Menu trên khung hình thật. Ảnh [chỉnh bố cục](build/java-work/38-editor.png) và [theo dõi FPS tại menu](build/java-work/38-menu-2.png). Hỗ trợ tối đa tám nút mới và thêm phím tắt, có lưu vị trí theo vùng màn hình an toàn. Ở khoảng 10 giờ 48 phút 35 giây ứng dụng rời tiền cảnh. Xyo khởi động lại với mã tiến trình khác trước khi có chunk đầu tiên trên đĩa.
- Bản 39 đã bỏ điều tiết 5 FPS trong lúc tạo thế giới. Cài đặt Ưu tiên FPS cho Minecraft 1.21.1 áp dụng 720 × 334, giới hạn 60, giảm tầm nhìn và hiệu ứng. `ios/java/Performance.h` giữ từng giá trị cũ trong .xyo-fps-options.json để phục hồi ở lần mở game sau khi tắt. JavaAssets giữ danh mục mới trong một ngày, vẫn kiểm tra mã SHA của tệp. Nếu có -XyoMeasure trong demo, logs/xyo-render.txt ghi thời gian, lượt swap mỗi giây, CPU luồng render theo một lõi và ms chờ glFinish. Khi đo, chỉ ghi ảnh theo yêu cầu.

### 14/12/2026 10:36 — Kiểm tra bản 37 trên iPhone

- Đã ký và cài. Phép thử riêng trên Softpipe công bố OpenGL 3.3, biên dịch và vẽ GLSL 150, đọc đúng màu. Zink qua Metal vẫn là lựa chọn mặc định. [Ảnh bộ dựng hình](build/java-work/37-graphics.png). Chưa đo chơi game bằng Softpipe.
- [Console](build/java-work/37-console-empty.png) trống sau khi mở launcher dù đang có các tệp log cũ. [Chỉnh RAM](build/java-work/37-memory.png) hiển thị giá trị 1.024 MB và dải 256–2.112 MB ở thời điểm đo. Hàm xóa instance đã xóa đúng bản rỗng có tên UUID tạo trong lượt thử, giữ lại 1.21.1 và Demo_World. Bài thử không chạm nút xác nhận trên dữ liệu của người dùng.
- Báo cáo cpu_resource hồi 10 giờ 25 phút ghi hệ thống không can thiệp. Không kết luận nguyên nhân bản 35 thoát chỉ dựa vào báo cáo đó. Chạy kiểm tra lượt sau không bật ghi ngoại lệ Java chi tiết.

### 14/12/2026 10:34 — Menu, khởi tạo thế giới, trình dựng hình và phím

- Bản 35 vượt qua màn hình Welcome, bấm Continue và Play Demo World thành công. Ảnh lấy trong Xyo tại [menu](build/java-work/ios-frame-35menu.png). Máy chủ tích hợp bắt đầu chạy trên điện thoại, tạo level.dat và các thư mục region, DIM1, DIM-1. Lúc 10 giờ 31 phút 40 giây, nhật ký tạo khu vực xuất hiện đạt 18% rồi tiến trình kết thúc. Chưa có bằng chứng về nguyên nhân.
- Bản 36 và 37 bổ sung bàn phím ngoài, nhập chữ bằng Aa, phím tắt và hàng 1–9. Đưa độ nhạy, tay thuận, đảo Y vào game. Cài đặt độ phân giải, thử Zink và Softpipe. Console chỉ hiển thị phần mới tính từ lúc bấm Chơi, theo dõi riêng tệp đã thay thế. RAM theo bộ nhớ máy và phần có thể cấp cho tiến trình, bước 64 MiB. Mã phím qua kiểm thử C ở WSL. Chưa xác nhận bàn phím Bluetooth thực tế.

### 14/12/2026 10:24 — Màn hình chào Java, điều khiển và kiểm thử thiết bị

- Bản 34 dựng được màn hình tải Mojang và Welcome to Minecraft trong thế giới đồ họa của game. Lỗi socket đã hết. Khi chạm, callback của liblwjgl bị dừng trong pthread_getspecific. Luồng đóng gói nạp thủ công bằng dlopen nên bản 35 gọi JNI_OnLoad đúng một lần với JavaVM để khởi tạo dữ liệu của luồng.
- GameSurface xử lý thao tác menu, xoay góc nhìn và các nút khi Minecraft khóa con trỏ. Tạm giữ màn hình thức khi Java chạy. Nếu dùng đồng thời các cờ kiểm thử -XyoFrameTest và -XyoTestButtons trong demo, chỉ cho phép thử hai nút màn hình chào và bắt đầu demo với đúng PID của phiên đó. Chạy bình thường không bật lưu ảnh hoặc thao tác thử.
- Trên iPhone, đặt options.txt lần đầu cho instance thử 1.21.1 chưa có thế giới và chưa có cài đặt. Tầm nhìn 3, mô phỏng 5, tối đa 30 FPS, đồ họa nhanh, hạt giảm, mipmap 0. Bản 35 cài thành công. Đạt kiểm tra CRC IPA, 4 kiểm thử Rust, Clippy và 3 kiểm thử Java. Còn cần kiểm tra bấm nút và mở thế giới.

### 14/12/2026 10:17 — Thử dựng hình Java 1.21.1 trên A16

- Bản 30 dừng ở callback lỗi khi không tạo được context. Bản 31 và 32 kiểm tra trước lúc mở game và báo XYO-G403/G406. Zink mặc định công bố OpenGL 2.1. Bản 33 yêu cầu chế độ tương thích Mesa 3.2, GLSL 150. Chỉ đi tiếp nếu biên dịch, liên kết, vẽ tam giác và đọc đúng màu từ bộ đệm GPU. Phép thử đã qua trên máy. Không dùng giá trị phiên bản để suy ra đầy đủ tính năng.
- Game đã chạy đến CoreAudio, tạo atlas khối, hạt, GUI và biên dịch shader. Báo cáo lỗi lúc 10 giờ 15 phút 48 giây ghi IllegalAccessError khi mở socket do jdk.net. Bản 34 giữ nguyên JAR gốc, bỏ qua mô-đun tùy chọn jdk.net trong cache iOS để java.base dùng socket tiêu chuẩn. Thêm chế độ thử -XyoFrameTest chỉ lưu bộ đệm của game khi chạy demo. Chưa xác minh menu và thế giới.

### 14/12/2026 10:04 — Từ bước khởi tạo game tới cầu nối GLFW

- Bản 27 vào Datafixer Bootstrap, ghi latest.log trong thư mục instance, nhận lỗi thiếu liblwjgl. Bản 28 thêm thư viện động iOS đã ghim SHA-256 từ dự án Amethyst. `Workspace.m` sắp xếp log theo thời điểm cập nhật và lọc khối XML trùng. Phiên bản đã xác minh đủ có thể mở nhanh, bấm Chơi vẫn kiểm tra lại. Bản 29 đăng ký được 4.247 hàm JNI và gọi GetVersion trên iPhone. Thông báo chênh lệch phiên bản LWJGL còn xuất hiện. Ngoại lệ tiếp theo là thiếu libglfw.dylib. Cả ba bài kiểm tra trong `test_runtime.py` đã đạt.
- Bản 30 thêm thư viện GLFW 3.4 biên dịch cho iOS, bộ đệm OSMesa, Zink, MoltenVK và mã chuyển khung hình thật lên UIKit. Cần xác minh riêng quá trình khởi tạo OpenGL, menu, điều khiển cảm ứng và thế giới. Thanh ghi lỗi hệ thống còn cảnh báo do OSHI dùng JNA trên iPhone. Không dùng ảnh thay cho khung hình game.

### 14/12/2026 09:53 — Kết nối JNI, hệ thống tệp JAR và chẩn đoán khởi động

- Đọc lỗi gốc của bản 24 tại khối catch trong Main, xác nhận thiếu getLocalHostName. `ios/package.sh` liên kết đủ 480 hàm JNI từ máy ảo. `JavaVM.m` đăng ký hàm IPv4 và IPv6. Build 25 đã qua lỗi lấy tên máy, thiếu bộ đọc đường dẫn jar. `runtime.py` bổ sung lớp jdk.zipfs và dịch vụ Java tương ứng. Bản 26 xác nhận zipfs hoạt động rồi phát hiện thiếu management và đường dẫn tương đối đến latest.log chưa đúng.
- Bản 27 thêm mã quản lý máy ảo từ 11 tệp OpenJDK đã ghim SHA-256 vào `openjdk-verify.json`, biên dịch cho iPhone và đặt thư mục làm việc của phiên Java theo instance. Đã giới hạn việc ghi chẩn đoán ngoại lệ JVM cho phiên chạy thử demo có tham số riêng. Chưa xác minh vào menu, tạo cửa sổ đồ họa hay vào thế giới.

### 14/12/2026 09:47 — Phối hợp thư viện Java theo phiên bản

- Bản 20 gọi được bộ xác minh OpenJDK. Bản 21 xử lý truy cập từ java.logging nhưng gặp JavaAWTAccess do lớp chuẩn 21 khác máy ảo 27. Build 22 lỗi khi ký với nhiều tệp rời. Bản 23 gom 485 lớp chuẩn Java 27 trong java-compat.jar, kiểm tra SHA-256 và giải nén vào Caches. Đã chuyển dữ liệu cấu hình đi kèm máy ảo sang phiên bản 27 trong `runtime.py`. Bản 23 qua bước logging rồi gặp Game version not set trong lúc tạo báo cáo lỗi. Bản 24 thêm `-XyoTraceJava` chỉ cho tài khoản demo để chẩn đoán ngoại lệ trước khi khởi tạo game, giới hạn tệp ở 2 MB với một bản xoay vòng.

### 14/12/2026 09:38 — Minecraft Java đã gọi Main.main trên iPhone

- Bản 17 ghi nhận thiếu jimage. Bản 18 dùng FileChannel của OpenJDK qua `jdk.image.use.jvm.map=false`, nạp thành công lớp Main từ bản game đã ký. Đã tách `studio.xyo.launcher.XyoEntry` khỏi gói mặc định để tránh xung đột chữ ký giữa lớp của Xyo và lớp của game. Bản 19 đã ghi nhận lệnh gọi tới `net.minecraft.client.main.Main.main(SourceFile:207)` lúc 09:37:10 rồi báo `java.lang.VerifyError: Could not link verifier` khi khởi tạo bộ đọc dữ liệu game. Chưa vào menu và thế giới.
- `ios/java/openjdk-verify.json` ghim phiên bản và mã SHA-256 của 10 tệp từ OpenJDK. `ios/java/runtime.py` kiểm tra các tệp, `ios/package.sh` biên dịch check_code.c cho arm64 iOS và liên kết VerifyClassForMajorVersion cho bản 20. Vẫn giữ xác minh bytecode và chữ ký JAR. `JavaVM.m` và `JavaAssets.m` truyền đường dẫn cấu hình nhật ký theo metadata game.

### 14/12/2026 09:30 — Xác minh tải đủ tệp và khắc phục lỗi nạp thư viện lớp

- Build 15 cài thành công. Trên thiết bị thật, [ảnh 12%](build/java-work/15-progress.png) và [ảnh 62%](build/java-work/15-progress-long.png) có cột cố định, cuối tên dài mờ dần. Bộ tải đã xác minh 3.938 tệp, 914.983.755 byte. Có 3.913 tên tài nguyên và 3.890 đối tượng riêng. Lần khởi động đầu thoát trong `ClassLoader::open_zip_file` khi thêm JAR vào đường dẫn khởi động của máy ảo.
- Build 16 thay đổi `JavaVM.m`, `JavaRuntime.m`, `JavaAssets.m`, `ios/package.sh`. Giải nén 14.314 mục JAR bổ sung vào Caches, nạp thư mục và gọi được XyoEntry. Đã thu lỗi XYO-J306 thiếu java.security khi tải lớp Main. Thêm `ios/java/test_runtime.py` cho WSL, qua kiểm tra bốn gói và dữ liệu hỏng. Build 17 bổ sung cấu hình OpenJDK di động từ gói 25 đã ghim SHA-256 trong `runtime.py`. Cần kiểm tra tới đâu trong game.
- Đã kiểm tra [Trang chủ](build/java-work/16-home.png), [danh sách có Xóa](build/java-work/16-instances.png), [Mod](build/java-work/16-mods.png), [Shader Pack](build/java-work/16-shaders.png) và [Resource Pack](build/java-work/16-packs.png) bằng giao diện UIKit thật. Tham số kiểm thử riêng `-XyoReviewUI` ghi các ảnh từ bên trong view của Xyo vào Documents/XyoUITest. `-XyoPlayTest` tự bấm Chơi cho instance Trang chủ. Không dùng các tham số này khi mở thông thường.

### 14/12/2026 09:24 — Tải lại từ đầu và kiểm tra giao diện Xyo trên iOS

- Build 14 đã cài qua USB. Xác minh instance cũ chỉ có nhật ký và các thư mục trống. Theo yêu cầu của chủ máy đã xóa 2.453 tệp do lượt tải trước tạo, đối chiếu bằng metadata Mojang cho 1.21.1, rồi thay instance qua dịch vụ tài liệu của iOS bằng bản có UUID mới, RAM 1.024 MB. Tài khoản được giữ nguyên. Xóa từ trong Xyo chỉ tác động tới thư mục của instance, có xác nhận và chờ huỷ tải trước khi xóa.
- `ios/Launcher.m`, `ios/InstanceDock.m`, `ios/Workspace.h`, `ios/Workspace.m` và `src/lib.rs` đưa ảnh nền, logo, danh sách và console vào giao diện. Đã thấy console trực tiếp khi tải. Nhật ký ghi đủ các mốc 0% đến 100% của danh mục, chỉ mục, tải và giải nén Java 21, tệp game, thư viện và cấu hình log. Lượt tải các tệp âm thanh còn tiếp diễn. Đã đổi thanh co giãn thành cột cố định cho build 15.
- Build 12 đã chạy được `System.getProperty("java.version")` trực tiếp trên iPhone với OpenJDK Zero 27-internal. Dùng java.base có sẵn trong IPA và các lớp bổ sung theo yêu cầu của game. Không khẳng định đang chạy JVM 21. Đã thử giải nén và kiểm tra CRC cho các gói lớp Java 8, 17, 21, 25 trên D. Rust qua 4 bài kiểm tra, Clippy đạt. Cần xác minh việc gọi Main, dựng hình và vào thế giới.

### 11/12/2026 — Thẻ nổi cho cài đặt, thư mục và Microsoft, build 7

- Chủ dự án chọn kiểu thẻ nổi giữa màn hình của nút **+ tạo instance** cho Điều khiển cảm ứng, Java và tài nguyên, trình xem thư mục và đăng nhập Microsoft. Dùng `XyoPresentNavigationCard` trong `ios/Workspace.m` và `ios/Workspace.h`. `ios/Accounts.m` mở trình duyệt xác thực bên trong thẻ. Thẻ rộng hơn cho trang Microsoft và co theo chiều ngang của iPhone.
- Các biểu mẫu dùng cùng khung bo góc, nền tối mờ và chừa chỗ cho bàn phím. Khi mở thư mục từ cài đặt Java, các trang dùng chung một thẻ. Nút quay lại khôi phục cả nội dung người dùng đang nhập.
- Đã kiểm tra trên iPhone vị trí thẻ khi mở và đóng cả bốn mục, mở bàn phím trong phần Java, quay lại từ thư mục và hủy màn hình Microsoft. Các ca này giữ nguyên cài đặt và tài khoản của người dùng. Bốn kiểm thử Rust và Clippy đã đạt.

### 11/12/2026 — Sửa logo và tiêu đề khi chuyển trang, build 6

- Trong `ios/Launcher.m`, giữ cùng một hàng tiêu đề suốt vòng đời màn hình, thay nội dung chữ khi đổi trang. `ios/InstanceDock.m` chỉ cập nhật bố cục bên trong thanh instance khi chạy hiệu ứng thu gọn. Giữ khoảng chạm bên ngoài thanh cho nội dung trang.
- Đã tái hiện trên iPhone ở build 5. Chụp vùng tiêu đề theo nhịp làm mới màn hình trong chín lần chuyển giữa Trang chủ, Phiên bản, Cài đặt và Tài khoản, có cả thao tác liên tiếp. Trước khi sửa có khung hình logo vượt 1.200 điểm. Sau khi sửa, logo giữ kích thước 34 × 34 điểm trong đủ 304 khung hình. Ảnh logo giống nhau từng điểm ảnh và mỗi trang có đúng một hình chữ ổn định. Xem `build/chuyen-trang-build-5-va-6.png`. Bốn kiểm thử Rust và Clippy đều đạt.

### 11/12/2026 00:41 — Menu dọc động, thanh ngang instance, menu tài khoản 408 và thẻ tạo instance, build 5

- Cập nhật điều hướng trong `src/lib.rs`, `ios/XyoUI.h` và `ios/Rail.m`: thanh dọc mặc định chỉ giữ Trang chủ và Phiên bản (bỏ Cài đặt và Tài khoản để tránh trùng với menu góc trên phải); khi mở Cài đặt/Tài khoản từ menu góc trên phải, thanh dọc không tô chọn sai mục. Khi chọn một instance, thanh dọc tự chuyển sang chế độ Instance gồm Trang chủ, Log, Mod, Shader, Resourcepack và Cài đặt instance.
- Thêm `ios/InstanceDock.m` hiển thị danh sách instance dạng icon theo chiều ngang ở góc dưới phải cùng nút tạo mới (`+`). Khi nhấn vào một instance, thanh ngang thu gọn về góc dưới phải và chỉ mở rộng trở lại khi quay về Trang chủ.
- Thêm `ios/AccountMenu.m` (port từ Lucian UX/UI Prompt #408, giữ bình luận giấy phép MIT) ở góc trên phải: nút avatar có chấm trạng thái, menu bật lò xo theo thứ tự (tên tài khoản, Tài khoản, Cài đặt, Trợ giúp, Đăng xuất), hỗ trợ bàn phím (Mũi tên/Esc/Enter), nhấn ngoài để đóng, Light/Dark token và Giảm chuyển động.
- Thiết kế lại luồng tạo instance trong `ios/Catalog.m` và `ios/Workspace.m` sang dạng thẻ nổi căn giữa có nền tối mờ giống hộp thêm tài khoản (`AccountPicker`). Thêm 7 SVG Phosphor Duotone mới vào `assets/icons/` (`terminal-window`, `puzzle-piece`, `sparkle`, `package`, `sign-out`, `plus-circle`, `question`), cập nhật `ios/Launcher.m`, `ios/package.sh` và `ios/Info.plist` (build 5).
- Đã đạt 4/4 kiểm thử Rust (`cargo test --locked`), `cargo clippy --locked --all-targets -- -D warnings` và đóng gói thành công `build/XyoLauncher-unsigned.ipa`. Chưa cài thử trực tiếp lên iPhone vật lý trong lượt này.

### 11/12/2026 — Cài đặt, tài khoản và instance Vanilla, build 4

- Trang chủ có nút Chơi, tên instance và tài khoản đang chọn. Luồng tạo instance gồm chọn phiên bản, đặt tên, RAM và Java. Thư mục trùng tên dùng hậu tố `-(1)`, `-(2)`. Cài đặt có tay thuận, độ nhạy, đảo trục Y, đường dẫn Java thủ công và thư mục tài nguyên trong Documents.
- Bộ lọc mặc định là Tất cả. Danh mục đóng gói có 1.041 ID duy nhất, gồm hai manifest và ba biến thể 2.0 ngày Cá tháng tư năm 2013. Lưới có tìm kiếm và dùng icon Vanilla của bản PC. Danh mục cập nhật độc lập với số build. Thêm kiểm thử so sánh toàn bộ tập ID nguồn với kết quả đưa ra lưới.
- Hộp thêm tài khoản có Offline, Microsoft Account và Ely.by. UUID offline dùng MD5 của chuỗi UTF-8 `OfflinePlayer:<tên>`, giữ nguyên hoa thường, đặt UUID version 3 và RFC 4122 variant. Đã đối chiếu Steve, steve, Alex và Notch. Đăng nhập Microsoft mở trang của Microsoft và xác thực Xbox Live, XSTS, Minecraft Services rồi đọc hồ sơ Java. Chưa thử hoàn tất bằng tài khoản Microsoft hoặc Ely.by cá nhân.
- Đã đạt bốn kiểm thử Rust và Clippy. Giai đoạn này chuẩn bị cấu hình chơi. Tải game, runtime và chạy thế giới Java thuộc mốc sau.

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
