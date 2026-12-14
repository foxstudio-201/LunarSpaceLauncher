#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
sdk=${SDKROOT:-"$HOME/.config/xcross/swift-sdks/xcross-darwin.artifactbundle/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS.sdk"}
test -d "$sdk/System/Library/Frameworks/UIKit.framework"
app=build/Payload/XyoLauncher.app
binary=XyoLauncher
export XYO_MODE=${1:-java}
export XYO_GAME_SOURCE=${2:-}
extra=()
min=16.0
if [[ $XYO_MODE == java-device ]]; then
    min=17.5
    app="build/java-device/Payload/XyoLauncher.app"
    bash ios/java/glfw.sh "$sdk" "$app"
    zero=build/java-work/zero/OpenJDK.xcframework/ios-arm64
    verify=build/java-work/verifier
    clang -target "arm64-apple-ios$min" -isysroot "$sdk" -O2 -DNDEBUG -I"$zero/Headers" -I"$verify" \
        -c "$verify/check_code.c" -o "$verify/verify.o"
    mgmt=build/java-work/management
    mgmt_objects=()
    for unit in ClassLoadingImpl GarbageCollectorImpl HotspotThread MemoryImpl MemoryManagerImpl MemoryPoolImpl ThreadImpl VMManagementImpl management; do
        clang -target "arm64-apple-ios$min" -isysroot "$sdk" -O2 -DNDEBUG -DSTATIC_BUILD -DLIBRARY_NAME=management \
            -I"$zero/Headers" -I"$verify" -I"$mgmt" -c "$mgmt/$unit.c" -o "$mgmt/$unit.o"
        mgmt_objects+=("$mgmt/$unit.o")
    done
    # JNI methods resolved by name have no direct call sites in the static VM.
    mapfile -t jni_symbols < <(llvm-nm-19 --defined-only "$zero/libdevice.a" 2>/dev/null |
        awk '$2=="T" && $3 ~ /^_Java_/ {print "-Wl,-u," $3}' | sort -u)
    test "${#jni_symbols[@]}" -gt 0
    extra=("${mgmt_objects[@]}" -Wl,-u,_JNI_OnLoad_management "${jni_symbols[@]}" "$verify/verify.o" -Wl,-export_dynamic,-u,_VerifyClassForMajorVersion
        -Wl,-u,_JNI_OnLoad_jimage,-u,_JNI_OnLoad_java,-u,_JNI_OnLoad_zip,-u,_JNI_OnLoad_nio,-u,_JNI_OnLoad_net
        -DXYO_JAVA -Wl,-rpath,@executable_path/Frameworks -Wl,-rpath,@executable_path/HotSpot21/lib/server -Wl,-rpath,@executable_path/HotSpot21/lib -I"$zero/Headers" -Ibuild/java-work -framework ImageIO -framework UniformTypeIdentifiers ios/java/Layouts.m ios/java/LwjglBindings.m ios/java/JavaVM.m -Ibuild/java-work/config27/include ios/java/Arm64Bridge.c ios/java/JavaAssets.m ios/java/JavaRuntime.m ios/java/ClassImage.c -lcompression "$zero/libdevice.a"
        -Wl,-u,_ZIP_Open,-u,_ZIP_Close,-u,_ZIP_FindEntry,-u,_ZIP_ReadEntry,-u,_ZIP_FreeEntry,-u,_ZIP_CRC32
        -Wl,-u,_ZIP_GZip_Fully,-u,_ZIP_GZip_InitParams,-u,_ZIP_GetNextEntry,-u,_ZIP_InflateFully
        -lc++ -lz -framework SystemConfiguration -framework CoreFoundation)
elif [[ $XYO_MODE == game-host ]]; then
    [[ -f "$XYO_GAME_SOURCE" ]]
    binary=XyoLauncherKit
    app="build/game-host/$binary.framework"
    extra=(-DXYO_BEDROCK -DXYO_EMBEDDED -Fbuild/game-host ios/Bedrock.m ios/XyoLauncherKit.m
           -framework IriOpticShaders -framework Metal -dynamiclib
           "-Wl,-install_name,@rpath/$binary.framework/$binary" -Wl,-rpath,@loader_path/..)
elif [[ $XYO_MODE == bedrock ]]; then
    app=build/bedrock/Payload/XyoLauncher.app
    extra=(-DXYO_BEDROCK -Fbuild/bedrock ios/Bedrock.m -framework IriOpticShaders -framework Metal
           -Wl,-rpath,@executable_path/Frameworks)
    runtime=$(python3 -c 'import plistlib; print(plistlib.load(open("build/bedrock/Bedrock.plist","rb")).get("RuntimeFramework",""))')
    if [[ -n "$runtime" ]]; then
        [[ "$runtime" =~ ^[A-Za-z_][A-Za-z0-9_-]*$ && -f "$XYO_GAME_SOURCE" ]]
        extra+=("-Wl,-needed_framework,$runtime")
    fi
