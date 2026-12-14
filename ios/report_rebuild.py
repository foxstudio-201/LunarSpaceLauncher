"""Produce a user-facing build report after the artifact integrity checks."""
import hashlib
from pathlib import Path
from datetime import datetime
from game_recovery_progress import OUTPUT, read, replace, count, ZONE


def verify_zip(path,digest):
    with path.open("rb") as f:
        if hashlib.file_digest(f,"sha256").hexdigest()!=digest:
            raise ValueError("Archive changed "+path.name)


def report():
    a=OUTPUT.parent
    source=read(a/"recovered-sources.json")
    link=read(a/"recovered-link.json")
    if link["defined"]!=source["total"] or any(row["undefined"] for row in link["groups"].values()):
        raise ValueError("Link test disagrees with fragment count")
    kit=read(a.parent.parent/"source-build-check.json")
    package="XyoRebuild.zip"
    kit_dir="XyoRebuild"
    results="source-build-check.json"
    method="hai lần build sạch ngoại tuyến trên Windows và WSL"
    verify_zip(a/"RecoveredSources.zip",source["archive_sha256"])
    verify_zip(a.parent.parent/"XyoRebuild.zip",kit["sha256"])
    latest=a.parent.parent/"source-build-check-D.json"
    if latest.exists():
        updated=read(latest)
        if (updated["archive"]!="XyoRebuild-D.zip" or not updated["main_project_tests_equal"]
                or not updated["pc_results_equal"] or updated["build_drive"]!="D:"
                or updated["world_comparisons"]!=kit["world_comparisons"] or len(updated["builds"])!=2):
            raise ValueError("Check the relocated source archive and test reports")
        verify_zip(a.parent.parent/updated["archive"],updated["sha256"])
        kit=updated
        package=updated["archive"]
        kit_dir="XyoRebuild-D"
        results=latest.name
        method="build ngoại tuyến trong hai thư mục trên D, chạy lại sau khi sửa cách khôi phục môi trường PowerShell"
    if f"Checked {source['total']} fragments. No runtime execution." not in (OUTPUT/"work/check-leaves.log").read_text():
        raise ValueError("Missing clean library check")
    if (OUTPUT/"work/check-leaves.err").stat().st_size:
        raise ValueError("Inspect the library check log")
    progress=read(OUTPUT/"progress.json")
    verified=read(OUTPUT/"verification.json")
    extra=read(OUTPUT/"extended-check.json")
    quality=read(OUTPUT/"code-quality.json")
    syntax=read(OUTPUT/"syntax.json")
    ordinary=read(OUTPUT/"classic-layouts.json")
    assets=read(OUTPUT/"asset-check.json")
    transforms=read(a.parent/"transform-check.json")
    camera=read(OUTPUT/"camera-entity-check.json")
    debug=read(OUTPUT/"debug-inputs.json")
    if set(debug)!=set(progress["images"]):
        raise ValueError("Debug input scan did not cover all slices")
    with_info=sum(any(row.values()) for row in debug.values())
    groups=source["groups"]
    main=[row for row in groups.values() if row["image"]=="minecraftpe"]
    nmain=sum(r["matched"] for r in main)
    narrow=sum(r["one_instruction"] for r in main)
    size=sum(r["matched_bytes"] for r in main)
    whole=main[0]["text_bytes"]
    available=quality["totals"]["pseudocode"]
    bad=quality["totals"]["without_pseudocode"]
    if (sum(x["matched"] for x in groups.values())!=source["total"] or
        available!=extra["all_slices_pseudocode"] or bad!=extra["all_slices_outstanding"] or
        available+bad!=verified["verified_table_entries"] or verified["not_retried"] or
        not progress["extended_complete"] or not syntax["included_extended"] or
        not syntax["all_retries_available_at_start"]):
        raise ValueError("Reports are not aligned")
    compiled=sum(syntax[k]["total"]["checked"] for k in ["primary","retry","extended"])
    failed=sum(syntax[k]["total"]["failed_batches"] for k in ["primary","retry","extended"])
    target=quality["images"]["minecraftpe"]
    lines=["# Xyo và Bedrock iOS 1.26.52.03","",
           "Cập nhật lúc "+datetime.now(ZONE).strftime("%H:%M ngày %d/%m/%Y")+" theo giờ Việt Nam.","",
           "**Chưa có bản Minecraft tích hợp có thể build lại hoặc cài trên iPhone.** "
           "Hai gói dưới đây được kiểm tra riêng. Không gói nào chứa ứng dụng Minecraft hoặc IPA mới.","",
           "## Hai bộ nguồn đã build lại","",
           "| Bộ nguồn | Kết quả | Giới hạn |","| --- | --- | --- |",
           f"| [Xyo và bộ dịch Metal](../../{package}) | {count(kit['files'])} tệp đã kiểm tra, {method} | Cần IPA gốc để đối chiếu. Chương trình kiểm thử chỉ dùng để liên kết. |",
           f"| [Hàm C++ được khôi phục](RecoveredSources.zip) | {count(source['total'])} đoạn khớp từng byte với các vùng lệnh gốc, {count(source['distinct'])} mẫu khác nhau | Nằm trong các thư viện rời, không khôi phục được quan hệ gọi giữa chúng. |","",
           f"Mỗi ZIP có README.md hướng dẫn build và kiểm tra. [Hai lần build Xyo](../../{results}) đạt cùng kết quả kiểm thử. "
           "Có thể đối chiếu riêng SHA-256 của thư viện tĩnh và hai framework trong báo cáo. "
           "Bản kiểm tra chạy trên PC với dữ liệu mô phỏng, chưa xác nhận bằng GPU của iPhone.","",
           "## Mức độ khôi phục chương trình chính","",
           f"Trong {count(progress['images']['minecraftpe']['entries'])} đầu hàm, {count(nmain)} đoạn C++ có mã máy trùng với toàn bộ khoảng từ một đầu hàm đến đầu kế tiếp, gồm {count(narrow)} đoạn chỉ dài một lệnh. "
           f"Các đoạn khớp chiếm {count(size)} trên {count(whole)} byte của vùng lệnh, tương đương {format(100*size/whole,'.4f').replace('.',',')}%. "
           "Chỉ số này không đánh giá khối lượng công việc còn lại. Tên, kiểu và lời gọi ban đầu chưa được xác thực.","",
           "| Nhóm | Đoạn khớp | Một lệnh | Số byte khớp |","| --- | ---: | ---: | ---: |"]
    for k,r in groups.items():
        lines.append(f"| {k} | {count(r['matched'])} | {count(r['one_instruction'])} | {count(r['matched_bytes'])} |")
    lines+=["","[Kết quả so byte](recovered-sources.json) · [Nhật ký build lại từ ZIP](full/work/check-leaves.log)","",
            f"[Thử liên kết arm64](recovered-link.json) kiểm tra đủ {count(link['defined'])} tên hàm tự đặt trong {len(link['groups'])} nhóm riêng. Không nhóm nào có ký hiệu ngoài chưa giải quyết. Không nhóm nào là chương trình chạy game. Thử nghiệm không liên kết tệp thực thi gốc.","",
            "## Đối chiếu toàn IPA","",
            f"- [Ba lượt phân tích](full/PROGRESS.md) đã đọc {count(progress['totals']['entries'])} mục trên 10 biến thể của bảy tệp. Có {count(available)} đoạn mã giả đạt tiêu chí đếm và {count(bad)} mục dở dang hoặc thiếu mã giả. Mỗi kiến trúc được tính riêng.",
            f"- [Kiểm tra thông tin biên dịch](full/debug-inputs.json) bằng llvm-objdump-19 cho thấy {with_info} trên {len(debug)} biến thể có phân đoạn LLVM, DWARF hoặc các mục bitcode, debug_info và debug_line đã tìm. [Kiểm tra chương trình chính](launch.json) ghi riêng dữ liệu giao diện và các tệp đầu vào để liên kết lại.",
            f"- [Kiểm tra cú pháp](full/syntax.json) nhắm Objective-C++ trên iOS arm64, với hai tệp khai báo chuẩn. Có {count(failed)} trên {count(compiled)} tệp chứa mã giả bị lỗi. Một đoạn sai có thể làm cả tệp không biên dịch được.",
            f"- [Trong minecraftpe](full/CODE-QUALITY.md), {count(target['opaque_type'])} đoạn có kiểu chưa xác định và {count(target['unrecovered_jump'])} đoạn có cảnh báo không khôi phục được bảng nhảy. Các nhóm có thể trùng nhau.",
            f"- [Địa hình ở chế độ thường](full/classic-layouts.json) có {ordinary['checked']} biến thể vẽ màu đã kiểm tra đầu vào. [Bài thử hai ZIP](../../{kit_dir}/build/game-host/world-check.json) so khớp {kit['world_comparisons']} giá trị qua tám lượt nạp BSL và Nostalgia. Chưa quan sát dữ liệu thế giới thật.",
            f"- Kho [tài nguyên](full/resources.zip) giữ đủ bản nhị phân. [520 JSON](full/mcb-json.zip) được đọc bằng lược đồ tham chiếu khác phiên bản. Với tệp thứ 521, [bản thử nghiệm của camera](full/camera-entity.candidate.json) phục hồi {camera['components']} thành phần. Mã hóa lại khớp đủ {camera['bytes']} byte. Cấu trúc ngoài của JSON được suy ra và chưa kiểm tra trong game."]
    if (OUTPUT/"flow-check.json").exists():
        flow=read(OUTPUT/"flow-check.json")
        lines.append(f"- [Đồ thị ở mức trung gian](full/flow-check.json) đã kiểm tra {count(flow['checked'])} trong {count(flow['expected'])} mục còn lại của chương trình chính. Có {count(flow['graphs'])} đồ thị và {count(flow['partial'])} đồ thị một phần, được tính riêng với mã giả.")
    lines+=[f"- [Đối chiếu tệp](full/asset-check.json) đã kiểm tra {count(assets['files'])} tệp IPA, {count(assets['resources'])} tài nguyên và {count(assets['metal_sources'])} nguồn Metal riêng biệt bằng thông tin kích thước, SHA-256 và CRC.",
            f"- [Phép biến đổi tọa độ](../transform-check.json) dùng tệp khai báo của bản build sạch đã qua {count(transforms['valid'])} bộ dữ liệu hợp lệ và từ chối {count(transforms['invalid'])} bộ không hợp lệ. [Ba bài thử CPU](../sanitizer-check.json) về đỉnh địa hình, khung bóng và chuyển chiều cũng đã qua AddressSanitizer cùng UndefinedBehaviorSanitizer."]
    lines+=["","## Hai phần còn thiếu để chơi cùng shader","",
            "1. [Kiểm tra liên kết](../host-check.json) xác nhận tệp game gốc chưa liên kết Xyo. Chưa có mã khởi động của game có thể biên dịch lại để hiện màn hình Xyo, nhận gói đã chọn và chuyển sang game khi bấm Chơi.",
            "2. [Kiểm tra giao diện](full/xyo-interface.json) chưa xác nhận được chương trình chính cấp camera, hình học, kết cấu và bộ đệm lệnh Metal của từng khung hình cho Xyo. Việc nhận diện tên vật liệu không cung cấp những dữ liệu đang thay đổi này.","",
            "Để hoàn tất theo cách tích hợp trực tiếp, cần một bản game có thể liên kết lại hoặc giao diện native của chính game cho phép thực hiện hai bước trên. Chưa có ảnh chụp shader thực tế trong thế giới. Không có lượt cài mới.","",
            "[Hướng dẫn dự án và nhật ký](../../../AGENTS.md) · [Danh mục IPA](full/files.tsv) · [Kiểm tra lượt đầu và lượt hai](full/verification.json) · [Kiểm tra lượt ba](full/extended-check.json)",""]
    replace(a/"REBUILD.md","\n".join(lines))
    print("Checked",source["total"],"fragments across the archives,",nmain,"from the game.",size,"of",whole,"code bytes.")


if __name__=="__main__":
    report()
