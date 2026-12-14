"""Assemble a linkable launcher for an iOS game target. Never modify the supplied IPA."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import tempfile

from bedrock_build import FW, LIB, REF, macho
from bedrock_resources import PREFIX, checked_source

OUT = Path("build/game-host")
KIT = "XyoLauncherKit"
BUNDLE = OUT / (KIT + ".framework")
FRAMEWORK = BUNDLE / KIT
INSTALL_NAME = "@rpath/XyoLauncherKit.framework/XyoLauncherKit"
SHADERS = "@rpath/IriOpticShaders.framework/IriOpticShaders"


def sha(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def dependencies(binary):
    output = subprocess.check_output(["llvm-objdump-19", "--macho", "--dylibs-used", binary], text=True)
    return [row.strip().split(" (compatibility version")[0] for row in output.splitlines()[1:] if row.strip()]


def assemble():
    build = json.loads((OUT / "source-report.json").read_text())
    if build["SourceSHA256"] != REF or sha(OUT / FW / LIB) != build["compiler_sha256"]:
        raise ValueError("The game or shader framework changed during compilation")
    meta = plistlib.loads((OUT / "Bedrock.plist").read_bytes())
    if meta["Version"] != build["Version"] or "RuntimeFramework" in meta:
        raise ValueError("Unexpected game-host metadata")
    info = dict(CFBundleExecutable=KIT, CFBundleName=KIT, CFBundlePackageType="FMWK",
                CFBundleIdentifier="studio.xyo.launcher.kit", CFBundleVersion="1",
                CFBundleShortVersionString="0.1.0", MinimumOSVersion="16.0",
                CFBundleSupportedPlatforms=["iPhoneOS"])
    (BUNDLE / "Info.plist").write_bytes(plistlib.dumps(info))
    (BUNDLE / "Modules").mkdir(exist_ok=True)
    (BUNDLE / "Modules/module.modulemap").write_text(
        'framework module XyoLauncherKit { umbrella header "XyoLauncherKit.h" export * }\n')
    resources = {"Headers/XyoLauncherKit.h": Path("ios/XyoLauncherKit.h"),
                 "Bedrock.plist": OUT / "Bedrock.plist"}
    assets = Path("assets")
    for folder in ["icons", "launcher", "splash"]:
        for src in (assets / folder).iterdir():
            if src.is_file():
                resources[src.relative_to(assets).as_posix()] = src
    for name in ["xyostudio.png", "sakura-valley.jpg"]:
        resources[name] = assets / name
    frames = {p for p in resources if p.startswith("splash/")}
    if frames != {f"splash/frame_{i:03}.jpg" for i in range(1,157)}:
        raise ValueError("Unexpected splash sequence")
    for name, src in resources.items():
        dest = BUNDLE / name
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(src, dest)
        if sha(dest) != sha(src):
            raise ValueError(f"Resource mismatch: {name}")
    expected = {KIT, "Info.plist", "Modules/module.modulemap", *resources}
    files = {p.relative_to(BUNDLE).as_posix() for p in BUNDLE.rglob("*") if p.is_file()}
    if expected != files or "icons/cube.svg" not in files:
        raise ValueError(f"Check the contents of {BUNDLE}: {expected ^ files}")
    return {"framework_sha256": sha(FRAMEWORK), "shader_sha256": build["compiler_sha256"],
            "files_verified": len(files), "splash_frames": len(frames)}


def build_game_library(tmp):
    source = Path("ios/game")
    output = OUT / "GameIntegration"
    output.mkdir(exist_ok=True)
    obj = tmp / "XyoBedrockHost.o"
    subprocess.run(["clang", "-target", "arm64-apple-ios16.0", "-isysroot", os.environ["SDKROOT"],
                    "-std=c++17", "-fobjc-arc", "-fblocks", "-O2", "-Wall", "-Wextra", "-Werror",
                    "-F" + str(OUT), "-c", source / "XyoBedrockHost.mm", "-o", obj], check=True)
    archive = "libXyoBedrockHost.a"
    subprocess.run(["llvm-ar-19", "--format=darwin", "rcs", tmp / archive, obj], check=True)
    shutil.copyfile(tmp / archive, output / archive)
    for header in ["XyoWorldData.h", "XyoBedrockHost.h"]:
        shutil.copyfile(source / header, output / header)
    return output / archive


def link_control(tmp, archive):
    kit = FRAMEWORK.read_bytes()
    if macho(kit) != 6 or SHADERS not in dependencies(FRAMEWORK):
        raise ValueError("Launcher must link the Metal framework")
    symbols = subprocess.check_output(["llvm-nm-19", "-g", FRAMEWORK], text=True)
    exports = {s.split()[-1] for s in symbols.splitlines() if s.strip()}
    if "_OBJC_CLASS_$_XyoGameLauncher" not in exports or exports & {"_main", "_UIApplicationMain"}:
        raise ValueError("Expected an embeddable UI, with no application entry point")
    control = tmp / "host"
    obj = tmp / "host.o"
    sdk = os.environ["SDKROOT"]
    languages = ["objective-c", "objective-c++"]
    for lang in languages:
        subprocess.run(["clang", "-target", "arm64-apple-ios16.0", "-isysroot", sdk,
                        "-fobjc-arc", "-fblocks", "-Werror", "-F" + str(OUT), "-I" + str(archive.parent), "-x", lang,
                        "-c", "ios/test_game_host.m", "-o", obj], check=True)
        subprocess.run(["/usr/lib/llvm-19/bin/ld64.lld", "-arch", "arm64", "-platform_version",
                        "ios", "16.0", "27.1", "-syslibroot", sdk, "-F" + str(OUT), obj,
                        archive, "-framework", KIT, "-framework", LIB, "-framework", "Foundation",
                        "-framework", "UIKit", "-lSystem", "-lobjc", "-lc++", "-rpath",
                        "@executable_path/Frameworks", "-o", control], check=True)
        linked = dependencies(control)
        data = control.read_bytes()
        if not {INSTALL_NAME, SHADERS}.issubset(linked) or macho(data) != 2:
            raise ValueError("The control host did not link both frameworks")
        if not all(name in data for name in [b"XyoBedrockHost", b"XyoChunkGeometry",
                b"installOnController:gameVersion:device:error:", b"encodeWorld:commands:drawable:error:",
                b"prepareFaces:count:vertexCount:device:error:", b"opaqueVertexConstants:worldTicks:"]):
            raise ValueError("The game integration code was omitted by the linker")
    return {"control_host_linked": True, "languages": languages,
            "static_game_library_sha256": sha(archive),
            "host_executed": False, "launcher_has_main": False,
            "shader_framework_linked": True}


def inspect_game(ipa, tmp):
    with checked_source(ipa, REF) as source:
        config = plistlib.loads(source.read(PREFIX + "Info.plist"))
        name = config["CFBundleExecutable"]
        if name != "minecraftpe":
            raise ValueError("Unexpected game executable")
        main = tmp / name
        with source.open(PREFIX + name) as src, main.open("wb") as dst:
            shutil.copyfileobj(src, dst, 2**20)
        deps = dependencies(main)
        return {"version": config["CFBundleVersion"], "entry": name,
                "main_nib": config.get("NSMainNibFile"), "executable_sha256": sha(main),
                "xyo_direct_dependency": INSTALL_NAME in deps,
                "shaders_direct_dependency": SHADERS in deps,
                "xyo_in_bundle": PREFIX + "Frameworks/" + BUNDLE.name + "/" + KIT in source.namelist(),
                "framework_dependencies": [item for item in deps if not item.startswith("/")]}


def run(ipa):
    with tempfile.TemporaryDirectory(prefix="xyo-host-") as directory:
        tmp = Path(directory)
        launcher = assemble()
        archive = build_game_library(tmp)
        report = {"launcher": launcher, "test": link_control(tmp, archive), "game": inspect_game(ipa, tmp),
                  "scope": "Game integration, frameworks and control host linked. No UI or GPU execution.",
                  "game_ipa_built": False, "installed": False, "world_frame_verified": False}
    (OUT / "host-check.json").write_text(json.dumps(report, indent=2) + "\n")
    print("Compiled the launcher and linked the control host for iPhone arm64.")
    print("Provided game links Xyo directly:", report["game"]["xyo_direct_dependency"])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ipa", type=Path)
    run(parser.parse_args().ipa)
