# Sakura-Guitar

Ứng dụng học guitar đa nền tảng **iOS & iPadOS** (iOS 17+, Swift 5, SwiftUI) hoạt động hoàn toàn trên thiết bị (*offline*, xử lý âm thanh & Core ML cục bộ).

---

## Tính năng chính

- **Lên dây đàn (Classical & Acoustic)**
  - Cần đàn 3+3 tương tác theo loại đàn (đầu đàn cổ điển khoét rãnh / acoustic liền khối), chọn dây thủ công hoặc chế độ **AUTO**, hỗ trợ 7 hệ lên dây (Standard, Open G, Open D, DADGAD, Drop D/G…).
  - Thu âm micro phát hiện cao độ theo thời gian thực với đồng hồ kim lệch cent và âm chuẩn tham chiếu (`A4` tuỳ chỉnh `435–445 Hz`).
- **Giáo trình, Điệu quạt & Bài hát phạm vi công cộng**
  - **43 bài học**, **14 thẻ lý thuyết**, **13 bài trắc nghiệm**, **15 thế hợp âm**, chia theo các chuyên đề gồm **9 điệu quạt** (`pop`, `ballad`, `slowrock`, `valse`, `bolero`, `reggae`, `bossa`, `rumba`, `flamenco`), kỹ thuật fingerstyle (PIMA, Travis, móc dây/ép dây) và **12 bài hát** phạm vi công cộng (thế bấm ngăn `0–4`, kiểm định khớp bản gốc đối chiếu).
- **Chơi theo (Play-Along) chấm điểm micro**
  - Đường chạy 6 dây theo nhịp (`50% / 75% / 100%`), chế độ **Chờ / Nhịp**, hiển thị ngón bấm & chiều quạt `↓ / ↑`, chấm điểm `Perfect` / `Tốt` qua bộ phát hiện onset & cao độ.
- **Kiểm tra đầu vào & Lộ trình 60 / 90 ngày**
  - Bài đánh giá đầu vào gồm tự khai báo, trắc nghiệm và thu âm micro; model phân loại 4 trình độ (`placement-model.json`) khởi tạo năng lực ban đầu (`SkillTracker`) và sắp xếp lịch học theo ngày trong tuần đã chọn.
- **Ôn bài hằng ngày & Ngọn lửa chuỗi ngày**
  - Phiên ôn tập thích ứng **30 / 45 / 60 giây** trước bài mới và buổi lộ trình (`tabToFret`, `noteName`, `chordName`, `strumPattern`), điểm + thưởng combo, mục tiêu `min(4 + streakDays, 12)` câu đúng & độ chính xác `≥ 70%`, có tuỳ chọn **Bỏ qua** (`warmup.allowSkip`).
  - Lớp phủ **Ngọn lửa chuỗi ngày** (`StreakFlame` + `DailyStreakOverlay`) chuyển động bằng `TimelineView` & `Canvas` (hỗ trợ *Reduce Motion*), dải 7 ngày `T2…CN`, và huy hiệu cột mốc (`3/7/14/30/60/90/100`).
- **Gia sư giọng nói tiếng Việt**
  - `AVSpeechSynthesizer` ưu tiên giọng `vi-VN`, đọc giới thiệu bài, đếm nhịp quạt trong lúc đếm ngược `3-2-1` và tổng kết kết quả; tự chặn phát tiếng khi micro đang nghe.
- **Nhập Tab & Sheet nhạc từ ảnh / PDF (`Bài hát`)**
  - Nhận dạng **6 dòng TAB** bằng `TabSymbols.mlmodel` (`f0`…`f24`, `x`) kèm tự đảo màu nền tối (`meanLum < 110`) và ước lượng nhịp theo khoảng cách ngang.
  - Tự động nhận **khuông nhạc 5 dòng** (`MusicSymbols.mlmodel`) và chuyển sang thế bấm guitar tối ưu bằng quy hoạch động **Viterbi** (`FretMapper.tab`), hỗ trợ chỉnh từng nốt trên ảnh và đưa thẳng vào Luyện / Chơi theo.
- **Giao diện thích ứng iPhone & iPad**
  - iPhone giữ thanh tab 4 mục; iPad dùng `NavigationSplitView` sidebar kèm chip chuỗi ngày & bố cục nhiều cột.

---

## Cấu trúc mã nguồn

