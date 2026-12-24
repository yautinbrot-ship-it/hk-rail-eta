# 全香港鐵路實時ETA — 開發筆記（v1）

交付物：`index.html`（單頁 app）、`manifest.json`（PWA）、本文件。
圖示 `icon-192.png` / `icon-512.png` 未包含，manifest 已預先指向該兩檔名，由主 agent 後補。
GitHub repo（hk-rail-eta）由主 agent 另行建立及推送，本工作無掂 GitHub。

## 數據源

| 模式 | 來源 | 方式 |
|---|---|---|
| 港鐵實時 ETA | `https://rt.data.gov.hk/v1/transport/mtr/getSchedule.php?line={LINE}&sta={STA}&lang=tc` | 瀏覽器 runtime fetch，每 30 秒更新 |
| 輕鐵實時 ETA | `https://rt.data.gov.hk/v1/transport/mtr/lrt/getSchedule?station_id={ID}` | 瀏覽器 runtime fetch，每 30 秒更新 |
| 港鐵／輕鐵站名清單 | opendata.mtr.com.hk 官方 CSV（見下「點解內嵌」） | 離線精簡後**內嵌**入 index.html |
| 電車站名清單 | 香港電車官網 `https://www.hktramways.com/js/nextTramData.js` | 離線抽取後**內嵌**（東行 64 站、西行 66 站，含跑馬地總站） |
| 電車班次 | 一般班距資訊（非實時，見下「電車探測結果」） | 內嵌時段表，版面有清楚標示 |

### 點解站名清單要內嵌（CORS 實測）

2026-12-24 以 `curl -H "Origin: https://example.com"` 實測：

- 港鐵 ETA API：回應含 `Access-Control-Allow-Origin: *` ✅ 瀏覽器可直接 fetch
- 輕鐵 ETA API：回應含 `Access-Control-Allow-Origin: *` ✅ 瀏覽器可直接 fetch
- 兩個 CSV（opendata.mtr.com.hk）：回應 **冇** `Access-Control-Allow-Origin` header ❌ 瀏覽器 fetch 會被 CORS 阻擋

所以站名清單改為離線生成、精簡內嵌（港鐵 10 線連官方線路色、東鐵／將軍澳線支線站合併入站表；輕鐵 68 站）。站名日後如有增減，需要重新生成內嵌資料。

## API 實測證據（2026-12-24 下午，HKT）

**港鐵** `line=TWL&sta=TSW`（14:25）：`status:1`，`data.TWL-TSW.DOWN` 有 4 班往中環（CEN），ttnt 2／6／9／13 分鐘（荃灣為總站，無 UP，app 已處理缺方向情況）。
**港鐵** `line=TWL&sta=MEF`（14:31）：`UP`（往荃灣 TSW，2／6 分鐘）同 `DOWN`（往中環 CEN，3／6 分鐘）齊全，欄位 dest／plat／ttnt 與 app 解析一致；`isdelay:"N"`。
**輕鐵** `station_id=600`（元朗，14:25）：`platform_list` 有 2、3、4 號月台等，每月台 `route_list` 含 route_no（610／614…）、dest_ch（屯門碼頭）、time_ch（「2 分鐘」「18 分鐘」）、train_length。
**輕鐵** `station_id=920`（三聖）：同樣正常回傳（往兆康 9 分鐘等），證實 CSV 嘅 Stop ID 就係 API 嘅 station_id。

⚠️ 輕鐵 API 實際欄位係 `platform_list[].route_list[]`（唔係 `routes[]`），app 已按實測結構寫。輕鐵 `time_ch` 係官方文字，app 原樣顯示，唔自行換算。

## 電車探測結果：行「時間表模式」（重要）

結論：**搵唔到可用嘅公開實時電車 ETA 接口**，所以電車分頁行時間表／班次資訊模式，版面頂部有黃色告示講明「電車未有公開實時數據」，全版冇任何扮實時嘅分鐘數。探測過程（2026-12-24）：

1. 官網冇網頁版追蹤器：`hktramways.com/tc/tram-tracker` 表面回 HTTP 200，實際內容係官網自訂 404 頁；sitemap 同全站選單都冇 tracker 連結，實時功能只喺官方手機 App（RFID、每 5 秒更新，2026 年 4 月推出）入面，App 後台 API 冇公開文件。
2. 官網互動地圖頁殘留舊「Next Tram」系統：`js/nextTram.js` 顯示佢會 call `nextTram/geteat.php?stop_code={CODE}`（XML 回應，欄位 arrive_in_second／tram_dest_tc 等），站表喺 `js/nextTramData.js`。
3. 實測該 endpoint（根路徑 `https://www.hktramways.com/nextTram/geteat.php`）：對 02W、70W、27E、64W、KTT 五個站（包括繁忙嘅畢打街、金鐘）全部回 HTTP 200 但內容係**空嘅 `<root/>`**（測試時間 14:27 HKT，電車正頻密行駛）— 個 feed 已經冇數據。
4. 而且該 endpoint 回應**冇** `Access-Control-Allow-Origin`，就算有數據，瀏覽器亦 fetch 唔到（除非經 proxy，v1 唔做）。

因此電車分頁：東行／西行站表（用返官網站表資料）+ 按時段嘅一般班距表（06:00–07:30 約 5–10 分鐘；繁忙時段約 3–6 分鐘；日間約 4–7 分鐘；晚上約 6–10 分鐘；深夜約 8–12 分鐘；跑馬地支線約 10–20 分鐘），而家時段會自動標示。日後若電車公司開放 API 或個 feed 復活，可按上面 endpoint 格式接返實時。

## 驗證結果

- ✅ 港鐵／輕鐵 API curl 實測通（見上），CORS 兩者皆 `*`
- ✅ index.html 內 `<script>` 抽出後 `node --check` **通過**
- ✅ 內嵌資料完整性抽查：港鐵 10 線、輕鐵 68 站、電車東行 64／西行 66 站；荃灣（TSW）、元朗（id 600）等關鍵站齊全；目的地代碼對照表（CEN=中環、LMC=落馬洲等）正常
- ✅ manifest.json 經 JSON 解析驗證：name「全香港鐵路實時ETA」、short_name「鐵路ETA」、display standalone、theme_color／background_color `#0f1420`（與 app 深色底一致）

## App 功能（v1）

- 頂部三
...[truncated 737 chars]