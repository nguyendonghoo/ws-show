# WS Show — App điều khiển video sự kiện (macOS)

Ngày: 2026-12-20 · Trạng thái: bản thiết kế chờ duyệt

## 1. Mục đích & lý do

Chạy hình ảnh cho sự kiện (gala, biểu diễn, hội thảo) từ một chiếc Mac:

- **Màn hình Mac = bàn điều khiển.** Người vận hành thấy kịch bản, preview, nút bấm.
- **Màn rời qua HDMI (extend display) = màn chiếu.** Chỉ hiện video/hình toàn màn hình, không bao giờ lộ chuột, menu, thông báo, hộp thoại.

Người vận hành nạp sẵn video, hình, nhạc; dàn kịch bản trước sự kiện; lúc diễn chỉ bấm GO hoặc bấm thẳng vào cue cần chạy, chuyển cảnh mượt.

**Thành công** = chạy hết một sự kiện mà màn chiếu không bao giờ bị giật, chớp đen ngoài ý muốn, hay lộ giao diện máy tính; người vận hành không phải "nghĩ" khi bấm.

## 2. Mục tiêu / Không làm / Tuyệt đối tránh

**Mục tiêu**
- Nạp (import) video, hình, nhạc vào một "show" — mọi file nằm trong máy, không cần mạng.
- Kịch bản dạng danh sách cue; mỗi cue: nội dung, lặp hay 1 lần, kiểu chuyển cảnh, chạy xong thì làm gì.
- Lặp nhóm clip (vd. clip 1→2→3→4→1…) liền mạch, không chớp đen giữa các clip.
- Chuyển cảnh mượt (crossfade) khi bấm cue khác giữa chừng.
- Nhạc nền chạy song song, độc lập với video.
- Tắt tiếng, âm lượng video, âm lượng nhạc nền riêng.
- Nhẹ: RAM mục tiêu < 150 MB khi chạy video 1080p, CPU thấp (giải mã phần cứng).
- Giao diện tiếng Việt, theo nhận diện Wondersound.

**Không làm (bản này)**
- Phát từ link online (YouTube, Drive…) — mọi thứ phải tải về trước.
- Bản Windows (làm sau; xem §8 "Đường cho Windows").
- Nhiều màn chiếu cùng lúc (chỉ 1 màn ra).
- Chèn chữ/tiêu đề, dựng/cắt video, camera trực tiếp, NDI/Syphon.
- Điều khiển từ điện thoại, chạy tự động theo giờ.
- Tự chuyển đổi định dạng video (webm, mkv…) — chỉ cảnh báo.

**Tuyệt đối tránh (dù chạy "đúng" vẫn là hỏng)**
- Màn chiếu lộ bất cứ thứ gì không phải nội dung: chuột, menu bar, dock, thông báo, hộp thoại, chớp đen giữa các clip trong vòng lặp.
- Máy ngủ / tắt màn hình giữa sự kiện.
- Mất kịch bản đã dàn (quên lưu, app lỗi).
- Lỡ tay sửa kịch bản trong lúc đang diễn.
- App nặng, quạt kêu, nóng máy.

## 3. Ràng buộc

- Chạy trên Mac này: macOS 26.5, chỉ có Command Line Tools (Swift 6.3), **không có Xcode** → build bằng Swift Package Manager + script đóng gói `.app`, ký ad-hoc. Không cần tài khoản Apple Developer.
- Target tối thiểu macOS 14, **chỉ Mac chip Apple (arm64)** — không build cho Intel (quyết định của Claude; máy chạy là M4 Pro).
- **Ổ đĩa còn ~13 GB trống (98% đầy)** → import phải có lựa chọn không chép file; cảnh báo khi dung lượng không đủ.
- Không dùng thư viện ngoài (chỉ framework Apple).
- Định dạng nhận: video mp4/mov/m4v (H.264, HEVC, ProRes), hình jpg/png/heic, nhạc mp3/m4a/aac/wav/aiff.

## 4. Các hướng đã cân nhắc

| Hướng | Ưu | Nhược |
|---|---|---|
| **A. Swift thuần (SwiftUI + AppKit + AVFoundation)** — **đã chọn** | Nhẹ nhất (~50–100 MB RAM), giải mã phần cứng, crossfade mượt, kiểm soát cửa sổ màn ra tốt nhất | Chỉ Mac; Windows sau phải viết lại app |
| B. Tauri (Rust + webview hệ thống) | Một code cho Mac + Windows, vẫn khá nhẹ | Cần cài Rust (~1,5 GB, ổ đã gần đầy); video qua webview kém kiểm soát hơn |
| C. Electron | Đa nền tảng, không cần cài thêm | 300–500 MB RAM — trái yêu cầu "nhẹ" |

