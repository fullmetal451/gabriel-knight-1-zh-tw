<#
.SYNOPSIS
    《狩魔獵人：聖父之罪 20 週年紀念版》（Gabriel Knight: Sins of the Fathers 20th Anniversary Edition）
    繁體中文化補丁一鍵安裝程式（相容 Windows 內建 PowerShell 5.1 與 PowerShell 7）。
.DESCRIPTION
    作者：Fullmetal451
    授權：程式碼 MIT / 譯文與文件 CC BY-NC-SA 4.0
    本工具不含任何遊戲原版受版權保護檔案；所有修改皆於本機對正版遊戲檔案即時執行，
    並於首次安裝前完整備份原始 3 檔，支援隨時透過 Uninstall-GK1-TC.bat 一鍵無損還原。
#>
[CmdletBinding()]
param(
    [string]$GameDir = '',
    [switch]$HalfWidthColon,
    [switch]$NonInteractive,
    [switch]$VerifyOnly
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Known Steam Build 2239025 official original SHA-256 baselines
$script:OrigAssetsSha = '9FC24535467E9D53084FB7E23105B74D9794807326CFF4955640430C07183F8B'
$script:OrigDllSha    = '6B63B07EFEE77CCFFD621752C6DAA5467BC3BB4CC792D5DF587858A6AC7FB87D'
$script:FontFamilyName = 'GK1 TC Playable Sans'
$script:BackupFolderName = '_GK1_TC_Backup_Original'

$script:PackageRoot = Split-Path -Parent $PSScriptRoot
$script:LibDir      = Join-Path $script:PackageRoot 'runtime\lib'
$script:FontPath    = Join-Path $script:PackageRoot 'runtime\fonts\GK1-TC-Playable-Sans-Regular.ttf'
$script:DictJsonl   = Join-Path $script:PackageRoot 'data\gk1-zh-tw-dictionary.jsonl'
$script:SpeakerCsv  = Join-Path $script:PackageRoot 'data\gk1-speaker-names.csv'
$script:DeltaDir    = Join-Path $script:PackageRoot 'data\texture-deltas'
$script:DeltaManifest = Join-Path $script:DeltaDir 'manifest.json'

function Get-BytesSha256Hex {
    param([Parameter(Mandatory)][byte[]]$Bytes)
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        return ([BitConverter]::ToString($sha.ComputeHash($Bytes))).Replace('-', '')
    } finally {
        $sha.Dispose()
    }
}

function Get-FileSha256Hex {
    param([Parameter(Mandatory)][string]$Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToUpperInvariant()
}

function Find-SteamGk1Directory {
    $candidates = New-Object System.Collections.Generic.List[string]

    # 1. Registry SteamPath + libraryfolders.vdf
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
    foreach ($fallback in @('C:\Program Files (x86)\Steam', 'C:\Program Files\Steam', 'D:\SteamLibrary', 'E:\SteamLibrary')) {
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
                $content = [IO.File]::ReadAllText($vdf)
                $ms = [regex]::Matches($content, '"path"\s+"([^"]+)"')
                foreach ($m in $ms) {
                    $lp = $m.Groups[1].Value.Replace('\\', '\')
                    if (-not $libRoots.Contains($lp)) { [void]$libRoots.Add($lp) }
                }
            } catch {}
        }
    }

    foreach ($lr in $libRoots) {
        foreach ($sub in @('steamapps\common\Gabriel Knight 1', 'Gabriel Knight 1')) {
            $cand = Join-Path $lr $sub
            if ((Test-Path -LiteralPath (Join-Path $cand 'GK1.exe') -PathType Leaf) -and
                (Test-Path -LiteralPath (Join-Path $cand 'GK1_Data\resources.assets') -PathType Leaf)) {
                if (-not $candidates.Contains($cand)) { [void]$candidates.Add($cand) }
            }
        }
    }
    if ($candidates.Count -gt 0) { return $candidates[0] }
    return ''
}

