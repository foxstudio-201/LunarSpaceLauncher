"""Package only the independently matched scalar C++ sources. Never create a game IPA."""
from collections import Counter
import hashlib
import json
from pathlib import Path
import sys
from zipfile import ZipFile, ZIP_DEFLATED

from recover_independent import sections, rebuild

README="""# Các đoạn C++ biên dịch lại độc lập

Đây là các đoạn được trích từ mã giả Ghidra của bản do người dùng cung cấp. Chỉ dùng cục bộ để đối chiếu. Không chứa dự án game đầy đủ, không dùng làm thư viện thay thế trong trò chơi. Tên hàm là số thứ tự. Kiểu dữ liệu được suy ra theo độ rộng. Mã máy giống nhau trong vùng đã so sánh không chứng minh tên, kiểu hay hợp đồng gọi của mã gốc.

Đã so SHA-256 của từng đoạn lệnh đã biên dịch với toàn bộ khoảng giữa hai đầu hàm liên tiếp của tệp gốc. Bỏ qua mục cuối vì không có giới hạn tiếp theo. Một số khoảng toàn lệnh trả về hoặc trùng nhau. Mỗi thư mục được biên dịch riêng. Không ghép các thư viện với nhau.

Trong WSL Ubuntu-24.04 với Python 3.11+, Clang++ 21 và llvm-ar-19, từ thư mục giải nén chạy

    python3 package_recovered.py --rebuild

Lệnh tạo libRecoveredLeaves.a riêng từng thư mục rồi so mã máy với bản ghi SHA-256. Không chạy bất kỳ đoạn mã nào. Báo cáo inventory.json đếm số đoạn khớp, số mẫu khác nhau và số byte trên mỗi tệp. Biên dịch bằng phiên bản Clang khác có thể cho kết quả khác.
"""


def sha(data):
    return hashlib.sha256(data).hexdigest()


def rebuild_all():
    base=Path(__file__).resolve().parent
    data=json.loads((base/"inventory.json").read_bytes())
    for name,digest in data["files"].items():
        file=(base/name).resolve()
        if not file.is_relative_to(base) or sha(file.read_bytes())!=digest:
            raise ValueError("File changed "+name)
    for key,entry in data["groups"].items():
        folder=(base/key).resolve()
        if not folder.is_relative_to(base):
            raise ValueError("Unexpected directory")
        rebuild(folder)
        status=json.loads((folder/"rebuilt.json").read_bytes())
        if status["fragments"]!=entry["matched"]:
            raise ValueError("Missing recovered fragments")
    print("Checked",data["total"],"fragments. No runtime execution.")


def pack():
    from game_recovery_progress import OUTPUT,read,replace
    from bedrock_resources import REFERENCE
    analysis=OUTPUT.parent
    original=read(OUTPUT/"inventory.json")
    if original["source_sha256"]!=REFERENCE:
        raise ValueError("Input changed")
    mapping={"main/first":("minecraftpe",analysis/"recovered-main")}
    for stage in ["retry","extended","optimized"]:
        location=analysis/("recovered-"+stage)
        if (location/"report.json").exists() and read(location/"report.json")["matched"]:
            mapping["main/"+stage]=("minecraftpe",location)
    for image in sorted(original["images"]):
        if image in ("libswiftIU.dylib","minecraftpe"):
            continue
        mapping["libraries/"+image]=(image,analysis/"recovered-libraries"/image)
    hashes={}
    groups={}
    checked=set()
    all_patterns=set()
    payload=analysis/"RecoveredSources.zip"
    temp=payload.with_suffix(".pending.zip")
    with ZipFile(temp,"w",ZIP_DEFLATED,compresslevel=6) as archive:
        def put(name,data):
            if name in hashes:
                raise ValueError("Duplicate source")
            hashes[name]=sha(data)
            archive.writestr(name,data)
        put("README.md",README.encode())
        for item in ["recover_independent.py","package_recovered.py"]:
            put(item,Path(__file__).with_name(item).read_bytes())
        for key,(image,folder) in mapping.items():
            source=(OUTPUT/"images"/image).read_bytes()
            if sha(source)!=original["images"][image]["sha256"]:
                raise ValueError("Image mismatch")
            _,(_,base,body,_),_=sections(source)
            positions=[int(k,16)-base for k in (OUTPUT/"work"/(image+".lst")).read_text().splitlines()]
            spans=Counter()
            distinct=set()
            stats=read(folder/"report.json")
            built=read(folder/"rebuilt.json")
            for file in sorted(folder.glob("group-*.json")):
                spec=read(file)
                if spec["level"] not in ["-O2","-Oz","-O3","-Os","-O1"]:
                    raise ValueError("Unexpected flags")
                for order,digest in spec["sha256"].items():
                    n=int(order)
                    if not 0<n<len(positions) or (image,n) in checked:
                        raise ValueError("Repeated or invalid ordinal")
                    lo,hi=positions[n-1:n+1]
                    if not 0<=lo<hi<=len(body) or (hi-lo)%4 or sha(body[lo:hi])!=digest:
                        raise ValueError("Original instructions differ")
                    checked.add((image,n))
                    distinct.add(digest)
                    all_patterns.add(digest)
                    spans[(hi-lo)//4]+=1
                put(key+"/"+file.name,file.read_bytes())
                cpp=file.with_suffix(".cpp")
                put(key+"/"+cpp.name,cpp.read_bytes())
            matched=sum(spans.values())
            size=sum(n*4*k for n,k in spans.items())
            if (matched!=built["fragments"] or matched!=stats["matched"] or stats["source_sha256"]!=REFERENCE or
                size!=stats["matched_bytes"] or stats["limited"] or sha((folder/"libRecoveredLeaves.a").read_bytes())!=built["sha256"]):
                raise ValueError("Library mismatch for "+key)
            groups[key]=dict(image=image,matched=matched,one_instruction=spans[1],distinct=len(distinct),
                             matched_bytes=size,text_bytes=len(body),objects=built["objects"])
            put(key+"/report.json",(folder/"report.json").read_bytes())
        report=dict(ipa_sha256=REFERENCE,groups=groups,total=len(checked),distinct=len(all_patterns),
                    files=hashes,game_rebuilt=False,executable_included=False)
        archive.writestr("inventory.json",json.dumps(report,indent=2)+"\n")
    with ZipFile(temp) as archive:
        if len(archive.namelist())!=len(hashes)+1 or archive.testzip():
            raise ValueError("ZIP check failed")
        for name,digest in hashes.items():
            if sha(archive.read(name))!=digest:
                raise ValueError("ZIP content mismatch")
    temp.replace(payload)
    report.pop("files")
    report["archive_sha256"]=sha(payload.read_bytes())
    replace(analysis/"recovered-sources.json",json.dumps(report,indent=2)+"\n")
    print(report["total"],report["distinct"],report["archive_sha256"])


if __name__=="__main__":
    if sys.argv[1:]==["--rebuild"]:
        rebuild_all()
    elif sys.argv[1:]==["--package"]:
        pack()
    else:
        raise SystemExit("Specify --rebuild or --package")
