"""Count source-recovery limitations in each verified pseudocode fragment, without executing it."""
import collections
from datetime import datetime
from hashlib import sha256
import json
import re

from bedrock_resources import REFERENCE
from game_recovery_progress import OUTPUT, ZONE, count, read, replace


HEADER = re.compile(rb"^/\* #(\d+)  (ok|partial) \*/\r?$",re.M)
UNKNOWN_TYPE = re.compile(rb"\b(?:undefined(?:[1-9]|1[0-6])?|unkbyte\w*|unkfloat\w*)\b")
AUTO_NAME = re.compile(rb"\b(?:FUN|DAT|PTR|LAB|UNK|SUB)_[a-fA-F0-9]{5,}\b")
METAL = re.compile(rb"MTLCreateSystemDefaultDevice|CAMetalLayer|MTL(?:RenderCommandEncoder|CommandBuffer|Device)")
CLASSIC = re.compile(rb"RenderChunk|FogAndDistanceControl|ViewPositionAndTime|u_viewRect|SunMoon")
XYO = re.compile(rb"XyoGameLauncher|XyoLauncherKit|IriOpticShaders|XyoBedrockHost")

# Only the public interface of the Xyo code built locally. A name in an
# executable does not tell us whether that method actually ran.
STARTUP = (b"rootWithGame:gameVersion:device:error:", b"xyoLauncher:playUntilExit:",
           b"installOnController:gameVersion:device:error:")
WORLD = (b"encodeState:cameraConstants:environment:textures:terrain:water:sky:celestial:"
         b"shadowTerrain:shadowWater:commands:drawable:error:",
         b"encodeWorld:commands:drawable:error:",
         b"drawWithConstants:instanceStream:index:atlas:fade:renderStage:")


def check_host():
    host=OUTPUT.parent.parent
    build=read(host/"host-check.json")
    info=read(OUTPUT/"inventory.json")
    if info["source_sha256"]!=REFERENCE or info["images"]["minecraftpe"]["sha256"]!=build["game"]["executable_sha256"]:
        raise ValueError("Mismatched IPA or game executable")

    def load(path,digest):
        body=path.read_bytes()
        if sha256(body).hexdigest()!=digest:
            raise ValueError("Mismatched binary "+path.name)
        return body

    def matches(data):
        return dict(startup=sum(name in data for name in STARTUP),
                    world=sum(name in data for name in WORLD))

    archive=load(host/"GameIntegration/libXyoBedrockHost.a",build["test"]["static_game_library_sha256"])
    launcher=load(host/"XyoLauncherKit.framework/XyoLauncherKit",build["launcher"]["framework_sha256"])
    if matches(archive)!={"startup":len(STARTUP),"world":len(WORLD)} or matches(launcher)!={"startup":2,"world":1}:
        raise ValueError("Xyo positive control missing a method")
    images={key:matches(load(OUTPUT/"images"/key,item["sha256"])) for key,item in info["images"].items()}
    result=dict(source_sha256=REFERENCE,host=matches(archive),framework=matches(launcher),images=images,
                runtime_tested=False,scope="Literal Xyo API names in verified files. Does not trace indirect calls.")
    replace(OUTPUT/"xyo-interface.json",json.dumps(result,indent=2)+"\n")
    return result


def fragments(path):
    body=path.read_bytes()
    parts=HEADER.split(body)
    for i in range(1,len(parts),3):
        if parts[i+1]==b"ok":
            yield int(parts[i]),parts[i+2]


def assess(folder, retry, expected, extra=None):
    counts=collections.Counter()
    seen=set()
    for root in ([folder,retry,extra] if extra else [folder,retry]):
        for path in sorted(root.glob("group-*.c.txt" if root==extra else "batch-*.c.txt")):
            if not path.with_name(path.stem[:-2]+".tsv").is_file():
                raise ValueError("Uncommitted batch")
            for number,body in fragments(path):
                if number in seen or not 1<=number<=expected:
                    raise ValueError("Duplicate or invalid ordinal")
                seen.add(number)
                counts["pseudocode"]+=1
                opaque=bool(UNKNOWN_TYPE.search(body))
                invented=bool(AUTO_NAME.search(body))
                warned=b"WARNING:" in body
                counts["opaque_type"]+=opaque
                counts["anonymous_label"]+=invented
                counts["warning"]+=warned
                counts["at_least_one_marker"]+=opaque or invented or warned
                counts["unrecovered_jump"]+=b"Could not recover jumptable" in body
                counts["metal_word"]+=bool(METAL.search(body))
                counts["classic_word"]+=bool(CLASSIC.search(body))
                counts["xyo_word"]+=bool(XYO.search(body))
    counts["without_pseudocode"]=expected-len(seen)
    return counts


