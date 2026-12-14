"""Collect the two source trees and pinned dependencies into a separate rebuild directory."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
from zipfile import ZipFile, ZIP_DEFLATED

ROOT=Path(__file__).resolve().parents[1]
REVISION="918e42fe35a0aaef2a83bab47368627e2dd4e12c"
README="""# Xyo và bộ dịch Metal cho iPhone

Bản nguồn để build riêng các thư viện của Xyo và kiểm thử liên kết. Gói có mã nguồn bộ dịch, giao diện, phần tích hợp dành cho chương trình chính và phụ thuộc Cargo đã khóa. Minecraft, IPA gốc, giấy ký, thư mục build và hai ZIP shader thử nghiệm nằm ngoài gói. Game chưa được biên dịch lại hoặc nối với Xyo.

## Build trên Windows

Cần PowerShell, Python 3.11 trở lên, Rust có target aarch64-apple-ios, WSL Ubuntu-24.04 với Clang, ld64.lld và llvm-nm phiên bản 19, iPhoneOS SDK của xcross. Giải nén vào đường dẫn ngắn trên ổ đĩa cục bộ. Tại gốc thư mục đã giải nén, chạy

```powershell
.\\ios\\rebuild-kit.ps1 -BedrockIPA "D:\\irioptic ios\\original\\Minecraft_1.26.52_pbixa2nn.ipa" -VerifySources
```

Thêm `-ShaderSamples "D:\\irioptic ios\\.tools\\shader-samples"` để chạy thêm kiểm thử với BSL_v10.1.9.zip và Nostalgia_v5.1.zip. IPA gốc được đọc để đối chiếu phiên bản và tài nguyên. Lệnh trên không tạo IPA và không cài lên iPhone. Cargo chạy ngoại tuyến. Mã phụ thuộc có trong vendor và shader-core/.tools/horizon-shader-sdk. Kiểm tra SHA-256 bằng `python ios/export_rebuild_sources.py --check` trước khi chỉnh sửa. Bỏ -VerifySources để build lại sau khi sửa.

## Đầu ra

- build/game-host/XyoLauncherKit.framework và IriOpticShaders.framework
- build/game-host/GameIntegration/libXyoBedrockHost.a cùng hai tệp khai báo
- build/game-host/host-check.json ghi trạng thái liên kết với chương trình kiểm thử và tệp gốc
- build/game-host/world-check.json khi có ZIP thử nghiệm

Ứng dụng sở hữu game phải tạo XyoBedrockHost trước khi trình bày màn hình và cấp camera, hình học, kết cấu, bộ đệm lệnh và đích vẽ Metal cho từng khung hình. Các bài thử trên máy tính dùng dữ liệu mô phỏng. Việc biên dịch thành công các thư viện không xác nhận game đã gọi những phương thức đó.
"""


def tree(root):
    for path in sorted(root.rglob("*")):
        if path.is_symlink():
            raise ValueError("Unexpected symlink "+str(path))
        if path.is_file() and "__pycache__" not in path.parts:
            yield path


def digest(file):
    with file.open("rb") as src:
        return hashlib.file_digest(src,"sha256").hexdigest()


def verify(base):
    meta=json.loads((base/"source-lock.json").read_bytes())
    for name,sha in meta["files"].items():
        path=(base/name).resolve()
        if not path.is_relative_to(base.resolve()) or digest(path)!=sha:
            raise ValueError("Source mismatch "+name)
    print("Checked",len(meta["files"]),"files against source-lock.json")


def export(base,core,vendor):
    if base.exists():
        raise FileExistsError("Choose a new output directory")
    sdk=core/".tools/horizon-shader-sdk"
    def git(*args):
        return subprocess.check_output(["git","-C",sdk,*args],text=True).strip()
    if git("rev-parse","HEAD")!=REVISION or git("status","--porcelain","--untracked-files=no"):
        raise ValueError("Expected the pinned shader dependency without changes")
    base.mkdir(parents=True)
    def put(item,relative):
        if item.is_symlink() or item.suffix.lower() in {".ipa",".p12",".mobileprovision",".dll",".dylib",".exe",".so",".a",".o"}:
            raise ValueError("Unexpected binary or link "+str(item))
        target=base/relative
        target.parent.mkdir(exist_ok=True,parents=True)
        shutil.copyfile(item,target)
    for pattern in ["Cargo.toml","Cargo.lock","build-ios.ps1","ios/*.h","ios/*.m","ios/package.sh",
                    "ios/build_game_host.py","ios/bedrock_build.py","ios/bedrock_resources.py",
                    "ios/test_game_world.py","ios/test_bedrock.py","ios/rebuild-kit.ps1",
                    "ios/export_rebuild_sources.py","ios/Info.plist"]:
        for file in ROOT.glob(pattern):
            put(file,file.relative_to(ROOT))
    for folder in ["ios/game","src","assets"]:
        for file in tree(ROOT/folder):
            put(file,file.relative_to(ROOT))
    for file in tree(core/"ios/Shaders"):
        if file.suffix not in {".metal",".md"}:
            put(file,Path("shader-core")/file.relative_to(core))
    for file in ["ios/Tests/gameface_events_test.cpp","ios/Tests/world_route_test.c",
                 "scripts/link-ios-shaders.sh","scripts/shader_notices.py",
                 "scripts/test-world-inputs.py","scripts/catalog-java-shaders.py"]:
        put(core/file,Path("shader-core")/file)
    for folder in ["crates/horizon-shaders","crates/horizon-core","third_party/naga"]:
        for file in tree(sdk/folder):
            if file.relative_to(sdk/folder).parts[0] in {"examples","tests"}:
                continue
            put(file,Path("shader-core")/file.relative_to(core))
    for file in ["LICENSE","Cargo.toml"]:
        put(sdk/file,Path("shader-core")/(sdk/file).relative_to(core))
    for file in tree(vendor):
        put(file,Path("vendor")/file.relative_to(vendor))
    (base/".cargo").mkdir()
    (base/".cargo/config.toml").write_text('[source.crates-io]\nreplace-with="vendor"\n[source.vendor]\ndirectory="vendor"\n[net]\noffline=true\n')
    (base/"README.md").write_text(README,encoding="utf-8")
    hashes={file.relative_to(base).as_posix():digest(file) for file in tree(base)}
    doc=dict(horizon_revision=REVISION,contains_game_source=False,contains_ipa=False,files=hashes)
    (base/"source-lock.json").write_text(json.dumps(doc,indent=2)+"\n")
    verify(base)


def pack(base):
    verify(base)
    names=list(json.loads((base/"source-lock.json").read_bytes())["files"])+["source-lock.json"]
    dest=base.with_suffix(".zip")
    with ZipFile(dest,"x",ZIP_DEFLATED,compresslevel=6) as archive:
        for name in names:
            archive.write(base/name,name)
    with ZipFile(dest) as archive:
        if archive.testzip() or archive.namelist()!=names:
            raise ValueError("Invalid source kit ZIP")
    print("Local source archive",dest.name,digest(dest))


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("--check",action="store_true")
    parser.add_argument("--pack",type=Path)
    parser.add_argument("--core",type=Path)
    parser.add_argument("--vendor",type=Path)
    parser.add_argument("--output",type=Path)
    args=parser.parse_args()
    if args.check:
        verify(ROOT)
    elif args.pack:
        pack(args.pack)
    elif args.output and args.core and args.vendor:
        export(args.output,args.core,args.vendor)
    else:
        parser.error("Provide --check, --pack DIR or --core, --vendor and --output")