```text
Sakura Guitar/
├── Sakura Guitar/
│   ├── SakuraGuitarApp.swift         # Root NavigationSplitView (iPad) / TabView (iPhone) & route
│   ├── Core/                         # Logic thuần Foundation/CoreGraphics/Accelerate
│   │   ├── GuitarMusic.swift         # Tuning, Pitch, GuitarInstrument, GuitarLesson, LessonCredit
│   │   ├── Curriculum.swift          # Nạp giáo trình JSON & stages
│   │   ├── FretMapper.swift          # Thế bấm đầu & chuyển Sheet -> Tab bằng Viterbi
│   │   ├── PlayAlongScorer.swift     # Chấm điểm thời gian thực Play-Along
│   │   ├── PlacementModel.swift      # Logistic Regression 4 mức trình độ
│   │   ├── ProgramPlan.swift         # Lộ trình 60/90 ngày & session hằng ngày
│   │   ├── ReviewModel.swift         # Dự đoán xác suất nhớ lại (spaced-repetition)
│   │   ├── WarmupEngine.swift        # Engine ôn bài cũ & logic chuỗi ngày
│   │   ├── TutorScript.swift         # Câu thoại tiếng Việt (thuần Foundation)
│   │   ├── TabStaffFinder.swift      # Bộ lọc thung lũng + shear projection tìm 6 dòng tab
│   │   ├── TabAssembler.swift        # Gom cụm X, ước lượng nhịp & NMS
│   │   └── GuitarAudio.swift         # Thu âm, phát âm tham chiếu & đếm nhịp AVAudioEngine
│   ├── TabOMR/                       # Nhận dạng TAB Core ML & cầu nối SheetToTabConverter
│   ├── OMR/                          # Bộ nhận dạng khuông nhạc & đọc PDF nhiều trang
│   ├── MLModels/
│   │   ├── TabSymbols.mlmodel        # Create ML Object Detector (26 lớp: f0..f24, x)
│   │   └── MusicSymbols.mlmodel      # Create ML Object Detector khuông nhạc cổ điển
│   ├── Resources/
│   │   ├── guitar-curriculum.json
│   │   ├── placement-model.json
│   │   └── review-model.json
│   └── Views/                        # Màn hình SwiftUI (Learn, Program, Library, Warmup, Streak, Tutor, Tuner…)
├── Tests/                            # GuitarCoreChecks & các bộ kiểm tra tự động + Fixtures
├── Tools/                            # Script sinh giáo trình, train ML, kiểm định giai điệu & run_checks.sh
└── Docs/                             # Tài liệu kỹ thuật, huấn luyện model & bản quyền nội dung
```

---

## Tài liệu kỹ thuật & Đánh giá mô hình

Toàn bộ chi tiết kiến trúc, tập dữ liệu, quy trình huấn luyện, giới hạn mô hình và kiểm thử đều nằm trong thư mục `Docs/`:

| Tài liệu | Nội dung chính |
| --- | --- |
| [Docs/HANDOFF.md](Docs/HANDOFF.md) | Nhật ký kiến trúc, thay đổi mã nguồn, cờ Debug và kết quả kiểm chứng qua từng giai đoạn (Phases 1–7). |
| [Docs/TAB_OMR_TRAINING.md](Docs/TAB_OMR_TRAINING.md) | Huấn luyện `TabSymbols.mlmodel` trên 3.000 dải tab tổng hợp (21.154 ô vuông, 2.000 iterations): trên 200 ảnh test tổng hợp đạt **200/200 khuông**, **F1 = `0.9911`** (Light `0.9919`, Dark `0.9887`). |
| [Docs/REVIEW_MODEL.md](Docs/REVIEW_MODEL.md) | Mô hình gợi ý câu ôn với 4 tầng lọc nhiễu (L1–L4, phát hiện người học nhiễu L3 `P = 0.9701`, `R = 1.0000`) & chọn `LogReg(C=0.003)` qua `GroupKFold(5)` + 1-SE (`AUC = 0.7836`, `logLoss = 0.5596` so với heuristic `0.5913`, gap train–test `-0.0149`). |
| [Docs/PLACEMENT_MODEL.md](Docs/PLACEMENT_MODEL.md) | Logistic Regression 4 bậc trình độ từ 40.000 người học giả lập IRT (test 8.000 mẫu: `Accuracy = 0.8385`, `Macro-F1 = 0.8193`, `Within-one = 0.9999`). |
| [Docs/MELODY_QA.md](Docs/MELODY_QA.md) | Kiểm định tự động 12 bài hát với nguồn MIDI/score phạm vi công cộng (Mutopia / Wikipedia `oldid`), **12/12 PASS** (`pitch ≥ 0.972`, `rhythm ≥ 0.889`, `key = 1.000`). |
| [Docs/CONTENT_LICENSES.md](Docs/CONTENT_LICENSES.md) | Bảng tác giả, năm mất / truyền thống, cơ sở phạm vi công cộng (`public-domain`), bản soạn và nguồn đối chiếu cho toàn bộ 12 bài hát. |

> **Lưu ý về dữ liệu huấn luyện**: Các mô hình `TabSymbols.mlmodel`, `placement-model.json` và `review-model.json` hiện được huấn luyện trên dữ liệu **tổng hợp/giả lập** vì chưa có tập thu thập từ người dùng thật; ứng dụng lưu log cục bộ (`review-events.jsonl`, `placement-results.jsonl`) để phục vụ huấn luyện lại sau này.

---

## Kiểm thử & Build

```bash
# 1. Kiểm thử logic Core, Giáo trình, Warmup, Tutor, ReviewModel & Melody Gate (macOS CLI)
./Tools/run_checks.sh

# 2. Kiểm định giai điệu 12 bài hát (không tạo WAV)
Tools/.venv/bin/python Tools/melody_check/check_melodies.py --no-wav

# 3. Build Simulator iOS / iPadOS (Xcode 17+ / iOS 17+)
xcodebuild -project "Sakura Guitar.xcodeproj" \
  -scheme "Sakura Guitar" \
  -destination "generic/platform=iOS Simulator" \
  -derivedDataPath /tmp/sakura-dd \
  CODE_SIGNING_ALLOWED=NO build
```

---

## Ghi nhận nguồn mở & Bản quyền

- Giáo trình bài hát dùng giai điệu **phạm vi công cộng** (tác giả mất trước năm 1926 hoặc dân ca truyền thống), do nhóm tự biên soạn hợp âm/tab thế bấm đầu (xem [Docs/CONTENT_LICENSES.md](Docs/CONTENT_LICENSES.md)).
- Tham chiếu dữ liệu mô hình: [GuitarSet (CC BY 4.0)](https://doi.org/10.5281/zenodo.3371780).
