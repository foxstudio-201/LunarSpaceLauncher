# Keep scratch databases, the Ghidra profile and all JVM temporary files with this checkout.
param([Parameter(Mandatory=$true)][scriptblock]$Run)
$ErrorActionPreference='Stop'
$root=(Get-Item -LiteralPath $PSScriptRoot).Parent.FullName
$storage=Join-Path $root 'build\analysis-local'
$prior=@{}
foreach($key in @('TEMP','TMP','TMPDIR','JAVA_TOOL_OPTIONS','JAVA_HOME','GHIDRA_HEADLESS_MAXMEM',
                  'XDG_CACHE_HOME','XDG_CONFIG_HOME','LOCALAPPDATA','APPDATA')){
    $prior[$key]=[Environment]::GetEnvironmentVariable($key,'Process')
}
Push-Location -LiteralPath $root
try {
    $paths=@{}
    foreach($name in @('temp','config','cache','home')){
        $paths[$name]=(New-Item -ItemType Directory -Force -Path (Join-Path $storage $name)).FullName
    }
    $env:TEMP=$paths.temp
    $env:TMP=$env:TEMP
    $env:TMPDIR=$env:TEMP
    $env:XDG_CACHE_HOME=$paths.cache
    $env:XDG_CONFIG_HOME=$paths.config
    $env:LOCALAPPDATA=$paths.cache
    $env:APPDATA=$paths.config
    $options=@($prior['JAVA_TOOL_OPTIONS'],
        ('-Djava.io.tmpdir="{0}"' -f $paths.temp),('-Duser.home="{0}"' -f $paths.home),
        ('-Dapplication.settingsdir="{0}"' -f $paths.config),('-Dapplication.cachedir="{0}"' -f $paths.cache),
        ('-Dapplication.tempdir="{0}"' -f $paths.temp))
    $env:JAVA_TOOL_OPTIONS=($options -join ' ').Trim()
    & $Run
} finally {
    foreach($key in $prior.Keys){Set-Item -LiteralPath "Env:$key" -Value $prior[$key]}
    Pop-Location
}
