# 開發者建置與測試指南（Build & Test）

本文件說明如何在本機自行修改譯文、驗證安裝／還原流程，或二次打包 GitHub Release。

---

## 1. 環境需求

- **玩家安裝／還原（僅需其一）**：Windows 10 / 11 內建之 **Windows PowerShell 5.1**（完全免安裝額外軟體）或 PowerShell 7+。
- **開發者自訂譯文／打包**：PowerShell 5.1+（推薦 PowerShell 7）；若需重新編譯貼圖，另需 Python 3.10+ 與 `Pillow`、`numpy`。

---

## 2. 修改譯文或角色名並套用

所有文字資料皆為純 UTF-8（無 BOM）明文格式，可直接編輯：

1. **修改對白／介面文字**：編輯 [`data/gk1-zh-tw-dictionary.jsonl`](../data/gk1-zh-tw-dictionary.jsonl) 對應列的 `target_zh_tw`（請保持合法單行 JSON，且切勿改動 `conversation_name`、`key`、`occurrence` 與 `intentional_source_blank`）。
2. **修改角色名**：編輯 [`data/gk1-speaker-names.csv`](../data/gk1-speaker-names.csv) 的 `display_zh_tw` 欄位。
3. **套用更新**：直接重新執行 `Install-GK1-TC.bat`（或以參數指定測試副本路徑）：
   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\installer\Install-Gk1Patch.ps1 -GameDir "D:\Games\GK1-TestCopy" -NonInteractive
   ```
   > 若希望改回半形冒號 `: ` 而非全形 `：`，可加上 `-HalfWidthColon` 參數。

---

## 3. 安全實測流程（建議於隔離副本測試）

建議複製一份乾淨的 Steam `Gabriel Knight 1` 目錄作為測試副本，完整驗證安裝與還原閉環：

```powershell
# 1. 安裝補丁至測試副本（會自動建立 _GK1_TC_Backup_Original 備份並驗證 36 張貼圖與字典）
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\installer\Install-Gk1Patch.ps1 -GameDir "C:\Temp\GK1-Test" -NonInteractive

# 2. 再次執行安裝，驗證冪等性（應自動由原版備份回復後重套並 PASS）
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\installer\Install-Gk1Patch.ps1 -GameDir "C:\Temp\GK1-Test" -NonInteractive

# 3. 執行一鍵還原，驗證 3 檔 SHA-256 100% 回到官方原版
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\installer\Uninstall-Gk1Patch.ps1 -GameDir "C:\Temp\GK1-Test" -NonInteractive
```

---

## 4. 打包 GitHub Release 壓縮檔

將本倉庫（排除 `.git/`）直接壓縮為 `GK1-TC-v1.0-beta.zip` 即可上傳至 GitHub Releases：

```powershell
Compress-Archive -Path .\Install-GK1-TC.bat, .\Uninstall-GK1-TC.bat, .\README.md, .\LICENSE, .\LICENSE-TRANSLATION, .\THIRD_PARTY_LICENSES.md, .\installer, .\data, .\runtime, .\docs -DestinationPath ..\GK1-TC-v1.0-beta.zip -Force
```

確認壓縮檔內 **絕不包含** 任何 `.assets`、`.resS`、官方 `.dll` 或個人本機路徑後，即可公開發布。
