# 第三方開源元件與字型授權（Third-Party Licenses）

本專案補丁套件內含以下開源程式庫與字型，均遵循其原始開源授權條款使用與散布：

---

## 1. AssetsTools.NET & classdata.tpk
- **專案來源**：https://github.com/nesrak1/AssetsTools.NET
- **用途**：於玩家本機即時讀取與寫入 Unity 5.4 `resources.assets` 結構與貼圖串流偏移。
- **授權條款**：MIT License（Copyright © nesrak1 and contributors）

## 2. Mono.Cecil & Mono.Cecil.Rocks
- **專案來源**：https://github.com/jbevain/cecil
- **用途**：於玩家本機即時對 `Assembly-CSharp-firstpass.dll` 進行最小化、可逆之 CIL/IL 角色名掛鉤，不重散佈官方 DLL。
- **授權條款**：MIT License（Copyright © Jb Evain and contributors）

## 3. Noto Sans TC（`runtime/fonts/GK1-TC-Playable-Sans-Regular.ttf`）
- **專案來源**：https://github.com/notofonts/noto-cjk
- **用途**：提供 Big5 13,424 字元繁體中文顯示子集（替換 `SubtitleFont` Path ID `20943`），實測全劇本 0 缺字。
- **授權條款**：SIL Open Font License 1.1（完整授權全文隨附於 `runtime/fonts/OFL-1.1.txt`）

---

## 關於原遊戲著作權
*Gabriel Knight: Sins of the Fathers 20th Anniversary Edition* 及其所有原版遊戲程式、劇本、語音、音樂與美術素材均為其原權利人所有。本專案不含任何官方原版遊戲檔案，所有貼圖均僅以本機還原用之 XOR 差分格式提供，須搭配合法取得之 Steam 正版遊戲方可套用。
