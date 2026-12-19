# 深度技術拆解與製作過程（Technical Deep Dive）

本文件完整記錄《狩魔獵人：聖父之罪 20 週年紀念版》（Unity 5.4.3f1 / x86 / Mono）繁體中文化過程中遇到的所有關鍵技術難題、逆向分析證據、演算法選擇與踩坑紀錄。

---

## 第一章：Unity 5.4.3f1 資產結構與動態偏移原位修補

### 1.1 資產分佈調查
經由 `AssetsTools.NET` 盤點 Steam Build `2239025` 的 `GK1_Data/resources.assets`（795,730,916 bytes）：
- **英文字典主槽**：Path ID `7573`（`TypeId = 49 / TextAsset`，資產名 `Dictionary`），原版含 `9,608` 筆 `<Entry>`，XML 結構單純，僅包含 `<ConversationName>`、`<Key>`、`<Value>` 三個子節點，無任何額外屬性。
- **日文版對齊差異**：實測日文補丁參考字典包含 `9,613` 筆條目，經複合鍵 `(conversation_name, key, occurrence)` 對齊後，發現英文獨有 `18` 筆、日文獨有 `23` 筆，聯集母表精確為 **`9,631` 列**（其中 `340` 列為原版刻意留白，實際需翻譯列為 **`9,291` 筆**）。
- **貼圖串流機制**：多數 2D 介面與特寫貼圖（`TypeId = 28 / Texture2D`）採外部串流儲存，其 `m_StreamData` 指向 `archive:/CAB-resources/resources.assets.resS` 中的 `(offset, size)` 區段。

### 1.2 為何堅持「動態查偏移」而非硬編碼偏移
實作過程發現：一旦 `resources.assets` 經由 `AssetsTools.NET` 寫入較大的字型或字典，資產檔案本體重排後，雖然外部 `.resS` 偏移通常不變，但不同來源版本或二次修補後絕不可假設偏移恆定。  
因此 `Install-Gk1Patch.ps1` 的 Step 5 在寫入貼圖前，**必定即時開啟目標 `resources.assets` 讀取每個 Path ID 的 `m_Name`、`m_TextureFormat`、`m_StreamData.offset` 與 `m_StreamData.size`**，四項全部核對無誤後才操作 `.resS`，寫入完畢立刻原區段讀回計算 SHA-256。

---

## 第二章：`Mono.Cecil` 零依賴 IL 注入（對話框角色名與全形冒號）

### 2.1 問題根源
原始遊戲的文字翻譯表（`Dictionary`）只翻譯對話正文；**對話框與字幕前綴的角色名（例如 `Gabriel: `、`Narrator: `、`Tutorial: `）被直接寫死在序列化場景事件與程式碼裡**，即便把 9,291 句正文 100% 翻完，畫面依然會不斷出現 `Gabriel: 這是什麼？`。

透過全量掃描遊戲 104 個 Unity 資產檔，抽出全遊戲所有實測顯示之說話者字串共 `53` 個（另加 `2` 個防呆別名共 `55` 筆），全數以 `SPEAKER_<RawName>` 鍵名追加寫入字典 XML（總條目 `9,631 + 55 = 9,686` 筆）。

### 2.2 精準掛鉤 5 個輸出點與保留原生 `Narrator` 邏輯
反組譯 `GK1_Data/Managed/Assembly-CSharp-firstpass.dll` 後，於 `PosTranslator` 動態注入靜態方法：

```csharp
public static string TranslateSpeaker(string rawName)
{
    if (string.IsNullOrEmpty(rawName)) return rawName;
    return PosTranslator.GetValue("SPEAKER_" + rawName.Trim(), rawName);
}
```

並針對 5 處字串組裝點做最小化 IL 掛鉤：
1. `MGXDialogEvent::Play`（`DialogEvent::subtitleSpeaker` + `": "` → `TranslateSpeaker(...)` + `"："`）
2. `DialogEvent::Play`（同上）
3. `PoSMGXTalkingHeadsDialogEvent::Play`（`PoSMGXTalkingHeadsDialogEvent::subtitleSpeaker`）
4. `SubtitleEvent::Play`（`SubtitleEvent::speakerName`）
5. `PosMGXInventoryWindow::ShowCurrentTutorial`（`"Tutorial: "` → `TranslateSpeaker("Tutorial") + "："`）

**關鍵防呆**：`MGXDialogEvent::Play` 內部另有兩處 `subtitleSpeaker.Equals("Narrator")` 邏輯用來控制旁白語音開關與字體樣式。我們的 IL 注入僅攔截最終送進 `String::Concat(string, string, string)` 之前的顯示字串，**刻意保持那兩處 `Equals("Narrator")` 判斷 100% 原始未動**，避免旁白系統異常。

