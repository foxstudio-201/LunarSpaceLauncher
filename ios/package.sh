#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
sdk=${SDKROOT:-"$HOME/.config/xcross/swift-sdks/xcross-darwin.artifactbundle/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS.sdk"}
test -d "$sdk/System/Library/Frameworks/UIKit.framework"
app=build/Payload/XyoLauncher.app
mkdir -p "$app"
clang -target arm64-apple-ios16.0 -isysroot "$sdk" --ld-path=/usr/lib/llvm-19/bin/ld64.lld -fobjc-arc -fblocks -O2 \
    -Werror=implicit-function-declaration -Wl,-dead_strip,-platform_version,ios,16.0,27.1 \
    ios/Launcher.m ios/Rail.m ios/Splash.m ios/Icons.m target/aarch64-apple-ios/release/libxyo_launcher.a \
    -framework Foundation -framework UIKit -framework QuartzCore -framework CoreGraphics \
    -o "$app/XyoLauncher"
cp ios/Info.plist assets/xyostudio.png assets/sakura-valley.jpg build/icons/AppIcon60@{2,3}x.png "$app/"
python3 - <<'PY'
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
from plistlib import load
import os
out = Path('build')
app = out/'Payload/XyoLauncher.app'
with (app/'Info.plist').open('rb') as plist:
    info = load(plist)
files = [info['CFBundleExecutable'], 'Info.plist', 'xyostudio.png', 'sakura-valley.jpg', 'AppIcon60@2x.png', 'AppIcon60@3x.png']
frames = [f'splash/frame_{n:03}.jpg' for n in range(1, 157)]
assert sorted(str(p.relative_to('assets')) for p in Path('assets/splash').glob('*.jpg')) == frames
from shutil import copyfile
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
temp = out/'XyoLauncher.tmp.ipa'
with ZipFile(temp, 'w', ZIP_DEFLATED) as ipa:
    for name in files:
        ipa.write(app/name, (app/name).relative_to(out))
with ZipFile(temp) as ipa:
    assert ipa.testzip() is None
os.replace(temp, out/'XyoLauncher-unsigned.ipa')
print(out/'XyoLauncher-unsigned.ipa')
PY