Người dùng chọn **A, làm Mac trước**, Windows sau. Định dạng show để trung lập nền tảng để bản Windows đọc lại được.

## 5. Thiết kế

### 5.1 Show (thư mục dự án)

Một show = một thư mục `Ten su kien.wsshow/`:

```
Gala 2026.wsshow/
  show.json        ← kịch bản + thư viện + cài đặt (JSON thuần, đường dẫn tương đối)
  media/           ← file đã chép vào
  thumbs/          ← ảnh thu nhỏ (tạo lại được, có thể xoá)
```

- **Import:** kéo thả file/thư mục vào app, hoặc nút "+ Thêm file".
  - Mặc định **chép vào `media/`** (an toàn, mang sang máy khác được).
  - Tuỳ chọn **"Liên kết file gốc (không chép)"** để tiết kiệm ổ đĩa — lưu đường dẫn tuyệt đối, hiện icon xích để biết.
  - Trước khi chép: kiểm tra dung lượng trống, cảnh báo nếu thiếu.
- **Tự lưu** mỗi thay đổi (ghi file tạm rồi đổi tên — không bao giờ để `show.json` dở dang). Giữ 1 bản `show.backup.json` trước lần lưu gần nhất.
- **Kiểm tra trước giờ diễn** (tự chạy khi mở show, và có nút "Kiểm tra"): file thiếu, file không đọc được/codec không hỗ trợ, chưa có màn ra. Lỗi hiện đỏ trên cue tương ứng.

### 5.2 Thư viện media

Mỗi item: tên hiển thị, loại (video / hình / nhạc), file, thời lượng, ảnh thu nhỏ. Video có thể bật/tắt tiếng gốc ở cấp item.

### 5.3 Cue (bước kịch bản)

Kịch bản = danh sách cue có thứ tự. Mỗi cue:

| Thuộc tính | Giá trị | Mặc định |
|---|---|---|
| Tên, màu nhãn | tự do | tên file đầu tiên |
| Nội dung | 1 hoặc nhiều item video/hình, có thứ tự | — |
| Thời lượng hình | giây, cho mỗi hình trong cue | 5 s (hình đứng một mình + lặp = đứng mãi) |
| Kiểu chạy | **Lặp** (cả nhóm lặp lại vô hạn) / **1 lần** | Lặp nếu nhiều item, 1 lần nếu 1 video |
| Chuyển cảnh vào | **Cắt** / **Mờ chồng (crossfade)** / **Mờ qua đen** | Mờ chồng |
| Thời gian chuyển | 0,2–5 s | 1 s |
| Chạy xong thì (chỉ khi 1 lần) | **Sang cue kế** / **Quay lại vòng lặp trước** / **Đứng ở khung cuối** / **Màn đen** / **Logo** | Đứng ở khung cuối |
| Âm lượng cue | 0–100% | 100% |
| Nhạc nền khi cue chạy | **Giữ nguyên** / **Hạ nhỏ** (còn ~20%) / **Tắt dần** — trả lại khi rời cue | Giữ nguyên |

"Quay lại vòng lặp trước" = quay lại cue Lặp gần nhất đã chạy trước cue này.

Ví dụ của người dùng:
- Cue 1 "Intro" = clip 1–4, Lặp.
- Cue 2 "Khai mạc" = clip 5, 1 lần, xong thì → Sang cue kế (hoặc Quay lại vòng lặp trước).

### 5.4 Phát lại (màn chiếu)