### 2.3 實戰踩坑：PowerShell / .NET 8 污染 Unity 5.4 `mscorlib`
在開發過程中（PowerShell 7 / .NET 8 環境）使用 `Mono.Cecil` 若直接寫：
```powershell
$mod.ImportReference([string].GetMethod('IsNullOrEmpty'))
```
會把宿主環境的 `System.Private.CoreLib` 寫進 Unity 5.4 DLL 的 `AssemblyReferences`，導致舊版 Mono 執行期崩潰！  
**解法**：一律以 `Mono.Cecil` 直接開啟目標遊戲目錄下的 `GK1_Data/Managed/mscorlib.dll`，從 Unity 5.4 原生 `System.String` 取得 `MethodDefinition` 再呼叫 `$mod.ImportReference(...)`，並於插入指令前後呼叫 `MethodBodyRocks.SimplifyMacros` / `OptimizeMacros` 防止短分支（`br.s`）溢位。經自動化測試驗證，修補後 DLL **零新增任何外部 AssemblyReference**（26/26 項 IL 檢查全綠 PASS）。

### 2.4 反組譯實證解決翻譯爭議（`GK-02737` / `GK-02738`）
翻譯階段遇到 2 筆高風險教學提示（物品組合時高亮色彩：英文寫綠色表示可組合、黃色表示不可組合，但日文參考版正好相反）。透過反組譯 `PosMGXInventoryWindow::DrawAt`（`IL_0780`–`07DB`），直接查到程式呼叫 `itemSelectedGreen` 與 `itemSelectedYellow` 的條件分支，實證英文原版 100% 正確、日文版誤譯，無需猜測即完成解鎖。

---

## 第三章：單槽靜態字型替換策略與 C# 內嵌加速

### 3.1 單槽替換與 0 缺字證明
經盤點 `resources.assets` 內 27 個字型槽，實測遊戲所有字幕、對話、UI 與教學均統一指向動態字型槽 **Path ID `20943`（`SubtitleFont`）**。  
我們選用開源字型 **Noto Sans TC**（SIL OFL 1.1），建置涵蓋 Big5 常用＋次常用共 **13,424 字元**與完整標點符號的子集字型（`GK1-TC-Playable-Sans-Regular.ttf`，4.85 MB）。全案 9,291 句譯文與 55 筆角色名經字碼覆蓋率檢查程式逐字掃描，確認 **`missingGlyphs = 0`**。

### 3.2 突破 PowerShell 迴圈效能瓶頸
`AssetsTools.NET` 序列化 Unity `Font.m_FontData` 需要逐一建立 `AssetTypeValueField`（`sbyte` 陣列）。對 4.85 MB 字型若用純 PowerShell `foreach` 迴圈建立 485 萬個物件，耗時超過 30 秒且吃掉大量記憶體。  
**解法**：在 `Install-Gk1Patch.ps1` 中透過 `Add-Type` 即時編譯一段 15 行內嵌 C# 靜態方法 `Gk1PatchFastOps.FillSignedByteArray`，同時與 Path `7573` 字典合併於**單次 `AssetsFileWriter` 寫出**，使 4.85 MB 字型序列化縮短至 **0.2 秒內**完成，並相容 Windows 內建 PowerShell 5.1（.NET Framework 4.x）與 PowerShell 7（.NET 8）。

---

## 第四章：36 張繁中貼圖製作工藝與 XOR+GZip 差分引擎

### 4.1 嚴格原位編碼規格（零超解析、零改變尺寸）
遊戲內所有圖片維持原版解析度與格式，不採用 AI 重繪或超解析破壞復古美術風格。依據目標 `m_TextureFormat` 與 `m_MipCount` 精準編碼：
- **`DXT1`（Format `10`）與 `DXT5`（Format `12`）**：透過 Pillow 內建 DDS 編碼器輸出，寫入前依 Unity 紋理座標系執行 `FLIP_TOP_BOTTOM` 並剝離 128-byte DDS Header；針對含 12 層 Mipmap 的鼓語書頁（`Drum_Code_Pages1_2` 等 3 張），逐層降採樣並依序串接至精確位元組（如 `2,796,240` B / `5,592,432` B）。
- **`ARGB32`（Format `5`）**：如 `Exit` / `ImageDisplayerExit` 按鈕採無損未壓縮像素寫入。
- **Alpha 通道保護**：對去背或帶透明邊框的 DXT5 資產（如 `PhoneInset_PhonebookPage`、`Hartridges_Notes_Small_pencil`），於修圖後將原始 Alpha 通道 `putalpha` 完整寫回，杜絕出現白框。

