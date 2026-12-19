<#
.SYNOPSIS
    《狩魔獵人：聖父之罪 20 週年紀念版》繁體中文化補丁一鍵還原程式。
.DESCRIPTION
    從 _GK1_TC_Backup_Original 完整還原原始 3 檔並核驗 SHA-256。
#>
[CmdletBinding()]
param(
    [string]$GameDir = '',
    [switch]$KeepBackupFolder,
    [switch]$NonInteractive
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:BackupFolderName = '_GK1_TC_Backup_Original'

function Find-SteamGk1Directory {
    $steamRoots = New-Object System.Collections.Generic.List[string]
    foreach ($regPath in @('HKCU:\Software\Valve\Steam', 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam', 'HKLM:\SOFTWARE\Valve\Steam')) {
        try {
            if (Test-Path -LiteralPath $regPath) {
                $p = Get-ItemProperty -LiteralPath $regPath -ErrorAction SilentlyContinue
                foreach ($prop in @('SteamPath', 'InstallPath')) {
                    if ($null -ne $p.$prop -and -not [string]::IsNullOrWhiteSpace([string]$p.$prop)) {
                        $val = ([string]$p.$prop).Replace('/', '\')
                        if (-not $steamRoots.Contains($val)) { [void]$steamRoots.Add($val) }
                    }
                }
            }
        } catch {}
    }
    foreach ($fallback in @('C:\Program Files (x86)\Steam', 'C:\Program Files\Steam')) {
        if ((Test-Path -LiteralPath $fallback -PathType Container) -and -not $steamRoots.Contains($fallback)) {
            [void]$steamRoots.Add($fallback)
        }
    }
    $libRoots = New-Object System.Collections.Generic.List[string]
    foreach ($sr in $steamRoots) {
        if (-not $libRoots.Contains($sr)) { [void]$libRoots.Add($sr) }
        $vdf = Join-Path $sr 'steamapps\libraryfolders.vdf'
        if (Test-Path -LiteralPath $vdf -PathType Leaf) {
            try {
                $ms = [regex]::Matches([IO.File]::ReadAllText($vdf), '"path"\s+"([^"]+)"')
                foreach ($m in $ms) {
                    $lp = $m.Groups[1].Value.Replace('\\', '\')
                    if (-not $libRoots.Contains($lp)) { [void]$libRoots.Add($lp) }
                }
            } catch {}
        }
    }
    foreach ($lr in $libRoots) {
        $cand = Join-Path $lr 'steamapps\common\Gabriel Knight 1'
        if (Test-Path -LiteralPath (Join-Path $cand $script:BackupFolderName) -PathType Container) {
            return $cand
        }
    }
    return ''
}

Write-Host '====================================================================' -ForegroundColor Cyan
Write-Host ' 《狩魔獵人：聖父之罪 20 週年紀念版》繁體中文化補丁 一鍵還原工具' -ForegroundColor Cyan
Write-Host '====================================================================' -ForegroundColor Cyan

if ([string]::IsNullOrWhiteSpace($GameDir)) {
    $detected = Find-SteamGk1Directory
    if (-not [string]::IsNullOrWhiteSpace($detected)) {
        Write-Host "[自動偵測] 找到備份所在遊戲目錄：$detected" -ForegroundColor Green
        if ($NonInteractive) {
            $GameDir = $detected
        } else {
            $ans = Read-Host '按 Enter 還原此目錄，或貼上其他遊戲路徑'
            $GameDir = if ([string]::IsNullOrWhiteSpace($ans)) { $detected } else { $ans.Trim().Trim('"') }
        }
    } elseif ($NonInteractive) {
        throw '找不到備份目錄，請以 -GameDir 參數指定遊戲路徑。'
    } else {
        $GameDir = (Read-Host '請貼上 Gabriel Knight 1 安裝目錄路徑').Trim().Trim('"')
    }
}

$GameDir = [IO.Path]::GetFullPath($GameDir).TrimEnd('\', '/')
$backupDir = Join-Path $GameDir $script:BackupFolderName
$manifestPath = Join-Path $backupDir 'backup-manifest.json'
if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
    throw "找不到原版備份清單：$manifestPath。亦可直接使用 Steam「驗證遊戲檔案的完整性」還原原版。"
}

$manifest = [IO.File]::ReadAllText($manifestPath, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
$restored = @{}
foreach ($prop in $manifest.files.PSObject.Properties) {
    $relTarget = [string]$prop.Name
    $expectedSha = ([string]$prop.Value).ToUpperInvariant()
    $bakFile = Join-Path $backupDir (Split-Path -Leaf $relTarget)
    $dstFile = Join-Path $GameDir $relTarget
    if (-not (Test-Path -LiteralPath $bakFile -PathType Leaf)) {
        throw "備份檔案遺失：$bakFile"
    }
    Write-Host "還原 $relTarget ..." -ForegroundColor Yellow
    Copy-Item -LiteralPath $bakFile -Destination $dstFile -Force
    $actualSha = (Get-FileHash -LiteralPath $dstFile -Algorithm SHA256).Hash.ToUpperInvariant()
    if ($actualSha -cne $expectedSha) {
        throw "還原後 SHA-256 驗證失敗：$relTarget（預期 $expectedSha，實際 $actualSha）"
    }
    $restored[$relTarget] = $actualSha
    Write-Host "  SHA-256 驗證一致：$($actualSha.Substring(0, 16))..." -ForegroundColor Green
}

if (-not $KeepBackupFolder) {
    Remove-Item -LiteralPath $backupDir -Recurse -Force
}

Write-Host ''
Write-Host '====================================================================' -ForegroundColor Green
Write-Host ' 還原完成！所有 3 個檔案已 100% 恢復至安裝補丁前原版狀態。' -ForegroundColor Green
Write-Host '====================================================================' -ForegroundColor Green

return [pscustomobject][ordered]@{
    status   = 'RESTORED'
    gameDir  = $GameDir
    restored = $restored
}
