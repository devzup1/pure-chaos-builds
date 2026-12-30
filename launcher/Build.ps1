param(
    [string]$Artwork = (Join-Path $PSScriptRoot 'TitleArt.png')
)
$ErrorActionPreference = 'Stop'
$compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$artPath = (Resolve-Path -LiteralPath $Artwork).Path
$iconPath = Join-Path $PSScriptRoot 'PlayPureChaos.ico'
$exePath = Join-Path $PSScriptRoot 'PlayPureChaos.exe'
$manifest = Join-Path $PSScriptRoot 'launcher.manifest'
$source = Join-Path $PSScriptRoot 'Launcher.cs'
$arguments = @(
    '/nologo', '/target:winexe', '/platform:x64', '/optimize+', '/debug-', '/warnaserror+', '/utf8output'
    '/reference:System.Drawing.dll', '/reference:System.Windows.Forms.dll'
    '/reference:System.IO.Compression.dll', '/reference:System.Security.dll', '/reference:System.Web.Extensions.dll'
    "/win32manifest:$manifest", "/win32icon:$iconPath", "/resource:$artPath,TitleArt.png"
    "/out:$exePath", $source
    (Join-Path $PSScriptRoot 'Preferences.cs')
    (Join-Path $PSScriptRoot 'Bindings.cs')
    (Join-Path $PSScriptRoot 'Pages.cs')
    (Join-Path $PSScriptRoot 'Options.cs')
    (Join-Path $PSScriptRoot 'Hardware.cs')
    (Join-Path $PSScriptRoot 'Recommendations.cs')
    (Join-Path $PSScriptRoot 'HardwarePage.cs')
    (Join-Path $PSScriptRoot 'GitHubFeed.cs')
    (Join-Path $PSScriptRoot 'UpdateSettings.cs')
    (Join-Path $PSScriptRoot 'Package.cs')
    (Join-Path $PSScriptRoot 'Installer.cs')
    (Join-Path $PSScriptRoot 'UpdatePage.cs')
    (Join-Path $PSScriptRoot 'ChangelogPage.cs')
    (Join-Path $PSScriptRoot 'UpdateController.cs')
)
& $compiler @arguments
if ($LASTEXITCODE -ne 0) { throw 'Launcher compilation failed.' }
Get-Item -LiteralPath $exePath | Select-Object FullName,Length
