# Lộ trình phát triển Sakura Guitar (Phases 9–13)

Tài liệu này hoạch định các giai đoạn tiếp theo dựa trên hiện trạng mã nguồn sau **Phase 7–8**: ứng dụng iOS/iPadOS 17+ (Swift 5, SwiftUI, gói `.app` ~`79 MB`), 43 bài học (9 điệu quạt, 12 bài hát phạm vi công cộng đạt `12/12 PASS` ở `Tools/melody_check`), ba mô hình dữ liệu tổng hợp (`TabSymbols.mlmodel`, `MusicSymbols.mlmodel`, `placement-model.json`, `review-model.json`), và bộ kiểm thử CLI `./Tools/run_checks.sh`.

---

## Phase 9 — Kiểm chứng với người dùng thật (`Effort: M`)

- **Mục tiêu**: Đưa bản build thực tế tới người học guitar qua TestFlight, thu thập dữ liệu sử dụng thực (có đồng ý rõ ràng) để hiệu chỉnh mô hình và hoàn thiện hồ sơ quyền riêng tư App Store.
- **Lý do**: Cả `TabSymbols.mlmodel` (3.000 dải tổng hợp), `placement-model.json` (40.000 người học IRT giả lập) và `review-model.json` (800 người học giả lập) đều chưa được kiểm chứng trên ảnh chụp thực tế và hành vi người dùng thật; 12 bài hát mới kiểm định tự động về cao độ/nhịp chứ chưa đánh giá trải nghiệm bấm đàn thực tế.
- **Công việc chính**:
  - Phát hành **TestFlight beta** (nhóm 20–50 người học từ mới bắt đầu tới trung cấp).
  - Thêm luồng **opt-in** gửi ảnh tab/sheet chụp thực tế để lập tập benchmark ảnh thật và fine-tune `TabSymbols.mlmodel`.
  - Hỗ trợ xuất/gộp log thực tế (`Application Support/SakuraGuitar/review-events.jsonl` và `placement-results.jsonl`) để huấn luyện lại `review-model.json` (`Tools/review/train.py`) và `placement-model.json` (`Tools/placement/train_placement.py --real`).
  - Tổ chức nghe kiểm tra và đánh thử (play-test) trực tiếp 12 bài hát trên đàn acoustic/classical để tinh chỉnh thế bấm, tempo và ngón gảy `p-i-m-a`.
  - Bổ sung **Privacy Manifest** (`PrivacyInfo.xcprivacy`) khai báo API `UserDefaults` / file timestamps, rà soát `NSMicrophoneUsageDescription` trong `Info.plist`.
- **Phụ thuộc**: Hoàn tất Phase 8; tài khoản Apple Developer & TestFlight.
- **Tiêu chí thành công**: ≥ 30 tester hoàn thành lộ trình tuần đầu; `TabSymbols` đạt `F1 ≥ 0.90` trên ≥ 100 ảnh chụp thật; `review-model.json` giữ chênh lệch AUC train–test `< 0.02` và vượt heuristic trên log thật; `PrivacyInfo.xcprivacy` vượt kiểm tra App Store Connect.

---

## Phase 10 — Âm thanh (`Effort: L`)

- **Mục tiêu**: Nâng cấp khả năng nghe hợp âm, nhận diện chiều quạt và thay âm thanh tổng hợp bằng mẫu âm đàn guitar thật.
- **Lý do**: Hiện `PlayAlongScorer` chấm hợp âm chỉ dựa trên `isOnset` (không phân biệt hợp âm đúng/sai khi quạt); chưa phát hiện chiều quạt (`↓`/`↑`) hay độ lệch nhịp từng cú quạt; `PracticeSound.guitar` dùng tổng hợp sóng điều hoà nên âm sắc chưa tự nhiên.
- **Công việc chính**:
  - Xây dựng bộ nhận diện hợp âm đa âm (**polyphonic chroma / pitch-class template**) cho bài quạt dây (`chords`, `strum-styles`), đối chiếu với `PlayChordGroup.pitchClasses`.
  - Bổ sung phân tích **strum-direction** (độ dốc năng lượng/phổ từ dây trầm lên cao vs. cao xuống trầm) và độ chính xác **onset timing** theo mẫu tiết tấu của từng điệu quạt.
  - Thu âm hoặc tích hợp bộ mẫu đàn guitar **CC0 / tự thu** (acoustic & classical, từng dây/phím hoặc multi-sample theo vùng phím) thay cho `PracticeSound` tổng hợp, kèm bộ suy giảm tự nhiên.
- **Phụ thuộc**: Phase 9 (thu thập dữ liệu âm thanh môi trường thực từ thiết bị).
- **Tiêu chí thành công**: Nhận diện đúng ≥ 90% hợp âm mở cơ bản (`Em`, `Am`, `C`, `G`, `D`, `Dm`, `E`, `A`) trong phòng yên tĩnh; phân biệt hướng quạt `d`/`u` ≥ 85%; độ trễ chấm điểm < 40 ms; bộ mẫu âm giữ tổng kích thước `.app` trong ngân sách mục tiêu.