- **Cửa sổ màn ra:** cửa sổ không viền, phủ kín màn rời, nền đen, ở mức cửa sổ cao hơn menu bar, ẩn chuột khi chuột nằm trên màn đó. Không nhận focus bàn phím (phím tắt luôn đi về bàn điều khiển).
- **Chọn màn:** tự chọn màn không phải màn chính; có menu chọn tay nếu cắm nhiều màn. Tự phát hiện cắm/rút HDMI: rút → nội dung vẫn chạy trong preview; cắm lại → tự hiện lại trên màn rời.
- **Không có màn rời:** chế độ "Thử" — màn ra hiện thành cửa sổ thường trên màn Mac để dàn kịch bản, test.
- **Tỉ lệ khung:** vừa khít giữ tỉ lệ, thừa thì viền đen (mặc định); tuỳ chọn "Lấp đầy (cắt mép)" cho từng cue.
- **Hai lớp A/B:** cue mới phát ở lớp dưới, lớp trên mờ dần → crossfade hình + âm (âm thanh lớp cũ giảm dần cùng lúc).
- **Lặp nhóm liền mạch:** chuyển giữa các clip trong vòng lặp không được có khung đen/khựng. (Builder chọn cơ chế — gợi ý: ghép các clip thành một composition rồi lặp.)
- **Màn đen (B)** và **Logo (L):** mờ về đen / mờ về màn logo Wondersound (nền navy `#121c28`, logo `wondersound-white`). Bấm lại để mờ trở lại nội dung đang chạy (vẫn chạy ngầm phía sau).
- **Chống ngủ:** khi có show mở, chặn máy ngủ và tắt màn hình.

### 5.5 Nhạc nền

- Một danh sách nhạc riêng (playlist), độc lập với cue.
- Phát / tạm dừng (mờ vào/ra 1–2 s), bài kế, lặp cả danh sách, trộn bài (tuỳ chọn).
- Âm lượng riêng. Cue có thể yêu cầu hạ/tắt nhạc nền (xem §5.3).

### 5.5b Đường âm thanh ra (quyết định của người dùng: linh hoạt)

Sự kiện có mixer và hệ thống âm thanh riêng — **không phát qua loa TV/màn chiếu**. Cách nối thay đổi theo từng sự kiện (HDMI ra bộ chia, 3.5mm, card USB…).

- App **chọn thiết bị âm thanh riêng**, không đi theo thiết bị mặc định của macOS (vì cắm HDMI là macOS tự chuyển sang TV).
- **Hai đường độc lập:** "Tiếng video" và "Nhạc nền", mỗi đường chọn một thiết bị. Mặc định cả hai cùng một thiết bị.
- Lựa chọn thiết bị lưu **theo máy** (cài đặt của app), không lưu trong show — vì thiết bị khác nhau theo địa điểm.
- Nút **"Thử tiếng"** cho từng đường (phát tiếng bíp ngắn) để soundcheck.
- **Kiểm tra trước giờ diễn:** cảnh báo vàng nếu đường nào đang ra thiết bị HDMI/DisplayPort (loa TV/màn chiếu) — vẫn cho chạy, vì có lúc cố ý đi HDMI ra bộ chia.
- **Thiết bị bị rút giữa chừng** (quyết định của Claude): tắt tiếng đường đó + báo động đỏ (không ra loa Mac, không bao giờ ra HDMI/TV); cắm lại → tự quay về thiết bị đã chọn (xem §9).

### 5.6 Hai chế độ: Chỉnh sửa / Diễn

- **Chỉnh sửa:** thêm file, kéo thả sắp xếp cue, sửa thuộc tính.
- **Diễn:** khoá mọi chỉnh sửa (không kéo, không xoá, không sửa) — chỉ còn chạy cue, GO, màn đen, logo, âm lượng. Tránh lỡ tay giữa sự kiện.
- Có thể chạy cue/thử ở cả hai chế độ.

### 5.7 Phím tắt (chỉ khi cửa sổ điều khiển đang focus)

| Phím | Việc |
|---|---|
| Space | GO — chạy cue kế tiếp |
| 1…9, 0 | Chạy cue 1…10 |
| ↑ / ↓ | Dời "cue kế tiếp" (không chạy) |
| B | Màn đen bật/tắt |
| L | Logo bật/tắt |
| M | Tắt/bật tiếng tổng |
| N | Nhạc nền phát/tạm dừng |
| ⌘S | (vẫn tự lưu, nhưng có cho yên tâm) |

Không dùng Esc cho thao tác nguy hiểm.

### 5.8 Bàn điều khiển (giao diện)

