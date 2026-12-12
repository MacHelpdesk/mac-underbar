# Underbar

游標移到 Mac 選單列右上角，放不下的圖示就會排在下方。移開即收起。想往左展開，仍然可以點 macOS 原本的雙箭頭。

**[下載 Underbar 0.1.1](https://github.com/MacHelpdesk/mac-underbar/releases/download/v0.1.1/Underbar-0.1.1.zip)**　·　[SHA-256 校驗檔](https://github.com/MacHelpdesk/mac-underbar/releases/download/v0.1.1/Underbar-0.1.1.zip.sha256)　·　[所有版本](https://github.com/MacHelpdesk/mac-underbar/releases)

<img src="docs/underbar.png" alt="Underbar 設定視窗，示範兩排圖示、四種間距與登入時開啟選項" width="444">

Underbar 不占用 Dock 或選單列的位置，也不需要螢幕錄製權限。

## 安裝

需要配備 Apple 晶片、執行 macOS 27 或以上版本的 Mac。

1. 解壓縮 `Underbar-0.1.1.zip`，將 `Underbar.app` 移到「應用程式」再開啟。發布版已使用 Developer ID 簽章並通過 Apple 公證。
2. 按「開啟輔助使用設定…」，在「系統設定」→「隱私權與安全性」→「輔助使用」中允許 Underbar。無須開啟螢幕錄製。
3. 將游標移到選單列右上角。如果圖示都放得下，Underbar 會留在背景待命。

如果你之前用過本機臨時簽章版，請先結束舊版，再把正式版放在同一位置。若 macOS 仍記著舊版的授權，請在「輔助使用」中重新加入新版 Underbar。

## 使用方式

| 操作 | 結果 |
| --- | --- |
| 游標停在右上角的狀態圖示區 | 下方出現第二排。游標可直接移進第二排，離開兩排就會收起。 |
| 點選上排的雙箭頭 | 用 macOS 自己的方式往左展開。選單關閉或游標離開後，程式會收起展開的項目。 |
| 點第二排的圖示 | 開啟原項目的選單或執行它的點按動作。若 App 不支援輔助使用的點按動作，會嘗試展開上排讓你直接操作。 |
| 游標停在第二排的圖示上 | 顯示 App 名稱。若該項目提供簡短說明，也會一併顯示。 |
| 第二排放不下 | 用觸控式軌跡板或滑鼠滾輪捲動。 |
| 點第二排右側的齒輪，或再開啟一次 App | 預覽及調整圖示間距、選擇是否登入時開啟，或結束程式。 |

沒有雙箭頭時不會出現第二排。只有因空間不足而被 macOS 收起、且系統提供輔助使用資訊的項目會出現。已在系統設定或其他管理工具中關閉的項目不會被強制打開。

## 圖示間距

「最小」「緊密」「適中」「寬鬆」分別使用 0、4、8、16 點間距。選擇後先看視窗上方的預覽，按「套用」才會寫入。按紅色關閉鈕會捨棄尚未套用的間距。

- 第二排立即更新。上排需等各 App 重新開啟，部分系統圖示或自訂按鈕不受影響。程式不會替你結束 App、登出或重啟系統服務。
- 只寫入這台 Mac 目前使用者的 `NSStatusItemSpacing`。保留其他 Mac 共用的值及 `NSStatusItemSelectionPadding`。此設定沒有 Apple 公開的相容性保證。
- 「還原間距」會回到第一次套用前的設定。原本沒有這台 Mac 專用的值時，會移除工具寫入的覆寫值。如果其他工具已經改過間距，會保留新的值。
- 若要移除 App 而且希望復原間距，請先按「還原間距」，取消「登入時開啟」後再結束程式。刪除 App 本身不會復原間距。

## 權限及限制

Underbar 使用 AppKit 的浮動面板與各 App 的圖像。它會透過輔助使用呼叫原來的按鈕。上排仍由 macOS 繪製，動態文字、數字或圖案不一定會在第二排重現。需要看原貌或使用特殊點按動作時，請點上排雙箭頭。

- 使用輔助使用權限找出項目並執行點按。程式觀察游標移動、滑鼠按下事件及選單視窗範圍，不讀取鍵盤輸入，不擷取螢幕，也不連網。
- 只在使用者勾選時，透過 `SMAppService` 加入登入項目。
- 這個 repo 只放方法與工具。第一次變更間距時才會建立 `~/.config/mac-second-row/spacing.plist`，用來還原設定。程式不會儲存滑鼠軌跡、App 清單或選單內容。
- 程式依據 macOS 27 的 `MenuBarAgent` 輔助使用結構和雙箭頭位置判斷哪些項目被收起。系統更新若改變該結構，程式可能無法辨識項目。

## 編譯與測試

需要 macOS 27 和 Xcode 27，不需要第三方套件。可用 Xcode 開啟 `Package.swift`，或使用下列指令。

```bash
git clone https://github.com/MacHelpdesk/mac-underbar.git
cd mac-underbar
swift test
/bin/bash scripts/build-app.sh
open .build/Underbar.app
```

自行編譯預設使用本機臨時簽章。程式碼或簽章變更後，macOS 可能要求重新授權「輔助使用」。

### 維護者發布流程

需要有效的 Developer ID Application 憑證，以及已設好的 `notarytool` 鑰匙圈設定檔。若有多張憑證，請用 `SIGN_IDENTITY` 指定要使用的憑證。請勿將帳號、金鑰或公證紀錄加入 Git。

- `scripts/release.sh --sign-only` 執行測試、編譯與正式簽章，不會上傳。
- 設定環境變數 `NOTARY_PROFILE` 後執行 `scripts/release.sh --notarize`，將簽章版 ZIP 送至 Apple。腳本會檢查公證結果、附上票證、再次封裝，並重新解壓驗證簽章、票證與 Gatekeeper。
- 若已送出公證但等待中斷，使用同一個設定檔執行 `scripts/release.sh --resume`。
- 驗證成功後，只需從 `.release/<版本>/` 取出版本 ZIP 和對應的 `.zip.sha256`。發布前請在同一資料夾執行 `shasum -a 256 -c Underbar-0.1.1.zip.sha256` 確認檔案完整。腳本不會自行發布到 GitHub。

## 驗證範圍

- 在 macOS 27.3、Apple 晶片內建顯示器上，以測試用的選單列項目實測滑入、跨排移動、離開收起、點開原選單、往左展開與使用後收起。
- 以獨立的 AppKit 測試程式設定啟動參數，確認 16 點的圖示加上四種間距後，寬度分別為 16、20、24、32 點。間距寫入與還原使用獨立測試區，未改動使用者的全域間距。
- 測試涵蓋跨螢幕座標、窄螢幕捲動範圍、選單使用期間、同一 App 的多個項目、間距預覽與還原。多台實體螢幕、全螢幕自動隱藏選單列、登入時開啟及各第三方 App 的特殊選單尚未逐一實測。

## 參考資料

Apple 說明了 [macOS 27 的雙箭頭機制](https://support.apple.com/en-us/148830) 及 [輔助使用 API](https://developer.apple.com/documentation/applicationservices/axuielement_h)。選單開著時，點按動作可能在成功後仍回報逾時，詳見 [AXUIElementPerformAction](https://developer.apple.com/documentation/applicationservices/1462091-axuielementperformaction)。本程式不會在逾時後再次點按。

## 授權

[MIT](LICENSE)
