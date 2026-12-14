"""Pin the user-supplied game version and prepare a native Xyo shader build."""
import argparse
import hashlib
import json
from pathlib import Path
import plistlib
import shutil
import struct
import re
from bedrock_resources import REFERENCE as REF,checked_source,index,verify_assets
from zipfile import ZipFile

MATERIAL = "fdfa8f16890cf54c50217ec71da90d2112f3d75c29539a47fd4dc720e4387ed8"
FW = "IriOpticShaders.framework"
LIB = "IriOpticShaders"

def macho(data):
    magic,cpu,_,kind=struct.unpack_from("<4I",data)
    if (magic,cpu)!=(0xfeedfacf,0x0100000c):
        raise ValueError("Expected a thin arm64 Mach-O")
    return kind

def stage_runtime(runtime,folder):
    """Only stage a game provider supplied as an actual iOS framework."""
    if runtime is None:
        return {}
    if not runtime.is_dir() or not re.fullmatch(r"[A-Za-z_][A-Za-z_0-9-]*\.framework",runtime.name):
        raise ValueError("Expected a game framework directory for the Xyo build")
    if runtime.name==FW:
        raise ValueError("The shader framework does not implement the game")
    name=runtime.stem
    info=plistlib.loads((runtime/"Info.plist").read_bytes())
    if info.get("CFBundleExecutable")!=name or info.get("CFBundlePackageType")!="FMWK":
        raise ValueError("Invalid runtime framework metadata")
    if not isinstance(info.get("NSPrincipalClass"),str) or not info["NSPrincipalClass"]:
        raise ValueError("No principal class for the Xyo runtime adapter")
    data=(runtime/name).read_bytes()
    if macho(data)!=6 or b"XyoBedrockRuntime" not in data or b"startFrom:client:completion:" not in data:
        raise ValueError("The game component lacks the XyoBedrockRuntime interface")
    dest=folder/runtime.name
    files=[]
    if runtime.resolve()==dest.resolve():
        raise ValueError("Choose the original runtime directory outside the build staging area")
    for item in sorted(runtime.rglob("*")):
        rel=item.relative_to(runtime)
        if rel.parts[0] in {"_CodeSignature","Headers","PrivateHeaders","Modules"}:
            continue
        if item.is_symlink() or any(part.endswith((".app",".appex",".framework")) for part in rel.parts):
            raise ValueError("Unexpected symlink or nested bundle in iPhone framework")
        if item.is_file():
            dst=dest/rel
            dst.parent.mkdir(parents=True,exist_ok=True)
            shutil.copy2(item,dst)
            files.append(rel.as_posix())
    return {"RuntimeFramework":name,"RuntimeClass":info["NSPrincipalClass"],
            "RuntimeSHA256":hashlib.sha256(data).hexdigest(),"RuntimeFiles":files}

def prepare(ipa,framework,folder,runtime=None):
    with checked_source(ipa,REF) as z:
        root="Payload/minecraftpe.app/"
        info=plistlib.loads(z.read(root+"Info.plist"))
        if info["CFBundleVersion"]!="1.26.52.03" or info["CFBundleIdentifier"]!="com.mojang.minecraftpe":
            raise ValueError("Game metadata mismatch")
        with z.open(root+info["CFBundleExecutable"]) as src:
            kind=macho(src.read(32))
        if kind!=2:
            raise ValueError("Unexpected executable type")
        material=z.read(root+"data/renderer/materials/RenderChunk.material.bin")
        assets=index(z)
        if hashlib.sha256(material).hexdigest()!=MATERIAL:
            raise ValueError("Unknown classic terrain input")
        bundled=sorted(name[len(root):] for name in z.namelist()
            if name.startswith(root+"Frameworks/") and name.endswith(".framework/Info.plist"))
        frameworks=[]
        for filename in bundled:
            fw=plistlib.loads(z.read(root+filename))
            path=root+filename.removesuffix("Info.plist")
            executable=path+fw["CFBundleExecutable"]
            with z.open(executable) as stream:
                fw_kind=macho(stream.read(32))
            frameworks.append(dict(name=fw["CFBundleExecutable"],macho_type=fw_kind,
                principal_class=fw.get("NSPrincipalClass"),
                headers=sum(n.startswith(path+"Headers/") for n in z.namelist())))
    lib=(framework/LIB).read_bytes()
    if macho(lib)!=6 or not all(key in lib for key in
             [b"IRIBedrockClient",b"iri_world_update",b"IRIShaderPackPicker",b"iri_shader_translate_scene_1_26_52"]):
        raise ValueError("Build the current arm64 shader framework first")
    folder.mkdir(parents=True,exist_ok=True)
    dest=folder/FW
    dest.mkdir(exist_ok=True)
    for file in (LIB,"Info.plist","ThirdPartyNotices.txt"):
        shutil.copy2(framework/file,dest/file)
    for file in (framework/"Headers").glob("*.h"):
        (dest/"Headers").mkdir(exist_ok=True)
        shutil.copy2(file,dest/"Headers"/file.name)
    modules=framework/"Modules"/"module.modulemap"
    if modules.is_file():
        (dest/"Modules").mkdir(exist_ok=True)
        shutil.copy2(modules,dest/"Modules"/modules.name)
    provider=stage_runtime(runtime,folder)
    meta=dict(Version=info["CFBundleVersion"],SourceSHA256=REF,
              MaterialSHA256=MATERIAL,FileType="MH_EXECUTE",**provider)
    (folder/"Bedrock.plist").write_bytes(plistlib.dumps(meta))
    (folder/"source-report.json").write_text(json.dumps(dict(**meta,
        bundled_frameworks=frameworks,compiler_sha256=hashlib.sha256(lib).hexdigest(),assets=assets,
        game_executable_copied=False),indent=2)+"\n")
    print("Checked Bedrock",info["CFBundleVersion"],"and the arm64 shader framework.")