---

## Phase 11 — Nội dung (`Effort: M`)

- **Mục tiêu**: Mở rộng kho bài hát có kiểm định giai điệu, bổ sung kỹ thuật nâng cao (hợp âm chặn, chạy âm giai, luyện nghe) và kho bài hát truyền thống Việt Nam.
- **Lý do**: Hiện mới có 1 bài hợp âm chặn (`strum-f-barre`), chưa có chuyên đề âm giai/ứng tác hay luyện nghe (ear training), và chưa có bài **dân ca Việt Nam** nào có nguồn tham chiếu kiểm chứng.
- **Công việc chính**:
  - Bổ sung các étude guitar cổ điển phạm vi công cộng từ Mutopia/IMSLP (Carcassi Op. 60, Fernando Sor Op. 35/60, Mauro Giuliani Op. 100) và dân ca Việt Nam (chỉ thêm khi có bản ký âm/nguồn đối chiếu xác thực) qua `Tools/melody_check/check_melodies.py`.
  - Tạo chuyên đề mới cho **hợp âm chặn (Barre Chords)** (dáng E-shape, A-shape, chuyển thế), **âm giai & ứng tác (Scales & Improvisation)** (Pentatonic, Major/Minor thế bấm đầu) và **luyện nghe (Ear Training)** (nhận diện quãng, hợp âm trưởng/thứ qua `PracticeSound`).
  - Nâng cấp `build_curriculum.py` và `stages` để lồng ghép các chuyên đề mới vào lộ trình 60/90 ngày.
- **Phụ thuộc**: Phase 9 (phản hồi độ khó từ người dùng thật); duy trì cổng `Tools/melody_check` (`pitch ≥ 0.90`, `rhythm ≥ 0.75`, `key ≥ 0.90`) và `Docs/CONTENT_LICENSES.md`.
- **Tiêu chí thành công**: ≥ 10 étude/bài mới đạt `100% PASS` trên `melody-report.json` và kiểm tra bản quyền; có đầy đủ thẻ lý thuyết, bài trắc nghiệm và bài thực hành cho 3 chuyên đề mới; `./Tools/run_checks.sh` `PASS`.

---

## Phase 12 — Gắn kết (`Effort: M`)

- **Mục tiêu**: Tăng tỷ lệ quay lại luyện tập hằng ngày qua Widget màn hình chính, thành tích, báo cáo tuần và đồng bộ tiến độ giữa iPhone và iPad.
- **Lý do**: Ngọn lửa chuỗi ngày (`StreakFlame`, `WarmupStore`) và tiến độ học (`@AppStorage`, `ProgramPlan`, `ImportedTabStore`) hiện chỉ tồn tại cục bộ trong app trên từng máy, chưa đồng bộ giữa iPhone và iPad và chưa hiển thị ra ngoài màn hình chính.
- **Công việc chính**:
  - Thêm **WidgetKit streak-flame widget** (Small/Medium + Lock Screen) dùng App Group chia sẻ `WarmupStore.loadSummary()` để nhắc giữ lửa hằng ngày.
  - Xây dựng hệ thống **thành tích (Achievements)**, **báo cáo tuần (Weekly Report)** tổng hợp phút tập/độ chính xác, và **nhắc lịch thông minh (Smarter Reminders)** thích ứng theo giờ hay tập và nguy cơ đứt chuỗi.
  - Đồng bộ tiến độ (`guitar.completed.v1`, `guitar.skills.v1`, `ProgramPlan`, `warmup.v1`, `ImportedTabStore`) qua **iCloud / CloudKit** (hoặc `NSUbiquitousKeyValueStore` + CloudKit private DB cho file nhập) giữa iPhone và iPad.
- **Phụ thuộc**: Phase 8 (giao diện iPad hoàn chỉnh), tài khoản Apple Developer có capability App Groups & iCloud.
- **Tiêu chí thành công**: Widget cập nhật trạng thái lửa tắt/sáng trong vòng 15 phút sau khi hoàn thành `Ôn bài cũ`; đồng bộ hoàn chỉnh giữa iPhone & iPad không mất dữ liệu khi xung đột thiết bị (merge max streak / union completed IDs); tỷ lệ giữ chân D7 trong TestFlight tăng ≥ 15% so với Phase 9.

---

## Phase 13 — Phát hành (`Effort: L`)

