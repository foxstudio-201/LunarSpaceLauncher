[CmdletBinding()]
param(
    [string]$BedrockIPA='D:\irioptic ios\original\Minecraft_1.26.52_pbixa2nn.ipa',
    [string]$ShaderSamples,
    [switch]$VerifySources
)
$ErrorActionPreference='Stop'
$project=(Get-Item -LiteralPath $PSScriptRoot).Parent.FullName
$source=(Resolve-Path -LiteralPath $BedrockIPA).Path
$samples=if($ShaderSamples){(Resolve-Path -LiteralPath $ShaderSamples).Path}
$vars=@('TEMP','TMP','TMPDIR','CARGO_HOME','CARGO_TARGET_DIR','CARGO_NET_OFFLINE','IPHONEOS_DEPLOYMENT_TARGET','CARGO_BUILD_JOBS')
$backup=@{}
foreach($key in $vars){$backup[$key]=[Environment]::GetEnvironmentVariable($key,'Process')}
function Invoke-KitCommand {
    param([string]$Program,[string[]]$Arguments)
    & $Program @Arguments
    if($LASTEXITCODE){ throw "Command failed in the source kit: $Program" }
}
Push-Location $project
try {
    if(!(Test-Path -LiteralPath 'source-lock.json')){throw 'Run this in the exported Xyo source kit.'}
    $env:TEMP=(New-Item -ItemType Directory -Path 'build\temp' -Force).FullName
    $env:TMP=$env:TEMP
    $env:TMPDIR=$env:TEMP
    if($VerifySources){Invoke-KitCommand python @('ios/export_rebuild_sources.py','--check')}
    $env:CARGO_HOME=Join-Path $project 'build\isolated-cargo'
    $env:CARGO_NET_OFFLINE='true'
    $env:CARGO_BUILD_JOBS='3'
    $core=Join-Path $project 'shader-core'
    Push-Location $core
    try {
        $env:CARGO_TARGET_DIR=Join-Path $core '.tools\shader-target'
        $env:IPHONEOS_DEPLOYMENT_TARGET='13.0'
        $manifest='ios\Shaders\Cargo.toml'
        Invoke-KitCommand cargo @('build','--manifest-path',$manifest,'--release','--frozen','--lib','--target','aarch64-apple-ios')
        Invoke-KitCommand cargo @('build','--manifest-path',$manifest,'--release','--frozen','--bin','pack_check')
        Invoke-KitCommand cargo @('rustc','--manifest-path',$manifest,'--release','--frozen','--lib','--crate-type','cdylib')
        Invoke-KitCommand wsl @('-d','Ubuntu-24.04','--','bash','-l','./scripts/link-ios-shaders.sh')
        Invoke-KitCommand python @('scripts/shader_notices.py')
    } finally { Pop-Location }
    $env:CARGO_TARGET_DIR=Join-Path $project 'target'
    $env:IPHONEOS_DEPLOYMENT_TARGET='16.0'
    $framework=Join-Path $core 'build\ios\IriOpticShaders.framework'
    Invoke-KitCommand cargo @('test','--frozen','--features','bedrock')
    & .\build-ios.ps1 -GameHost -BedrockIPA $source -ShaderFramework $framework
    if($LASTEXITCODE){throw 'Game host library did not build'}
    if($samples) {
        $localSamples=Join-Path $core '.tools\shader-samples'
        New-Item -ItemType Directory -Path $localSamples -Force | Out-Null
        foreach($name in @('BSL_v10.1.9.zip','Nostalgia_v5.1.zip')){
            $orig=Join-Path $samples $name
            $dest=Join-Path $localSamples $name
            if(!(Test-Path -LiteralPath $dest)){ Copy-Item -LiteralPath $orig -Destination $dest }
            if((Get-FileHash -LiteralPath $orig).Hash -ne (Get-FileHash -LiteralPath $dest).Hash){ throw 'Different shader sample in this test directory' }
        }
        Invoke-KitCommand cargo @('rustc','--release','--frozen','--lib','--features','bedrock','--crate-type','cdylib')
        Invoke-KitCommand python @('ios/test_bedrock.py',$core,'--libraries-only')
        Invoke-KitCommand python @('ios/test_game_world.py',$core)
    }
    if($VerifySources){Invoke-KitCommand python @('ios/export_rebuild_sources.py','--check')}
    Write-Output 'Xyo launcher and Metal libraries built. The Minecraft executable was not rebuilt. No IPA created.'
} finally {
    foreach($key in $vars){Set-Item -LiteralPath "Env:$key" -Value $backup[$key]}
    Pop-Location
}
