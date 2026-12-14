"""Test Xyo's Bedrock selection ABI with real shader IDs. No phone or game needed."""
from pathlib import Path
import argparse
import ctypes as c
import json
import plistlib
import runpy
from zipfile import ZipFile

ROOT=Path(__file__).resolve().parents[1]

def main():
    args=argparse.ArgumentParser()
    args.add_argument("core",type=Path)
    args.add_argument("--libraries-only",action="store_true",help="Run the selection tests without expecting standalone IPA builds")
    options=args.parse_args()
    core=options.core
    api=runpy.run_path(str(core/"scripts/catalog-java-shaders.py"))
    lib=api["load_library"](core/".tools/shader-target/release/irioptic_metal.dll")
    samples=core/".tools/shader-samples"
    a,b=samples/"BSL_v10.1.9.zip",samples/"Nostalgia_v5.1.zip"
    packs=api["catalog"](lib,[a,b,a])["packs"]
    assert len(packs)==2
    assert [[d["programs"] for d in p["dimensions"]] for p in packs]==[[15,12,15],[29,31,36]]
    assert not any(d["skipped"] for p in packs for d in p["dimensions"])
    dll=c.CDLL(str(ROOT/"target/release/xyo_launcher.dll"))
    step=dll.xyo_bedrock_next
    step.argtypes=[c.c_char_p]
    step.restype=c.c_uint32
    assert step(None)==0 and step(b"invalid")==0
    a,b=[p["id"] for p in packs]
    state=dict(runtime=False,selected=a,available=[a,b],activeId=None,pendingId=None,presented=False)
    def check(expected,**changes):
        data=json.dumps({**state,**changes},separators=(",",":")).encode()
        assert step(data)==expected,(expected,changes)
    check(1)
    check(2,available=[b])
    check(0,selected="../../Instances/test")
    check(0,selected=a.upper())
    # A simulated renderer exercises launch decisions, without starting a game.
    check(3,runtime=True)
    check(4,runtime=True,pendingId=a)
    check(3,runtime=True,pendingId=a,selected=b)
    check(5,runtime=True,selected=None,pendingId=a)
    check(0,runtime=True,activeId=a,presented=False)
    check(4,runtime=True,activeId=a,presented=True)
    for bedrock in (() if options.libraries_only else (True,False)):
        name="XyoLauncher-Bedrock-unsigned.ipa" if bedrock else "XyoLauncher-unsigned.ipa"
        with ZipFile(ROOT/"build"/name) as z:
            root="Payload/XyoLauncher.app/"
            files=z.namelist()
            assert [p for p in files if p.endswith(".app/Info.plist")]==[root+"Info.plist"]
            main=z.read(root+"XyoLauncher")
            assert plistlib.loads(z.read(root+"Info.plist"))["CFBundleIdentifier"]=="studio.xyo.launcher"
            assert ("Bedrock.plist" in [p.removeprefix(root) for p in files])==bedrock
            assert (b"XyoBedrockRuntime" in main)==bedrock
            assert (b"@rpath/IriOpticShaders.framework/IriOpticShaders" in main)==bedrock
            assert all(s not in main for s in (b"irioptic-bedrock:",b"minecraft://"))
            assert not any(p.endswith((".ipa","/minecraftpe")) for p in files)
    result={"test":"Windows ABI" if options.libraries_only else "Windows ABI and unsigned app structure","runtime_present":False,
            "tests_with_real_zip_names":[{"name":p["name"],"sha256":p["id"],
                "translated_passes":[d["programs"] for d in p["dimensions"]]} for p in packs],
            "selection_cases":12,"phone_tested":False}
    out=ROOT/"build"/("game-host" if options.libraries_only else "bedrock")
    out.mkdir(exist_ok=True,parents=True)
    (out/"selection-tests.json").write_text(json.dumps(result,indent=2)+"\n")
    print("Passed 12 selection cases and six pack translations." if options.libraries_only else
          "Passed 12 selection cases, six pack translations and both package layouts.")

if __name__ == "__main__":
    main()
