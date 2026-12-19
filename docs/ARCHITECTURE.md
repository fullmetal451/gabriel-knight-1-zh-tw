# 系統架構與合規設計（Architecture）

本文件說明《狩魔獵人：聖父之罪 20 週年紀念版》繁體中文化補丁的整體架構、檔案修補邊界、合規策略與可逆安全護欄。

---

## 1. 總體架構圖

```mermaid
flowchart TD
    subgraph UserPC["玩家本機（已安裝正版 Steam GK1）"]
        OrigAssets["GK1_Data/resources.assets\n(795 MB)"]
        OrigResS["GK1_Data/resources.assets.resS\n(998 MB)"]
        OrigDll["GK1_Data/Managed/Assembly-CSharp-firstpass.dll\n(1.24 MB)"]
        Mscorlib["GK1_Data/Managed/mscorlib.dll\n(Unity 5.4 原生)"]
    end

    subgraph PatchPkg["本開源補丁套件（~10 MB，零官方原檔）"]
        DictData["data/gk1-zh-tw-dictionary.jsonl\n(9,631 列純繁中，無英日原文)"]
        SpkCsv["data/gk1-speaker-names.csv\n(55 筆 SPEAKER_*)"]
        FontTtf["runtime/fonts/GK1-TC-Playable-Sans-Regular.ttf\n(Noto Sans TC / OFL 1.1)"]
        DeltaGz["data/texture-deltas/*.xor.gz\n(36 張 XOR+GZip 差分，5.10 MB)"]
        Libs["runtime/lib/\nAssetsTools.NET + Mono.Cecil"]
    end

    subgraph Installer["installer/Install-Gk1Patch.ps1（PS 5.1 / 7 雙相容）"]
        Step1["[1] 驗證官方基準 SHA-256\n建立 _GK1_TC_Backup_Original 備份"]
        Step2["[2] 記憶體組裝 9,686 筆 UTF-8 XML\n(9,631 主表 + 55 角色名)"]
        Step3["[3] 單次原子寫入 resources.assets\nPath 20943 字型 + Path 7573 字典"]
        Step4["[4] Mono.Cecil 即時 IL 注入\n新增 TranslateSpeaker + 5 處掛鉤"]
        Step5["[5] 即時查 m_StreamData 偏移\n原位 XOR 解碼寫入 36 張貼圖"]
        Verify["[Verify] 全項讀回 SHA-256 驗證 PASS"]
    end

    OrigAssets --> Step1
    OrigResS --> Step1
    OrigDll --> Step1
    Step1 --> Step2
    DictData --> Step2
    SpkCsv --> Step2
    Step2 --> Step3
    FontTtf --> Step3
    Libs --> Step3
    Step3 --> Step4
    Mscorlib --> Step4
    Libs --> Step4
    Step4 --> Step5
    DeltaGz --> Step5
    Step5 --> Verify
```

---

## 2. 受修改檔案矩陣與 Steam 相容性

本補丁嚴格限縮修改範圍至 Unity 資料與文字顯示層，**完全不碰觸執行檔與 Steam API**：

| 遊戲檔案 | 是否修改 | 修改內容 | Steam 成就／存檔影響 |
| :--- | :---: | :--- | :---: |
| `GK1.exe` | **否** | 零改動 | 完全保留 |
| `steam_api.dll` / 引擎執行期 | **否** | 零改動 | 完全保留 |
| `GK1_Data/resources.assets` | **是** | 僅替換 Path `20943`（`SubtitleFont`）與 Path `7573`（`Dictionary`），其餘 2 萬餘資產逐位元保留 | 無影響 |
| `GK1_Data/resources.assets.resS` | **是** | 依 `resources.assets` 即時查得之 `m_StreamData.offset`，原位覆寫 36 張 Texture2D 串流區段 | 無影響 |
| `GK1_Data/Managed/Assembly-CSharp-firstpass.dll` | **是** | 透過 `Mono.Cecil` 新增 1 個靜態輔助方法與 5 處對話／教學字串掛鉤，零新增外部 Assembly 依賴 | 無影響 |

---

## 3. 零侵權／開源合規設計原則

為確保本專案能長期合法公開於 GitHub 並供社群審閱與二次開發，設計上採四道隔離防線：

1. **零官方二進位重散佈**：倉庫與 Release 皆不包含 `resources.assets`、`.resS` 或 `Assembly-CSharp-firstpass.dll`。
2. **純繁中字典剝離原文**：`data/gk1-zh-tw-dictionary.jsonl` 在匯出階段透過程式強制驗證刪除 `source_en`（官方英文劇本）與 `reference_ja`（日文參考），僅保留技術鍵名（`conversation_name`, `key`, `occurrence`）與作者自創之繁體中文譯文。
3. **Per-Asset XOR + GZip 差分貼圖**：每張貼圖僅散佈 `gzip(original_bytes XOR localized_bytes)`。缺乏正版 Steam `.resS` 檔案時無法還原任何原版美術底圖；安裝時於玩家本機與正版檔案進行 XOR 運算即時重組，並校驗原版與成品雙重 SHA-256。
4. **全開源執行期與字型**：僅捆綁 MIT 授權之 `AssetsTools.NET`、`Mono.Cecil` 與 SIL OFL 1.1 授權之 Noto Sans TC 子集字型，絕不散佈任何商業系統字型檔。

---

## 4. 安裝與還原狀態機（可重複升級、零殘留）

```mermaid
stateDiagram-v2
    [*] --> OfficialOriginal: Steam 正版安裝
    OfficialOriginal --> Patched: 執行 Install-GK1-TC.bat\n(先建立 _GK1_TC_Backup_Original 備份)
    Patched --> Patched: 重跑 Install-GK1-TC.bat 升級版本\n(自動由原版備份復原乾淨基底後重套)
    Patched --> OfficialOriginal: 執行 Uninstall-GK1-TC.bat\n(逐檔還原並驗證 SHA-256)
    Patched --> OfficialOriginal: Steam「驗證遊戲檔案完整性」
```

- **冪等性保證**：即使玩家日後升級到 v1.1 或誤中斷安裝，只要 `_GK1_TC_Backup_Original/backup-manifest.json` 存在，安裝器都會先自原版備份回復乾淨基底再重新套用補丁，確保永遠不會對已打補丁的檔案「二次套用」而損毀。
- **原子寫入保護**：`resources.assets` 與 `Assembly-CSharp-firstpass.dll` 皆先寫入 `.gk1tc.tmp` 暫存檔，完成 flush 並關閉串流後才原子替換目標檔，並立即讀回驗證 SHA-256。