```
┌──────────────────────────────────────────────────────────────────────────┐
│ ▬▬▬▬▬▬▬▬▬▬▬▬ dải màu Memphis 12 ô ▬▬▬▬▬▬▬▬▬▬▬▬                               │
│ wondersound   Gala 2026      [ Chỉnh sửa | ● DIỄN ]     Màn ra: LG HDMI ● │
├───────────────────────────────┬──────────────────────────────────────────┤
│ ĐANG CHIẾU                    │ KỊCH BẢN                                  │
│ ┌───────────────────────────┐ │ ▶ 1  Intro (clip 1–4)      LẶP   mờ 1s    │
│ │                           │ │   2  Khai mạc (clip 5)     1 lần → cue 3 │
│ │   preview màn chiếu       │ │ ▸ 3  MC nói (logo.png)     LẶP           │
│ │                           │ │   4  Clip tài trợ          1 lần → lặp ↩ │
│ └───────────────────────────┘ │   5  …                                    │
│ Intro · clip 3/4 · 00:12/00:30│                                           │
│ KẾ TIẾP: 3 MC nói  [thumb]    │                                           │
│ ┌───────────────────────────┐ │                                           │
│ │        GO   (Space)       │ │                                           │
│ └───────────────────────────┘ │                                           │
│ [ Màn đen  B ] [ Logo  L ]    │                                           │
├───────────────────────────────┴──────────────────────────────────────────┤
│ THƯ VIỆN  [clip1][clip2][clip3][clip4][clip5][logo][nhac1]… [+ Thêm file] │
├──────────────────────────────────────────────────────────────────────────┤
│ 🔊 Video ───●──── 80%  [M]    ♪ Nhạc nền ▶ "Song A" ──●── 40%  [⏭]  [N] │
│ Ra: Video → USB Audio ●   Nhạc → USB Audio ●   [Thử tiếng]               │
└──────────────────────────────────────────────────────────────────────────┘
```

- ▶ = cue đang chạy (viền/chấm đỏ-cam "LIVE"), ▸ = cue kế tiếp (viền xanh).
- Chế độ Diễn: bấm 1 cue = chạy ngay cue đó. Chế độ Chỉnh sửa: bấm cue = chọn để sửa (bảng thuộc tính bên phải/popover); chạy thật bằng nút ▶ trên thẻ cue (xem §6).
- Thanh tiến trình của cue đang chạy; đếm ngược thời gian còn lại với cue 1 lần.

### 5.9 Nhận diện Wondersound (từ `wds-slide-engine/apps/demo/themes/wondersound.md`)

Áp vào giao diện app (không phải slide 1920×1080, nên chỉ lấy hệ màu, font, chi tiết thương hiệu):

- **Nền bàn điều khiển: Navy `#121c28`** (tông tối). Lý do (quyết định của Claude): người vận hành ngồi trong khán phòng tối — giao diện trắng chói mắt và hắt sáng. Guideline cho phép navy cho vùng tối. Các vùng phụ dùng navy sáng hơn một bậc thay vì kẻ viền (quy tắc "No-line").
- **Màu:** xanh thương hiệu `#1352d8` cho GO / cue kế tiếp; cam `#f97316` hoặc coral `#ff4757` cho trạng thái LIVE; vàng `#ffb700` cho cảnh báo; xanh lá `#04a33e` cho "sẵn sàng"; chữ trắng/peach trên navy, chữ phụ `#64748b`→ sáng hơn cho đủ tương phản.
- **Font:** Bricolage Grotesque (tiêu đề, số cue, nút GO), Nunito (chữ thường) — nhúng file TTF từ `wds-slide-engine/apps/demo/themes/wondersound-editorial.kit/fonts/` vào app.
- **Chi tiết Memphis:** thẻ cue bo góc 20 px, bóng lệch `8px 8px 0 <màu>` cho cue đang chạy/kế tiếp; dải màu Memphis 12 ô ở đầu cửa sổ. Tối đa một chi tiết Memphis mỗi vùng.
- **Logo:** `wondersound-white.svg` trên header (nền navy rất tối → bản trắng thuần, theo quy tắc chọn logo), cao ≥ 28 pt trong app, không đổi màu, không kéo giãn. Màn Logo (L) trên màn chiếu dùng cùng file, căn giữa, nền navy.

## 6. Quyết định của Claude (người dùng có thể sửa)