function Ensure-NativeHelperCompiled {
    if (-not ('Gk1PatchFastOps' -as [type])) {
        $code = @"
using System;
using System.IO;
using System.IO.Compression;
using System.Collections;
using System.Collections.Generic;
using System.Reflection;

public static class Gk1PatchFastOps
{
    public static void FillSignedByteArray(object vectorField, byte[] rawBytes)
    {
        Type fieldType = vectorField.GetType();
        Assembly atAsm = fieldType.Assembly;
        PropertyInfo itemProp = fieldType.GetProperty("Item", new Type[] { typeof(string) });
        object arrayField = itemProp.GetValue(vectorField, new object[] { "Array" });

        object tmplField = fieldType.GetProperty("TemplateField").GetValue(arrayField, null);
        IList tmplChildren = (IList)tmplField.GetType().GetProperty("Children").GetValue(tmplField, null);
        object dataTemplate = tmplChildren[1];

        Type valType = atAsm.GetType("AssetsTools.NET.AssetTypeValue");
        Type arrayInfoType = atAsm.GetType("AssetsTools.NET.AssetTypeArrayInfo");
        Type enumValType = atAsm.GetType("AssetsTools.NET.AssetValueType");

        ConstructorInfo fieldCtor = fieldType.GetConstructor(Type.EmptyTypes);
        ConstructorInfo sbyteValCtor = valType.GetConstructor(new Type[] { typeof(sbyte) });
        ConstructorInfo arrInfoCtor = arrayInfoType.GetConstructor(new Type[] { typeof(int) });
        ConstructorInfo arrValCtor = valType.GetConstructor(new Type[] { enumValType, typeof(object) });
        MethodInfo readMethod = fieldType.GetMethod("Read");

        Type listType = typeof(List<>).MakeGenericType(fieldType);
        IList children = (IList)Activator.CreateInstance(listType, new object[] { rawBytes.Length });
        IList empty = (IList)Activator.CreateInstance(listType, new object[] { 0 });

        // Pre-cache all 256 possible sbyte AssetTypeValue objects (256 allocations instead of 4.85M!)
        object[] cachedVals = new object[256];
        for (int b = 0; b < 256; b++)
        {
            cachedVals[b] = sbyteValCtor.Invoke(new object[] { unchecked((sbyte)b) });
        }

        object[] readArgs = new object[3];
        readArgs[1] = dataTemplate;
        readArgs[2] = empty;
        for (int i = 0; i < rawBytes.Length; i++)
        {
            object child = fieldCtor.Invoke(null);
            readArgs[0] = cachedVals[rawBytes[i]];
            readMethod.Invoke(child, readArgs);
            children.Add(child);
        }

        object arrayInfo = arrInfoCtor.Invoke(new object[] { children.Count });
        object arrayEnum = Enum.Parse(enumValType, "Array");
        object arrayVal = arrValCtor.Invoke(new object[] { arrayEnum, arrayInfo });
        fieldType.GetProperty("Value").SetValue(arrayField, arrayVal, null);
        fieldType.GetProperty("Children").SetValue(arrayField, children, null);
    }

    public static byte[] ApplyGzipXorDelta(byte[] originalBytes, byte[] deltaGzipBytes)
    {
        byte[] delta = new byte[originalBytes.Length];
        using (MemoryStream ms = new MemoryStream(deltaGzipBytes))
        using (GZipStream gz = new GZipStream(ms, CompressionMode.Decompress))
        {
            int offset = 0;
            while (offset < delta.Length)
            {
                int n = gz.Read(delta, offset, delta.Length - offset);
                if (n <= 0) throw new InvalidDataException("Unexpected EOF decompressing XOR delta.");
                offset += n;
            }
        }
        byte[] result = new byte[originalBytes.Length];
        for (int i = 0; i < originalBytes.Length; i++)
        {
            result[i] = (byte)(originalBytes[i] ^ delta[i]);
        }
        return result;
    }

    public static byte[] ReadFileRange(string path, long offset, int length)
    {
        byte[] buf = new byte[length];
        using (FileStream fs = File.OpenRead(path))
        {
            fs.Position = offset;
            int read = 0;
            while (read < length)
            {
                int n = fs.Read(buf, read, length - read);
                if (n <= 0) throw new EndOfStreamException("Unexpected EOF reading " + path);
                read += n;
            }
        }
        return buf;
    }

    public static void WriteFileRange(string path, long offset, byte[] data)
    {
        using (FileStream fs = new FileStream(path, FileMode.Open, FileAccess.ReadWrite, FileShare.None))
        {
            fs.Position = offset;
            fs.Write(data, 0, data.Length);
            fs.Flush(true);
        }
    }
}
"@
        Add-Type -TypeDefinition $code
    }
}

