"""Summarize the local read-only Ghidra batches, counting each input only once."""
import argparse
import json
from datetime import datetime, timezone, timedelta
from pathlib import Path
import time
from index_game_archive import OUTPUT

ZONE=timezone(timedelta(hours=7))


def read(file):
    return json.loads(file.read_bytes())


def replace(file, text):
    tmp = file.with_suffix(file.suffix + ".tmp")
    tmp.write_text(text,encoding="utf-8")
    tmp.replace(file)


def count(value):
    return format(value,",").replace(",",".")


def retries(base,rows):
    # Published TSVs are immutable. Do not hold the worker's progress file open
    # on Windows while the worker tries to replace it.
    needed=checked=additional=0
    finished=True
    for name,row in rows.items():
        issues=row["partial"]+row["unresolved"]
        if not issues:
            continue
        needed+=issues
        folder=base/"retry"/name
        finished=finished and (folder/"summary.json").is_file()
        for table in folder.glob("batch-*.tsv"):
            for record in table.read_bytes().splitlines():
                n,status=record.split(b"\t")
                if int(n)<=row["processed"]:
                    checked+=1
                    additional+=status==b"ok"
    if checked>needed:
        raise ValueError("Duplicate retry results")
    return dict(needed=needed,checked=checked,additional=additional,
                pending=needed-checked,finished=finished and needed==checked)