- Bàn điều khiển nền tối navy (lý do ở §5.9).
- Show là một thư mục chứa `show.json` + `media/`; mặc định chép file, có tuỳ chọn liên kết.
- Mặc định chuyển cảnh: mờ chồng 1 s; mặc định "chạy xong": đứng ở khung cuối (an toàn nhất — không bao giờ tự nhảy sang thứ chưa định).
- Có chế độ Diễn khoá chỉnh sửa.
- Màn Logo dùng logo Wondersound trắng trên navy.
- Tên app tạm: **WS Show**.
- **Bấm cue ở chế độ Chỉnh sửa = chọn để sửa, không lên màn chiếu.** Muốn chạy thật thì bấm nút ▶ trên thẻ cue (hoặc phím số / GO). Ở chế độ Diễn, bấm cue = chạy ngay. Lý do: dàn kịch bản lúc khán giả đã ngồi mà lỡ tay bấm thì không lộ nội dung.
- **"Sang cue kế" = đi theo con trỏ KẾ TIẾP đang hiện trên màn** (mặc định là cue ngay sau; nếu người vận hành đã dời bằng ↑/↓ thì theo chỗ đã dời). Lý do: cái gì hiện trên màn là cái sẽ chạy — không bất ngờ.
- **"Quay lại vòng lặp trước" = tiếp tục từ chỗ đã dừng.** Vòng lặp bị tạm dừng (không chạy ngầm) khi cue 1 lần chiếm màn, rồi mờ vào lại từ vị trí cũ. Giữ tối đa 1 vòng lặp tạm dừng → không tốn RAM.
- **Thông báo / hộp thoại của app khác:** app không tự tắt được (macOS không cho). Thay vào đó, bảng "Kiểm tra trước giờ diễn" nhắc: bật Không làm phiền (Focus), màn Mac là màn chính, không bật mirroring, sạc đã cắm.
- **App lỗi giữa chừng:** lưu trạng thái đang chạy (cue, vị trí, nhạc) mỗi khi đổi. Mở lại app → màn chiếu lên ngay nền đen, bàn điều khiển hỏi "Chạy tiếp cue X từ 01:23?" — không tự chạy. (Khoảng vài giây desktop lộ ra lúc app chết là không tránh được.)

## 7. Để lại cho người làm (builder)

- Cơ chế lặp liền mạch (composition, AVQueuePlayer, …) — miễn đạt "không chớp đen".
- Cấu trúc code, cách chia module, cách đóng gói `.app` bằng SPM + script.
- Cách hiển thị logo SVG (chuyển sang PDF/PNG lúc build hay render).
- Chi tiết layout pixel, icon, animation nhỏ trên bàn điều khiển.
- Cách tạo thumbnail.

## 8. Đường cho Windows (sau này)

- `show.json` là JSON thuần, đường dẫn tương đối `media/…`, không chứa thứ riêng của macOS (bookmark, alias) trừ trường tuỳ chọn cho file liên kết → bản Windows đọc được cùng show.
- Có `"formatVersion": 1` trong `show.json` để nâng cấp về sau.
- Khuyến nghị dùng video H.264/HEVC mp4 (chạy được cả hai nền tảng); ProRes chỉ chắc chạy trên Mac.

## 9. Bổ sung sau audit độc lập (2026-12-20)

**Build:** `swift build` (SwiftPM) hỏng trên máy này do file sót từ Swift 5.10 cũ trong Command Line Tools. → Build bằng `swiftc` qua script (không SwiftPM), tự đóng `.app`, chép font + logo vào `Contents/Resources`. Không dùng `#Preview`. Logo SVG tải trực tiếp được, không cần chuyển đổi.

**Nội dung cue:** một cue chỉ chứa **toàn video** hoặc **toàn hình** (không trộn). Video nhóm khác kích thước/fps/xoay được chuẩn hoá khi ghép vòng lặp. Kiểm tra trước giờ diễn cảnh báo codec không giải mã phần cứng được.

**Nạp sẵn:** cue KẾ TIẾP luôn được nạp sẵn ở lớp chờ. Bấm thẳng cue chưa nạp → giữ khung cũ tới khi khung đầu cue mới sẵn sàng rồi mới mờ. Ảnh lớn thu nhỏ về độ phân giải màn ra.

**Bảng trạng thái:**
- GO trong lúc đang chuyển cảnh → hoàn tất chuyển cảnh ngay rồi chạy cue kế. Bỏ qua bấm lặp trong 400 ms.
- Tự sang cue kế khi hết clip cũng "dùng" con trỏ KẾ TIẾP (không nhảy 2 cue khi trùng với GO).
- Bấm cue đang chạy → không làm gì.
- Sau khi chạy cue bất kỳ, KẾ TIẾP = cue ngay sau cue đó.
- "Vòng lặp trước" = cue Lặp chạy gần nhất theo thời gian; chưa có → về màn đen.
- Một cue 1 lần nối cue 1 lần trong khi vòng lặp đang tạm dừng → 3 player (2 lớp A/B + 1 vòng lặp tạm dừng).
- Một hình đứng một mình mặc định = Lặp (đứng mãi).