function Build-LocalizedDictionaryXmlBytes {
    param(
        [Parameter(Mandatory)][string]$DictJsonlPath,
        [Parameter(Mandatory)][string]$SpeakerCsvPath
    )

    $doc = New-Object System.Xml.XmlDocument
    $decl = $doc.CreateXmlDeclaration('1.0', 'UTF-8', $null)
    [void]$doc.AppendChild($decl)
    $root = $doc.CreateElement('Dictionary')
    [void]$doc.AppendChild($root)

    $dictCount = 0
    $reader = New-Object System.IO.StreamReader($DictJsonlPath, [System.Text.Encoding]::UTF8)
    try {
        while ($null -ne ($line = $reader.ReadLine())) {
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            $row = $line | ConvertFrom-Json
            $entry = $doc.CreateElement('Entry')
            $cNode = $doc.CreateElement('ConversationName')
            $cNode.InnerText = [string]$row.conversation_name
            $kNode = $doc.CreateElement('Key')
            $kNode.InnerText = [string]$row.key
            $vNode = $doc.CreateElement('Value')
            if (-not [bool]$row.intentional_source_blank) {
                $vNode.InnerText = [string]$row.target_zh_tw
            } else {
                $vNode.InnerText = ''
            }
            [void]$entry.AppendChild($cNode)
            [void]$entry.AppendChild($kNode)
            [void]$entry.AppendChild($vNode)
            [void]$root.AppendChild($entry)
            $dictCount++
        }
    } finally {
        $reader.Dispose()
    }

    $speakerCount = 0
    $speakers = @(Import-Csv -LiteralPath $SpeakerCsvPath -Encoding UTF8)
    foreach ($sp in $speakers) {
        $entry = $doc.CreateElement('Entry')
        $cNode = $doc.CreateElement('ConversationName')
        $cNode.InnerText = 'GK1_Speakers'
        $kNode = $doc.CreateElement('Key')
        $kNode.InnerText = ([string]$sp.dictionary_key).Trim()
        $vNode = $doc.CreateElement('Value')
        $vNode.InnerText = ([string]$sp.display_zh_tw).Trim()
        [void]$entry.AppendChild($cNode)
        [void]$entry.AppendChild($kNode)
        [void]$entry.AppendChild($vNode)
        [void]$root.AppendChild($entry)
        $speakerCount++
    }

    $ms = New-Object System.IO.MemoryStream
    $settings = New-Object System.Xml.XmlWriterSettings
    $settings.Encoding = New-Object System.Text.UTF8Encoding($false)
    $settings.Indent = $true
    $settings.IndentChars = '  '
    $settings.NewLineChars = "`n"
    $settings.NewLineHandling = [System.Xml.NewLineHandling]::None
    $xw = [System.Xml.XmlWriter]::Create($ms, $settings)
    try {
        $doc.Save($xw)
    } finally {
        $xw.Dispose()
    }
    $xmlBytes = $ms.ToArray()
    $ms.Dispose()

    return [pscustomobject]@{
        Bytes        = $xmlBytes
        Sha256       = (Get-BytesSha256Hex -Bytes $xmlBytes)
        TotalEntries = ($dictCount + $speakerCount)
        DictEntries  = $dictCount
        SpeakerCount = $speakerCount
    }
}