fi
mkdir -p "$app"
clang -target "arm64-apple-ios$min" -isysroot "$sdk" --ld-path=/usr/lib/llvm-19/bin/ld64.lld -fobjc-arc -fblocks -O2 \
    -Werror=implicit-function-declaration -Wl,-dead_strip,-platform_version,ios,"$min",27.1 \
    ios/Launcher.m ios/Rail.m ios/AccountMenu.m ios/InstanceDock.m ios/Splash.m ios/Icons.m ios/Workspace.m ios/Catalog.m ios/Accounts.m target/aarch64-apple-ios/release/libxyo_launcher.a \
    -framework Foundation -framework UIKit -framework QuartzCore -framework CoreGraphics -framework WebKit -framework Security -framework QuickLook \
    "${extra[@]}" -o "$app/$binary"
if [[ $XYO_MODE == game-host ]]; then
    SDKROOT="$sdk" python3 ios/build_game_host.py "$XYO_GAME_SOURCE"
    exit 0
fi
cp ios/Info.plist assets/xyostudio.png assets/sakura-valley.jpg build/icons/AppIcon60@{2,3}x.png "$app/"
python3 - <<'PY'
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
from plistlib import load
import os
bedrock = os.environ['XYO_MODE']=='bedrock'
java_device = os.environ['XYO_MODE']=='java-device'
out = Path('build/bedrock' if bedrock else 'build/java-device' if java_device else 'build')
app = out/'Payload/XyoLauncher.app'
with (app/'Info.plist').open('rb') as plist:
    info = load(plist)
files = [info['CFBundleExecutable'], 'Info.plist', 'xyostudio.png', 'sakura-valley.jpg', 'AppIcon60@2x.png', 'AppIcon60@3x.png']
frames = [f'splash/frame_{n:03}.jpg' for n in range(1, 157)]
assert sorted(str(p.relative_to('assets')) for p in Path('assets/splash').glob('*.jpg')) == frames
from shutil import copyfile
if java_device:
    from plistlib import dump
    from ios.java.runtime import embed
    info["CFBundleVersion"]="52"
    info["MinimumOSVersion"]="17.5"
    with (app/"Info.plist").open("wb") as plist:
        dump(info,plist)
    files.extend(embed(app))
if bedrock:
    from plistlib import dump
    with (out/"Bedrock.plist").open("rb") as plist:
        game=load(plist)
    runtime=game.get("RuntimeFramework")
    info["CFBundleVersion"]="9" if runtime else "8"
    with (app/"Info.plist").open("wb") as plist:
        dump(info,plist)
    framework='IriOpticShaders.framework'
    rel=Path('Frameworks')/framework
    (app/rel).mkdir(exist_ok=True,parents=True)
    for name in ['IriOpticShaders','Info.plist','ThirdPartyNotices.txt']:
        copyfile(out/framework/name,app/rel/name)
        files.append(str(rel/name))
    (app/rel/'IriOpticShaders').chmod(0o755)
    copyfile(out/'Bedrock.plist',app/'Bedrock.plist')
    files.append('Bedrock.plist')
    if runtime:
        for name in game["RuntimeFiles"]:
            rel=Path(runtime+".framework")/name
            dest=app/"Frameworks"/rel
            dest.parent.mkdir(exist_ok=True,parents=True)
            copyfile(out/rel,dest)
            if name==runtime:
                dest.chmod(0o755)
            files.append(dest.relative_to(app).as_posix())
(app/'splash').mkdir(exist_ok=True)
for frame in frames:
    copyfile(Path('assets')/frame, app/frame)
files.extend(frames)
icons = sorted(Path('assets/icons').glob('*.svg'))
assert icons, 'Duotone SVGs are missing'
(app/'icons').mkdir(exist_ok=True)
for src in [*icons, Path('assets/icons/LICENSE')]:
    rel = src.relative_to('assets')
    copyfile(src, app/rel)
    files.append(str(rel))
(app/'launcher').mkdir(exist_ok=True)
for src in sorted(Path('assets/launcher').iterdir()):
    rel=src.relative_to('assets')
    copyfile(src, app/rel)
    files.append(str(rel))
temp = out/'XyoLauncher.tmp.ipa'
with ZipFile(temp, 'w', ZIP_DEFLATED) as ipa:
    for name in files:
        ipa.write(app/name, (app/name).relative_to(out))
    if bedrock and runtime:
        from ios.bedrock_resources import checked_source,copy_assets
        with checked_source(os.environ['XYO_GAME_SOURCE'],game['SourceSHA256']) as src:
            copy_assets(src,ipa)
with ZipFile(temp) as ipa:
    assert ipa.testzip() is None
output = Path('build')/('XyoLauncher-Bedrock-unsigned.ipa' if bedrock else 'XyoLauncher-unsigned.ipa')
if java_device:
    output=Path("build/XyoLauncher-Java-unsigned.ipa")
os.replace(temp,output)
print(output)
PY
