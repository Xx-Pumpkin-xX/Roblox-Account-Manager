<#
  Builds a clean release zip of this fork, with "READ ME FIRST.txt" and LICENSE inside.

  Run from anywhere:
      powershell -ExecutionPolicy Bypass -File .\packaging\package.ps1 -Version vn-fix-1

  Output: dist\RAM-<Version>.zip
  The build goes into a fresh folder that RAM has never run from, so it cannot
  contain anyone's AccountData.json, settings or logs. The script also checks this
  and refuses to zip if a personal file shows up.
#>
param([string]$Version = 'vn-fix')

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root

# 1. Find MSBuild
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
if (-not (Test-Path $vswhere)) { throw 'Visual Studio Build Tools not found. Install them with the ".NET desktop build tools" workload.' }
$msb = & $vswhere -latest -products * -requires Microsoft.Component.MSBuild -find 'MSBuild\**\Bin\MSBuild.exe' | Select-Object -First 1
if (-not $msb) { throw 'MSBuild not found. Install Visual Studio Build Tools with the ".NET desktop build tools" workload.' }

# 2. Restore NuGet packages if needed
if (-not (Test-Path (Join-Path $root 'packages'))) {
    $nuget = Join-Path $root 'nuget.exe'
    if (-not (Test-Path $nuget)) {
        Write-Host 'Downloading nuget.exe...'
        Invoke-WebRequest https://dist.nuget.org/win-x86-commandline/latest/nuget.exe -OutFile $nuget
    }
    & $nuget restore 'RBX Alt Manager.sln'
    if ($LASTEXITCODE) { throw 'NuGet restore failed.' }
}

# 3. Build into a fresh folder
$dist = Join-Path $root "dist\RAM-$Version"
$zip  = Join-Path $root "dist\RAM-$Version.zip"
if (Test-Path $dist) { Remove-Item $dist -Recurse -Force }
if (Test-Path $zip)  { Remove-Item $zip -Force }

# Double backslash: stays correct even if PowerShell quotes the argument because of spaces in the path
& $msb 'RBX Alt Manager.sln' -p:Configuration=Release '-p:Platform=Any CPU' "-p:OutputPath=$dist\\" -v:minimal -nologo
if ($LASTEXITCODE) { throw 'Build failed - see the errors above.' }

# 4. Add the read-me and license
Copy-Item (Join-Path $PSScriptRoot 'READ ME FIRST.txt') $dist
Copy-Item (Join-Path $root 'LICENSE') $dist

# 5. Refuse to package personal data
$personal = 'AccountData.json', 'AccountControlData.json', 'RAMSettings.ini', 'RAMTheme.ini',
            'RecentGames.json', 'FavoriteGames.json', 'proxies.txt'
$found = @(Get-ChildItem $dist -Recurse -Force | Where-Object {
    ($personal -contains $_.Name) -or ($_.Name -like 'AccountData*') -or ($_.PSIsContainer -and $_.Name -eq 'AccountDumps')
})
if ($found.Count) {
    $found | ForEach-Object { Write-Host "  personal file: $($_.FullName)" -ForegroundColor Red }
    throw 'Personal files found in the build folder - NOT creating the zip.'
}

# 6. Zip
Compress-Archive -Path (Join-Path $dist '*') -DestinationPath $zip
Write-Host ''
Write-Host "Done: $zip" -ForegroundColor Green
Write-Host 'Upload this file to a GitHub Release.'