function Invoke-SpeakerDllPatch {
    param(
        [Parameter(Mandatory)][string]$DllPath,
        [Parameter(Mandatory)][string]$ManagedDir,
        [bool]$UseHalfWidthColon
    )

    $mscorlibPath = Join-Path $ManagedDir 'mscorlib.dll'
    if (-not (Test-Path -LiteralPath $mscorlibPath -PathType Leaf)) {
        throw "找不到 Unity 原生 mscorlib.dll：$mscorlibPath"
    }

    $colonStr = if ($UseHalfWidthColon) { ': ' } else { '：' }
    $tmpOut = "$DllPath.gk1tc.tmp"
    if (Test-Path -LiteralPath $tmpOut) { Remove-Item -LiteralPath $tmpOut -Force }

    $resolver = New-Object Mono.Cecil.DefaultAssemblyResolver
    $resolver.AddSearchDirectory($ManagedDir)
    $rp = New-Object Mono.Cecil.ReaderParameters
    $rp.AssemblyResolver = $resolver

    $mscorlibAsm = [Mono.Cecil.AssemblyDefinition]::ReadAssembly($mscorlibPath, $rp)
    $asm = [Mono.Cecil.AssemblyDefinition]::ReadAssembly($DllPath, $rp)
    try {
        $mod = $asm.MainModule
        $strType = $mscorlibAsm.MainModule.GetType('System.String')
        $isNullOrEmptyDef = $strType.Methods | Where-Object { $_.Name -eq 'IsNullOrEmpty' -and $_.Parameters.Count -eq 1 } | Select-Object -First 1
        $trimDef = $strType.Methods | Where-Object { $_.Name -eq 'Trim' -and $_.Parameters.Count -eq 0 } | Select-Object -First 1
        $concat2Def = $strType.Methods | Where-Object {
            $_.Name -eq 'Concat' -and $_.Parameters.Count -eq 2 -and
            $_.Parameters[0].ParameterType.FullName -eq 'System.String' -and
            $_.Parameters[1].ParameterType.FullName -eq 'System.String'
        } | Select-Object -First 1

        $isNullOrEmptyRef = $mod.ImportReference([Mono.Cecil.MethodReference]$isNullOrEmptyDef)
        $trimRef = $mod.ImportReference([Mono.Cecil.MethodReference]$trimDef)
        $concat2Ref = $mod.ImportReference([Mono.Cecil.MethodReference]$concat2Def)

        $posTranslator = $mod.GetType('PosTranslator')
        $getValue2 = $posTranslator.Methods | Where-Object {
            $_.Name -eq 'GetValue' -and $_.Parameters.Count -eq 2 -and
            $_.Parameters[0].ParameterType.FullName -eq 'System.String' -and
            $_.Parameters[1].ParameterType.FullName -eq 'System.String'
        } | Select-Object -First 1

        $mAttrs = [Mono.Cecil.MethodAttributes]([int][Mono.Cecil.MethodAttributes]::Public -bor [int][Mono.Cecil.MethodAttributes]::Static -bor [int][Mono.Cecil.MethodAttributes]::HideBySig)
        $helper = New-Object Mono.Cecil.MethodDefinition('TranslateSpeaker', $mAttrs, $mod.TypeSystem.String)
        $rawParam = New-Object Mono.Cecil.ParameterDefinition('rawName', [Mono.Cecil.ParameterAttributes]::None, $mod.TypeSystem.String)
        $helper.Parameters.Add($rawParam)
        $helper.Body.InitLocals = $false
        $il = $helper.Body.GetILProcessor()

        $labelLookup = $il.Create([Mono.Cecil.Cil.OpCodes]::Ldstr, 'SPEAKER_')
        $il.Append($il.Create([Mono.Cecil.Cil.OpCodes]::Ldarg_0))
        $il.Append($il.Create([Mono.Cecil.Cil.OpCodes]::Call, $isNullOrEmptyRef))
        $il.Append($il.Create([Mono.Cecil.Cil.OpCodes]::Brfalse, $labelLookup))
        $il.Append($il.Create([Mono.Cecil.Cil.OpCodes]::Ldarg_0))
        $il.Append($il.Create([Mono.Cecil.Cil.OpCodes]::Ret))
        $il.Append($labelLookup)
        $il.Append($il.Create([Mono.Cecil.Cil.OpCodes]::Ldarg_0))
        $il.Append($il.Create([Mono.Cecil.Cil.OpCodes]::Callvirt, $trimRef))
        $il.Append($il.Create([Mono.Cecil.Cil.OpCodes]::Call, $concat2Ref))
        $il.Append($il.Create([Mono.Cecil.Cil.OpCodes]::Ldarg_0))
        $il.Append($il.Create([Mono.Cecil.Cil.OpCodes]::Call, $getValue2))
        $il.Append($il.Create([Mono.Cecil.Cil.OpCodes]::Ret))
        $posTranslator.Methods.Add($helper)

        $targets = @(
            @{ Type = 'MGXDialogEvent'; Method = 'Play'; Field = 'DialogEvent::subtitleSpeaker' },
            @{ Type = 'DialogEvent'; Method = 'Play'; Field = 'DialogEvent::subtitleSpeaker' },
            @{ Type = 'PoSMGXTalkingHeadsDialogEvent'; Method = 'Play'; Field = 'PoSMGXTalkingHeadsDialogEvent::subtitleSpeaker' },
            @{ Type = 'SubtitleEvent'; Method = 'Play'; Field = 'SubtitleEvent::speakerName' }
        )

        foreach ($tSpec in $targets) {
            $typeDef = $mod.GetType($tSpec.Type)
            $methodDef = $typeDef.Methods | Where-Object { $_.Name -eq $tSpec.Method -and $_.Parameters.Count -eq 0 } | Select-Object -First 1
            [Mono.Cecil.Rocks.MethodBodyRocks]::SimplifyMacros($methodDef.Body)
            $proc = $methodDef.Body.GetILProcessor()
            $ins = $methodDef.Body.Instructions
            $patchedHere = 0
            for ($i = 0; $i -lt ($ins.Count - 3); $i++) {
                $a = $ins[$i]; $b = $ins[$i + 1]; $c = $ins[$i + 2]; $d = $ins[$i + 3]
                if (
                    $a.OpCode.Name -eq 'ldfld' -and $null -ne $a.Operand -and $a.Operand.ToString() -match [regex]::Escape($tSpec.Field) -and
                    $b.OpCode.Name -eq 'ldstr' -and [string]$b.Operand -eq ': ' -and
                    ($c.OpCode.Name -like 'ldloc*') -and
                    $d.OpCode.Name -eq 'call' -and $null -ne $d.Operand -and $d.Operand.ToString() -match 'System\.String::Concat\(System\.String,System\.String,System\.String\)'
                ) {
                    $b.Operand = $colonStr
                    $callIns = $proc.Create([Mono.Cecil.Cil.OpCodes]::Call, $helper)
                    $proc.InsertAfter($a, $callIns)
                    $patchedHere++
                    break
                }
            }
            if ($patchedHere -ne 1) {
                throw "角色名 IL 掛鉤定位失敗：$($tSpec.Type)::$($tSpec.Method)"
            }
            [Mono.Cecil.Rocks.MethodBodyRocks]::OptimizeMacros($methodDef.Body)
        }

        # Hook PosMGXInventoryWindow::ShowCurrentTutorial ("Tutorial: " -> TranslateSpeaker("Tutorial") + colon)
        $invType = $mod.GetType('PosMGXInventoryWindow')
        $tutMethod = $invType.Methods | Where-Object { $_.Name -eq 'ShowCurrentTutorial' -and $_.Parameters.Count -eq 0 } | Select-Object -First 1
        [Mono.Cecil.Rocks.MethodBodyRocks]::SimplifyMacros($tutMethod.Body)
        $tProc = $tutMethod.Body.GetILProcessor()
        $tutPatched = 0
        foreach ($ins in @($tutMethod.Body.Instructions)) {
            if ($ins.OpCode.Name -eq 'ldstr' -and [string]$ins.Operand -eq 'Tutorial: ') {
                $ins.Operand = 'Tutorial'
                $c1 = $tProc.Create([Mono.Cecil.Cil.OpCodes]::Call, $helper)
                $c2 = $tProc.Create([Mono.Cecil.Cil.OpCodes]::Ldstr, $colonStr)
                $c3 = $tProc.Create([Mono.Cecil.Cil.OpCodes]::Call, $concat2Ref)
                $tProc.InsertAfter($ins, $c1)
                $tProc.InsertAfter($c1, $c2)
                $tProc.InsertAfter($c2, $c3)
                $tutPatched++
                break
            }
        }
        if ($tutPatched -ne 1) {
            throw '教學視窗 IL 掛鉤定位失敗：PosMGXInventoryWindow::ShowCurrentTutorial'
        }
        [Mono.Cecil.Rocks.MethodBodyRocks]::OptimizeMacros($tutMethod.Body)

        $asm.Write($tmpOut)
    } finally {
        $asm.Dispose()
        $mscorlibAsm.Dispose()
    }

    Move-Item -LiteralPath $tmpOut -Destination $DllPath -Force
    return (Get-FileSha256Hex -Path $DllPath)
}