def main():
    interfaces=check_host()
    progress=read(OUTPUT/"progress.json")
    verification=read(OUTPUT/"verification.json")
    if (verification["input_sha256"]!=REFERENCE or progress["source_sha256"]!=REFERENCE or
        verification["pending"] or verification["ir_pending"] or verification["not_retried"] or
        verification["verified_table_entries"]!=progress["totals"]["entries"]):
        raise ValueError("Finish and verify all passes first")
    third=read(OUTPUT/"extended-check.json") if (OUTPUT/"extended-check.json").exists() else None
    rows={}
    total=collections.Counter()
    for key,entry in progress["images"].items():
        extra=OUTPUT/"extended"/key if third and key=="minecraftpe" else None
        row=assess(OUTPUT/entry["folder"],OUTPUT/"retry"/key,entry["entries"],extra)
        rows[key]=row
        total.update(row)
    if total["pseudocode"]!=verification["pseudocode_after_retry"]+(third["additional"] if third else 0):
        raise ValueError("Pseudocode totals differ")
    report=dict(source_sha256=REFERENCE, generated=datetime.now(ZONE).isoformat(timespec="seconds"),
                totals=total, images=rows,
                scope="Lexical markers only. This does not prove compilability, call paths or runtime behavior.")
    replace(OUTPUT/"code-quality.json",json.dumps(report,indent=2)+"\n")
    lines=["# Mức độ khôi phục mã của IPA 1.26.52.03","",
           "Mỗi mục tính một lần. Nếu lượt đầu thiếu mã giả, dùng kết quả đạt ở lần thử lại.",
           "Các nhóm dấu hiệu có thể trùng nhau. Đây là phép đếm theo văn bản, chưa thử biên dịch lại toàn bộ game.","",
           "| Tệp | Có mã giả | Kiểu chưa rõ | Nhãn tự sinh | Có cảnh báo | Chưa có mã giả đạt |",
           "| --- | ---: | ---: | ---: | ---: | ---: |"]
    for name,row in [*rows.items(),("Tổng",total)]:
        fields=["pseudocode","opaque_type","anonymous_label","warning","without_pseudocode"]
        lines.append("| "+name+" | "+" | ".join(count(row[f]) for f in fields)+" |")
    game=rows["minecraftpe"]
    images=interfaces["images"]
    startup=sum(bool(item["startup"]) for item in images.values())
    world=sum(bool(item["world"]) for item in images.values())
    lines+=["","## Chương trình chính","",
            f"Trong {count(game['pseudocode'])} đoạn mã giả, {count(game['at_least_one_marker'])} đoạn có kiểu dữ liệu chưa rõ, nhãn tự sinh hoặc cảnh báo.",
            f"Ghidra báo chưa khôi phục được bảng nhảy ở {count(game['unrecovered_jump'])} đoạn.","",
            f"Có {count(game['metal_word'])} đoạn chứa ít nhất một tên Metal đã tìm, {count(game['classic_word'])} đoạn chứa tên liên quan đến địa hình hoặc bầu trời và {count(game['xyo_word'])} đoạn chứa tên thư viện hoặc lớp Xyo đã tìm.",
            "Tên xuất hiện trong văn bản có thể nằm trong chú thích. Lời gọi gián tiếp có thể không giữ tên. Phép đếm không xác nhận game đã chuyển dữ liệu sang Xyo.","",
            "## Đối chiếu giao diện của Xyo","",
            "Thư viện XyoBedrockHost chứa đủ ba tên phương thức khởi động và ba tên phương thức chuyển dữ liệu đã kiểm tra.",
            f"Trong {len(images)} tệp Mach-O của IPA gốc, {startup} tệp chứa ít nhất một tên khởi động và {world} tệp chứa ít nhất một tên chuyển dữ liệu. [Chi tiết](xyo-interface.json).",
            "Việc tìm tên không xác định được mọi khả năng tích hợp khác. Chưa kiểm chứng đường gọi trên iPhone.","",
            "[Danh sách phép tìm](../../../../ios/assess_game_code.py) · [Số liệu](code-quality.json) · [Đối chiếu tệp](verification.json) · [Liên kết iOS](../../host-check.json)",""]
    replace(OUTPUT/"CODE-QUALITY.md","\n".join(lines))
    print(dict(total))


if __name__=="__main__":
    main()
