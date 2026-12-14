"""Verify a clean checkout and a second offline build made from the source-only archive."""
from pathlib import Path
import argparse
import hashlib
from zipfile import ZipFile
import json
from game_recovery_progress import read, replace

BASE=Path("build")


def sha(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream,"sha256").hexdigest()


def check(drive_d=False):
    suffix="-D" if drive_d else ""
    archive=BASE/f"XyoRebuild{suffix}.zip"
    if drive_d and BASE.resolve().drive.upper()!="D:":
        raise ValueError("Use the D: checkout to verify the relocated builds")
    stops={"ipa","p12","mobileprovision","exe","pfx","o","a","zip","dll","dylib"}
    with ZipFile(archive) as z:
        lock=json.loads(z.read("source-lock.json"))
        if lock["contains_game_source"] or lock["contains_ipa"] or set(z.namelist())!=set(lock["files"])|{"source-lock.json"}:
            raise ValueError("Wrong archive")
        if len(z.namelist())!=len(lock["files"])+1:
            raise ValueError("Duplicate members")
        for name,digest in lock["files"].items():
            if name.rsplit(".",1)[-1].lower() in stops or hashlib.sha256(z.read(name)).hexdigest()!=digest:
                raise ValueError("Wrong source member "+name)
    reports=[]
    tests=[]
    builds=[("XyoRebuild-D","rebuild-D"),("fresh-D","fresh-D")] if drive_d else [
        ("XyoRebuild","rebuild"),("fresh-test","fresh")]
    for folder,log in builds:
        root=BASE/folder
        if read(root/"source-lock.json")!=lock:
            raise ValueError("Lockfile mismatch")
        if drive_d:
            for child in ["build/temp","build/isolated-cargo","target","shader-core/.tools/shader-target","build/game-host"]:
                path=root/child
                if not path.is_dir() or not path.resolve().is_relative_to(root.resolve()) or path.resolve().drive.upper()!="D:":
                    raise ValueError("Build path outside this checkout: "+str(path))
        logs=BASE if drive_d else BASE/"source-kit-work"
        for tag in (["","-final"] if drive_d else [""]):
            lines=(logs/(log+tag+".log")).read_bytes()
            if not all(s in lines for s in [b"8 passed; 0 failed",b"Passed 12 selection cases and six pack translations.",
                                           b"Verified 904 uniform values across 8 pack loads.",b"The Minecraft executable was not rebuilt. No IPA created."]):
                raise ValueError("Build validation incomplete: "+folder+tag)
            if lines.count(f"Checked {len(lock['files'])} files against source-lock.json".encode())<2:
                raise ValueError("Missing source checks")
            if tag and b"Restored process environment." not in lines:
                raise ValueError("Missing process environment comparison")
        game=root/"build/game-host"
        info=read(game/"host-check.json")
        if (not info["test"]["control_host_linked"] or not info["test"]["shader_framework_linked"]
             or info["test"]["host_executed"] or info["game_ipa_built"] or info["installed"]):
            raise ValueError("Unexpected link test")
        binaries={"host":(game/"GameIntegration/libXyoBedrockHost.a",info["test"]["static_game_library_sha256"]),
                  "launcher":(game/"XyoLauncherKit.framework/XyoLauncherKit",info["launcher"]["framework_sha256"]),
                  "metal":(game/"IriOpticShaders.framework/IriOpticShaders",info["launcher"]["shader_sha256"])}
        for name,(path,digest) in binaries.items():
            if sha(path)!=digest:
                raise ValueError("Linked binary was changed: "+name)
        frame=read(game/"world-check.json")
        selection=read(game/"selection-tests.json")
        if frame["metal_executed"] or frame["from_minecraft"] or selection["phone_tested"]:
            raise ValueError("PC test claims a real device")
        tests.append((frame,selection))
        reports.append(dict(folder=folder,binaries={key:p[1] for key,p in binaries.items()},game=info["game"]))
    if tests[0]!=tests[1] or reports[0]["game"]!=reports[1]["game"]:
        raise ValueError("Builds disagree about test outputs or source game")
    report=dict(archive=archive.name,sha256=sha(archive),files=len(lock["files"]),horizon=lock["horizon_revision"],
                builds=reports,identical_binaries={k:v==reports[1]["binaries"][k] for k,v in reports[0]["binaries"].items()},
                selection_cases=tests[0][1]["selection_cases"],world_comparisons=sum(r["comparisons"] for r in tests[0][0]["runs"]),
                pc_results_equal=True,game_rebuilt=False,device_verified=False,ipa_created=False)
    if drive_d:
        if tests[0]!=(read(BASE/"game-host/world-check.json"),read(BASE/"game-host/selection-tests.json")):
            raise ValueError("Relocated kit and main project disagree on PC tests")
        report.update(build_drive="D:",main_project_tests_equal=True,process_environment_restored=True,
                      build_method="Two isolated offline builds, rerun after changing the PowerShell environment cleanup in both scripts.")
    replace(BASE/f"source-build-check{suffix}.json",json.dumps(report,indent=2)+"\n")
    print(report["files"],report["identical_binaries"],report["world_comparisons"])


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--drive-d",action="store_true",help="Check the new pair of offline builds on D: and preserve the earlier report.")
    check(parser.parse_args().drive_d)