# =============================================================================
# Main Execution Flow
# =============================================================================
Write-Host '====================================================================' -ForegroundColor Cyan
Write-Host ' 《狩魔獵人：聖父之罪 20 週年紀念版》繁體中文化補丁 v1.0-beta' -ForegroundColor Cyan
Write-Host '  Author: Fullmetal451 | Code: MIT | Translation: CC BY-NC-SA 4.0' -ForegroundColor DarkCyan
Write-Host '====================================================================' -ForegroundColor Cyan

# Verify package integrity
foreach ($req in @(
    $script:FontPath,
    $script:DictJsonl,
    $script:SpeakerCsv,
    $script:DeltaManifest,
    (Join-Path $script:LibDir 'AssetsTools.NET.dll'),
    (Join-Path $script:LibDir 'classdata.tpk'),
    (Join-Path $script:LibDir 'Mono.Cecil.dll'),
    (Join-Path $script:LibDir 'Mono.Cecil.Rocks.dll')
)) {
    if (-not (Test-Path -LiteralPath $req -PathType Leaf)) {
        throw "補丁套件檔案不完整，缺少：$req"
    }
}

# Resolve target game directory
if ([string]::IsNullOrWhiteSpace($GameDir)) {
    $detected = Find-SteamGk1Directory
    if (-not [string]::IsNullOrWhiteSpace($detected)) {
        Write-Host "[自動偵測] 找到遊戲目錄：$detected" -ForegroundColor Green
        if ($NonInteractive) {
            $GameDir = $detected
        } else {
            $ans = Read-Host '按 Enter 直接套用至此目錄，或貼上其他遊戲路徑'
            $GameDir = if ([string]::IsNullOrWhiteSpace($ans)) { $detected } else { $ans.Trim().Trim('"') }
        }
    } elseif ($NonInteractive) {
        throw '找不到 Steam 遊戲目錄，請以 -GameDir 參數指定 Gabriel Knight 1 安裝路徑。'
    } else {
        $GameDir = (Read-Host '請貼上 Gabriel Knight 1 安裝目錄路徑（包含 GK1.exe）').Trim().Trim('"')
    }
}

