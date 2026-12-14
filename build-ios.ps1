[CmdletBinding()]
param(
    [string]$BedrockIPA,
    [string]$BedrockRuntime,
    [string]$ShaderFramework = 'D:\irioptic ios\build\ios\IriOpticShaders.framework',
    [switch]$GameHost,
    [switch]$Java
)
$ErrorActionPreference = 'Stop'
$buildVars=@('TEMP','TMP','TMPDIR','CARGO_HOME','CARGO_TARGET_DIR','IPHONEOS_DEPLOYMENT_TARGET')
$originalEnv=@{}
foreach($key in $buildVars){ $originalEnv[$key]=[Environment]::GetEnvironmentVariable($key,'Process') }
Push-Location $PSScriptRoot
try {
    $localTemp=(New-Item -ItemType Directory -Force -Path 'build\temp').FullName
    $env:TEMP=$localTemp
    $env:TMP=$localTemp
    $env:TMPDIR=$localTemp
    $env:CARGO_TARGET_DIR=Join-Path $PSScriptRoot 'target'
    if(!(Test-Path -LiteralPath 'source-lock.json')){
        $env:CARGO_HOME=(New-Item -ItemType Directory -Force -Path 'build\cargo-home').FullName
        $offline=Join-Path $PSScriptRoot 'build\source-kit-work\crates'
        $registry=Join-Path $env:CARGO_HOME 'config.toml'
        if((Test-Path -LiteralPath $offline -PathType Container) -and !(Test-Path -LiteralPath $registry)){
            $vendorDir=$offline.Replace('\','/')
            $policy="[source.crates-io]`nreplace-with='local-crates'`n[source.local-crates]`ndirectory='$vendorDir'`n"
            [IO.File]::WriteAllText($registry,$policy)
        }
    }
    if($GameHost -and !$BedrockIPA){$BedrockIPA='D:\irioptic ios\original\Minecraft_1.26.52_pbixa2nn.ipa'}
    $env:IPHONEOS_DEPLOYMENT_TARGET = '16.0'
    $mode = 'java'
    if(!$GameHost -and !$BedrockIPA -and !$BedrockRuntime -and (Test-Path -LiteralPath 'ios/java/runtime.py')){ $Java=$true }
    if($Java){
        if($GameHost -or $BedrockIPA -or $BedrockRuntime){throw 'Select Java or Bedrock for this build.'}
        $mode='java-device'
        python -B ios/java/runtime.py --prepare
        if($LASTEXITCODE){throw 'Preparing the Java runtime failed'}
    }
    $features = @()
    $gameOptions = @()
    $runtimeOptions = @()
    if ($BedrockRuntime -and !$BedrockIPA) { throw 'Pass the game source IPA with its runtime.' }
    if ($GameHost) {
        if (!$BedrockIPA -or $BedrockRuntime) { throw 'Use -GameHost with -BedrockIPA only.' }
        $runtimeOptions = @('--directory','build/game-host')
    } elseif ($BedrockRuntime) {
        $runtimeOptions = @('--runtime',$BedrockRuntime)
    }
    if ($GameHost -or $BedrockRuntime) {
        $source = (Resolve-Path -LiteralPath $BedrockIPA).Path.Replace('\','/')
        $gamePath = wsl -d Ubuntu-24.04 -- wslpath -a -u $source
        if ($LASTEXITCODE) { throw 'Cannot resolve game source path in WSL' }
        $gameOptions = @($gamePath.Trim())
    }
    if ($BedrockIPA) {
        $mode = 'bedrock'
        if ($GameHost) { $mode = 'game-host' }
        $features = @('--features','bedrock')
        python ios/bedrock_build.py $BedrockIPA --framework $ShaderFramework @runtimeOptions
        if ($LASTEXITCODE) { throw 'Bedrock version or Metal framework check failed' }
    }
    cargo build --release --locked --target aarch64-apple-ios @features
    if ($LASTEXITCODE) { throw 'Rust build failed' }

    if ($GameHost) {
        wsl -d Ubuntu-24.04 -- bash -l ios/package.sh $mode @gameOptions
        if ($LASTEXITCODE) { throw 'Game-host framework build or verification failed' }
        return
    }

    $icons = New-Item -ItemType Directory -Force -Path 'build/icons'
    Add-Type -AssemblyName System.Drawing
    $source = [Drawing.Image]::FromFile((Resolve-Path 'assets/xyostudio.png').Path)
    try {
        foreach ($scale in 2,3) {
            $size = 60 * $scale
            $icon = [Drawing.Bitmap]::new($size,$size,[Drawing.Imaging.PixelFormat]::Format24bppRgb)
            $graphics = [Drawing.Graphics]::FromImage($icon)
            try {
                $graphics.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                $graphics.Clear([Drawing.Color]::Black)
                $graphics.DrawImage($source,0,0,$size,$size)
                $icon.Save((Join-Path $icons.FullName "AppIcon60@${scale}x.png"),[Drawing.Imaging.ImageFormat]::Png)
            } finally { $graphics.Dispose(); $icon.Dispose() }
        }
    } finally { $source.Dispose() }

    wsl -d Ubuntu-24.04 -- bash -l ios/package.sh $mode @gameOptions
    if ($LASTEXITCODE) { throw 'iOS packaging failed' }
    if ($BedrockIPA) {
        python ios/bedrock_build.py build/XyoLauncher-Bedrock-unsigned.ipa --source $BedrockIPA
        if ($LASTEXITCODE) { throw 'Bedrock package verification failed' }
    }
} finally {
    foreach($key in $buildVars){ Set-Item -LiteralPath "Env:$key" -Value $originalEnv[$key] }
    Pop-Location
}
