<#
  RE4 UHD Japanese language unlock
  https://github.com/Pipanic/re4-uhd-japanese-unlock

  Makes Steam's "Japanese" language option work in the worldwide Steam release of
  Resident Evil 4 (2005) / Ultimate HD Edition (app 254700). See README.md for details.

  Normally started by double-clicking "Install Japanese.bat" / "Uninstall Japanese.bat".
  Manual use:
      powershell -ExecutionPolicy Bypass -File japanese_patch.ps1 [-Revert] [-ExePath <path to bio4.exe>]
#>
param(
    [switch]$Revert,
    [string]$ExePath
)

$ErrorActionPreference = 'Stop'

# --- Patch data (virtual address, stock bytes, patched bytes) ---------------------------
$Sites = @(
    @{ Va = 0x6AA605; Stock = '85c0b0087402'; Patched = 'e90600000090' }
    @{ Va = 0x6AA610; Stock = ('cc' * 64); Patched = '85c07504b0085bc3e8000000005bff93a36706018b108bc88b4210ffd08d8b2a0000008a103a11750a404184d275f4b0025bc3b0075bc36a6170616e65736500' }
    @{ Va = 0x9638C8; Stock = 'c6410802'; Patched = 'c6410800' }
    @{ Va = 0x975DEC; Stock = 'e25d9700'; Patched = '085e9700' }
    @{ Va = 0x975E08; Stock = 'cccccc'; Patched = '32c0c3' }
    @{ Va = 0x65226C; Stock = 'c6410802'; Patched = 'eb369090' }
    @{ Va = 0x6522A4; Stock = ('cc' * 15); Patched = 'c641080283f8fe7504c6410800ebbd' }
)
# Nearby bytes that must be untouched (confirms this is the right exe version).
$StockOnly = @(
    @{ Va = 0x9638D4; Stock = 'c6420802' }
    @{ Va = 0x652266; Stock = '8b0d406fc000' }
    @{ Va = 0x7457F3; Stock = '6a00' }
    @{ Va = 0x74620A; Stock = '3c010f95c2' }
)

function Convert-HexToBytes([string]$hex) {
    $b = New-Object byte[] ($hex.Length / 2)
    for ($i = 0; $i -lt $b.Length; $i++) { $b[$i] = [Convert]::ToByte($hex.Substring($i * 2, 2), 16) }
    return ,$b
}
function Get-FileOffset([int]$va) { return $va - 0x401000 + 0x400 }
function Test-BytesAt([byte[]]$data, [int]$offset, [byte[]]$expected) {
    for ($i = 0; $i -lt $expected.Length; $i++) { if ($data[$offset + $i] -ne $expected[$i]) { return $false } }
    return $true
}
function Exit-WithMessage([string]$msg, [int]$code) {
    if ($code -eq 0) { Write-Host $msg -ForegroundColor Green } else { Write-Host $msg -ForegroundColor Red }
    exit $code
}