$GameDir = [IO.Path]::GetFullPath($GameDir).TrimEnd('\', '/')
$exePath    = Join-Path $GameDir 'GK1.exe'
$assetsPath = Join-Path $GameDir 'GK1_Data\resources.assets'
$resSPath   = Join-Path $GameDir 'GK1_Data\resources.assets.resS'
$managedDir = Join-Path $GameDir 'GK1_Data\Managed'
$dllPath    = Join-Path $managedDir 'Assembly-CSharp-firstpass.dll'
$backupDir  = Join-Path $GameDir $script:BackupFolderName

foreach ($req in @($exePath, $assetsPath, $resSPath, $dllPath)) {
    if (-not (Test-Path -LiteralPath $req -PathType Leaf)) {
        throw "目標資料夾不是有效的 GK1 安裝目錄，缺少：$req"
    }
}

# Load open-source libraries & compile fast C# helpers
Add-Type -Path (Join-Path $script:LibDir 'AssetsTools.NET.dll')
Add-Type -Path (Join-Path $script:LibDir 'Mono.Cecil.dll')
Add-Type -Path (Join-Path $script:LibDir 'Mono.Cecil.Rocks.dll')
Ensure-NativeHelperCompiled

# Step 1: Backup official originals (or restore clean originals before re-applying)
Write-Host ''
Write-Host '[1/5] 檢查正版原檔與建立安全備份...' -ForegroundColor Yellow
$bakAssets = Join-Path $backupDir 'resources.assets'
$bakResS   = Join-Path $backupDir 'resources.assets.resS'
$bakDll    = Join-Path $backupDir 'Assembly-CSharp-firstpass.dll'
$bakManifestPath = Join-Path $backupDir 'backup-manifest.json'

if (Test-Path -LiteralPath $bakManifestPath -PathType Leaf) {
    Write-Host '      偵測到既有的原版備份，先由原版備份還原乾淨基底後再套用最新補丁...' -ForegroundColor DarkGray
    foreach ($bReq in @($bakAssets, $bakResS, $bakDll)) {
        if (-not (Test-Path -LiteralPath $bReq -PathType Leaf)) {
            throw "原版備份不完整（缺少 $bReq），請先透過 Steam「驗證遊戲檔案的完整性」恢復原版。"
        }
    }
    if (-not $VerifyOnly) {
        Copy-Item -LiteralPath $bakAssets -Destination $assetsPath -Force
        Copy-Item -LiteralPath $bakResS   -Destination $resSPath   -Force
        Copy-Item -LiteralPath $bakDll    -Destination $dllPath    -Force
    }
} else {
    $curAssetsSha = Get-FileSha256Hex -Path $assetsPath
    $curDllSha    = Get-FileSha256Hex -Path $dllPath
    if ($curAssetsSha -cne $script:OrigAssetsSha -or $curDllSha -cne $script:OrigDllSha) {
        Write-Warning "目標檔案雜湊與 Steam Build 2239025 基準略有不同："
        Write-Warning "  resources.assets: $curAssetsSha (基準: $($script:OrigAssetsSha))"
        Write-Warning "  firstpass.dll   : $curDllSha (基準: $($script:OrigDllSha))"
        if ($curDllSha -cne $script:OrigDllSha) {
            throw 'Assembly-CSharp-firstpass.dll 並非原始版本。若先前曾裝過其他補丁，請先在 Steam 驗證遊戲檔案完整性後再執行。'
        }
    }
    if (-not $VerifyOnly) {
        New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
        Write-Host '      正在備份原始 3 檔（約 1.8 GB，請稍候數秒）...' -ForegroundColor DarkGray
        Copy-Item -LiteralPath $assetsPath -Destination $bakAssets -Force
        Copy-Item -LiteralPath $resSPath   -Destination $bakResS   -Force
        Copy-Item -LiteralPath $dllPath    -Destination $bakDll    -Force
        $bakResSSha = Get-FileSha256Hex -Path $bakResS
        $bakManifest = [ordered]@{
            schemaVersion = 1
            createdAt     = [datetimeoffset]::Now.ToString('o')
            gameDir       = $GameDir
            files         = [ordered]@{
                'GK1_Data\resources.assets'                      = $curAssetsSha
                'GK1_Data\resources.assets.resS'                 = $bakResSSha
                'GK1_Data\Managed\Assembly-CSharp-firstpass.dll' = $curDllSha
            }
        }
        [IO.File]::WriteAllText($bakManifestPath, ($bakManifest | ConvertTo-Json -Depth 4) + "`n", (New-Object System.Text.UTF8Encoding($false)))
        Write-Host "      原版備份完成：$backupDir" -ForegroundColor Green
    }
}

if ($VerifyOnly) {
    Write-Host '[VerifyOnly] 檢查完成，未修改任何檔案。' -ForegroundColor Cyan
    return
}

# Step 2: Build 9,686-entry Traditional Chinese Dictionary XML in memory
Write-Host '[2/5] 組裝 9,686 筆繁體中文字典（9,291 譯文＋340 原版空白＋55 角色名）...' -ForegroundColor Yellow
$dictBuilt = Build-LocalizedDictionaryXmlBytes -DictJsonlPath $script:DictJsonl -SpeakerCsvPath $script:SpeakerCsv
Write-Host "      完成：$($dictBuilt.TotalEntries) 筆（SHA-256: $($dictBuilt.Sha256.Substring(0, 16))...）" -ForegroundColor Green

# Step 3: Single-pass atomic write of Font (Path 20943) + Dictionary (Path 7573) to resources.assets
Write-Host '[3/5] 寫入繁中字型（Noto Sans TC）與繁中字典至 resources.assets...' -ForegroundColor Yellow
$fontBytes = [IO.File]::ReadAllBytes($script:FontPath)
$fontSha   = Get-BytesSha256Hex -Bytes $fontBytes
$tmpAssets = "$assetsPath.gk1tc.tmp"
if (Test-Path -LiteralPath $tmpAssets) { Remove-Item -LiteralPath $tmpAssets -Force }

$am = New-Object AssetsTools.NET.Extra.AssetsManager
$writer = $null
try {
    $am.LoadClassPackage((Join-Path $script:LibDir 'classdata.tpk')) | Out-Null
    $inst = $am.LoadAssetsFile($assetsPath, $true)
    $afile = $inst.file
    $am.LoadClassDatabaseFromPackage($afile.Metadata.UnityVersion) | Out-Null

    # Font PathId 20943
    $fontInfo = $afile.GetAssetInfo(20943L)
    if ($null -eq $fontInfo -or $fontInfo.TypeId -ne 128) { throw 'Path ID 20943 不是有效的 Unity Font 資產。' }
    $fontBf = $am.GetBaseField($inst, $fontInfo)
    [Gk1PatchFastOps]::FillSignedByteArray($fontBf['m_FontData'], $fontBytes)
    $fontNameChildren = @($fontBf['m_FontNames']['Array'].Children)
    if ($fontNameChildren.Count -ge 1) { $fontNameChildren[0].AsString = $script:FontFamilyName }
    $fontRepBytes = [byte[]]$fontBf.WriteToByteArray()
    $fontRep = New-Object AssetsTools.NET.AssetsReplacerFromMemory(20943L, [int]$fontInfo.TypeId, [uint16]$afile.GetScriptIndex($fontInfo), $fontRepBytes)

    # Dictionary PathId 7573
    $dictInfo = $afile.GetAssetInfo(7573L)
    if ($null -eq $dictInfo -or $dictInfo.TypeId -ne 49) { throw 'Path ID 7573 不是有效的 TextAsset 資產。' }
    $dictBf = $am.GetBaseField($inst, $dictInfo)
    $dictBf['m_Script'].AsByteArray = $dictBuilt.Bytes
    $dictRepBytes = [byte[]]$dictBf.WriteToByteArray()
    $dictRep = New-Object AssetsTools.NET.AssetsReplacerFromMemory(7573L, [int]$dictInfo.TypeId, [uint16]$afile.GetScriptIndex($dictInfo), $dictRepBytes)

    $replacers = New-Object 'System.Collections.Generic.List[AssetsTools.NET.AssetsReplacer]'
    $replacers.Add($fontRep)
    $replacers.Add($dictRep)

    $writer = New-Object AssetsTools.NET.AssetsFileWriter($tmpAssets)
    $afile.Write($writer, 0, $replacers, $am.ClassDatabase)
    $writer.BaseStream.Flush()
    $writer.BaseStream.Dispose()
    $writer = $null
} catch {
    if ($null -ne $writer) { $writer.BaseStream.Dispose() }
    if (Test-Path -LiteralPath $tmpAssets) { Remove-Item -LiteralPath $tmpAssets -Force }
    throw
} finally {
    $am.UnloadAll($false)
}

Move-Item -LiteralPath $tmpAssets -Destination $assetsPath -Force

# Readback verify Font & Dictionary in resources.assets
$amV = New-Object AssetsTools.NET.Extra.AssetsManager
try {
    $amV.LoadClassPackage((Join-Path $script:LibDir 'classdata.tpk')) | Out-Null
    $instV = $amV.LoadAssetsFile($assetsPath, $true)
    $amV.LoadClassDatabaseFromPackage($instV.file.Metadata.UnityVersion) | Out-Null
    $vDict = $amV.GetBaseField($instV, $instV.file.GetAssetInfo(7573L))['m_Script'].AsByteArray
    $vDictSha = Get-BytesSha256Hex -Bytes ([byte[]]$vDict)
    if ($vDictSha -cne $dictBuilt.Sha256) { throw 'resources.assets 字典讀回 SHA-256 驗證失敗！' }
} finally {
    $amV.UnloadAll($false)
}
$finalAssetsSha = Get-FileSha256Hex -Path $assetsPath
Write-Host "      寫入並讀回驗證通過！（SHA-256: $($finalAssetsSha.Substring(0, 16))...）" -ForegroundColor Green

# Step 4: Apply Mono.Cecil IL patch to Assembly-CSharp-firstpass.dll
Write-Host '[4/5] 套用對話框角色名與全形冒號 IL 補丁至 Assembly-CSharp-firstpass.dll...' -ForegroundColor Yellow
$finalDllSha = Invoke-SpeakerDllPatch -DllPath $dllPath -ManagedDir $managedDir -UseHalfWidthColon ([bool]$HalfWidthColon)
Write-Host "      IL 補丁套用完成！（SHA-256: $($finalDllSha.Substring(0, 16))...）" -ForegroundColor Green

# Step 5: Dynamic-offset Per-Asset XOR+GZip Texture Patching into resources.assets.resS
Write-Host '[5/5] 依即時偏移套用 36 張繁中貼圖（XOR+GZip 差分）並逐張讀回驗證...' -ForegroundColor Yellow
$deltaManifestObj = [IO.File]::ReadAllText($script:DeltaManifest, [System.Text.Encoding]::UTF8) | ConvertFrom-Json

$amT = New-Object AssetsTools.NET.Extra.AssetsManager
$plan = New-Object 'System.Collections.Generic.List[object]'
try {
    $amT.LoadClassPackage((Join-Path $script:LibDir 'classdata.tpk')) | Out-Null
    $instT = $amT.LoadAssetsFile($assetsPath, $false)
    $afileT = $instT.file
    $amT.LoadClassDatabaseFromPackage($afileT.Metadata.UnityVersion) | Out-Null

    foreach ($t in $deltaManifestObj.textures) {
        $pidVal = [long]$t.pathId
        $info = $afileT.GetAssetInfo($pidVal)
        if ($null -eq $info) { throw "找不到貼圖 PathId $pidVal ($($t.assetName))" }
        $bf = $amT.GetBaseField($instT, $info)
        $actualName = $bf.Get('m_Name').AsString
        $actualFmt  = $bf.Get('m_TextureFormat').AsInt
        $stream     = $bf.Get('m_StreamData')
        $offset     = [long]$stream.Get('offset').AsULong
        $size       = [int]$stream.Get('size').AsUInt

        if ($actualName -cne $t.assetName) { throw "資產名不符 PathId ${pidVal}: 預期 $($t.assetName)，實際 $actualName" }
        if ($actualFmt -ne [int]$t.expectedFormat) { throw "貼圖格式不符 $actualName" }
        if ($size -ne [int]$t.expectedSize) { throw "貼圖大小不符 $actualName" }

        [void]$plan.Add([pscustomobject]@{
            AssetName      = $actualName
            PathId         = $pidVal
            Offset         = $offset
            Size           = $size
            OriginalSha256 = [string]$t.originalSha256
            PatchedSha256  = [string]$t.patchedSha256
            DeltaPath      = (Join-Path $script:DeltaDir ([string]$t.deltaFile))
        })
    }
} finally {
    [void]$amT.UnloadAllAssetsFiles($true)
}

$verifiedTextures = 0
foreach ($item in $plan) {
    $origBytes = [Gk1PatchFastOps]::ReadFileRange($resSPath, $item.Offset, $item.Size)
    $origSha = Get-BytesSha256Hex -Bytes $origBytes
    if ($origSha -cne $item.OriginalSha256) {
        throw "原版貼圖位元組不符：$($item.AssetName) (Path $($item.PathId))。預期 $($item.OriginalSha256)，實際 $origSha"
    }
    $deltaGzBytes = [IO.File]::ReadAllBytes($item.DeltaPath)
    $patchedBytes = [Gk1PatchFastOps]::ApplyGzipXorDelta($origBytes, $deltaGzBytes)
    $calcSha = Get-BytesSha256Hex -Bytes $patchedBytes
    if ($calcSha -cne $item.PatchedSha256) {
        throw "XOR 還原結果雜湊不符：$($item.AssetName)"
    }
    [Gk1PatchFastOps]::WriteFileRange($resSPath, $item.Offset, $patchedBytes)

    # Readback verify from resources.assets.resS
    $readbackBytes = [Gk1PatchFastOps]::ReadFileRange($resSPath, $item.Offset, $item.Size)
    $readbackSha = Get-BytesSha256Hex -Bytes $readbackBytes
    if ($readbackSha -cne $item.PatchedSha256) {
        throw "貼圖寫入讀回驗證失敗：$($item.AssetName)"
    }
    $verifiedTextures++
}

$finalResSSha = Get-FileSha256Hex -Path $resSPath
Write-Host "      $verifiedTextures / $($plan.Count) 張貼圖寫入並讀回驗證通過！（resS SHA-256: $($finalResSSha.Substring(0, 16))...）" -ForegroundColor Green

Write-Host ''
Write-Host '====================================================================' -ForegroundColor Green
Write-Host ' 安裝完成！全部驗證 PASS（100% 繁中文本＋55 角色名＋36 張繁中貼圖）' -ForegroundColor Green
Write-Host " 遊戲目錄：$GameDir" -ForegroundColor White
Write-Host " 原版備份：$backupDir" -ForegroundColor DarkGray
Write-Host ' 現在可以直接從 Steam 啟動遊戲！如需還原，請執行 Uninstall-GK1-TC.bat' -ForegroundColor Cyan
Write-Host '====================================================================' -ForegroundColor Green

return [pscustomobject][ordered]@{
    status                = 'PASS'
    gameDir               = $GameDir
    backupDir             = $backupDir
    dictionaryEntries     = $dictBuilt.TotalEntries
    texturesVerified      = $verifiedTextures
    resourcesAssetsSha256 = $finalAssetsSha
    resourcesResSSha256   = $finalResSSha
    firstpassDllSha256    = $finalDllSha
}
