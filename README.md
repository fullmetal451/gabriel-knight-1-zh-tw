# 《狩魔獵人：聖父之罪 20 週年紀念版》繁體中文化補丁

> **Gabriel Knight: Sins of the Fathers 20th Anniversary Edition — Traditional Chinese (zh-TW) Localization Patch**  
> **製作團隊**：Fullmetal451（統籌／職業翻譯審定）× GPT (Codex) × Gemini (Antigravity) 協力製作  
> **版本**：`v1.0-beta` ｜ **適用平台**：Steam（Unity 5.4.3f1 / Build `2239025`）

本專案為經典解謎冒險遊戲《狩魔獵人：聖父之罪 20 週年紀念版》之**繁體中文（台灣用語）完整中文化補丁與開源工具鏈**。  
專案遵循**零原版遊戲檔案重散佈**原則：本倉庫與發布檔不含任何官方原版資產、原版劇本或原版底圖；所有修改均在玩家本機針對已購買之正版 Steam 檔案即時動態生成，並提供完整原版備份與一鍵無損還原。

---

## 中文化進度總覽

| 模組 | 狀態 | 數量／規格 |
| :--- | :---: | :--- |
| **全遊戲文本字典** | **100.0% 完工** | `9,291 / 9,291` 句全數翻譯審定（另含 `340` 筆原版刻意空白，`0` 漏翻、`0` 英文回退） |
| **對話框角色名＋全形冒號** | **100.0% 完工** | 全遊戲 `53` 實測顯示角色名＋`2` 備用鍵（共 `55` 筆 `SPEAKER_*`）、全形冒號 `：`、旁白顯示 `旁白：` |
| **繁體中文字型** | **100.0% 完工** | 單槽替換 `SubtitleFont`（Path `20943`），內嵌開源 Noto Sans TC（Big5 13,424 字集，實測 `0` 缺字） |
| **高影響力與沉浸閱讀貼圖** | **36 張完工** | 涵蓋全數 P0 解謎關鍵圖（電話簿、鼓語、巫毒密碼）＋地圖／介面＋全部 10 日開場詩＋全部 8 期《紐奧良時報》頭版＋關鍵書信／剪報／警局檔案／藥局立牌／哈特里奇鉛筆筆記 |
| **Steam 一鍵安裝與還原** | **已完成實測** | 免裝 Python、免裝 PowerShell 7、無第三方 `.exe`；Windows 10/11 雙擊即裝，支援 Steam 成就與雲端存檔 |

---

## 實機遊戲截圖（1920×1080）

### 主選單與 Day 1 開場引言詩
![繁體中文主選單](docs/images/01_main_menu.jpg)
![Day 1 開場引言詩實機渲染](docs/images/02_day1_quote.jpg)

### 對話框角色名（全形冒號）與旁白系統
![聖喬治書店對話：葛蕾絲](docs/images/03_dialogue_grace.jpg)
![聖喬治書店對話：蓋布瑞爾](docs/images/04_dialogue_gabriel.jpg)
![旁白敘述實機畫面](docs/images/05_dialogue_narrator.jpg)

### 《紐奧良時報》繁中頭版貼圖、互動熱點與介面導覽
![紐奧良時報頭版特寫與旁白同步](docs/images/06_newspaper_frontpage.jpg)
![全場景互動熱點中文化](docs/images/07_hotspots_overlay.jpg)
![介面操作教學完整中文化](docs/images/08_tutorial_ui.jpg)

---

## 玩家安裝教學（30 秒完成，免安裝任何開發環境）

