#!/usr/bin/env bash
set -euo pipefail
sdk=$1
app=$2
src=build/java-work/glfw/src
out=build/java-work/glfw-ios
mkdir -p "$app/Frameworks"
clang -target arm64-apple-ios17.5 -isysroot "$sdk" --ld-path=/usr/lib/llvm-19/bin/ld64.lld \
    -fobjc-arc -fblocks -O2 -I"$src" -Ibuild/java-work/glfw/include -D_GLFW_BUILD_DLL \
    -dynamiclib -Wl,-install_name,@rpath/libglfw.dylib -Wl,-rpath,@loader_path \
    -Wl,-platform_version,ios,17.5,27.1 -framework Foundation -framework UIKit -framework QuartzCore -framework CoreGraphics \
    "$src"/{context,input,monitor,platform,vulkan,window,egl_context,null_init,null_monitor,null_joystick,cocoa_time,posix_thread,posix_module}.c \
    "$out"/{init,osmesa_context,null_window}.c ios/java/GameSurface.m ios/java/GameOverlay.m -o "$app/Frameworks/libglfw.dylib"