**Màn đen / Logo:** là lớp hình phủ lên trên (Logo trên Màn đen); cue vẫn chạy bên dưới, GO không tắt chúng. Tiếng video khi Màn đen: theo cài đặt, mặc định tắt tiếng. "Chạy xong → Logo" = bật lớp Logo.

**Nhạc nền:** mức = tổng × âm lượng người chỉnh × mức hạ của cue đang trên màn (kể cả vòng lặp quay lại). Mọi lần mờ bắt đầu từ mức hiện tại. "Tắt dần" = mức 0 nhưng bài vẫn chạy. Phím N độc lập.

**Màn ra:** Ở chế độ Diễn, chuột chạm vào màn ra thì bị đẩy về màn Mac. Rút HDMI → đóng ngay cửa sổ màn ra (không bao giờ đè lên màn Mac); cắm lại → gắn lại theo ID màn. Cửa sổ hiện trên mọi Space, trên mức screensaver. Chặn App Nap + chặn tắt màn hình.

**Âm thanh mất thiết bị:** app tự theo dõi thay đổi thiết bị và tự xử lý; **mặc định khi mất thiết bị = tắt tiếng + báo động đỏ** (không ra loa Mac, không bao giờ ra TV). Nhạc nền dùng cùng loại player để định tuyến giống nhau.

**Chống lỡ tay:** phím tắt xử lý tập trung, bỏ qua khi đang gõ chữ. Chế độ Diễn: ⌘Q/⌘W/⌘H hỏi xác nhận; M phải giữ 1 giây mới tắt tiếng tổng.

**Kiểm tra trước giờ diễn thêm:** ổ đĩa gần đầy, Low Power Mode, tần số quét màn ra (video 25/50 fps trên màn 60 Hz sẽ hơi giật), file liên kết trên ổ ngoài (lưu thêm bookmark), hot corners / Mission Control.

**Cắt bớt:** bỏ "trộn bài", bỏ "Lấp đầy" theo cue (để sau), bỏ dải màu Memphis 12 ô (hắt sáng trong phòng tối). RAM < 150 MB là mục tiêu đo, không phải tiêu chí đạt.
**Thêm:** "Xem thử" riêng trong preview (không lên màn chiếu) ở chế độ Chỉnh sửa; đếm ngược thời gian còn lại ngay trên nút GO.

**Thương hiệu (sửa §5.9):** nền navy toàn bàn điều khiển là **lệch có chủ đích** so với guideline (guideline thiên nền sáng) vì phòng tối. Chỉ giữ bóng lệch Memphis cho thẻ cue, bỏ dải 12 ô. KẾ TIẾP dùng **khối xanh đặc + chữ trắng** (viền xanh trên navy không đủ tương phản). LIVE = **cam `#f97316`**, lỗi = **coral `#ff4757`**. Font là variable font — gọi theo tên họ + độ đậm; kiểm tra Bricolage ở cỡ chữ nhỏ.

## 10. Sửa theo người dùng (2026-12-20) — thay §5.3, §5.8, §5.9 nơi mâu thuẫn

### 10.1 Kịch bản = các dòng (Phần), mỗi dòng nhiều ô

- Kịch bản là danh sách **dòng**, mỗi dòng = một **Phần** (Phần 1, Phần 2…), có tên.
- Trong dòng là các **ô** xếp ngang theo thứ tự (mỗi ô = 1 video hoặc 1 hình, có thumbnail). Dòng nhiều ô thì **xuống hàng trong cùng dòng** (không cuộn ngang) để thấy được nhiều ảnh.
- **Cụm:** chọn nhiều ô liền nhau → "Gom cụm" → có **viền bao quanh** các ô đó. Cụm là một đơn vị chạy (vd. video 1 + video 2 lặp chung). Cụm chỉ toàn video hoặc toàn hình (§9).
- Mỗi **ô lẻ** hoặc **cụm** = một **cue** với các thuộc tính ở §5.3 (lặp/1 lần, chuyển cảnh, chạy xong thì…, âm lượng, nhạc nền).
- **GO** đi lần lượt: cue kế trong dòng → hết dòng thì sang ô/cụm đầu của dòng sau. Bấm ô/cụm bất kỳ = chạy nó (theo luật chế độ Diễn/Chỉnh sửa ở §6). Phím số 1…9 = nhảy tới **đầu Phần** 1…9.
- Kéo thả ô giữa các dòng, kéo thả thứ tự dòng (chế độ Chỉnh sửa).