### 4.2 代表性修圖演算法紀錄
針對不同材質與幾何變形的遊戲內文件，開發專屬 Python 合成管線：
1. **3D 透視反投影與二次曲面燭光擬合（藥局贈油立牌 `Voodooshop_Lagniappe_Sign_Inset`）**：精準量測立牌四角座標，將立牌反透視拉平至正面平面；以二維二次多項式 `[1, x, y, x², xy, y²]` 擬合立牌背景的真實燭光暖色漸層，僅遮罩清理文字區（100% 保留雙骷髏、巫毒娃娃、大紅 `$50.00` 與手繪雙黑框），渲染繁中手寫字後再正透視投回原圖，背景蠟燭與煙霧零插值損耗。
2. **傾角旋轉無損合成（1810《紐奧良號角報》剪報 `InventoryInset_Interface-VoodooArticle`）**：量出報紙精確 `-5.1°` 傾角，僅針對報頭、日期列、主標題三條水平帶進行修補後旋轉貼回，左方維維符圖案與紙張摺痕維持原始像素 100% 無損。
3. **鉛筆拓印凹痕局部壓暗演算法（哈特里奇筆記×2 `HartridgeNotes` / `Small_pencil`）**：捨棄生硬蓋白字的做法，先以局部亮度閾值只將原亮色英文壓痕（`Authentic!` / `Benin`）壓暗回周圍真實深灰鉛筆筆觸，再以極細可變字重（`wght=260`）疊加淡米灰紙底與微粒雜訊，真實還原「鉛筆拓印前頁壓痕」的偵探手感。
4. **8 期《紐奧良時報》頭版雙版型引擎**：實測區分一般版（`d01, d02, d04, d05, d07, d10`）與緊湊版（`d03, d06`）兩套右欄星座運勢座標，以 Multiply 混合模式呈現 1993 年真實油墨印刷質感，並保留所有新聞照片、山姆珠寶廣告原四邊框與插圖。
5. **巫毒密碼便條零劇透規範**：以復古便條紙底材合成繁中解說，嚴格保留原版第 2 頁缺字問號 `?`，避開日文版誤將謎底提前寫出的劇透錯誤。

### 4.3 Per-Asset XOR + GZip 合規差分引擎
為使 36 張總計 `30,005,040` bytes 的繁中貼圖能合法且輕量地上傳 GitHub：
- **打包期**：讀取唯讀正版基準與成品位元組，逐張計算 `delta = orig XOR localized` 並以 `gzip (level=9, mtime=0)` 壓縮為 `*.xor.gz`。因未改動區域（佔畫面 70–95%）XOR 結果全為 `0x00`，36 張總體積由 **30.00 MB 大幅壓縮至 5.10 MB（壓縮率 82.2%）**。
- **安裝期**：在玩家本機以 C# `Gk1PatchFastOps.ApplyGzipXorDelta` 即時解壓並與正版 `.resS` 進行 XOR 還原，同時檢核 `originalSha256` 與 `patchedSha256` 雙雜湊，確保零第三方 `.exe`、防毒零誤報、100% 合規。

---

## 第五章：9,291 句兩階段 AI 協作翻譯與品質治理工作流

本專案採「**人類職業翻譯統籌（Fullmetal451）× GPT (Codex) × Gemini (Antigravity)**」多代理接力協作模式完成：前期由 GPT (Codex) 奠定 Unity 資產管線、母表架構與測試護欄，中後期由 Gemini (Antigravity) 推進多輪劇本翻譯審校、DLL IL 注入、36 張貼圖工程與 Steam 安裝器整合，全案關鍵語意與風格取捨則統一由 Fullmetal451 審定拍板。

面對近萬句充滿 1993 年紐奧良俚語、雙關語、巫毒民俗、歷史考據與黑色幽默的劇本，單純丟給模型直翻必然出現人稱漂移、術語分裂與翻譯腔。本專案建立並落地了一套可審計的五步管線：

1. **單一權威母表與不可變來源雜湊**：以 `gk1-dictionary-master.jsonl`（9,631 列）為唯一真相來源，透過 `source_hash` 鎖定所有原版欄位，安全合併前強制建立快照與回歸驗證。
2. **劇本脈絡分批與角色語氣鎖定**：打破原檔零散排序，按劇情章節與場景重排分批，搭配 **195 筆專有名詞術語表（`gk1-glossary.csv`）** 與 **16 位主要角色語氣指南**（如蓋布瑞爾的油嘴滑舌、葛蕾絲的冷面吐槽、莫斯利的老派警探口吻、瑪麗亞的神秘優雅）。
3. **Pass 1 翻譯 → Pass 2 獨立審校**：每批先由翻譯代理產出初稿，再由獨立審校代理逐句抓出誤譯、漏譯、雙關語流失、語氣偏差與名詞不一致，並標記風險等級：
   - **紅燈**：雙關語、文化典故、關鍵解謎線索、重大語氣取捨 → 強制交由人工翻譯定稿（提供 A/B 候選與分析）。
   - **黃燈**：邊界潤飾與次要用語 → 篩選重點供人工拍板。
   - **綠燈**：零疑慮常規句 → 通過自動規範檢查後直接核准。
4. **外語原汁保留政策**：對白中的法語、海地克里奧爾語、德語與拉丁文（如 *Cabrit sans cor'*、*Schattenjäger* 相關德語原詞）原則保留原文以維持故事跨文化懸疑感，僅在影響理解處自然融合上下文。
5. **自動化回歸測試防線**：每輪合併與打包皆執行 5 組自動化驗證套件（母表結構、Runtime 別名一致、術語規範、可玩版字典打包、DLL IL 26 項測試），確保最終達成 **`9,291 / 9,291`（100.0%）approved、`0` blocked、`0` 英文回退**。