1. **請務必先於 Steam 購買並安裝正版遊戲**：[Gabriel Knight: Sins of the Fathers 20th Anniversary Edition（Steam 商店頁）](https://store.steampowered.com/app/262000/Gabriel_Knight_Sins_of_the_Fathers_20th_Anniversary_Edition/)。
2. 前往本倉庫 **Releases** 頁面下載最新版 `GK1-TC-v1.0-beta.zip` 並解壓縮至任意資料夾。
3. **雙擊執行 [`Install-GK1-TC.bat`](Install-GK1-TC.bat)**：
   - 自動偵測本機 Steam 遊戲安裝路徑（亦可手動貼上路徑）。
   - 首次安裝會自動將原始 3 檔完整備份至 `<遊戲目錄>\_GK1_TC_Backup_Original\`。
   - 本機即時寫入繁中字典、開源繁中字型、`Mono.Cecil` 角色名 IL 補丁，並以動態偏移 XOR 差分還原 36 張繁中貼圖。
   - 全程執行 SHA-256 讀回驗證，顯示 `安裝完成！全部驗證 PASS` 後即可直接從 Steam 啟動遊玩。

### 一鍵還原官方原版
- **雙擊執行 [`Uninstall-GK1-TC.bat`](Uninstall-GK1-TC.bat)**，系統將自動從 `_GK1_TC_Backup_Original\` 還原原始 3 檔並核驗 SHA-256。
- 或隨時於 Steam 收藏庫對遊戲右鍵 →「內容」→「已安裝檔案」→「驗證遊戲檔案的完整性」恢復原版。

> **目前版本提醒（`v1.0-beta`）**：所有資產寫入、36 張貼圖讀回雜湊、字型覆蓋率與 26 項 DLL IL 驗證皆已全綠通過；尚未在真實 Steam 實機全程通關 Day 1–10。如遊玩過程發現錯別字、語意、斷行或 UI 顯示異常，歡迎直接填寫 **[問題回報表單（Google Forms，免登入即可填寫）](https://docs.google.com/forms/d/e/1FAIpQLSd-Wf3AbxseUbhlsveul4P9tvsgDUaO-b6jRmKfOkURzewnsA/viewform)** 或透過 [GitHub Issues](https://github.com/fullmetal451/gabriel-knight-1-zh-tw/issues) 回報！

---

## 本專案技術亮點

- **動態偏移原位修補（Dynamic-Offset Patching）**：絕不寫死歷史偏移量；每次安裝皆透過開源 `AssetsTools.NET` 從玩家本機 `resources.assets` 即時解析資產結構與 `m_StreamData.offset`。
- **零外部組件依賴的 `Mono.Cecil` IL 注入**：在玩家本機即時於 `PosTranslator` 注入 `TranslateSpeaker(string)` 並掛鉤 5 個對話／教學點，嚴格匯入 Unity 5.4 原生 `mscorlib.dll`（避免 `.NET` 新版 `System.Private.CoreLib` 污染），並保留原生 `Narrator` 語音開關判斷零更動。
- **合規 Per-Asset XOR + GZip 貼圖差分引擎**：36 張繁中貼圖僅以 `original XOR localized` 壓縮差分形式散佈（30.0 MB 壓縮至 5.10 MB），不含任何可單獨還原的原版遊戲美術底圖，且無需捆綁第三方二進位 `.exe`。
- **兩階段 AI 協作＋職業翻譯紅黃燈審校流程**：以英語原文為唯一權威來源、參考驗證版日文結構，採 Pass 1 翻譯 → Pass 2 獨立審校 → 紅／黃燈人工定稿，並以 195 筆術語庫與 16 位角色語氣表確保全劇本統一性。

詳細技術原理與製作過程，請參閱：
- **[系統架構與合規設計 (`docs/ARCHITECTURE.md`)](docs/ARCHITECTURE.md)**
- **[深度技術拆解與製作過程 (`docs/TECHNICAL_DEEP_DIVE.md`)](docs/TECHNICAL_DEEP_DIVE.md)**
- **[開發者建置與測試指南 (`docs/BUILD_AND_TEST.md`)](docs/BUILD_AND_TEST.md)**

---

## 倉庫結構

```text
gabriel-knight-1-zh-tw/
├── Install-GK1-TC.bat             # 玩家一鍵安裝入口（雙擊即用）
├── Uninstall-GK1-TC.bat           # 玩家一鍵還原入口
├── installer/
│   ├── Install-Gk1Patch.ps1       # 完整本機即時修補引擎（相容 PS 5.1 / PS 7）
│   └── Uninstall-Gk1Patch.ps1     # 備份核驗與一鍵還原腳本
├── data/
│   ├── gk1-zh-tw-dictionary.jsonl # 9,631 列純繁中譯文（已剝離英／日原文）
│   ├── gk1-speaker-names.csv      # 55 筆對話框角色名對照表
│   ├── gk1-glossary.csv           # 195 筆專有名詞術語表
│   └── texture-deltas/            # 36 張繁中貼圖之 XOR+GZip 差分檔與 manifest.json
├── runtime/
│   ├── fonts/                     # 開源 Noto Sans TC Big5 子集字型＋OFL-1.1.txt
│   └── lib/                       # AssetsTools.NET / Mono.Cecil / classdata.tpk
├── docs/                          # 架構圖、技術深度解析與開發者建置文件
├── LICENSE                        # MIT License（程式碼與工具）
├── LICENSE-TRANSLATION            # CC BY-NC-SA 4.0（譯文與文件）
└── THIRD_PARTY_LICENSES.md        # 第三方開源軟體與字型授權清單
```

---

## 製作與協力致謝

本專案由 **Fullmetal451** 發起並擔任譯文總審定與專案統籌，結合 **GPT (Codex)** 與 **Gemini (Antigravity)** 兩套 AI 代理接力協力完成：
- **Fullmetal451**：專案方向拍板、術語與角色語氣定調、全案紅／黃燈高難度雙關語與文化典故翻譯審定、實機驗證與截圖。
- **GPT (Codex)**：前期逆向盤點、Unity 5.4 資產管線與單槽字型方案奠基、母表架構與自動化驗證腳本建置。
- **Gemini (Antigravity)**：後段多輪全劇本兩階段翻譯與獨立審校、`Mono.Cecil` 角色名與全形冒號 IL 注入、36 張繁中貼圖製作與 XOR+GZip 差分安裝器整合。
- **特別致謝**：全程承受無數輪翻譯、審校、修圖與除錯，被海量 Token 燒乾卻依然義無反顧撐到完工的 **Fullmetal451 的錢包**。

---

## 授權與版權聲明

- **本專案程式碼與工具鏈**：採 [MIT License](LICENSE) 釋出（Copyright © 2026 Fullmetal451）。
- **本專案繁體中文譯文、術語表與技術文件**：採 [CC BY-NC-SA 4.0](LICENSE-TRANSLATION) 釋出，限非商業用途共享，衍生改作須標示署名並以相同方式分享。
- **第三方開源元件**：詳見 [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md)。
- **版權聲明**：*Gabriel Knight: Sins of the Fathers 20th Anniversary Edition* 及其所有原版美術、音樂、引擎程式碼與原劇本之著作權歸其原權利人（Pinkerton Road / Phoenix Online Studios / Activision）所有。本專案為非官方免費社群中文化補丁，不提供亦不散佈任何官方原版遊戲檔案，使用本補丁前請務必前往 [Steam 商店頁面](https://store.steampowered.com/app/262000/Gabriel_Knight_Sins_of_the_Fathers_20th_Anniversary_Edition/) 支持購買正版遊戲。