### 10.2 Cụm hình: chế độ Dừng (bấm mới chuyển)

- Cụm hình có 2 cách chạy: **Tự chuyển** sau X giây (lặp hoặc không) / **Dừng — bấm mới chuyển**.
- Ở chế độ Dừng: mỗi hình đứng yên vô hạn; **GO / → sang hình kế, ← lùi hình trước**, hết cụm thì GO sang cue kế. Dùng cho phần câu hỏi, quiz, slide thuyết trình.
- Chuyển giữa các hình: theo kiểu chuyển cảnh của cụm (mặc định mờ chồng 0,5 s).

### 10.3 Nhập PDF

- Kéo PDF vào → app **tự tách từng trang thành hình** (render bằng PDFKit có sẵn của macOS, theo độ phân giải màn ra, lưu PNG vào `media/`), tạo sẵn **một dòng mới gồm 1 cụm hình chế độ Dừng**, tên dòng = tên file PDF.
- Tỉ lệ trang khác màn → viền đen (giữ tỉ lệ).

### 10.4 Bố cục bàn điều khiển (thay §5.8)

```
┌──────────────────────────────────────────────┬──────────────────────────────┐
│ wondersound  Gala 2026   [Chỉnh sửa|● DIỄN]  │  Màn ra: LG HDMI ●           │
├──────────────────────────────────────────────┼──────────────────────────────┤
│ KỊCH BẢN                                     │ ĐANG CHIẾU                   │
│ Phần 1 · Đón khách                           │ ┌──────────────────────────┐ │
│  ┏━━━━━━━━━━━━━━━━━━┓                         │ │                          │ │
│  ┃[video1][video2] ┃ LẶP                     │ │   preview màn chiếu      │ │
│  ┗━━━━━━━━━━━━━━━━━━┛                         │ │                          │ │
│ Phần 2 · Khai mạc                            │ └──────────────────────────┘ │
│  [clip5] 1 lần → [clip6]                     │ Phần 1 · cụm 1 · 00:12/00:30 │
│ Phần 3 · Quiz (quiz.pdf)  DỪNG               │ KẾ TIẾP: Phần 2 · clip5      │
│  ┏━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┓   │ ┌──────────────────────────┐ │
│  ┃[p1][p2][p3][p4][p5][p6][p7][p8][p9]   ┃   │ │  GO (Space)   còn 0:18   │ │
│  ┃[p10][p11][p12]                        ┃   │ └──────────────────────────┘ │
│  ┗━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┛   │ [◀ Lùi] [Màn đen B] [Logo L] │
│ [+ Thêm phần]                                │                              │
├──────────────────────────────────────────────┴──────────────────────────────┤
│ THƯ VIỆN [clip1][clip2]…[nhac1] [+ Thêm file/PDF]                           │
│ 🔊 Video ──●── 80% [M]   ♪ Nhạc nền ▶ "Song A" ──●── 40% [⏭][N]             │
│ Ra: Video → USB Audio ●   Nhạc → USB Audio ●   [Thử tiếng]                  │
└─────────────────────────────────────────────────────────────────────────────┘
```

- Trái (~60%): kịch bản. Phải (~40%): màn chiếu preview + KẾ TIẾP + GO + Lùi/Màn đen/Logo. Dưới: thư viện + âm thanh.
- Ô đang chiếu: viền cam LIVE; cue kế tiếp: khối/viền xanh đặc.

### 10.5 Giao diện tối (thay màu nền §5.9)

- **Nền: gradient đen → xám** (vd. `#0b0c0e` → `#2a2d33`), các vùng phụ xám nhạt hơn một bậc thay vì kẻ viền.
- Giữ từ Wondersound: font Bricolage Grotesque / Nunito, logo `wondersound-white`, màu nhấn (xanh `#1352d8` cho KẾ TIẾP/GO, cam `#f97316` LIVE, coral `#ff4757` lỗi, vàng `#ffb700` cảnh báo, xanh lá `#04a33e` sẵn sàng), bo góc 20 px, bóng lệch Memphis cho ô/cụm đang chạy.
- Màn Logo trên màn chiếu: nền đen, logo `wondersound-white` căn giữa.