def summarize(base=OUTPUT):
    jobs = read(base/"work/jobs.json")
    info = read(base/"inventory.json")
    native = read(base/"assembly/status.json")
    materials = read(base/"graphics.json")
    assets = read(base/"resources.json")
    mcb = read(base/"mcb-summary.json")
    if any(row["source_sha256"]!=info["source_sha256"] for row in (materials,assets,mcb)):
        raise ValueError("Source IPA reports are inconsistent")
    if set(native)!=set(jobs):
        raise ValueError("Assembly does not cover every slice")
    fields = ["entries","processed","pseudocode","partial","unresolved"]
    total = dict.fromkeys(fields,0)
    rows = {}
    for name, item in sorted(jobs.items(),key=lambda kv:-kv[1]["entries"]):
        group = "game" if name=="minecraftpe" else (
            "thumb" if item["architecture"].startswith("armv7") else "pseudocode")
        location = base/group/name
        progress = location/"progress.json"
        row = read(progress)
        if (row["entries"]!=item["entries"] or row["processed"]>item["entries"] or
            row["processed"]!=row["pseudocode"]+row["partial"]+row["unresolved"]):
            raise ValueError("Invalid count for "+name)
        for field in fields:
            total[field]+=row[field]
        rows[name] = dict(**row,folder=location.relative_to(base).as_posix(),
                          last_batch=datetime.fromtimestamp(progress.stat().st_mtime,ZONE).isoformat(timespec="seconds"))
    now=datetime.now(ZONE).strftime("%d/%m/%Y %H:%M:%S")
    pending=total["entries"]-total["processed"]
    ir = {}
    for name in rows:
        info_file = base/"intermediate"/name/"progress.json"
        if info_file.exists():
            ir[name] = read(info_file)
    decoded=sum(item["decoded"] for item in ir.values())
    ir_partial=sum(item["partial"] for item in ir.values())
    ir_missing=sum(item["missing"] for item in ir.values())
    queued=total["partial"]+total["unresolved"]-decoded-ir_partial-ir_missing
    if queued < 0:
        # The main worker may have completed a batch since we read its progress.
        raise RuntimeError("Reports advanced during this snapshot")
    retry=retries(base,rows)
    extra_file=base/"extended/minecraftpe/progress.json"
    extra=read(extra_file) if extra_file.is_file() else None
    extra_done=(base/"extended/minecraftpe/summary.json").is_file()
    report={"snapshot":now,"timezone":"UTC+7","source_sha256":info["source_sha256"],
            "totals":total,"pending":pending,"images":rows,
            "retry":retry,"pseudocode_after_retry":total["pseudocode"]+retry["additional"],
            "extended":extra,"extended_complete":extra_done,
            "ir":ir,"ir_decoded":decoded,"ir_partial":ir_partial,"ir_missing":ir_missing,"ir_pending":queued,
            "native_assembly_files":len(native),
            "llvm_unknown_markers":sum(r["unknown_markers"] for r in native.values()),
            "world_frame_verified":False,"game_ipa_built":False,"installed":False}
    lines=[
        "# Kết quả đọc Minecraft Bedrock iOS 1.26.52.03",
        "",
        "Số liệu từ các lô đã ghi xong. Cập nhật lúc "+now+" theo giờ Việt Nam.",
        "",
        f"Lượt đầu đã xử lý **{count(total['processed'])} / {count(total['entries'])} mục** trong bảng hàm, còn {count(pending)} mục chưa ghi xong.",
        "",
        f"Lượt hai đã kiểm tra **{count(retry['checked'])} / {count(retry['needed'])} mục** còn thiếu hoặc dở dang, thu thêm {count(retry['additional'])} đoạn mã giả. Còn {count(retry['pending'])} mục chờ thử lại.",
        f"Tổng hai lượt có **{count(report['pseudocode_after_retry'])} đoạn mã giả** đạt tiêu chí đếm. [Kiểm tra độc lập gần nhất](verification.json) ghi mốc đối chiếu riêng.",
        "",
        "## Chi tiết lượt đầu","",
        "Mỗi kiến trúc tính riêng. Các lần thử lại cùng một mục chỉ được tính một lần trong bảng chính.",
        "Cột mã giả đếm các đoạn Ghidra trả về mà không gặp dấu hiệu lệnh lỗi đã kiểm tra. "
        "Đầu ra có thể thiếu tên, kiểu dữ liệu và các nhánh gọi. Chưa xác minh khả năng biên dịch lại.",
        "",
        "| Thành phần | Số mục | Đã xử lý | Mã giả | Một phần | Chưa dịch được |",
        "| --- | ---: | ---: | ---: | ---: | ---: |"
    ]
    for name,row in rows.items():
        lines.append("| ["+name+"]("+row["folder"]+"/) | "+" | ".join(count(row[k]) for k in fields)+" |")
    lines+=["| **Tổng** | "+" | ".join(count(total[k]) for k in fields)+" |","",
            f"[Đầu ra trung gian của Ghidra](intermediate/) cho những mục thiếu mã giả gồm {count(decoded)} vùng lệnh đọc được, {count(ir_partial)} vùng đọc được một phần, {count(ir_missing)} vùng chưa đọc được và {count(queued)} mục đang chờ.",
            "Bản trung gian mô tả thao tác của lệnh máy trong khoảng giữa hai mục liên tiếp. Khoảng này có thể bao gồm phần đệm hoặc dữ liệu. Số liệu này tính riêng với mã giả.","",
            "## Tệp đã kiểm tra","",
            f"- [Danh mục IPA](files.tsv) gồm {count(info['files'])} tệp. Từng tệp có SHA-256 và đã kiểm tra CRC.",
            f"- [Hợp ngữ](assembly/) cho {len(native)} biến thể. LLVM ghi {count(report['llvm_unknown_markers'])} dấu hiệu lệnh chưa nhận dạng.",
            f"- [Đồ họa và giao diện](graphics.zip) gồm {count(materials['unique_metal'])} nguồn Metal riêng biệt từ {materials['parsed_materials']} tệp vật liệu. Xem materials.json trong ZIP để tra từng lượt vẽ.",
            f"- [Tài nguyên](resources.zip) đã đối chiếu {count(assets['verified_payloads'])} mục từ {count(assets['archives'])} kho Bedrock.",
            f"- [JSON đã khôi phục](mcb-json.zip) có {mcb['restored_json']} tệp. [Nhật ký MCB](mcb-summary.json) ghi phiên bản lược đồ và tệp còn thiếu.",
            "", "## Khả năng chạy trên iPhone", "",
            "Chưa tạo được dự án Minecraft có thể biên dịch lại. Chưa xác nhận trò chơi gọi Xyo hoặc chuyển dữ liệu cảnh 3D tới Metal. Chưa tạo hoặc cài IPA mới.",""]
    if extra is not None:
        index=lines.index("## Chi tiết lượt đầu")
        lines[index:index]=["## Lượt bổ sung cho minecraftpe","",
            f"Đã thử thêm {count(extra['checked'])} mục thiếu mã giả sau lượt hai. Thu thêm {count(extra['additional'])} đoạn đạt tiêu chí đếm và {count(extra['partial'])} đoạn một phần.",
            f"Tổng ba lượt có {count(report['pseudocode_after_retry']+extra['additional'])} đoạn đạt tiêu chí đếm. Chỉ tính một lần cho mỗi mục.",""]
    links=[(base/"extended-check.json","Kết quả kiểm tra lượt bổ sung","extended-check.json"),
           (base/"asset-check.json","Kiểm tra chéo SHA-256, CRC và chỉ mục tài nguyên","asset-check.json"),
           (base/"camera-entity-check.json","Kiểm tra 13 thành phần của camera khi nhân vật chết","camera-entity-check.json"),
           (base/"camera-entity.candidate.json","Bản JSON thử nghiệm của camera, còn thiếu lược đồ bao ngoài","camera-entity.candidate.json"),
           (base/"flow-check.json","Các khối lệnh đã kiểm tra riêng ở mức trung gian","flow-check.json"),
           (base/"CODE-QUALITY.md","Dấu hiệu thiếu thông tin trong mã giả","CODE-QUALITY.md"),
           (base/"syntax.json","Kiểm tra cú pháp bằng Clang","syntax.json"),
           (base/"../recovered-main/report.json","Khôi phục từng hàm độc lập của lượt đầu","../recovered-main/report.json"),
           (base/"../RecoveredSources.zip","Các hàm C++ đã biên dịch riêng và so khớp từng byte","../RecoveredSources.zip"),
           (base/"../../../XyoRebuild-D.zip","Mã nguồn Xyo và Metal trên D, không chứa game","../../../XyoRebuild-D.zip"),
           (base/"../../../source-build-check-D.json","Kết quả hai lần build độc lập trên D","../../../source-build-check-D.json"),
           (base/"../../../XyoRebuild.zip","Bộ nguồn đối chiếu trước khi đổi đường dẫn","../../../XyoRebuild.zip"),
           (base/"../../../source-build-check.json","Kết quả build trước khi đổi đường dẫn","../../../source-build-check.json"),
           (base/"../REBUILD.md","Tổng kết khả năng build","../REBUILD.md")]
    lines.extend(f"- [{label}]({relative})" for file,label,relative in links if file.exists())
    lines.append("")
    replace(base/"progress.json",json.dumps(report,indent=2)+"\n")
    replace(base/"PROGRESS.md","\n".join(lines))
    return report


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--watch",action="store_true")
    args=parser.parse_args()
    while True:
        try:
            result=summarize()
        except (RuntimeError,PermissionError,json.JSONDecodeError):
            if not args.watch:
                raise
            time.sleep(5)
            continue
        if not args.watch or not (result["pending"] or result["ir_pending"] or not result["retry"]["finished"]
                                 or (result["extended"] and not result["extended_complete"])):
            print(result["totals"])
            break
        # Avoid leaving a watcher running if a worker stopped or the machine went to sleep.
        stamp=max(file.stat().st_mtime for file in OUTPUT.glob("*/*/progress.json"))
        if time.time()-stamp>1800:
            break
        time.sleep(30)
