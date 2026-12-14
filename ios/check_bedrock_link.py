"""Offline integration probe. Build tiny arm64 link tests, never execute game code."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import tempfile
from zipfile import ZipFile

from bedrock_build import REF, FW, LIB, macho,stage_runtime

APP="Payload/minecraftpe.app/"
BUILD=Path("build/bedrock")
SDK=Path(os.environ.get("SDKROOT",Path.home()/".config/xcross/swift-sdks/xcross-darwin.artifactbundle/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS.sdk"))

def probe_link(obj, library, folder):
    linker=os.environ.get("LD64","/usr/lib/llvm-19/bin/ld64.lld")
    result=subprocess.run([linker,"-arch","arm64","-platform_version","ios","16.0","27.1",
                           "-syslibroot",SDK,"-o",folder/"test",obj,library,"-lSystem"],
                          text=True,capture_output=True)
    return {"accepted":result.returncode==0,
            "diagnostics":result.stderr.replace(str(folder)+"/","").splitlines()[:5]}

def inspect_game_ui(ipa, info):
    nib=info.get("NSMainNibFile","")
    nibs=[name for name in ipa.namelist() if name.endswith("/"+nib+".nib")]
    nib_bytes=b"".join(ipa.read(n) for n in nibs)
    menu=ipa.read(APP+"data/resource_packs/vanilla/__brarchive/ui.brarchive")
    offset=menu.index(b'{"namespace":"start"')
    start,_=json.JSONDecoder().raw_decode(menu[offset:].decode("utf-8",errors="replace"))
    play=start["play_button@start.main_button"]["$pressed_button_name"]
    settings=start["settings_button@start.main_button"]["$pressed_button_name"]
    scripts=[name for name in ipa.namelist() if name.startswith(APP+"data/gui/dist/hbui/") and name.endswith(".js")]
    js=b"\n".join(ipa.read(name) for name in scripts)
    markers=[b"XyoBedrockRuntime",b"irioptic:shader:request",b"IriOpticShaderChannel",b"showOpenFilePicker"]
    return {"main_nib":nib,"native_view_types":[name for name in
            ("minecraftpeAppDelegate","minecraftpeViewControllerImpl") if name.encode() in nib_bytes],
            "start_play_binding":play,"start_settings_binding":settings,
            "oreui_scripts":len(scripts),"menu_references":{key.decode():js.count(key) for key in markers},
            "scope":"Bundled entry points and declared menu actions, no live interaction."}

def run(ipa_path):
    with ipa_path.open("rb") as stream:
        if hashlib.file_digest(stream,"sha256").hexdigest()!=REF:
            raise ValueError("This UI layout was only checked on the supplied 1.26.52.03 IPA.")
    compiler=os.environ.get("CC") or shutil.which("clang") or next(Path("/opt").glob("swift-*/usr/bin/clang"))
    with tempfile.TemporaryDirectory(prefix="xyo-link-") as temp,ZipFile(ipa_path) as z:
        root=Path(temp)
        obj=root/"probe.o"
        subprocess.run([compiler,"-target","arm64-apple-ios16.0","-isysroot",SDK,"-x","c","-",
                        "-c","-o",obj],input=b"int main(void){return 0;}",check=True)
        control=probe_link(obj,BUILD/FW/LIB,root)
        if not control["accepted"]:
            raise RuntimeError(control)
        main=plistlib.loads(z.read(APP+"Info.plist"))
        checked=[]
        paths=[APP+"Info.plist"]+sorted(n for n in z.namelist() if
            re.fullmatch(re.escape(APP)+r"Frameworks/[^/]+\.framework/Info\.plist",n))
        for filename in paths:
            info=plistlib.loads(z.read(filename))
            base=filename.removesuffix("Info.plist")
            name=info["CFBundleExecutable"]
            if name!=Path(name).name:
                raise ValueError("Invalid component")
            target=root/name
            if base!=APP:
                fw=root/(name+".framework")
                fw.mkdir()
                target=fw/name
                (fw/"Info.plist").write_bytes(z.read(filename))
            with z.open(base+name) as src,target.open("wb") as dst:
                shutil.copyfileobj(src,dst,2**20)
            with target.open("rb") as src:
                kind=macho(src.read(32))
            try:
                stage_runtime(target if base==APP else target.parent,root/"stage")
                adapter="candidate"
            except ValueError as error:
                adapter=str(error)
            checked.append({"name":name,"kind":{2:"MH_EXECUTE",6:"MH_DYLIB"}.get(kind,kind),
                "xyo_adapter_check":adapter,
                "principal_class":info.get("NSPrincipalClass"),
                "sdk_files":[n for n in z.namelist() if n.startswith(base) and "/data/" not in n and
                    n.endswith((".swiftinterface",".modulemap",".h",".tbd",".a"))],
                "link":probe_link(obj,target,root)})
        report={"source_sha256":REF,"version":main["CFBundleVersion"],"arm64_control":control,
                "components":checked,"game_frontend":inspect_game_ui(z,main),
                "scope":"Linker input acceptance only. No proof of runtime compatibility or frames.",
                "game_launched":False,"device_modified":False}
    (BUILD/"link-check.json").write_text(json.dumps(report,indent=2)+"\n")
    for c in checked:
        print(c["name"],c["kind"],c["link"]["accepted"],c["principal_class"],len(c["sdk_files"]))
    print("Game menu:",report["game_frontend"]["start_play_binding"])

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("ipa",type=Path)
    run(p.parse_args().ipa)