### 10.6 Tab + Phần có tên (người dùng duyệt 2026-12-20)

- Phía trên khung kịch bản có **thanh tab**; mỗi tab = một kịch bản con có **tên** (vd. "Đón khách", "Lễ chính", "Tiệc tối", "Dự phòng"). Thêm / đổi tên / xoá / kéo sắp xếp tab ở chế độ Chỉnh sửa.
- Trong mỗi tab là các **Phần có tên** (§10.1); đổi tên bằng bấm đúp vào tiêu đề. Phần có thể thu gọn/mở rộng.
- GO và phím số chỉ chạy trong **tab đang mở**. Đổi tab không làm gián đoạn thứ đang chiếu; KẾ TIẾP chuyển sang đầu tab mới chỉ khi người dùng bấm một ô trong tab đó.
- Tab đang có nội dung LIVE có chấm cam trên tên tab.

**Trạng thái: thiết kế đã được người dùng duyệt.**

## 11. Âm thanh trên kịch bản (người dùng bổ sung 2026-12-20) — thay §5.5

### 11.1 Âm thanh từng ô video

- Mỗi ô video trên kịch bản hiện sẵn **icon loa + % âm lượng** ngay trên thumbnail. Bấm icon = bật/tắt tiếng gốc; kéo/scroll trên icon (hoặc trong bảng thuộc tính) = chỉnh 0–100%.
- Thiết lập này thuộc **ô trong kịch bản** (cùng 1 video đặt ở 2 chỗ có thể khác âm lượng).
- **Mặc định cho ô mới** đặt trong Cài đặt show: "Tiếng gốc video mới: Bật / Tắt" + "Âm lượng mặc định: X%" (mặc định Bật, 100%).
- Âm lượng cue (§5.3) bỏ — thay bằng âm lượng từng ô. Ô hình không có loa.

### 11.2 Dòng nhạc nền dưới mỗi Phần

- Dưới mỗi Phần có một **dòng nhạc nền** (thu gọn thành nút "+ Nhạc nền" nếu chưa có). Kéo file nhạc vào dòng này; nhiều bài thì phát nối tiếp.
- Điều khiển trên dòng: **▶/⏸**, **1 lần / Lặp**, **thanh âm lượng**, **tắt tiếng**, **⏭ bài kế**, công tắc **"Tự phát khi vào phần"** (mặc định bật).
- **Luật chạy:**
  - Vào một Phần có nhạc nền (bất kỳ ô nào của phần đó được chạy) + "Tự phát" bật → nhạc của phần trước mờ ra, nhạc phần này mờ vào (2 s). Đang phát đúng nhạc phần này rồi thì không phát lại.
  - Vào Phần **không có** dòng nhạc → **giữ nguyên** nhạc đang phát (nhạc chảy qua nhiều phần).
  - Muốn dừng nhạc ở một phần: thêm dòng nhạc rỗng với "Dừng nhạc khi vào phần".
  - 1 lần: hết bài cuối thì im; Lặp: quay lại bài đầu.
- Hạ nhạc theo cue (§5.3 "Nhạc nền khi cue chạy") vẫn giữ, nhân lên trên âm lượng dòng nhạc.
- Thanh dưới cùng còn: tên bài đang phát + thuộc phần nào, **âm lượng tổng nhạc nền**, N (phát/tạm dừng), ⏭. Không còn playlist chung.

## 12. Nút khẩn cấp (người dùng bổ sung 2026-12-20)

Khu **KHẨN CẤP** luôn hiện ở cột phải (nổi bật ở chế độ Diễn), mỗi nút một cú bấm, có trạng thái sáng khi đang bật:
- **Màn đen** (B) · **Logo** (L) — như §9.
- **Nền dự phòng** — cue do người dùng chọn trước (chuột phải ô/cụm → "Đặt làm nền dự phòng"); bấm là chuyển ngay (mờ 0,3 s), bỏ qua debounce. Chưa đặt → dùng Logo.
- **Tắt hết tiếng** — tắt ngay video + nhạc nền (bấm lại để mở). Nút trên màn hình không cần giữ (phím M vẫn giữ 1 s).
- **Dừng nhạc nền** — mờ nhạc ra trong 0,5 s.
- **Tạm dừng / Tiếp tục video** — đứng hình tại chỗ.