def verify(ipa,folder,source=None):
    report=json.loads((folder/"source-report.json").read_bytes())
    with ZipFile(ipa) as z:
        root="Payload/XyoLauncher.app/"
        info=plistlib.loads(z.read(root+"Info.plist"))
        assert info["CFBundleIdentifier"]=="studio.xyo.launcher"
        main=z.read(root+info["CFBundleExecutable"])
        assert macho(main)==2 and b"@rpath/IriOpticShaders.framework/IriOpticShaders" in main
        assert b"@executable_path/Frameworks" in main and b"XyoBedrock" in main
        assert b"Documents/Bedrock/ShaderPacks" in main or "Documents/Bedrock/ShaderPacks".encode("utf-16le") in main
        assert b"irioptic-bedrock:" not in main
        assert z.read(root+"Bedrock.plist")==(folder/"Bedrock.plist").read_bytes()
        fw=root+"Frameworks/"+FW+"/"
        assert hashlib.sha256(z.read(fw+LIB)).hexdigest()==report["compiler_sha256"]
        assert z.read(fw+"ThirdPartyNotices.txt")
        assert not any(k.endswith(("/minecraftpe","/libswiftIU.dylib",".ipa")) for k in z.namelist())
        assert [n for n in z.namelist() if n.endswith(".app/Info.plist")]==[root+"Info.plist"]
        runtime=report.get("RuntimeFramework")
        if runtime:
            if not source:
                raise ValueError("The game IPA is required to verify Bedrock assets")
            rel=f"{runtime}.framework/{runtime}"
            if f"@rpath/{rel}".encode() not in main:
                raise ValueError("The application did not link the selected game framework")
            if hashlib.sha256(z.read(root+"Frameworks/"+rel)).hexdigest()!=report["RuntimeSHA256"]:
                raise ValueError("Game framework binary differs from the specified one")
            with checked_source(source,report["SourceSHA256"]) as original:
                verify_assets(original,z)
        elif any(name.startswith(root+"data/") for name in z.namelist()):
            raise ValueError("Shader-only build unexpectedly includes game assets")
        assert z.read(root+"icons/cube.svg")
        assert sum(k.startswith(root+"splash/") for k in z.namelist())==156
    report.update(build=info["CFBundleVersion"],bundle=info["CFBundleIdentifier"],
        RuntimeLinked=bool(runtime),game_resources_packaged=bool(runtime),
        launcher_sha256=hashlib.sha256(main).hexdigest(),
        metal_compiler_packaged=True,signed=False,installed=False,game_started=False,world_presented=False)
    with ipa.open("rb") as src:
        report["ipa_sha256"]=hashlib.file_digest(src,"sha256").hexdigest()
    ipa.with_suffix(".json").write_text(json.dumps(report,indent=2)+"\n")
    print("Verified Xyo shader framework. Bedrock provider linked:",bool(runtime))

if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("ipa",type=Path)
    p.add_argument("--framework",type=Path)
    p.add_argument("--runtime",type=Path)
    p.add_argument("--source",type=Path)
    p.add_argument("--directory",type=Path,default=Path("build/bedrock"))
    args=p.parse_args()
    if args.framework:
        prepare(args.ipa,args.framework,args.directory,args.runtime)
    else:
        verify(args.ipa,args.directory,args.source)