- **Mục tiêu**: Tối ưu kích thước ứng dụng, chuẩn hoá quy trình kiểm thử/CI, hỗ trợ đa ngôn ngữ và hoàn thiện tài sản phát hành App Store.
- **Lý do**: Hai model Core ML (`TabSymbols.mlmodel` 32.5 MB + `MusicSymbols.mlmodel` 32.3 MB) đẩy gói `.app` lên `79 MB`; dự án mới có CLI script `./Tools/run_checks.sh` (chưa có `XCTest` target hay GitHub Actions CI) và chỉ hỗ trợ tiếng Việt.
- **Công việc chính**:
  - Lượng tử hoá (**quantize**) `TabSymbols.mlmodel` và `MusicSymbols.mlmodel` sang **FP16 / INT8** bằng `coremltools`, đưa tổng dung lượng `.app` xuống **`< 40 MB`** mà giữ độ lệch `mAP50 < 0.01`.
  - Thiết lập **GitHub Actions CI** tự động chạy `./Tools/run_checks.sh`, `check_melodies.py --no-wav` và `xcodebuild` (iPhone + iPad) trên mỗi PR.
  - Bổ sung **XCTest target** trong Xcode bao phủ `Core/`, `TabOMR/`, `OMR/`, và UI smoke tests cho luồng ôn bài/nhập tab.
  - Thực hiện **kiểm toán khả năng tiếp cận (Accessibility Audit)**: nhãn VoiceOver đầy đủ cho cần đàn/tab/lửa chuỗi ngày, hỗ trợ Dynamic Type (tới AX3) không vỡ layout.
  - Bổ sung **bản địa hoá tiếng Anh (English localization)** qua String Catalog (`Localizable.xcstrings`) cho toàn bộ UI & `TutorScript`.
  - Chuẩn bị tài sản **App Store**: ảnh chụp màn hình iPhone/iPad, video xem trước, mô tả, chính sách quyền riêng tư và trang hỗ trợ.
- **Phụ thuộc**: Phases 9–12 ổn định tính năng và cấu trúc dữ liệu.
- **Tiêu chí thành công**: Kích thước `.app < 40 MB`; CI xanh 100% trên mọi commit; `XCTest` pass không flakiness; đạt kiểm tra Accessibility Inspector (0 cảnh báo tap target < 44pt hoặc thiếu label); sẵn sàng nộp duyệt App Store.

---

## Rủi ro & quyết định cần chủ sản phẩm

| Chủ đề | Phương án & Đánh đổi | Rủi ro chính | Quyết định cần chốt |
| --- | --- | --- | --- |
| **Kiếm tiền (Free vs. Freemium)** | **Free hoàn toàn** (mở rộng người dùng nhanh, phù hợp portfolio/cộng đồng) vs. **Freemium** (miễn phí lộ trình cơ bản & lên dây; gói Pro mở kho bài hát/étude, nhập ảnh/PDF không giới hạn và CloudKit). | Khoá tính năng cốt lõi quá sớm làm giảm tệp TestFlight; miễn phí toàn bộ nhưng gánh chi phí thu âm/server sau này. | Chốt mô hình ngay trước Phase 9 để thiết kế ranh giới paywall và không gây bất ngờ cho người dùng beta. |
| **Thu thập dữ liệu & Đồng ý (Consent)** | **100% cục bộ (offline-first)** mặc định vs. **Opt-in chia sẻ log ẩn danh** (`review-events.jsonl`, `placement-results.jsonl`) & ảnh tab tự chọn để huấn luyện lại model. | Gửi ảnh người dùng chụp có thể dính thông tin cá nhân/bản quyền tác phẩm; thiếu consent rõ ràng sẽ vi phạm App Review Guidelines. | Có bật kênh opt-in thu thập ảnh/log ở Phase 9 không, lưu ở đâu (CloudKit/S3), và cơ chế xoá dữ liệu người dùng. |
| **Phiên bản iOS tối thiểu** | **Giữ iOS 17+** (tận dụng `@Observable`, `ContentTransition`, Swift Charts, TipKit/Widget mới, mã nguồn gọn) vs. hạ xuống iOS 16 (chi phí viết lại state management lớn) hay nâng lên **iOS 18+** ở Phase 12–13. | Hạ xuống iOS 16 tốn effort L không cần thiết; nâng lên iOS 18 sớm sẽ loại bỏ các máy iPad/iPhone đời cũ còn dùng tốt. | Giữ **iOS 17+** làm baseline phát hành v1.0 cho cả iPhone và iPad. |
| **Ưu tiên danh mục bài hát** | **Cổ điển & Dân gian quốc tế PD** (nguồn Mutopia/IMSLP dồi dào, an toàn bản quyền) vs. **Dân ca & nhạc Việt Nam** (thu hút người dùng Việt mạnh hơn nhưng khó tìm bản ký âm PD chuẩn hoá và dễ vướng bản quyền hậu 1926). | Đưa bài hát phổ thông Việt Nam chưa rõ tình trạng bản quyền gây rủi ro pháp lý khi lên App Store. | Tỷ lệ ưu tiên trong Phase 11 (ví dụ: 70% étude cổ điển/quốc tế PD đã kiểm định + 30% dân ca Việt Nam có nguồn ký âm truyền thống xác thực). |