# --- Find bio4.exe ------------------------------------------------------------------------
function Find-GameExe {
    $here = $PSScriptRoot
    foreach ($c in @(
        (Join-Path $here 'Bin32\bio4.exe'),
        (Join-Path $here 'bio4.exe'),
        (Join-Path $here '..\Bin32\bio4.exe'))) {
        if (Test-Path -LiteralPath $c) { return (Resolve-Path -LiteralPath $c).Path }
    }
    # Ask Steam where its libraries are.
    $steam = $null
    foreach ($key in 'HKCU:\Software\Valve\Steam', 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam') {
        try {
            $p = Get-ItemProperty -Path $key -ErrorAction Stop
            if ($p.SteamPath) { $steam = $p.SteamPath; break }
            if ($p.InstallPath) { $steam = $p.InstallPath; break }
        } catch { }
    }
    if (-not $steam) { return $null }
    $steam = $steam -replace '/', '\'
    $libs = @($steam)
    $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
    if (Test-Path -LiteralPath $vdf) {
        foreach ($m in [regex]::Matches((Get-Content -LiteralPath $vdf -Raw), '"path"\s+"([^"]+)"')) {
            $libs += ($m.Groups[1].Value -replace '\\\\', '\')
        }
    }
    foreach ($lib in ($libs | Select-Object -Unique)) {
        $installDir = 'Resident Evil 4'
        $acf = Join-Path $lib 'steamapps\appmanifest_254700.acf'
        if (Test-Path -LiteralPath $acf) {
            $m = [regex]::Match((Get-Content -LiteralPath $acf -Raw), '"installdir"\s+"([^"]+)"')
            if ($m.Success) { $installDir = $m.Groups[1].Value }
        }
        $exe = Join-Path $lib ("steamapps\common\{0}\Bin32\bio4.exe" -f $installDir)
        if (Test-Path -LiteralPath $exe) { return $exe }
    }
    return $null
}

Write-Host ''
Write-Host 'RE4 UHD Japanese language unlock' -ForegroundColor Cyan
Write-Host ''

if (-not $ExePath) { $ExePath = Find-GameExe }
if (-not $ExePath -or -not (Test-Path -LiteralPath $ExePath)) {
    Exit-WithMessage ("Could not find Resident Evil 4 (bio4.exe).`n" +
        "Copy these files into the game folder (the one that contains Bin32 and BIO4) and try again.") 1
}
$ExePath = (Resolve-Path -LiteralPath $ExePath).Path
Write-Host "Game exe: $ExePath"

if (Get-Process -Name bio4 -ErrorAction SilentlyContinue) {
    Exit-WithMessage 'Resident Evil 4 is running. Close the game and try again.' 1
}

$data = [IO.File]::ReadAllBytes($ExePath)
$hint = "This doesn't look like the current Steam version of bio4.exe. " +
        "Use Steam's 'Verify integrity of game files' to restore it, then try again. Nothing was changed."

foreach ($s in $StockOnly) {
    if (-not (Test-BytesAt $data (Get-FileOffset $s.Va) (Convert-HexToBytes $s.Stock))) { Exit-WithMessage $hint 1 }
}

$changes = @()
foreach ($s in $Sites) {
    $stock = Convert-HexToBytes $s.Stock
    $patched = Convert-HexToBytes $s.Patched
    $want = if ($Revert) { $stock } else { $patched }
    $off = Get-FileOffset $s.Va
    if (Test-BytesAt $data $off $want) { continue }
    if (-not ((Test-BytesAt $data $off $stock) -or (Test-BytesAt $data $off $patched))) { Exit-WithMessage $hint 1 }
    $changes += ,@($off, $want)
}

if ($changes.Count -eq 0) {
    if ($Revert) { Exit-WithMessage 'Already uninstalled: the game is in its original state.' 0 }
    Exit-WithMessage 'Already installed. Set the game language to Japanese in Steam and play.' 0
}

if (-not $Revert) {
    $backup = "$ExePath.original_backup"
    if (-not (Test-Path -LiteralPath $backup)) {
        Copy-Item -LiteralPath $ExePath -Destination $backup
        Write-Host "Backup saved: $backup"
    }
}

foreach ($c in $changes) { [Array]::Copy($c[1], 0, $data, $c[0], $c[1].Length) }
try {
    [IO.File]::WriteAllBytes($ExePath, $data)
} catch {
    Exit-WithMessage "Could not write to bio4.exe: $($_.Exception.Message)" 1
}

if ($Revert) {
    Exit-WithMessage 'Uninstalled: the game is back to its original language behaviour.' 0
}
Write-Host ''
Write-Host 'Installed!' -ForegroundColor Green
Write-Host 'Now in Steam: right-click Resident Evil 4 > Properties > General > Language > Japanese.'
Write-Host 'Run this again after a Steam update or a file verification.'
exit 0
