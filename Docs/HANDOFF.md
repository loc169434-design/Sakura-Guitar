# Sakura Guitar — Ghi chú bàn giao

## Phase 1 — Giáo trình v2, Schema v2 & Engine lõi (01/12/2026)

### Đã hoàn tất
- **Runner kiểm tra & Git**:
  - Tạo [Tools/run_checks.sh](Tools/run_checks.sh) biên dịch toàn bộ `Sakura Guitar/Core/*.swift` (trừ `GuitarAudio.swift`) cùng [Tests/GuitarCoreChecks.swift](Tests/GuitarCoreChecks.swift).
  - Thêm `.gitignore` loại trừ `Tools/.venv/`, `.build/`, `Tools/**/.build/`, `*.xcuserstate`, `xcuserdata/`, `**/__pycache__/`.
- **Schema v2 ([GuitarMusic.swift](Sakura%20Guitar/Core/GuitarMusic.swift), [PracticeSound.swift](Sakura%20Guitar/Core/PracticeSound.swift))**:
  - Mở rộng `TabEvent` thêm `stroke` (`"d"`/`"u"`) và `GuitarLesson` thêm `unit`, `skills`, `stage`.
  - `isValid` chấp nhận `schemaVersion` 1–2, tối đa 64 ô nhịp, 1.024 sự kiện, hỗ trợ thêm nhịp `3/4` và `6/8`.
  - Xoá `PracticePlan` cũ (sẽ thay bằng `ProgramPlan` ở Phase 4).
  - `PracticeSound.render` hỗ trợ quạt lên (`stroke == "u"`) với độ lệch dây từ dây 1 lên dây 6.
- **Bộ sinh giáo trình ([Tools/curriculum/build_curriculum.py](Tools/curriculum/build_curriculum.py))**:
  - Lưu 5 bài cũ tại [Tools/curriculum/legacy-lessons.json](Tools/curriculum/legacy-lessons.json) và xoá `guitar-lessons.json` khỏi `Resources/`.
  - Sinh [Sakura Guitar/Resources/guitar-curriculum.json](Sakura%20Guitar/Resources/guitar-curriculum.json): **22 bài học**, **8 thẻ lý thuyết**, **13 bài trắc nghiệm**, **15 hợp âm**, **5 chuyên đề**, **12 chặng lộ trình** và ngân hàng kiểm tra đầu vào (15 câu hỏi + 4 bài thu âm).
- **Engine thuần Foundation trong `Core/`**:
  - [Curriculum.swift](Sakura%20Guitar/Core/Curriculum.swift) (+ [CurriculumBundle.swift](Sakura%20Guitar/Views/CurriculumBundle.swift) trong `Views/`).
  - [FretMapper.swift](Sakura%20Guitar/Core/FretMapper.swift): ánh xạ cao độ sang thế bấm ưu tiên phím 0–4.
  - [QuizEngine.swift](Sakura%20Guitar/Core/QuizEngine.swift): sinh câu hỏi xác định theo `SplitMix64` cho toàn bộ 9 dạng quiz và 15 câu kiểm tra đầu vào.
  - [SkillTracker.swift](Sakura%20Guitar/Core/SkillTracker.swift): cập nhật thành thạo kỹ năng theo BKT (tối đa 10 lượt mỗi lần quan sát).
- **Kết nối app tạm thời**:
  - [SakuraGuitarApp.swift](Sakura%20Guitar/SakuraGuitarApp.swift) đọc `Curriculum.bundled()`.
  - [LearnGuitarView.swift](Sakura%20Guitar/Views/LearnGuitarView.swift) biên dịch không cần `PracticePlan`, hiển thị đủ 22 bài mới.

### Lệnh & Kết quả kiểm tra
- `./Tools/run_checks.sh`:
  - `PASS: curriculum, catalog, tuner, instruments, quiz, skills, fretmapper, coach, model integration, score timing, audio mix`
- Build Simulator (`iPhone 17`):
  - `xcodebuild -project "Sakura Guitar.xcodeproj" -scheme "Sakura Guitar" -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath /tmp/sakura-dd build` → `** BUILD SUCCEEDED **`, không có cảnh báo Swift.
- Ảnh chụp màn hình Simulator:
  - `p1_learn.png`, `p1_practice.png`, `p1_lesson.png` trong thư mục scratch.

## Phase 2 — Hub Học, Chuyên đề, Trắc nghiệm, Lý thuyết & Thư viện hợp âm (01/12/2026)

### Đã hoàn tất
- **Điều hướng `GuitarRoute` ([SakuraGuitarApp.swift](Sakura%20Guitar/SakuraGuitarApp.swift), [SkillStore.swift](Sakura%20Guitar/Views/SkillStore.swift))**:
  - Chuyển `NavigationStack` sang `GuitarRoute` (`.lesson`, `.playAlong`, `.unit`, `.drill`, `.theory`, `.chordLibrary`, `.placement`, `.session`, `.imported`), ẩn thanh tab khi đang mở màn hình con.
  - Hỗ trợ mở route trực tiếp trong Debug qua `-openRoute <kind>:<id>`.
  - Lưu tiến độ bài tập/lý thuyết/trắc nghiệm vào `guitar.completed.v1` và thành thạo kỹ năng `SkillTracker` vào `guitar.skills.v1`.
- **Bộ trực quan tái sử dụng (`Sakura Guitar/Views/Diagrams/`)**:
  - [FretboardView.swift](Sakura%20Guitar/Views/Diagrams/FretboardView.swift): cần đàn ngang (dây 1 ở trên), chấm khảm phím 3/5/7/9/12, ô bấm ≥ 44pt.
  - [ChordDiagramView.swift](Sakura%20Guitar/Views/Diagrams/ChordDiagramView.swift): sơ đồ thế bấm dọc 5 phím, `×`/`○`, số ngón, thanh chặn barre và nhãn phím gốc.
  - [TabSnippetView.swift](Sakura%20Guitar/Views/Diagrams/TabSnippetView.swift), [StaffNoteView.swift](Sakura%20Guitar/Views/Diagrams/StaffNoteView.swift), [RhythmView.swift](Sakura%20Guitar/Views/Diagrams/RhythmView.swift), [TheoryVisual.swift](Sakura%20Guitar/Views/Diagrams/TheoryVisual.swift).
- **Màn hình mới**:
  - [LearnGuitarView.swift](Sakura%20Guitar/Views/LearnGuitarView.swift): thẻ anh hùng **Tiếp tục**, lưới 2 cột gồm 5 chuyên đề (vòng tiến độ + biểu tượng nền) và thẻ **Thư viện hợp âm**.
  - [UnitView.swift](Sakura%20Guitar/Views/UnitView.swift): `PathNodeRow` timeline cho bài học, trắc nghiệm và lý thuyết.
  - [QuizView.swift](Sakura%20Guitar/Views/QuizView.swift): câu hỏi 2×2 và chạm cần đàn cho `noteToFret`, hiệu ứng đúng/sai, tổng kết sao và cập nhật `SkillTracker`.
  - [TheoryCardsView.swift](Sakura%20Guitar/Views/TheoryCardsView.swift): thẻ lý thuyết vuốt trang.
  - [ChordLibraryView.swift](Sakura%20Guitar/Views/ChordLibraryView.swift): lưới 15 hợp âm kèm sheet nghe mẫu quạt xuống.
  - [LessonPracticeView.swift](Sakura%20Guitar/Views/LessonPracticeView.swift): thêm nút chính **Chơi theo** (placeholder cho Phase 3).

### Lệnh & Kết quả kiểm tra
- `./Tools/run_checks.sh`: PASS.
- Build Simulator (`iPhone 17`): `** BUILD SUCCEEDED **`, không cảnh báo Swift.
- Ảnh chụp màn hình Simulator trong thư mục scratch: `p2_learn.png`, `p2_unit_chords.png`, `p2_drill_notes.png`, `p2_drill_staff.png`, `p2_drill_chords.png`, `p2_theory_tab.png`, `p2_chord_library.png`.

## Phase 3 — Chế độ Chơi theo (Note Highway) & Chấm điểm micro (01/12/2026)

### Đã hoàn tất
- **Chỉnh gọn Learn hub ([LearnGuitarView.swift](Sakura%20Guitar/Views/LearnGuitarView.swift))**:
  - Khi số chuyên đề lẻ, thẻ cuối (**Bài hát**) tự mở rộng hết chiều ngang dưới lưới 2 cột.
- **Độ lớn & phát hiện gảy ([GuitarAudio.swift](Sakura%20Guitar/Core/GuitarAudio.swift))**:
  - `PitchCapture` tính RMS của cửa sổ phân tích và truyền về `@MainActor`.
  - `GuitarAudio` theo dõi `level`, `onsets` và `lastOnsetTime` dựa trên ngưỡng thích ứng (`max(0.015, noiseFloor * 3)` với trễ 120 ms) và reset sạch trong `stop()`.
- **Bộ chấm điểm thuần Foundation ([PlayAlongScorer.swift](Sakura%20Guitar/Core/PlayAlongScorer.swift))**:
  - `PlayTrack(lesson:)` chuyển ticks sang beats, nhóm hợp âm nhiều nốt theo `chordID` và giữ thông tin ngón bấm/chiều quạt.
  - `PlayAlongScorer` chấm `perfect` (< 80 ms) / `good` (trong `[−150 ms, +250 ms]`) cho nốt đơn theo MIDI và nhóm hợp âm theo onset, hỗ trợ chế độ **Chờ** (không đánh lỡ khi chờ) và tính combo/độ chính xác/sao.
  - Đã thêm test `checkPlayAlongScorer` trong [Tests/GuitarCoreChecks.swift](Tests/GuitarCoreChecks.swift).
- **Giao diện Chơi theo ([PlayAlongView.swift](Sakura%20Guitar/Views/PlayAlong/PlayAlongView.swift), [SakuraGuitarApp.swift](Sakura%20Guitar/SakuraGuitarApp.swift))**:
  - Đường chạy 6 làn ngang trong `TimelineView` + `Canvas` duy nhất (dây 1 ở trên cùng), vạch chạm phát sáng mint, viên nốt hiển thị số phím và đuôi ngân, badge hợp âm + mũi tên quạt `↓`/`↑`, hiệu ứng hạt và chữ phản hồi (`Perfect`/`Tốt`), combo lửa khi ≥ 5.
  - Đếm ngược `3-2-1`, `PlayClock` hỗ trợ tốc độ `50%/75%/100%` và chế độ **Chờ / Nhịp**, tự chuyển sang chế độ **Xem** khi bị từ chối quyền micro, bảng cần đàn + hợp âm thu nhỏ bên dưới và bố cục ngang (`width > height`).
  - Kết nối `.playAlong(id)` trong `GuitarRoot` cập nhật `SkillTracker` và đánh dấu hoàn thành khi đạt ≥ 70%. Hỗ trợ `-demoHits YES` trong Debug.

### Lệnh & Kết quả kiểm tra
- `./Tools/run_checks.sh`:
  - `PASS: curriculum, catalog, tuner, instruments, quiz, skills, fretmapper, playalong, coach, model integration, score timing, audio mix`
- Build Simulator (`iPhone 17`): `** BUILD SUCCEEDED **`, không cảnh báo Swift.
- Ảnh chụp màn hình Simulator trong thư mục scratch: `p3_learn.png`, `p3_ode_1.png`, `p3_ode_2.png`, `p3_strum.png`. (Bỏ qua ảnh ngang vì `xcrun simctl` không hỗ trợ xoay Simulator qua CLI.)

## Phase 4 — Model ước tính trình độ, Kiểm tra đầu vào & Lộ trình 60/90 ngày (01/12/2026)

### Đã hoàn tất
- **Chỉnh sửa hiển thị Phase 3 ([FretboardView.swift](Sakura%20Guitar/Views/Diagrams/FretboardView.swift), [PlayAlongView.swift](Sakura%20Guitar/Views/PlayAlong/PlayAlongView.swift))**:
  - Thêm `rowHeight` cho `FretboardView` (`26pt` ở PlayAlong) để phần thanh tiến độ và `%` nằm gọn trong safe area; thêm dải header `26pt` và lọc nhãn hợp âm trùng liên tiếp + nền tối dưới chữ phản hồi trên đường chạy.
- **Huấn luyện model trình độ ([Tools/placement/train_placement.py](Tools/placement/train_placement.py), [Docs/PLACEMENT_MODEL.md](Docs/PLACEMENT_MODEL.md))**:
  - Tạo venv `Tools/.venv` (`numpy 2.5.5`, `scikit-learn 1.9.1`) và huấn luyện `LogisticRegression` đa lớp (4 mức) trên 40.000 người học giả lập theo IRT (`seed=2026`), xuất [Sakura Guitar/Resources/placement-model.json](Sakura%20Guitar/Resources/placement-model.json).
  - Chỉ số trên tập kiểm thử (8.000 mẫu): **accuracy = `0.8385`**, **macro-F1 = `0.8193`**, **within-one = `0.9999`**.
- **Model & Lộ trình thuần Foundation (`Core/`)**:
  - [PlacementModel.swift](Sakura%20Guitar/Core/PlacementModel.swift): chuẩn hoá `StandardScaler`, softmax dự đoán 4 mức và `initialMastery` khởi tạo `SkillTracker`.
  - [ProgramPlan.swift](Sakura%20Guitar/Core/ProgramPlan.swift): lộ trình 60/90 ngày, ngày tập trong tuần, `todaySession` (bài mới + ôn kỹ năng yếu + bài củng cố khi độ thành thạo chặng trước < 0.5), `behindCount`, `checkinDue` và `shortfall`.
  - Bổ sung `checkPlacementModel` (khớp 5 vector kiểm tra trong `1e-6`) và `checkProgramPlan` (kiểm tra lịch T2/T4/T6 = 39 buổi, bài củng cố, +1 bài cho 60 ngày) trong [Tests/GuitarCoreChecks.swift](Tests/GuitarCoreChecks.swift).
- **Giao diện Kiểm tra đầu vào & Lộ trình 60/90 ngày**:
  - [PlacementStore.swift](Sakura%20Guitar/Views/Placement/PlacementStore.swift), [PlacementTestView.swift](Sakura%20Guitar/Views/Placement/PlacementTestView.swift): 5 bước (giới thiệu, 3 câu hỏi tự khai báo, 15 câu quiz, 4 bài thu âm micro có đếm ngược/bỏ qua, kết quả ước tính trình độ + 6 thanh kỹ năng), lưu JSONL cục bộ và hỗ trợ xuất từ [SettingsSheet.swift](Sakura%20Guitar/Views/SettingsSheet.swift).
  - [ProgramReminders.swift](Sakura%20Guitar/Views/Program/ProgramReminders.swift), [ProgramSetupView.swift](Sakura%20Guitar/Views/Program/ProgramSetupView.swift), [ProgramView.swift](Sakura%20Guitar/Views/Program/ProgramView.swift), [SessionRunnerView.swift](Sakura%20Guitar/Views/Program/SessionRunnerView.swift), [WeeklyCheckinView.swift](Sakura%20Guitar/Views/Program/WeeklyCheckinView.swift).
  - Đổi tab giữa thành **Lộ trình** (`map.fill`) trong [SakuraGuitarApp.swift](Sakura%20Guitar/SakuraGuitarApp.swift), xoá `SelfPracticeView` cũ trong [LearnGuitarView.swift](Sakura%20Guitar/Views/LearnGuitarView.swift), thêm `onClose` cho `QuizView`, `TheoryCardsView`, `PlayAlongView` để chạy nối tiếp trong `SessionRunnerView`.

### Lệnh & Kết quả kiểm tra
- `./Tools/run_checks.sh`:
  - `PASS: curriculum, catalog, tuner, instruments, quiz, skills, fretmapper, playalong, placement, program, coach, model integration, score timing, audio mix`
- Build Simulator (`iPhone 17`): `** BUILD SUCCEEDED **`, không cảnh báo Swift.
- Ảnh chụp màn hình Simulator trong thư mục scratch: `p3_ode_2.png`, `p3_strum.png`, `p4_program_empty.png`, `p4_program_demo.png`, `p4_program_setup.png`, `p4_placement_intro.png`, `p4_placement_result.png`.

## Phase 5 — Đọc Tab / Sheet từ ảnh & PDF, Model Tab OMR & Thư viện Bài hát (01/12/2026)

### Đã hoàn tất
- **Chỉnh sửa nhãn kỹ năng ([ProgramView.swift](Sakura%20Guitar/Views/Program/ProgramView.swift))**:
  - Đổi nhãn `"strumming"` thành `"Quạt dây"`.
- **Sinh dữ liệu & huấn luyện `TabSymbols.mlmodel` ([Tools/TabOMRDataGen](Tools/TabOMRDataGen), [Tools/TabOMRTrain](Tools/TabOMRTrain), [Docs/TAB_OMR_TRAINING.md](Docs/TAB_OMR_TRAINING.md))**:
  - Tạo 3.000 dải tab tổng hợp (`seed = 501`, `--validation 0.12`, 26 lớp `f0`…`f24` và `x`, chiều cao `H = 11 * s`, bước cửa sổ `0.6H`) → 18.629 ô train / 2.525 ô validation, không rò rỉ dải nguồn (`validate_dataset.py`).
  - Train Create ML 2.000 vòng (3.191 s, `train mAP50 = 0.9876`, `validation mAP50 = 0.9873`). Chọn bản Final vòng 2000 (chỉ số đánh giá tổng hợp cao nhất trong 3 ứng viên 1500/1750/2000) đặt tại [Sakura Guitar/MLModels/TabSymbols.mlmodel](Sakura%20Guitar/MLModels/TabSymbols.mlmodel) (**SHA256**: `074ee4f4257ed4ee65afa49cc8666ea83ebb8f68b385296549baa4f7d1ed03c5`).
  - Đánh giá trên 200 dải test tổng hợp (`seed = 777`, `evaluate.swift`): tìm khuông **200/200 (100%)**, **Precision = 0.9870**, **Recall = 0.9953**, **F1 = 0.9911** (Light F1 = `0.9919`, Dark F1 = `0.9887`).
- **Pipeline Tab OMR thuần Foundation/CoreML (`Core/`, `TabOMR/`)**:
  - [TabStaffFinder.swift](Sakura%20Guitar/Core/TabStaffFinder.swift): tự đảo màu ảnh nền tối (`meanLum < 110`), bộ lọc thung lũng hai phía + quét đa góc nghiêng tìm 6 dòng tab (loại 5 dòng khuông nhạc).
  - [TabAssembler.swift](Sakura%20Guitar/Core/TabAssembler.swift): gắn dây theo dòng gần nhất (có bù độ nghiêng), gom cụm X trong `0.85 * s`, khử trùng IoU NMS `0.5`, ước lượng nhịp từ `medianGap` về `[1, 2, 4, 6, 8, 12, 16]` ticks, giữ `x` trên annotation cảnh báo mà không đưa vào sự kiện phát.
  - [TabSymbolDetector.swift](Sakura%20Guitar/TabOMR/TabSymbolDetector.swift): bộ chạy `VNCoreMLRequest` theo cửa sổ trượt (không phụ thuộc UIKit để dùng chung với `evaluate.swift`).
- **Port Sheet OMR & chuyển đổi Sheet → Tab ([OMR/](Sakura%20Guitar/OMR), [FretMapper.swift](Sakura%20Guitar/Core/FretMapper.swift), [SheetToTabConverter.swift](Sakura%20Guitar/TabOMR/SheetToTabConverter.swift))**:
  - Port bộ đọc sheet & [MusicSymbols.mlmodel](Sakura%20Guitar/MLModels/MusicSymbols.mlmodel) từ dự án Piano (gỡ `playbackEvents()`/`song()` khỏi `ScannedScore.swift`).
  - Bổ sung `FretMapper.tab(notes:tuning:preferOpen:)` tối ưu thế bấm qua quy hoạch động Viterbi và [SheetToTabConverter.swift](Sakura%20Guitar/TabOMR/SheetToTabConverter.swift) hỗ trợ dịch quãng 8 guitar (`-12` bán âm).
- **Tab Bài hát, Nhập ảnh/PDF & Màn hình kiểm tra ([Views/Library/](Sakura%20Guitar/Views/Library), [SakuraGuitarApp.swift](Sakura%20Guitar/SakuraGuitarApp.swift))**:
  - [ImportedTabStore.swift](Sakura%20Guitar/Views/Library/ImportedTabStore.swift), [ImportPipeline.swift](Sakura%20Guitar/Views/Library/ImportPipeline.swift), [LibraryView.swift](Sakura%20Guitar/Views/Library/LibraryView.swift), [TabImportView.swift](Sakura%20Guitar/Views/Library/TabImportView.swift), [ImportReviewView.swift](Sakura%20Guitar/Views/Library/ImportReviewView.swift).
  - Mở rộng `GuitarTab` thành 4 tab (`learn`, `program`, `library`, `tune`), hỗ trợ chọn tới 4 ảnh hoặc PDF 4 trang, lớp phủ khung tin cậy mint/vàng có phóng to, sửa từng nốt và chuyển thẳng sang **Luyện** hoặc **Chơi theo**.

### Lệnh & Kết quả kiểm tra
- `./Tools/run_checks.sh`: `PASS: curriculum, catalog, tuner, instruments, quiz, skills, fretmapper, playalong, placement, program, tabomr, coach, model integration, score timing, audio mix`.
- Build Simulator (`iPhone 17`): `** BUILD SUCCEEDED **`.
- Kích thước gói `.app` (`Sakura Guitar.app`): tăng từ **`9.1M`** (trước model) lên **`74M`** (đã gồm `TabSymbols.mlmodelc` và `MusicSymbols.mlmodelc`).
- Cờ Debug mới: `-startTab library`, `-importFixture <đường dẫn tuyệt đối tới ảnh>`.
- Kiểm thử trên 2 ảnh mẫu [Tests/Fixtures/tab-sample-light.png](Tests/Fixtures/tab-sample-light.png) (`28/28` nốt khớp, 1 nhận nhầm chữ `"A"` ở nhãn `TAB`, `F1 = 0.9825`) và [Tests/Fixtures/tab-sample-dark.png](Tests/Fixtures/tab-sample-dark.png) (`39/39` nốt khớp, `F1 = 1.0000`). Ảnh chụp Simulator trong scratch: `p5_library_empty.png`, `p5_import_light.png`, `p5_import_dark.png`, `p5_library_list.png`.
- **Giới hạn đã biết**: dữ liệu train/test là tổng hợp từ font hệ thống (chưa có ảnh chụp tay hoặc ảnh ngoài đời thật), trường độ tab ước lượng từ khoảng cách ngang, và nốt chặn tiếng `x` chỉ hiển thị ở màn hình kiểm tra (không phát âm thanh).

## Phase 6 — Giao diện iPad, Ôn bài hàng ngày, Gia sư giọng nói, Điệu quạt, Bài hát & Model gợi ý ôn tập (01/12/2026)

### Đã hoàn tất
- **Giáo trình Điệu quạt, Fingerstyle & Bài hát phạm vi công cộng ([build_curriculum.py](Tools/curriculum/build_curriculum.py), [guitar-curriculum.json](Sakura%20Guitar/Resources/guitar-curriculum.json), [SongCreditsView.swift](Sakura%20Guitar/Views/Songs/SongCreditsView.swift), [CONTENT_LICENSES.md](Docs/CONTENT_LICENSES.md), [ContentChecks.swift](Tests/ContentChecks.swift))**:
  - Mở rộng giáo trình lên **43 bài học** (giữ nguyên toàn bộ 22 bài gốc), **14 thẻ lý thuyết**, **13 bài trắc nghiệm**, **15 hợp âm**, thêm chuyên đề `strum-styles` (**Điệu quạt**, màu `teal`) với **9 bài điệu quạt** (`pop`, `ballad`, `slowrock`, `valse`, `bolero`, `reggae`, `bossa`, `rumba`, `flamenco`) và 4 thẻ lý thuyết gắn `TheoryVisual` hiện có.
  - Bổ sung 2 thẻ fingerstyle (`th-classical-stroke`, `th-travis`) và **12 bài hát** phạm vi công cộng (8 bài fingerstyle, 8–16 ô nhịp, thế bấm ngăn 0–4, nhạc sĩ mất trước năm 1926 hoặc dân ca truyền thống), phân bổ qua chặng `stages` 5–12; bổ sung màn hình [SongCreditsView.swift](Sakura%20Guitar/Views/Songs/SongCreditsView.swift) và bảng cấp phép [CONTENT_LICENSES.md](Docs/CONTENT_LICENSES.md).
- **Model dự đoán khả năng nhớ lại ([Tools/review/](Tools/review), [ReviewModel.swift](Sakura%20Guitar/Core/ReviewModel.swift), [review-model.json](Sakura%20Guitar/Resources/review-model.json), [REVIEW_MODEL.md](Docs/REVIEW_MODEL.md), [ReviewModelChecks.swift](Tests/ReviewModelChecks.swift))**:
  - Giả lập 800 người học (`seed = 2026`, 600 train / 200 test tách theo người học) và lọc 4 tầng (`L1`: 59.163 → 55.956; `L2`: → 54.000; `L3` MAD z-score: → 48.205, phát hiện 67/600 người học nhiễu với `P = 0.9701`, `R = 1.0000`; `L4`: → 48.203).
  - `GroupKFold(5)` theo người học + quy tắc 1-SE chọn `LogReg(C=0.003)` (`CV logLoss = 0.57032 <= 0.57045`). Trên tập test người học mới (`n = 13.540`): **AUC = `0.7836`**, **log-loss = `0.5596`** (vượt heuristic `0.5913` và bản chưa lọc `0.5652`), **Brier = `0.1891`**, **ECE = `0.0259`**, chênh lệch AUC train–test `-0.0149` (`< 0.02`); kiểm tra dịch chuyển phân phối (`n = 300`, khoảng cách gấp đôi & nhiều nhiễu hơn) đạt clean `AUC = 0.7209`, `logLoss = 0.5987`.
  - [ReviewModel.swift](Sakura%20Guitar/Core/ReviewModel.swift) nạp `review-model.json` từ bundle (dự phòng `.heuristic`), cộng `userBias` vào logit trong `recallProbability(_:userBias:)`, khớp 5 vector kiểm tra trong `1e-6`.
- **Gia sư giọng nói tiếng Việt ([TutorScript.swift](Sakura%20Guitar/Core/TutorScript.swift), [VoiceTutor.swift](Sakura%20Guitar/Views/Tutor/VoiceTutor.swift), [PlayAlongView.swift](Sakura%20Guitar/Views/PlayAlong/PlayAlongView.swift), [SettingsSheet.swift](Sakura%20Guitar/Views/SettingsSheet.swift), [TutorChecks.swift](Tests/TutorChecks.swift))**:
  - `VoiceTutor` dùng `AVSpeechSynthesizer` ưu tiên giọng `vi-VN` chất lượng `.premium`/`.enhanced` (kèm cờ `hasVietnameseVoice`), đọc `tutor.voiceEnabled` và `tutor.rate` (`0.4…0.6`), cập nhật `isSpeaking` qua delegate, giữ nguyên `.playAndRecord` hoặc đặt `.playback` (`[.mixWithOthers, .duckOthers]`), và chặn đọc khi `GuitarAudio` đang `.listening`/`.requesting`.
  - `TutorScript` thuần Foundation sinh câu tiếng Việt không lặp liên tiếp theo seed (`warmupIntro`, `correct` theo chuỗi, `wrong` kèm gợi ý, `warmupResult`, `strumCount` ánh xạ `d`/`u` sang `xuống`/`lên`, 12 `styleExplanation`, `lessonIntro`, `playAlongIntro`, `playAlongSummary`).
  - `PlayAlongView` đọc giới thiệu + đếm quạt ô 1 trong lúc đếm ngược `3-2-1` và dừng giọng nói trước khi bật micro (`audio.listen()`), dừng micro trước khi đọc tổng kết ở `resultSheet`; `SettingsSheet` thêm 3 mục **Gia sư giọng nói**, **Ôn bài** (`warmup.allowSkip`), và **Nguồn bài hát**.
- **Ôn bài hàng ngày & Cổng kiểm tra ([WarmupEngine.swift](Sakura%20Guitar/Core/WarmupEngine.swift), [WarmupStore.swift](Sakura%20Guitar/Views/Warmup/WarmupStore.swift), [WarmupView.swift](Sakura%20Guitar/Views/Warmup/WarmupView.swift), [LessonPracticeView.swift](Sakura%20Guitar/Views/LessonPracticeView.swift), [SessionRunnerView.swift](Sakura%20Guitar/Views/Program/SessionRunnerView.swift), [WarmupChecks.swift](Tests/WarmupChecks.swift))**:
  - Chặn trước bài học mới (chưa có trong `guitar.completed.v1`) và trước buổi học lộ trình khi chưa hoàn thành/bỏ qua hôm nay và đã có dữ liệu ôn tập (người dùng mới tinh vào thẳng bài học).
  - Thời lượng `30s`/`45s`/`60s` theo số kỹ năng ôn (`<= 2` / `3…5` / `>= 6`), mục tiêu `min(4 + streakDays, 12)` câu đúng với độ chính xác `>= 70%`, chuỗi ngày `+1`/`-2` (sàn `0`), điểm `10 + 2 * min(combo, 5)` tự chuyển câu sau `320 ms` (flash mint) hoặc hiện đáp án đúng `800 ms`, ưu tiên chọn câu theo `ReviewModel.bundled().recallProbability` trong dải `0.5…0.85` không lặp câu liền kề.
  - Lưu trạng thái vào `warmup.v1`, cập nhật `SkillStore` (`guess = 0.05` cho `tabToFret`, `0.25` cho 4 lựa chọn) và ghi sự kiện JSONL `v=1` vào `Application Support/SakuraGuitar/review-events.jsonl`; hỗ trợ `warmup.allowSkip`, `-warmupDemo YES`, `-warmupReset YES`, nút loa đọc `lessonIntro` và dòng `lesson.credit?.displayLine` trong `LessonPracticeView`.
- **Giao diện iPad thích ứng ([GuitarTheme.swift](Sakura%20Guitar/Views/GuitarTheme.swift), [SakuraGuitarApp.swift](Sakura%20Guitar/SakuraGuitarApp.swift), [LearnGuitarView.swift](Sakura%20Guitar/Views/LearnGuitarView.swift), [ProgramView.swift](Sakura%20Guitar/Views/Program/ProgramView.swift), [LibraryView.swift](Sakura%20Guitar/Views/Library/LibraryView.swift), [ImportReviewView.swift](Sakura%20Guitar/Views/Library/ImportReviewView.swift), [TunerView.swift](Sakura%20Guitar/Views/TunerView.swift))**:
  - Khi `horizontalSizeClass == .regular` (hoặc `-forceSidebar YES` trong Debug), thay thanh tab dưới cùng bằng `NavigationSplitView` sidebar (`Học`, `Lộ trình`, `Bài hát`, `Lên dây`) kèm chip chuỗi/điểm từ `WarmupStore.loadSummary()`, giữ nguyên thanh tab con nhộng trên iPhone.
  - Mở rộng bố cục iPad cho Learn (hàng hero + thẻ Ôn bài cũ, lưới chuyên đề thích ứng), Program, Library, ImportReview, Tuner, Quiz, Theory, Placement, Unit, ChordLibrary, Warmup, LessonPractice và SessionRunner.

### Lệnh & Kết quả kiểm tra
- `./Tools/run_checks.sh`:
  - `PASS: curriculum, catalog, tuner, instruments, quiz, skills, fretmapper, playalong, placement, program, tabomr, coach, model integration, score timing, audio mix` (đã gồm `ContentChecks`, `WarmupChecks`, `ReviewModelChecks`, `TutorChecks`).
- Build Simulator `iPhone 17` (`34988FC2-9DB8-47DE-9B22-A0E203E769D2`) và `iPad Pro 11-inch (M5)` (`2FBE55C4-6BC0-4F6B-AA0B-83E65981A554`) với `-derivedDataPath /tmp/sakura-dd-qa CODE_SIGNING_ALLOWED=NO build`:
  - Cả hai đều `** BUILD SUCCEEDED **`.
- Kích thước gói `.app` (`du -sh "/tmp/sakura-dd-qa/Build/Products/Debug-iphonesimulator/Sakura Guitar.app"`): **`78M`**.
- Cờ Debug mới: `-warmupDemo YES`, `-warmupReset YES`, `-warmup.allowSkip NO`, `-openSettings YES`, `-forceSidebar YES`.
- Kiểm thử Simulator (`iPhone 17` & `iPad Pro 11-inch (M5)`): xác nhận fresh install không hiện cổng ôn bài; `-warmupDemo YES` chặn trước bài mới & buổi lộ trình nhưng giữ mở bài đã hoàn thành; timeout hiện `Thử lại` + `Bỏ qua` khi cho phép bỏ qua và khoá bài mới khi `-warmup.allowSkip NO`; `SettingsSheet` đủ 3 mục; `PlayAlong` đọc đếm nhịp trước khi bật micro; sidebar iPad và tab bar iPhone hiển thị sạch không cắt/chồng chữ.

## Phase 7 — Cổng kiểm định giai điệu bài hát & Ngọn lửa chuỗi ngày (01/12/2026)

### Đã hoàn tất
- **Cổng kiểm định giai điệu & sửa toàn bộ 12 bài hát ([Tools/melody_check/](Tools/melody_check), [build_curriculum.py](Tools/curriculum/build_curriculum.py), [guitar-curriculum.json](Sakura%20Guitar/Resources/guitar-curriculum.json), [CONTENT_LICENSES.md](Docs/CONTENT_LICENSES.md), [MELODY_QA.md](Docs/MELODY_QA.md), [ContentChecks.swift](Tests/ContentChecks.swift))**:
  - Thu thập 12 nguồn tham chiếu thực tế ([fetch_references.py](Tools/melody_check/fetch_references.py)): lưu 8 file `.mid` phạm vi công cộng từ Mutopia Project trong `Tools/melody_check/sources/`, cùng 1 file `.mid` CC-BY-3.0 và 3 khối `<score>` Wikipedia gắn `oldid` theo URL + SHA-256 trong `Tools/melody_check/references/*.json`.
  - [check_melodies.py](Tools/melody_check/check_melodies.py) trích xuất nốt cao nhất mỗi onset, căn chỉnh chuỗi quãng bất biến dịch giọng (gấp quãng 8 `mod 12`, Needleman–Wunsch), chấm **pitch** (`>= 0.90`), **rhythm** (`>= 0.75`), **key** (`>= 0.90`), kiểm tra thế bấm cho toàn bộ 43 bài (ngăn 0–4 với bài hát, độ mở ngón `<= 4`), khớp bảng quạt cho 9 bài `strum-styles`, xuất [melody-report.json](Tools/melody_check/melody-report.json) và render 24 file WAV Karplus–Strong (`Tools/melody_check/out/`, được `.gitignore` loại trừ).
  - Thay `song-aura-lee` bằng `song-first-noel` (`first_noel.mid`, PD), chuyển `song-auld-lang-syne` & `song-silent-night` thành giai điệu thế bấm đầu, sửa 8 bài chưa đạt theo tham chiếu (`song-lagrima`, `song-adelita`, `song-scarborough-fair`, `song-londonderry-air`, `song-pachelbel-canon`, `song-minuet-in-g`, `song-brahms-lullaby`, `song-greensleeves`), giữ `song-fur-elise`. Kết quả **12/12 PASS** (11 bài đạt `pitch = 1.000, rhythm = 1.000, key = 1.000`, `song-minuet-in-g` `0.985/0.985/1.000`, `song-fur-elise` `0.972/0.889/1.000`). [ContentChecks.swift](Tests/ContentChecks.swift) kiểm tra `melody-report.json` `passed == true` cho mọi bài có credit.
- **Ngọn lửa chuỗi ngày ([WarmupEngine.swift](Sakura%20Guitar/Core/WarmupEngine.swift), [WarmupStore.swift](Sakura%20Guitar/Views/Warmup/WarmupStore.swift), [StreakFlame.swift](Sakura%20Guitar/Views/Streak/StreakFlame.swift), [DailyStreakOverlay.swift](Sakura%20Guitar/Views/Streak/DailyStreakOverlay.swift), [SakuraGuitarApp.swift](Sakura%20Guitar/SakuraGuitarApp.swift), [LearnGuitarView.swift](Sakura%20Guitar/Views/LearnGuitarView.swift), [WarmupChecks.swift](Tests/WarmupChecks.swift))**:
  - `StreakState` theo ngày lịch (`Calendar.current`): tính ngày hoạt động khi vượt ôn bài hoặc hoàn thành bài học/trắc nghiệm/lý thuyết/buổi lộ trình (`recordActivity`), `+1` mỗi ngày liên tiếp / `-2` mỗi ngày lỡ (sàn `0`), `longestStreak`, `last7Days` (`T2…CN`), các cột mốc `3/7/14/30/60/90/100`, `shouldShowDailyFlame` (lần mở đầu ngày hoặc `ignitePending`), `markDailyFlameShown`.
  - [StreakFlame.swift](Sakura%20Guitar/Views/Streak/StreakFlame.swift) vẽ giọt lửa nhiều lớp + hạt tàn bay qua `TimelineView(.animation)` và `Canvas`, trạng thái tắt viền xám kèm khói mờ, giữ tĩnh khi bật Reduce Motion; [DailyStreakOverlay.swift](Sakura%20Guitar/Views/Streak/DailyStreakOverlay.swift) có hiệu ứng thắp lửa + `.sensoryFeedback(.success)`, đếm số `.contentTransition(.numericText())`, huy hiệu `'Cột mốc N ngày'`, tối đa 520pt trên iPad.
  - Gắn overlay vào `SakuraGuitarApp.swift` (sau splash, khi active hoặc quay về `path.isEmpty`) và gắn chip ngọn lửa trên header Học (iPhone) & sidebar (iPad).

### Lệnh & Kết quả kiểm tra
- `./Tools/run_checks.sh`:
  - `PASS: curriculum, catalog, tuner, instruments, quiz, skills, fretmapper, playalong, placement, program, tabomr, coach, model integration, score timing, audio mix`
- Build Simulator `iPhone 17` (`34988FC2-9DB8-47DE-9B22-A0E203E769D2`) và `iPad Pro 11-inch (M5)` (`2FBE55C4-6BC0-4F6B-AA0B-83E65981A554`) với `-derivedDataPath /tmp/sakura-dd-qa CODE_SIGNING_ALLOWED=NO build`:
  - Cả hai đều `** BUILD SUCCEEDED **`.
- Kích thước gói `.app` (`du -sh "/tmp/sakura-dd-qa/Build/Products/Debug-iphonesimulator/Sakura Guitar.app"`): **`79M`**.
- Cờ Debug mới: `-streakDemo N`, `-forceDailyFlame YES`, `-igniteDemo YES`.
- Kiểm thử Simulator (`iPhone 17` & `iPad Pro 11-inch (M5)`): xác nhận overlay xuất hiện ở lần mở đầu ngày, trạng thái chưa thắp (`-streakDemo 4`), thắp lửa + rung (`-streakDemo 5 -igniteDemo YES`), hai khung cách nhau `0.5 s` khác nhau (`FLICKER_DIFFER_OK`), huy hiệu `'Cột mốc 7 ngày'` (`-streakDemo 7`), và chip lửa trên header iPhone / sidebar iPad hiển thị sạch.

## Phase 8 — Dashboard iPad, Không gian luyện tập & Lộ trình (03/12/2026)

### Đã hoàn tất
- **Bộ khung giao diện iPad & Lộ trình cá nhân ([GuitarTheme.swift](Sakura%20Guitar/Views/GuitarTheme.swift), [SakuraGuitarApp.swift](Sakura%20Guitar/SakuraGuitarApp.swift), [LearnGuitarView.swift](Sakura%20Guitar/Views/LearnGuitarView.swift), [ProgramView.swift](Sakura%20Guitar/Views/Program/ProgramView.swift), [UnitView.swift](Sakura%20Guitar/Views/UnitView.swift))**:
  - Thêm `canvasMaxWidth` (`1280`), `bentoColumns(for:spacing:)`, `guitarReadWidth(_:)`, `SectionHeader` và `BentoCard` trong `GuitarTheme`; bổ sung thẻ mini `Hôm nay` dưới thanh bên iPad và cờ Debug `-skipDailyFlame` trong `SakuraGuitarApp`.
  - Mở rộng `LearnGuitarView` thành dashboard bento trên màn hình rộng (hàng hero với `TabSnippetView`/`ChordDiagramView`, `StreakFlame`, thẻ `Ôn bài cũ`, lưới chuyên đề thích ứng, biểu đồ cột Swift Charts `Tuần này` qua `WarmupStore.dailyHistory(days: 7)`, `Kỹ năng` kèm 3 gợi ý ôn tập, dải 8 hợp âm và `Bài hát nổi bật`); `ProgramView` thêm thẻ `Hôm nay`, bản đồ nhiệt 60/90 ngày và lưới 12 chặng 2 cột; `UnitView` hiển thị thẻ 2 cột kèm xem trước hợp âm/tab/lý thuyết, vòng tiến độ và nhãn `N ô nhịp` một dòng; bố cục iPhone giữ nguyên.
- **Thư viện, Lên dây, Hợp âm & Sơ đồ ([LibraryView.swift](Sakura%20Guitar/Views/Library/LibraryView.swift), [TunerView.swift](Sakura%20Guitar/Views/TunerView.swift), [ChordLibraryView.swift](Sakura%20Guitar/Views/ChordLibraryView.swift), [FretboardView.swift](Sakura%20Guitar/Views/Diagrams/FretboardView.swift), [RhythmView.swift](Sakura%20Guitar/Views/Diagrams/RhythmView.swift), [StaffNoteView.swift](Sakura%20Guitar/Views/Diagrams/StaffNoteView.swift), [TabSnippetView.swift](Sakura%20Guitar/Views/Diagrams/TabSnippetView.swift), [TheoryVisual.swift](Sakura%20Guitar/Views/Diagrams/TheoryVisual.swift))**:
  - `LibraryView` chuyển sang master–detail trên iPad với bộ lọc (`Tất cả`, `Fingerstyle`, `Điệu quạt`, `Đã nhập`), vùng kéo-thả `.dropDestination(for: Data.self)` (`Kéo thả ảnh hoặc PDF`), các mục `Đã nhập` / `Bài hát` (12 bài) / `Điệu quạt` (9 bài) và cột xem trước bên phải (`Tab`/`Khuông`, `GuitarScoreView`, `Luyện` / `Chơi theo`); trên iPhone bổ sung mục `Bài hát` & `Điệu quạt` và giữ nguyên thanh tab.
  - `TunerView` dựng dashboard bento gồm `Cần đàn` cạnh `Đo cao độ`, đồ thị `Cao độ` `Canvas` 6 giây (dải `±5` cent), chip `Trạng thái 6 dây`, hàng `Âm mẫu` và lưới 7 `Kiểu lên dây`; `ChordLibraryView` thêm lưới 3/4/5 cột và bảng chi tiết `BentoCard`; các sơ đồ trong `Views/Diagrams/` phóng to tỷ lệ cho `.regular` width và giữ nguyên trên iPhone.
- **Không gian luyện tập, Ôn bài & Buổi học ([WarmupStore.swift](Sakura%20Guitar/Views/Warmup/WarmupStore.swift), [LessonPracticeView.swift](Sakura%20Guitar/Views/LessonPracticeView.swift), [WarmupView.swift](Sakura%20Guitar/Views/Warmup/WarmupView.swift), [SessionRunnerView.swift](Sakura%20Guitar/Views/Program/SessionRunnerView.swift))**:
  - `WarmupStore` bổ sung `WarmupDay` và `dailyHistory(days:now:)` (kèm chuỗi 7 ngày mẫu khi bật `-warmupDemo` / `-streakDemo`).
  - `LessonPracticeView` chuyển sang không gian 2 cột `63/37` trên iPad (`Bản nhạc`, `FretboardCard`, `Các ô nhịp`, `Điều khiển`, `Gợi ý`, `Mẹo`, `Kỹ năng`, `Chơi theo` / `Gia sư` / `Hoàn thành`) giữ nhãn dây `E4..E2` không bị cắt trên iPad 11"; `WarmupView` thêm cột trái (`Thời gian`, `Tiến độ` + `StreakFlame`, biểu đồ Swift Charts `7 ngày gần nhất`); `SessionRunnerView` thêm cột trái `Buổi tập` + `Lộ trình buổi`.
- **Lộ trình phát triển ([ROADMAP.md](Docs/ROADMAP.md))**:
  - Hoạch định **Phases 9–13** (Kiểm chứng người dùng thật & TestFlight, Âm thanh đa âm & mẫu đàn thật, Nội dung étude/hợp âm chặn/âm giai/dân ca VN, Gắn kết Widget & CloudKit, Phát hành & lượng tử hoá model `< 40 MB`) kèm bảng rủi ro và quyết định sản phẩm.

### Lệnh & Kết quả kiểm tra
- `./Tools/run_checks.sh`:
  - `PASS: curriculum, catalog, tuner, instruments, quiz, skills, fretmapper, playalong, placement, program, tabomr, coach, model integration, score timing, audio mix`
- Build Simulator `iPhone 17` (`34988FC2-9DB8-47DE-9B22-A0E203E769D2`) và `iPad Pro 11-inch (M5)` (`2FBE55C4-6BC0-4F6B-AA0B-83E65981A554`) với `-derivedDataPath /tmp/sakura-dd-qa CODE_SIGNING_ALLOWED=NO build`:
  - Cả hai đều `** BUILD SUCCEEDED **`.
- Kích thước gói `.app` (`du -sh "/tmp/sakura-dd-qa/Build/Products/Debug-iphonesimulator/Sakura Guitar.app"`): **`83M`**.
- Kiểm thử Simulator (`iPhone 17`, `iPad Pro 11-inch (M5)`, `iPad Pro 13-inch (M5)`): xác nhận các màn Learn, Program, Unit, Library, Tuner, ChordLibrary, LessonPractice (`song-lagrima`, `strum-style-pop`), Warmup và SessionRunner hiển thị sạch không cắt/chồng chữ hay khoảng trống lớn; biểu đồ Swift Charts và bản đồ nhiệt 90 ngày có dữ liệu; màn hình Learn, Library và Lesson trên iPhone khớp baseline.

## Phase 8b — Giao diện Chế độ Dễ & Chơi theo 3D bóng nảy (03/12/2026)

### Đã hoàn tất
- **Bộ khung Chế độ Dễ & Cài đặt ([GuitarUIMode.swift](Sakura%20Guitar/Views/GuitarUIMode.swift), [EasyKit.swift](Sakura%20Guitar/Views/EasyKit.swift), [SettingsSheet.swift](Sakura%20Guitar/Views/SettingsSheet.swift), [SakuraGuitarApp.swift](Sakura%20Guitar/SakuraGuitarApp.swift))**:
  - `GuitarUIMode` (`.easy` mặc định / `.pro`, khoá `@AppStorage("guitar.uiMode")`) và `EasyStars.count(done:total:)` chấm `0…3` sao.
  - `EasyKit`: `TapHint` (nhấn nhá, ẩn với VoiceOver, tĩnh khi bật Reduce Motion), `PulsingPlayButton` (2 vòng lan toả), `StarRow` và nút tròn 44pt `EasyModeToggleButton`; `SettingsSheet` thêm mục đầu tiên **Giao diện** (`Dễ` / `Chuyên nghiệp`); `SakuraGuitarApp` hỗ trợ điều hướng `GuitarRoute.warmup`.
- **Học & Chuyên đề Chế độ Dễ ([LearnGuitarView.swift](Sakura%20Guitar/Views/LearnGuitarView.swift), [UnitView.swift](Sakura%20Guitar/Views/UnitView.swift), [LessonPracticeView.swift](Sakura%20Guitar/Views/LessonPracticeView.swift))**:
  - `LearnGuitarView` ở `.easy`: tiêu đề gọn + ngọn lửa + `EasyModeToggleButton()`, thẻ hero **Chơi tiếp** toàn phần chạm kèm `PulsingPlayButton(size: 100)` và `TapHint()`, nút **Ôn bài** khi chưa qua ôn tập, lưới 2 cột (iPhone) / `GuitarTheme.bentoColumns` (iPad) hiển thị biểu tượng lớn + `StarRow` cùng ô **Hợp âm** (ẩn biểu đồ/kỹ năng/bài hát nổi bật); giữ nguyên bố cục `.pro`.
  - `UnitView` ở `.easy`: đường zíc-zắc nút tròn lớn (84pt/104pt, `TapHint("Bấm")`, tự cuộn tới nút tiếp theo qua `ScrollViewReader`, căn giữa `760pt` trên iPad); giữ nguyên `.pro`.
  - `LessonPracticeView` ở `.easy`: hàng nút quay lại / loa gia sư / chuyển chế độ, tiêu đề + nhãn điệu, sơ đồ hợp âm lớn (`150pt`) hoặc `FretboardView` nốt đầu, hai nút lớn `minHeight: 76` (**Chơi** + `TapHint()` và **Nghe mẫu**), giữ dòng `lesson.credit?.displayLine` và cổng `Ôn bài cũ`; bố cục 2 cột trên iPad, giữ nguyên `.pro`.
- **Lõi `Highway3D` & Chơi theo 3D bóng nảy ([Highway3D.swift](Sakura%20Guitar/Core/Highway3D.swift), [HighwayChecks.swift](Tests/HighwayChecks.swift), [GuitarCoreChecks.swift](Tests/GuitarCoreChecks.swift), [PlayAlongView.swift](Sakura%20Guitar/Views/PlayAlong/PlayAlongView.swift), [Highway3DCanvas.swift](Sakura%20Guitar/Views/PlayAlong/Highway3DCanvas.swift))**:
  - `Highway3D` (thuần Foundation + CoreGraphics): `HighwayGroup`, `HighwayLayout.groups(from:)`, phép chiếu phối cảnh `HighwayProjection` (`depth`, `scale`, `laneY`, `hitX`, `point`) và quỹ đạo `BounceBall` (`phase`, `arcHeight`, `height`); `HighwayChecks.run(_:)` gắn vào `GuitarCoreChecks`.
  - `PlayAlongView` & `Highway3DCanvas`: bổ sung `PlayClock.pause` / `resume`; khi `.easy` mặc định `waitMode = true`, thanh trên tối giản (đóng, tạm dừng 52pt, tốc độ `100/50/75%`, `EasyModeToggleButton()`, huy hiệu `mic.slash.fill`), cần đàn hình thang phối cảnh nổi 3D (dây bạc 1–3 / dây đồng 4–6, khối hợp âm/nốt đùn 3D có mũi tên quạt, bóng trắng nảy + cung chấm tròn tương lai + hạt + `Tuyệt!` / `Tốt`, bản đồ thu nhỏ đáy, bảng gợi ý `ChordDiagramView` / `FretboardView` bên dưới hoặc cột phải `<= 300pt` khi xoay ngang) và `EasyPlayAlongResultSheet` gọi `onFinish` đúng một lần; giữ nguyên highway 2D và bảng kết quả ở `.pro`.

### Lệnh & Kết quả kiểm tra
- `./Tools/run_checks.sh`:
  - `PASS: curriculum, catalog, tuner, instruments, quiz, skills, fretmapper, playalong, placement, program, tabomr, coach, model integration, score timing, audio mix, highway3d`
- Build Simulator `iPhone 17` (`34988FC2-9DB8-47DE-9B22-A0E203E769D2`) và `iPad Pro 11-inch (M5)` (`2FBE55C4-6BC0-4F6B-AA0B-83E65981A554`) với `-derivedDataPath /tmp/sakura-dd-qa CODE_SIGNING_ALLOWED=NO build`:
  - Cả hai đều `** BUILD SUCCEEDED **`.
- Kích thước gói `.app` (`du -sh "/tmp/sakura-dd-qa/Build/Products/Debug-iphonesimulator/Sakura Guitar.app"`): **`85M`**.
- Kiểm thử Simulator (`iPhone 17`, `iPad Pro 11-inch (M5)`, `iPad Pro 13-inch (M5)`): xác nhận chế độ mặc định `.easy` trên Learn, Unit (`unit:strum-styles`), Lesson (`song-lagrima`, `strum-style-pop`), Settings (`Giao diện`), PlayAlong 3D (`playAlong:strum-style-pop -demoHits YES` dịch chuyển bóng sau `0.5 s` với `650.241` px khác biệt trên iPhone và `1.066.351` px trên iPad Pro 13, `playAlong:song-lagrima`), cùng hồi quy `-guitar.uiMode pro` khớp Phase 8.

## Phase 8c — Điều hướng Quay lại thống nhất & Không gian toàn màn hình (03/12/2026)

### Đã hoàn tất
- **Nút Quay lại thống nhất & Thanh bên chỉ ở trang gốc ([GuitarTheme.swift](Sakura%20Guitar/Views/GuitarTheme.swift), [SakuraGuitarApp.swift](Sakura%20Guitar/SakuraGuitarApp.swift))**:
  - Thêm `GuitarBackButton(_ title: String = "Quay lại", action:)` (nút viên thuốc tối thiểu `44pt`) kèm `SwipeBackEnabler` (`UIGestureRecognizerDelegate` trả `viewControllers.count > 1`) để giữ vuốt quay lại từ mép trái an toàn khi ẩn thanh điều hướng hệ thống mà không treo ở root.
  - Thay `NavigationSplitView` trong `iPadLayout` của `SakuraGuitarApp` bằng `NavigationStack(path: $path)` bọc thanh bên `248pt` ở root (`Học`, `Lộ trình`, `Bài hát`, `Lên dây`), giúp mọi màn hình điều hướng đẩy vào (`!path.isEmpty`) bung 100% toàn màn hình không còn thanh bên trái.
- **Chơi theo 3D tràn viền & Toàn màn hình trên iPad ([Highway3D.swift](Sakura%20Guitar/Core/Highway3D.swift), [Highway3DCanvas.swift](Sakura%20Guitar/Views/PlayAlong/Highway3DCanvas.swift), [PlayAlongView.swift](Sakura%20Guitar/Views/PlayAlong/PlayAlongView.swift), [ChordLibraryView.swift](Sakura%20Guitar/Views/ChordLibraryView.swift), [ImportReviewView.swift](Sakura%20Guitar/Views/Library/ImportReviewView.swift), [QuizView.swift](Sakura%20Guitar/Views/QuizView.swift), [TheoryCardsView.swift](Sakura%20Guitar/Views/TheoryCardsView.swift))**:
  - Cập nhật mặc định `HighwayProjection.init` (`boardTop = 0.19`, `boardBottom = 0.88`, `farScale = 0.78`), canh khoảng cách mini-map và ghim nhãn đánh giá trong vùng chơi trên `Highway3DCanvas`.
  - `PlayAlongView`: thay nút `X` bằng `GuitarBackButton` ở cả `.easy` và `.pro` (cố định viên thuốc tốc độ/chế độ 1 dòng cho màn iPhone hẹp), thêm `EasyModeToggleButton()` vào `.pro`, đưa sân khấu 3D tràn viền hai cạnh với lớp gradient mờ đỉnh màn hình.
  - Gắn `GuitarBackButton` và mở rộng khung toàn màn hình cho `ChordLibraryView` (lên tới 6 cột khi `containerWidth >= 920`), `ImportReviewView` (`maxWidth: 1400`), `QuizView` và `TheoryCardsView` (`maxWidth: 980` trên `.regular`).
- **Bài học, Chuyên đề, Buổi học & Ôn bài toàn màn hình ([UnitView.swift](Sakura%20Guitar/Views/UnitView.swift), [LessonPracticeView.swift](Sakura%20Guitar/Views/LessonPracticeView.swift), [SessionRunnerView.swift](Sakura%20Guitar/Views/Program/SessionRunnerView.swift), [WarmupView.swift](Sakura%20Guitar/Views/Warmup/WarmupView.swift), [PlacementTestView.swift](Sakura%20Guitar/Views/Placement/PlacementTestView.swift))**:
  - `UnitView`: thêm `GuitarBackButton` + `EasyModeToggleButton()`, mở rộng biên độ zíc-zắc (`±105pt`) + dấu chấm nối trên iPad ở `.easy` và lưới 2–3 cột `maxWidth: 1400` ở `.pro`.
  - `LessonPracticeView`: luôn ẩn navigation bar hệ thống, gắn `GuitarBackButton` ở cả `.easy` và `.pro`, dùng `GeometryReader` lấp đầy chiều cao màn hình iPad (`190pt`/`165pt` hợp âm hoặc `FretboardView` `56pt` trong `BentoCard`) & iPhone, đồng thời giữ `E4..E2` không cắt trên iPad ở `.pro`.
  - `SessionRunnerView`: bỏ cột bên trái `sessionProgressRail` khi đang làm bài tập để `PlayAlongView`/`QuizView`/`TheoryCardsView` chiếm toàn bộ màn hình; thay nút `X` bằng `GuitarBackButton` và mở rộng chiều rộng trên `WarmupView` (`maxWidth: 1400`) và `PlacementTestView` (`maxWidth: 980`).

### Lệnh & Kết quả kiểm tra
- `./Tools/run_checks.sh`:
  - `PASS: curriculum, catalog, tuner, instruments, quiz, skills, fretmapper, playalong, placement, program, tabomr, coach, model integration, score timing, audio mix, highway3d`
- Build Simulator `iPhone 17` (`34988FC2-9DB8-47DE-9B22-A0E203E769D2`) và `iPad Pro 11-inch (M5)` (`2FBE55C4-6BC0-4F6B-AA0B-83E65981A554`) với `-derivedDataPath /tmp/sakura-dd-qa CODE_SIGNING_ALLOWED=NO build`:
  - Cả hai đều `** BUILD SUCCEEDED **`.
- Kích thước gói `.app` (`du -sh "/tmp/sakura-dd-qa/Build/Products/Debug-iphonesimulator/Sakura Guitar.app"`): **`85M`**.
- Kiểm thử Simulator (`iPhone 17`, `iPad Pro 13-inch (M5)`): xác nhận các tab gốc `Học` / `Lộ trình` giữ thanh bên trái trên iPad; mọi màn hình đẩy vào (`playAlong:strum-style-pop`, `playAlong:song-lagrima`, `lesson:strum-style-pop`, `lesson:song-lagrima`, `unit:strum-styles`, `drill:q-chords-1`, `chordLibrary`, `session`, `warmup`) ẩn thanh bên trái, hiển thị `< Quay lại`, lấp đầy khung hình sạch; bóng 3D dịch chuyển (`968.091` px diff trên Pro 13, `914.595` px trên iPhone 17); thanh `topBar` `.pro` trên iPhone giữ `"100%"` và `"Nhịp"` trên 1 dòng.

## Phase 9 — Tổng hợp vật lý đàn Guitar, AI nhận hợp âm đa âm, Phòng tập Studio, Lặp đoạn & Chuyên đề Lead/Chặn (08/12/2026)

### Đã hoàn tất
- **Tổng hợp Karplus–Strong & AI nhận diện hợp âm đa âm ([PracticeSound.swift](Sakura%20Guitar/Core/PracticeSound.swift), [ChordRecognizer.swift](Sakura%20Guitar/Core/ChordRecognizer.swift), [GuitarAudio.swift](Sakura%20Guitar/Core/GuitarAudio.swift), [AudioDSPChecks.swift](Tests/AudioDSPChecks.swift))**:
  - `PracticeSound.guitar(...)` nâng cấp lên mô hình dẫn sóng Extended Karplus–Strong (tách pha Thiran, `SplitMix64` định danh, lọc lược vị trí gảy `.acoustic`/`.classical`, cộng hưởng thân đàn biquad 2 tầng `102 Hz` + `215 Hz`), giữ nguyên bất biến kiểm thử `GuitarCoreChecks`; bổ sung `BackingGroove`, `chord(...)`, `interval(...)`, `metronomeLoop(...)` và `backingLoop(...)`.
  - `ChordRecognizer` (thuần `Foundation` + `Accelerate`) tính phổ lớp cao độ 12-bin chuẩn hoá L2 (`MIDI 40..76`) kèm ước lượng chiều quạt `"d"`/`"u"` hai cửa sổ (`28 ms` / `28 ms`); `GuitarAudio` cập nhật `chroma: ChromaFrame?` trong `PitchCapture` (cả khi `overlap == true`, xoá khi `stop()`) và thêm `playSamples(_:loop:)`.
  - `AudioDSPChecks` kiểm chứng sai số cao độ `< 8 cent` trên 6 dây buông, trọng tâm phổ `.acoustic > .classical`, nhận diện 8 hợp âm mở (kể cả mẫu giảm tốc 12 kHz & lọc nhiễu trắng/im lặng) và phân biệt quạt xuống/lên.
- **Tab thứ 5 Phòng tập Studio & Thành tích ([MusicTheoryEngine.swift](Sakura%20Guitar/Core/MusicTheoryEngine.swift), [StudioHubView.swift](Sakura%20Guitar/Views/Studio/StudioHubView.swift), [ScaleJamView.swift](Sakura%20Guitar/Views/Studio/ScaleJamView.swift), [ChordTrainerView.swift](Sakura%20Guitar/Views/Studio/ChordTrainerView.swift), [MetronomeView.swift](Sakura%20Guitar/Views/Studio/MetronomeView.swift), [EarTrainerView.swift](Sakura%20Guitar/Views/Studio/EarTrainerView.swift), [ProgramView.swift](Sakura%20Guitar/Views/Program/ProgramView.swift), [SakuraGuitarApp.swift](Sakura%20Guitar/SakuraGuitarApp.swift), [StudioChecks.swift](Tests/StudioChecks.swift), [GuitarCoreChecks.swift](Tests/GuitarCoreChecks.swift))**:
  - `MusicTheoryEngine` thuần `Foundation` cung cấp 6 âm giai (`ScaleKind`), 4 vùng thế bấm (`FretBoxPosition`), 5 vòng jam (`JamProgression.presets`), 3 chế độ `EarTrainerEngine` và 8 huy hiệu `AchievementEngine`.
  - `SakuraGuitarApp` bổ sung tab thứ 5 `.studio` (**Phòng tập**) vừa khít 5 tab trên iPhone 393pt và sidebar 5 mục trên iPad, kèm định tuyến `scaleJam`, `chordTrainer`, `metronome`, `earTrainer`.
  - `StudioHubView` & `ProgramView` hiển thị 4 công cụ Studio và kệ **Thành tích** (`AchievementsShelfCard`, 8 huy hiệu); `ScaleJamView` cho chạm cần đàn 12 phím nghe Karplus–Strong và chạy vòng nền Jam (`Khớp âm giai`, `70–130 BPM`); `ChordTrainerView` đếm ngược 60s chuyển hợp âm (`Micro AI` qua `audio.chroma` & `Chạm tay`); `MetronomeView` có con lắc, `Chạm theo nhịp` 4 lần, `4/4·3/4·2/4·6/8`, chia phách và `Tự tăng tốc`; `EarTrainerView` luyện nghe 8 câu có `ChordDiagramView` đáp án và báo điểm về `SkillTracker`.
- **Nâng cấp Chơi theo & Hệ thống 4 màu ngón tay ([PlayAlongScorer.swift](Sakura%20Guitar/Core/PlayAlongScorer.swift), [PlayAlongView.swift](Sakura%20Guitar/Views/PlayAlong/PlayAlongView.swift), [Highway3DCanvas.swift](Sakura%20Guitar/Views/PlayAlong/Highway3DCanvas.swift), [ChordDiagramView.swift](Sakura%20Guitar/Views/Diagrams/ChordDiagramView.swift), [FretboardView.swift](Sakura%20Guitar/Views/Diagrams/FretboardView.swift))**:
  - Mã hoá 4 màu ngón tay (`1 Trỏ = teal`, `2 Giữa = mint`, `3 Áp = gold`, `4 Út = pink`) trên sơ đồ hợp âm, `FretHighlight` và chú thích `FingerLegendRow`.
  - `PlayAlongScorer` bổ sung `PlayTrack.sliced(bars:)`, `meanOffsetMs`, `lastTimingOffsetMs` và kiểm định hợp âm đa âm qua `ChordRecognizer.matches` (`threshold: 0.48`).
  - `PlayAlongView` & `Highway3DCanvas` bổ sung trình đơn **Lặp đoạn** (`Cả bài`, `2 ô đầu`, `Nửa đầu`, `Nửa sau`, `Tự tăng tốc 50% → 75% → 100%`), rung dây sin `0.32s` khi chạm nốt, viền sốt combo (`×2`/`×3`), thanh đo nhịp `Sớm ──●── Trễ` và tổng kết độ lệch nhịp `RhythmSummaryBadge`.
- **Mở rộng giáo trình Lead & Chặn ([build_curriculum.py](Tools/curriculum/build_curriculum.py), [guitar-curriculum.json](Sakura%20Guitar/Resources/guitar-curriculum.json), [TheoryVisual.swift](Sakura%20Guitar/Views/Diagrams/TheoryVisual.swift))**:
  - Tăng lên **48 bài học**, **16 thẻ lý thuyết**, **14 bài trắc nghiệm**, **18 hợp âm** (thêm `Cadd9`, `B7`, `F#m`), thêm chuyên đề `lead-barre` (**Lead & Chặn**: `th-barre-power`, `th-pentatonic-box`, `barre-f-c-am-g`, `barre-bm-g-d-a`, `scale-am-pentatonic`, `scale-c-major-open`, `lead-blues-riff`, `q-barre-lead`) và minh hoạ `pentatonicBox` (phím 4–8).

### Lệnh & Kết quả kiểm tra
- `./Tools/run_checks.sh`:
  - `PASS: curriculum, catalog, tuner, instruments, quiz, skills, fretmapper, playalong, placement, program, tabomr, coach, model integration, score timing, audio mix, highway3d, audiodsp, studio`
- `Tools/.venv/bin/python Tools/melody_check/check_melodies.py --no-wav`:
  - `12/12 passed`, mã thoát `0`, `0` lỗi khả năng bấm / quạt dây trên toàn bộ `48` bài học.
- Build Simulator `iPhone 17` (`34988FC2-9DB8-47DE-9B22-A0E203E769D2`) và `iPad Pro 11-inch (M5)` (`2FBE55C4-6BC0-4F6B-AA0B-83E65981A554`) với `-derivedDataPath /tmp/sakura-dd-qa CODE_SIGNING_ALLOWED=NO build`:
  - Cả hai đều `** BUILD SUCCEEDED **`.
- Kích thước gói `.app` (`du -sh "/tmp/sakura-dd-qa/Build/Products/Debug-iphonesimulator/Sakura Guitar.app"`): **`89M`**.
- Kiểm thử Simulator (`iPhone 17`, `iPad Pro 13-inch (M5)`): xác nhận thanh 5 tab gọn trên iPhone 393pt và sidebar 5 mục trên iPad; `StudioHubView`, `ProgramView` (`Thành tích`), `ScaleJamView`, `ChordTrainerView`, `MetronomeView`, `EarTrainerView`, `unit:lead-barre` (Easy & Pro), 18 hợp âm 4 màu, `pentatonicBox`, và `PlayAlongView` (3D tràn viền + lặp đoạn + viền combo + đo nhịp + 1 dòng top bar Easy/Pro, bóng 3D dịch chuyển `852.587` px trên iPhone và `1.567.028` px trên iPad Pro 13).

## Phase 10 — Warm Daylight Tactile UI, 100% Landscape UX & Simply-Guitar 3D Stage (09/12/2026)

### Đã hoàn tất
- **Hệ thống giao diện Warm Daylight & Khóa ngang Landscape ([GuitarTheme.swift](Sakura%20Guitar/Views/GuitarTheme.swift), [EasyKit.swift](Sakura%20Guitar/Views/EasyKit.swift), [Info.plist](Sakura%20Guitar/Info.plist), [project.pbxproj](Sakura%20Guitar.xcodeproj/project.pbxproj), [SakuraGuitarApp.swift](Sakura%20Guitar/SakuraGuitarApp.swift), [StudioSplash.swift](Sakura%20Guitar/Views/StudioSplash.swift), [SettingsSheet.swift](Sakura%20Guitar/Views/SettingsSheet.swift), [SongCreditsView.swift](Sakura%20Guitar/Views/Songs/SongCreditsView.swift), [.gitignore](.gitignore))**:
  - Chuyển toàn bộ bảng màu sang Warm Daylight (kem ấm `#F6F3EC`, thẻ trắng nổi 3D viền/đế `#E1DACB`/`#D2C9B8`, mực `#1E242B`, CTA xanh lá `#22C55E`/`#169C46`, `ivoryPaper`, `meadowTop`/`Mid`/`Bottom`) cùng `BentoCard`, `GuitarButtonStyle`, `TactileCardButtonStyle`, `GuitarBackButton`, ép `.preferredColorScheme(.light)` và xoá sạch ghi đè dark mode.
  - Khoá xoay ngang `LandscapeLeft`/`LandscapeRight` trên cả iPhone & iPad (`UIRequiresFullScreen = YES`, `UIApplicationSupportsMultipleScenes = NO`, `AppOrientationDelegate.enforceLandscape()`), thay sidebar/tab-bar bằng thanh pill điều hướng ngang thống nhất 4 tab (`Học`, `Bài hát`, `Lên dây`, `Công cụ`) kèm chuỗi lửa/sao bên trái và Cài đặt bên phải.
  - Thiết kế lại `LearnGuitarView` thành bố cục 2 vùng ngang (thẻ `Bài tiếp theo` + `BẮT ĐẦU ▶` + `Ôn 30 giây` / `Lộ trình` bên trái; dải chương cuộn ngang / lưới 3 cột bên phải) và `UnitView` thành lộ trình bậc đá ngang (`TapHint("Bắt đầu!")`) ở chế độ Dễ, lưới thẻ 3 cột ở chế độ Tab.
- **Màn hình luyện tập 2 cột, Bản nhạc giấy ngà & Lộ trình Warm Daylight ([LessonPracticeView.swift](Sakura%20Guitar/Views/LessonPracticeView.swift), [GuitarScoreView.swift](Sakura%20Guitar/Views/GuitarScoreView.swift), [WarmupView.swift](Sakura%20Guitar/Views/Warmup/WarmupView.swift), [DailyStreakOverlay.swift](Sakura%20Guitar/Views/Streak/DailyStreakOverlay.swift), [ProgramView.swift](Sakura%20Guitar/Views/Program/ProgramView.swift), [ProgramSetupView.swift](Sakura%20Guitar/Views/Program/ProgramSetupView.swift), [SessionRunnerView.swift](Sakura%20Guitar/Views/Program/SessionRunnerView.swift), [WeeklyCheckinView.swift](Sakura%20Guitar/Views/Program/WeeklyCheckinView.swift), [PlacementTestView.swift](Sakura%20Guitar/Views/Placement/PlacementTestView.swift))**:
  - `LessonPracticeView` chia 2 cột ngang cho cả Dễ (sơ đồ hợp âm gỗ chạm nghe được hoặc cần đàn nốt mở + legend 4 ngón + nút `VÀO CHƠI ĐÀN`) và Tab (`GuitarScoreView` giấy ngà + cần đàn + dải ô nhịp trái, `Điều khiển` / `Gợi ý` / `Kỹ năng` phải).
  - `WarmupView`, `DailyStreakOverlay`, cụm `Program` (bổ sung `.toolbar(.hidden, for: .navigationBar)` trên `ProgramView`) và `PlacementTestView` chuyển sang thẻ nổi 3D nền kem ấm vừa khít chiều cao ngang iPhone.
- **Sân khấu 3D Simply Guitar, Sơ đồ gỗ & Tuner Studio ([Highway3D.swift](Sakura%20Guitar/Core/Highway3D.swift), [Highway3DCanvas.swift](Sakura%20Guitar/Views/PlayAlong/Highway3DCanvas.swift), [PlayAlongView.swift](Sakura%20Guitar/Views/PlayAlong/PlayAlongView.swift), [Diagrams](Sakura%20Guitar/Views/Diagrams), [TunerView.swift](Sakura%20Guitar/Views/TunerView.swift), [HeadstockView.swift](Sakura%20Guitar/Views/HeadstockView.swift), [ChordLibraryView.swift](Sakura%20Guitar/Views/ChordLibraryView.swift), [LibraryView.swift](Sakura%20Guitar/Views/Library/LibraryView.swift), [ImportReviewView.swift](Sakura%20Guitar/Views/Library/ImportReviewView.swift), [TabImportView.swift](Sakura%20Guitar/Views/Library/TabImportView.swift))**:
  - Sân khấu `PlayAlongView` Dễ dùng nền đồng cỏ nắng xanh tươi, cần đàn gỗ hồng mộc 3D nổi khối kèm thanh minimap & thẻ hợp âm nổi đáy màn hình; chế độ Tab giữ khuông 2D gỗ hồng mộc rõ nét; toàn bộ `Diagrams/*` dùng cần đàn gỗ + xương ngựa ngà + mực tương phản cao trên giấy ngà.
  - `TunerView` + `HeadstockView` 2 cột vừa khít iPhone ngang và iPad; `ChordLibraryView` 2 khung ngang cho 18 hợp âm; `LibraryView` nền kem ấm có nút lọc, `Quét Tab từ Ảnh / PDF` và `▶ Chơi`.
- **Trắc nghiệm, Lý thuyết & Công cụ Studio ngang 2 cột ([QuizView.swift](Sakura%20Guitar/Views/QuizView.swift), [TheoryCardsView.swift](Sakura%20Guitar/Views/TheoryCardsView.swift), [StudioHubView.swift](Sakura%20Guitar/Views/Studio/StudioHubView.swift), [ChordTrainerView.swift](Sakura%20Guitar/Views/Studio/ChordTrainerView.swift), [ScaleJamView.swift](Sakura%20Guitar/Views/Studio/ScaleJamView.swift), [MetronomeView.swift](Sakura%20Guitar/Views/Studio/MetronomeView.swift), [EarTrainerView.swift](Sakura%20Guitar/Views/Studio/EarTrainerView.swift))**:
  - Đồng bộ bố cục 2–3 cột ngang Warm Daylight cho 4 công cụ Studio, `QuizView` và `TheoryCardsView`, không cắt xén trên chiều cao ngang 393pt.

### Lệnh & Kết quả kiểm tra
- `./Tools/run_checks.sh`:
  - `PASS: curriculum, catalog, tuner, instruments, quiz, skills, fretmapper, playalong, placement, program, tabomr, coach, model integration, score timing, audio mix, highway3d, audiodsp, studio`
- `Tools/.venv/bin/python Tools/melody_check/check_melodies.py --no-wav`:
  - `12/12 passed`, mã thoát `0`.
- Build Simulator `iPhone 17` (`34988FC2-9DB8-47DE-9B22-A0E203E769D2`) và `iPad Pro 11-inch (M5)` (`2FBE55C4-6BC0-4F6B-AA0B-83E65981A554`) với `-derivedDataPath /tmp/sakura-dd-qa CODE_SIGNING_ALLOWED=NO build`:
  - Cả hai đều `** BUILD SUCCEEDED **`, kích thước `.app` **`88M`**.
- Kiểm thử Simulator (`iPhone 17`, `iPad Pro 13-inch (M5)`): xác nhận lần mở đầu trên iPad Pro 13 vào thẳng chế độ ngang (`UIApplicationSupportsMultipleScenes = false`), 0 ghi đè dark mode, 1 nút `< Quay lại` trên `ProgramView`, mọi màn hình `Học`, `Unit`, `Lesson` (Dễ/Tab), `PlayAlong` 3D (dịch chuyển `4504` px trên iPhone 17 và `1855` px trên iPad Pro 13), `Bài hát`, `Lên dây`, `Công cụ`, `Thư viện hợp âm`, `Lộ trình`, `Ôn bài cũ`, `Trắc nghiệm`, `Lý thuyết` hiển thị rõ nét không chồng chéo.

## Phase 11 — Nano Banana Pro Visual Storytelling Artwork Across Chapters, Lessons, Songs & Tools (09/12/2026)

### Đã hoàn tất
- **Hệ thống minh hoạ `LessonArtwork` + `LessonArtView` & 18 bộ ảnh Nano Banana Pro ([LessonArtwork.swift](Sakura%20Guitar/Core/LessonArtwork.swift), [LessonArtworkTests.swift](Tests/LessonArtworkTests.swift), [GuitarCoreChecks.swift](Tests/GuitarCoreChecks.swift), [EasyKit.swift](Sakura%20Guitar/Views/EasyKit.swift), `Sakura Guitar/Assets.xcassets/LessonArt/`)**:
  - Tạo mới `LessonArtwork` thuần `Foundation` ánh xạ toàn bộ 8 chương/tra cứu, 48 bài học, 16 thẻ lý thuyết, 14 bài trắc nghiệm và 4 công cụ Studio tới 18 bộ ảnh 16:9 (`800×450` JPEG q84, tổng `2.18 MB` trong `Assets.xcassets/LessonArt/`, không dùng `provides-namespace`).
  - `LessonArtworkTests` kiểm định phủ 100% mục học, tồn tại đủ 18 `.imageset` trên đĩa và bất biến **không hai mục liền kề nào trùng ảnh** trên cả 7 chương, 12 bài hát và 9 điệu quạt.
  - Bổ sung `LessonArtView` (`Color.clear` + `overlay` + `clipShape`) an toàn bố cục trong `EasyKit.swift` để ảnh `.scaledToFill()` không làm phình thẻ.
- **Minh hoạ Trang chủ, Lộ trình bài học, Luyện tập, Thư viện, Lý thuyết & Phòng tập ([LearnGuitarView.swift](Sakura%20Guitar/Views/LearnGuitarView.swift), [UnitView.swift](Sakura%20Guitar/Views/UnitView.swift), [LessonPracticeView.swift](Sakura%20Guitar/Views/LessonPracticeView.swift), [ProgramView.swift](Sakura%20Guitar/Views/Program/ProgramView.swift), [LibraryView.swift](Sakura%20Guitar/Views/Library/LibraryView.swift), [TheoryCardsView.swift](Sakura%20Guitar/Views/TheoryCardsView.swift), [StudioHubView.swift](Sakura%20Guitar/Views/Studio/StudioHubView.swift))**:
  - `LearnGuitarView`: thẻ `BÀI TIẾP THEO` và cả 8 thẻ chương (7 chương + `18 Hợp âm`) nâng cấp thành thẻ minh hoạ Warm Daylight; `UnitView`: từng bước bậc đá ngang và lưới 3 cột Tab đều mang ảnh minh hoạ riêng biệt.
  - `LessonPracticeView` hiển thị ảnh minh hoạ đầu thẻ hành động (Dễ) và thẻ `Gợi ý` (Tab), vừa khít chiều cao ngang `393pt`; `ProgramView` thêm banner ảnh trên 12 chặng lộ trình.
  - `LibraryView` thay biểu tượng chung bằng ảnh bìa `78×52` rõ nét (hỗ trợ ảnh quét OMR) kèm ảnh hero `128pt` bên khung xem trước iPad; `TheoryCardsView` ghép sơ đồ lý thuyết trái với minh hoạ trực quan phải; `StudioHubView` hiển thị ảnh riêng cho 4 công cụ (`Đổi hợp âm 60s`, `Máy đếm nhịp`, `Cần đàn & Nhạc đệm`, `Luyện tai nghe`).

### Lệnh & Kết quả kiểm tra
- `./Tools/run_checks.sh`:
  - `PASS: curriculum, catalog, tuner, instruments, quiz, skills, fretmapper, playalong, placement, program, tabomr, coach, model integration, score timing, audio mix, highway3d, audiodsp, studio, lessonart`
- `Tools/.venv/bin/python Tools/melody_check/check_melodies.py --no-wav`:
  - `12/12 passed`, mã thoát `0`.
- Build Simulator `iPhone 17` (`34988FC2-9DB8-47DE-9B22-A0E203E769D2`) và `iPad Pro 11-inch (M5)` (`2FBE55C4-6BC0-4F6B-AA0B-83E65981A554`) với `-derivedDataPath /tmp/sakura-dd-qa CODE_SIGNING_ALLOWED=NO build`:
  - Cả hai đều `** BUILD SUCCEEDED **`, kích thước `.app` **`90M`** (+2 MB so với Phase 10).
- Kiểm thử Simulator (`iPhone 17`, `iPad Pro 13-inch (M5)`): xác nhận ảnh Nano Banana Pro hiển thị đầy đủ trên `LearnGuitarView`, `UnitView`, `LessonPracticeView` (Dễ/Tab), `LibraryView`, `TheoryCardsView`, `StudioHubView` và `ProgramView` không fallback, không trùng ảnh kề nhau, không cắt chữ trên chiều cao ngang 393pt.

## Phase 12 — Zero-AI Visual Overhaul: Authentic Historical Composer Portraits, Artist Search, Native Vector Covers & Piano-Ecosystem Store Logo (09/12/2026)

### Đã hoàn tất
- **Xoá hoàn toàn ảnh AI `LessonArt/` & Bộ 19 chân dung nhạc sĩ lịch sử ([GuitarMusic.swift](Sakura%20Guitar/Core/GuitarMusic.swift), [guitar-curriculum.json](Sakura%20Guitar/Resources/guitar-curriculum.json), [LessonArtwork.swift](Sakura%20Guitar/Core/LessonArtwork.swift), [LessonArtworkTests.swift](Tests/LessonArtworkTests.swift), [ContentChecks.swift](Tests/ContentChecks.swift), `Sakura Guitar/Assets.xcassets/Composers/`)**:
  - Xoá toàn bộ `Sakura Guitar/Assets.xcassets/LessonArt/` (0 ảnh bài học AI còn lại trong repo).
  - Bổ sung 19 chân dung bảo tàng & ảnh tư liệu Public Domain Wikimedia Commons căn khung mặt `480×480` (`0.93 MB` trong `Assets.xcassets/Composers/`): Beethoven 1804 (*Für Elise 1810*) & 1820 (*Ode to Joy 1824*), Francisco Tárrega 1891/1900, Brahms 1866 (*Wiegenlied 1868*), Robert Burns 1787, Mozart 1780, J.S. Bach 1746, Pachelbel 1680, Franz Xaver Gruber 1846, James Lord Pierpont 1857, Mildred & Patty Hill 1893, John Newton 1772, Fernando Sor, Caravaggio 1596, Vermeer 1672, William Sandys 1823, George Petrie 1855 và ảnh tư liệu Guitar Mỹ 1933 (Library of Congress).
  - Mở rộng `LessonCredit` (`artist`, `year`, `eraNote`, `portraitAsset`) cho toàn bộ 19 bài hát; thêm `LessonCoverStyle` (8 kiểu phủ 100% chương, bài học, thẻ lý thuyết, trắc nghiệm, công cụ Studio) và kiểm thử tự động trong `LessonArtworkTests`.
- **Ảnh bìa Vector thuần SwiftUI & Tìm kiếm theo nghệ sĩ ([EasyKit.swift](Sakura%20Guitar/Views/EasyKit.swift), [LearnGuitarView.swift](Sakura%20Guitar/Views/LearnGuitarView.swift), [UnitView.swift](Sakura%20Guitar/Views/UnitView.swift), [LibraryView.swift](Sakura%20Guitar/Views/Library/LibraryView.swift), [SongCreditsView.swift](Sakura%20Guitar/Views/Songs/SongCreditsView.swift), [LessonPracticeView.swift](Sakura%20Guitar/Views/LessonPracticeView.swift), [ProgramView.swift](Sakura%20Guitar/Views/Program/ProgramView.swift), [TheoryCardsView.swift](Sakura%20Guitar/Views/TheoryCardsView.swift), [StudioHubView.swift](Sakura%20Guitar/Views/Studio/StudioHubView.swift))**:
  - Nâng cấp `LessonArtView` (trong `EasyKit.swift`) dựng 100% đồ hoạ vector sắc nét (cần đàn gỗ, thế bấm, hoa văn lỗ thoát âm + mũi tên quạt, rosette p-i-m-a, khuông nhạc/TAB, công cụ Studio) kèm khung chân dung bảo tàng `ComposerPortraitCover` (có ghi chú `NĂM YYYY` không chạm badge góc trên) và `MasterTrioCover` trên Chương 6.
  - `LibraryView` bổ sung thanh tìm kiếm theo tên bài/nghệ sĩ/năm, dải lọc `Nghệ sĩ` kèm avatar chân dung tròn, năm sáng tác và hộp lịch sử `eraNote` (đồng bộ sang `SongCreditsView` & `LessonPracticeView`).
- **Biểu tượng đồng bộ hệ sinh thái `Piano for Free` & Bộ tài nguyên Store (`Sakura Guitar/Assets.xcassets/AppIcon.appiconset/`, [StoreAssets](StoreAssets/))**:
  - Cập nhật `Guitar.png` & `GuitarDark.png` (`1024×1024`, 24-bit RGB, `hasAlpha: no`) cùng đầy đủ bộ xuất bản trong `StoreAssets/`: `Apple-AppStore/AppIcon-1024x1024-iOS.png` (`1024×1024`, `hasAlpha: no`), `Google-PlayStore/PlayStore-Icon-512x512.png` (`512×512`, `301K`), `Google-PlayStore/PlayStore-FeatureGraphic-1024x500.png` (`1024×500`, `543K`), `Master/SakuraGuitar-Icon-1024x1024.png` và hướng dẫn `README-Store-Upload.md`.

### Lệnh & Kết quả kiểm tra
- `./Tools/run_checks.sh`:
  - `PASS: curriculum, catalog, tuner, instruments, quiz, skills, fretmapper, playalong, placement, program, tabomr, coach, model integration, score timing, audio mix, highway3d, audiodsp, studio, lessonart`
- `Tools/.venv/bin/python Tools/melody_check/check_melodies.py --no-wav`:
  - `12/12 passed`, mã thoát `0`.
- Build Simulator `iPhone 17` (`34988FC2-9DB8-47DE-9B22-A0E203E769D2`) và `iPad Pro 11-inch (M5)` (`2FBE55C4-6BC0-4F6B-AA0B-83E65981A554`) với `-derivedDataPath /tmp/sakura-dd-qa CODE_SIGNING_ALLOWED=NO build`:
  - Cả hai đều `** BUILD SUCCEEDED **`, kích thước `.app` **`93M`**.
- Kiểm thử Simulator (`iPhone 17`, `iPad Pro 13-inch (M5)`): xác nhận toàn bộ màn hình `Học`, `Unit`, `LibraryView`, `LessonPracticeView`, `TheoryCardsView`, `StudioHubView`, `ProgramView` dùng vector thuần hoặc chân dung Wikimedia đúng thời kỳ sáng tác, tìm/lọc nghệ sĩ chính xác, `contact_sheet.jpg` không cắt đầu, `StoreAssets/` đạt chuẩn Apple/Google.

## Phase 13 — 3D SceneKit Hand & Tuner Coach, 4-Tier Multi-Exercise SubLessons + Spaced Review, Angry Birds 3-Star Scoring, Subscription Hearts & Placement Onboarding (10/12/2026)

### Đã hoàn tất
- **Lộ trình 4 Cấp độ, Bài con đa bài tập + Ôn tập xen kẽ, Sao Angry Birds & Tim gói Pro ([CourseProgression.swift](Sakura%20Guitar/Core/CourseProgression.swift), [CourseProgressionTests.swift](Tests/CourseProgressionTests.swift), [GuitarCoreChecks.swift](Tests/GuitarCoreChecks.swift))**:
  - Thêm `DifficultyTier` (`Cấp 1 · Nhập môn` → `Cấp 4 · Nâng cao`), `SubLesson` & `SubExercise` (`.hand3D`, `.theory`, `.drill`, `.practice`, `.spacedReview` tự động ôn bài cũ cuối mỗi bài con), `StarProgressStore` (chấm `0–3★` ngưỡng `90%/75%/60%`, lưu `guitar.sublessonStars.v1`) và `HeartsState` (`5/5` tim miễn phí, hồi +1 tim mỗi 3 giờ, `Sakura Pro ❤️∞`, lưu `guitar.hearts.v1`).
- **Mô phỏng Bàn tay 3D SceneKit & Đặt ngón trực quan ([Hand3DPoseEngine.swift](Sakura%20Guitar/Core/Hand3DPoseEngine.swift), [Hand3DCoachView.swift](Sakura%20Guitar/Views/Hand3D/Hand3DCoachView.swift), [Hand3DTests.swift](Tests/Hand3DTests.swift), [ChordLibraryView.swift](Sakura%20Guitar/Views/ChordLibraryView.swift), [LessonPracticeView.swift](Sakura%20Guitar/Views/LessonPracticeView.swift), [TheoryCardsView.swift](Sakura%20Guitar/Views/TheoryCardsView.swift))**:
  - Dựng cần đàn gỗ hồng mộc/thích 3D kèm 6 dây đồng/bạc, lược đàn ngà và bàn tay trái 3D có khớp ngón `1..4` tô màu, chiếu ngang `SCNCamera.projectionDirection = .horizontal` với 3 góc nhìn (`Góc nhìn của bạn`, `Nghiêng 3D`, `Chính diện`), xoay 360° và hoạt cảnh `Xem đặt từng ngón` phát âm Karplus–Strong.
  - Tích hợp mặc định vào `SubLessonRunnerView`, `LessonPracticeView` chế độ Dễ (`Bàn tay 3D | Sơ đồ gỗ`), toàn bộ 18 hợp âm trong `ChordLibraryView` và các thẻ kỹ thuật của `TheoryCardsView`.
- **Huấn luyện viên vặn khoá Tuner, Lộ trình bài con, Trình độ đầu vào & Paywall ([TunerView.swift](Sakura%20Guitar/Views/TunerView.swift), [HeadstockView.swift](Sakura%20Guitar/Views/HeadstockView.swift), [SubLessonRunnerView.swift](Sakura%20Guitar/Views/SubLesson/SubLessonRunnerView.swift), [PlacementOnboardingView.swift](Sakura%20Guitar/Views/Placement/PlacementOnboardingView.swift), [PlacementTestView.swift](Sakura%20Guitar/Views/Placement/PlacementTestView.swift), [SubscriptionPaywallSheet.swift](Sakura%20Guitar/Views/Subscription/SubscriptionPaywallSheet.swift), [SakuraGuitarApp.swift](Sakura%20Guitar/SakuraGuitarApp.swift), [LearnGuitarView.swift](Sakura%20Guitar/Views/LearnGuitarView.swift), [UnitView.swift](Sakura%20Guitar/Views/UnitView.swift), [QuizView.swift](Sakura%20Guitar/Views/QuizView.swift), [StudioHubView.swift](Sakura%20Guitar/Views/Studio/StudioHubView.swift), [LibraryView.swift](Sakura%20Guitar/Views/Library/LibraryView.swift), [SongCreditsView.swift](Sakura%20Guitar/Views/Songs/SongCreditsView.swift), [guitar-curriculum.json](Sakura%20Guitar/Resources/guitar-curriculum.json))**:
  - `TunerView` + `HeadstockView` thêm chế độ `Hướng dẫn vặn khóa` (vòng sáng củ khoá đang chỉnh, cung xoay `↺/↻`, dải 6 dây chạm nghe mẫu).
  - Xoá sạch chú thích nguồn ảnh/link thừa (`Chân dung`, `Ảnh tư liệu`, `Tranh bảo tàng`, `Nguồn bản nhạc`) trong `guitar-curriculum.json`, `LibraryView` và `SongCreditsView`.

### Lệnh & Kết quả kiểm tra
- `./Tools/run_checks.sh`:
  - `PASS: curriculum, catalog, tuner, instruments, quiz, skills, fretmapper, playalong, placement, program, tabomr, coach, model integration, score timing, audio mix, highway3d, audiodsp, studio, lessonart, progression, hand3d` (đủ 21 bộ kiểm thử).
- `Tools/.venv/bin/python Tools/melody_check/check_melodies.py --no-wav`:
  - `12/12 passed`, mã thoát `0`.
- Build Simulator `iPhone 17` (`34988FC2-9DB8-47DE-9B22-A0E203E769D2`) và `iPad Pro 11-inch (M5)` (`2FBE55C4-6BC0-4F6B-AA0B-83E65981A554`) với `-derivedDataPath /tmp/sakura-dd-qa CODE_SIGNING_ALLOWED=NO build`:
  - Cả hai đều `** BUILD SUCCEEDED **`, kích thước `.app` **`98M`**.
- Kiểm thử Simulator (`iPhone 17`, `iPad Pro 13-inch (M5)`): xác nhận màn hình chào `PlacementOnboardingView`, thanh trên (`🔥 · ⭐ · ❤️ 5/5`), thanh 4 cấp độ trên `Học`, bản đồ sao `SubLesson` trên `UnitView`, bàn tay 3D SceneKit trên `SubLessonRunnerView` / `LessonPracticeView` / `ChordLibraryView` / `TheoryCardsView`, hướng dẫn vặn khoá `TunerView`, và hộp thoại `Sakura Pro` khi `0/5 ❤️`.

## Phase 14 — Blender 5.2.2 LTS Skinned 22-Bone 3D Guitarist Hand (SCNSkinner) & C-Profile Acoustic Guitar Stage (11/12/2026)

### Đã hoàn tất
- **Tài nguyên Blender 5.2.2 LTS & Động học 22 xương thuần Foundation ([SakuraGuitarHandRig.blend](StoreAssets/3D-Source/SakuraGuitarHandRig.blend), [SakuraGuitarHandRig.usdz](StoreAssets/3D-Source/SakuraGuitarHandRig.usdz), [guitar-hand-rig.json](Sakura%20Guitar/Resources/guitar-hand-rig.json), [GuitarHandRigAsset.swift](Sakura%20Guitar/Core/GuitarHandRigAsset.swift), [Hand3DPoseEngine.swift](Sakura%20Guitar/Core/Hand3DPoseEngine.swift), [Hand3DTests.swift](Tests/Hand3DTests.swift))**:
  - Xuất cảnh studio Blender 5.2.2 LTS (`LeftHand_Mesh` 3.682 đỉnh tứ giác Catmull-Clark, 6 khe vật liệu da/móng/4 đai màu, bộ xương 22 khớp `LeftHand_Armature`, cần đàn gỗ thích chữ C + đầu đàn nghiêng + 6 khoá chrome + lược ngà có rãnh + 9 phím niken logarit + thùng đàn spruce/mahogany hình số 8 + hoa văn rosette + 6 dây 3D + phím gảy san hô `RightHand_Pick`).
  - Nạp trước hệ toạ độ SceneKit qua `guitar-hand-rig.json` (~1.1 MB) cùng `GuitarHandRigAsset` và `Hand3DPose.resolvedRigPose(in:pressedFingers:)` hỗ trợ đủ 18 hợp âm (`pressed` / `hover` / ngón cái áp cần chữ C) và 231 thế bấm nốt đơn / fingerstyle, kiểm định chặt chẽ trong `Hand3DTests`.
- **Trình diễn `SCNSkinner` thời gian thực & Góc soi vòm ngón ([Hand3DCoachView.swift](Sakura%20Guitar/Views/Hand3D/Hand3DCoachView.swift), [ChordLibraryView.swift](Sakura%20Guitar/Views/ChordLibraryView.swift))**:
  - Dựng bàn tay da thật hữu cơ `SCNSkinner` 22 xương uốn mượt `simd_quatf` qua `SCNTransaction`, kèm 11 khối `GuitarStage`, 6 dây 3D lún động `-0.024` khi bấm, hạt đánh dấu buông/tắt tại lược đàn, vòng sáng đích và hoạt cảnh phím gảy `RightHand_Pick` quét dây khi `Gảy thử`.
  - Hỗ trợ 4 góc máy (`👁 Góc nhìn của bạn`, `📐 Nghiêng 3D`, `🔍 Soi vòm ngón`, `🎯 Chính diện`), nút bật/tắt `🎨 Đai màu`, co nhãn gọn không cắt chữ trên cả `SubLessonRunnerView`, `LessonPracticeView`, `ChordLibraryView` (thêm `-debugChord` / `-debugHandCamera`) và `TheoryCardsView`.

### Lệnh & Kết quả kiểm tra
- `./Tools/run_checks.sh`:
  - `PASS: curriculum, catalog, tuner, instruments, quiz, skills, fretmapper, playalong, placement, program, tabomr, coach, model integration, score timing, audio mix, highway3d, audiodsp, studio, lessonart, progression, hand3d` (đủ 21 bộ kiểm thử).
- `Tools/.venv/bin/python Tools/melody_check/check_melodies.py --no-wav`:
  - `12/12 passed`, mã thoát `0`.
- Build Simulator `iPhone 17` (`34988FC2-9DB8-47DE-9B22-A0E203E769D2`) và `iPad Pro 11-inch (M5)` (`2FBE55C4-6BC0-4F6B-AA0B-83E65981A554`) với `-derivedDataPath /tmp/sakura-dd-qa CODE_SIGNING_ALLOWED=NO build`:
  - Cả hai đều `** BUILD SUCCEEDED **`, kích thước `.app` **`99M`**.
- Kiểm thử Simulator (`iPhone 17`, `iPad Pro 13-inch (M5)`): xác nhận `C` (`side3D`, `tunnelArch`, `playerPOV`), `G`, `F·chặn` (`SCNSkinner` chặn phẳng phím 1), `SubLessonRunnerView`, `LessonPracticeView` Dễ và `TheoryCardsView` hiển thị tự nhiên, đủ 4 nút góc máy + `Đai màu` không cắt chữ.

## Phase 15 — Multi-Sampled Studio Acoustic Steel-String Guitar SoundBank, Room Reverb & Dreadnought 3D Body Upgrade (11/12/2026)

### Đã hoàn tất
- **Ngân hàng mẫu đàn Guitar Acoustic & Classic thu âm thật ([build_acoustic_bank.py](Tools/build_acoustic_bank.py), [acoustic-guitar-bank.bin](Sakura%20Guitar/Resources/acoustic-guitar-bank.bin), [GeneralUser-GS-LICENSE.txt](Sakura%20Guitar/Resources/GeneralUser-GS-LICENSE.txt))**:
  - Trích xuất 22 vùng mẫu thu phòng thu từ `GeneralUser-GS.sf2` (10 vùng dây sắt Acoustic `E2..E6`, `id=0` và 12 vùng dây nylon Classic, `id=1`, `406.453` mẫu PCM16, định dạng nhị phân `"SGAB"` v1 dung lượng `795 KB`) kèm giấy phép gốc `GeneralUser-GS-LICENSE.txt`.
- **Động cơ phát âm đa vùng & Hồi âm phòng thu ([AcousticSampleBank.swift](Sakura%20Guitar/Core/AcousticSampleBank.swift), [PracticeSound.swift](Sakura%20Guitar/Core/PracticeSound.swift), [GuitarAudio.swift](Sakura%20Guitar/Core/GuitarAudio.swift), [AudioDSPChecks.swift](Tests/AudioDSPChecks.swift))**:
  - Nạp nhị phân thuần `Foundation` (`AcousticSampleBank.shared` hỗ trợ cả `Bundle.main` và chạy test CLI), nội suy bậc 3 Catmull-Rom 4 điểm có nối vòng lặp mượt (`loopStart..<loopEnd`), hiệu chuẩn cao độ `A4 = 440 Hz` sai số `< 8 cents` trên mọi dây và phím đàn, EQ cộng hưởng thùng gỗ Sitka Spruce Dreadnought (`105 Hz`, `220 Hz`, `3.1 kHz` steel / `2.6 kHz` nylon), gảy rải dây trầm tự nhiên và giữ fallback Karplus–Strong nếu thiếu tệp.
  - Nối `AVAudioPlayerNode` qua `AVAudioUnitReverb` (`.smallRoom`, `wetDryMix = 10%`) → `engine.mainMixerNode` trong `GuitarAudio.start(...)` cho toàn bộ hợp âm, bài học, tuner, mô phỏng tay 3D, khởi động và đệm nhịp.
- **Nâng cấp Thùng đàn Dreadnought 3D, Viền trắng, Pickguard giọt nước & Chế độ Acoustic/Classic ([SakuraGuitarHandRig.blend](StoreAssets/3D-Source/SakuraGuitarHandRig.blend), [SakuraGuitarHandRig.usdz](StoreAssets/3D-Source/SakuraGuitarHandRig.usdz), [guitar-hand-rig.json](Sakura%20Guitar/Resources/guitar-hand-rig.json), [Hand3DCoachView.swift](Sakura%20Guitar/Views/Hand3D/Hand3DCoachView.swift), [Hand3DTests.swift](Tests/Hand3DTests.swift))**:
  - Mở rộng `guitar-hand-rig.json` lên `14` `stageMeshes` với `Guitar_BodyBinding` trắng kem (`#FAF6EE`), miếng bảo vệ `Guitar_Pickguard` đồi mồi sẫm (`#2C150E`), ngựa đàn hồng mộc kèm lược xương trắng & 6 chốt dây `Guitar_BridgeSaddle`, mặt Sitka Spruce (`#DFB478`) và hông gỗ gụ (`#BC6026`) hai mặt (`isDoubleSided = true`).
  - Tự động chuyển hình ảnh theo `@AppStorage("guitar.instrument")`: chế độ `Acoustic` hiện `Guitar_Pickguard`, phím gảy `RightHand_Pick` và dây đồng phosphor; chế độ `Classic` ẩn miếng bảo vệ & phím gảy và chuyển sang dây treble pearl-nylon.

### Lệnh & Kết quả kiểm tra
- `./Tools/run_checks.sh`:
  - `PASS: curriculum, catalog, tuner, instruments, quiz, skills, fretmapper, playalong, placement, program, tabomr, coach, model integration, score timing, audio mix, highway3d, audiodsp, studio, lessonart, progression, hand3d` (đủ 21 bộ kiểm thử).
- `Tools/.venv/bin/python Tools/melody_check/check_melodies.py --no-wav`:
  - `12/12 passed`, mã thoát `0`.
- Build Simulator `iPhone 17` (`34988FC2-9DB8-47DE-9B22-A0E203E769D2`) và `iPad Pro 11-inch (M5)` (`2FBE55C4-6BC0-4F6B-AA0B-83E65981A554`) với `-derivedDataPath /tmp/sakura-dd-qa CODE_SIGNING_ALLOWED=NO build`:
  - Cả hai đều `** BUILD SUCCEEDED **`, kích thước `.app` **`100M`**, xác nhận có `acoustic-guitar-bank.bin` (`795K`) và `GeneralUser-GS-LICENSE.txt` (`2.3K`) trong bundle.
- Kiểm thử Simulator (`iPhone 17`, `iPad Pro 13-inch (M5)`): xác nhận `ChordLibraryView` góc `side3D` ở chế độ `Acoustic` (mặt Sitka spruce, viền trắng, pickguard đồi mồi, phím gảy, 22 xương `SCNSkinner`) và `Classic` (ẩn pickguard + phím gảy, dây nylon ngà).

## Phase 16 — Unlooped Full-Decay Studio Guitar Recordings, Real Fret-Slide String Squeaks & Supinated Human Hand Poses (11/12/2026)

### Đã hoàn tất
- **Ngân hàng thu âm không vòng lặp & Tiếng két két chuyển dây thật 44.1 kHz ([build_acoustic_bank.py](Tools/build_acoustic_bank.py), [acoustic-guitar-bank.bin](Sakura%20Guitar/Resources/acoustic-guitar-bank.bin), [GeneralUser-GS-LICENSE.txt](Sakura%20Guitar/Resources/GeneralUser-GS-LICENSE.txt))**:
  - Nâng cấp `acoustic-guitar-bank.bin` lên `4.51 MB` (`40` vùng mẫu thu thật không vòng lặp `loop_mode == 0`): `17` vùng dây sắt `FluidR3_GM` Acoustic Steel `2.15s` + `17` vùng dây nylon `FreePats CC0-1.0` Spanish Classical `2.15s` + `6` mẫu thu tiếng rít trượt dây quấn (`44.1 kHz`, `id = 2`), kèm ghi nhận bản quyền đầy đủ trong `GeneralUser-GS-LICENSE.txt`.
- **Động cơ âm thanh một lần & Tự động lồng tiếng trượt phím khi đổi hợp âm ([AcousticSampleBank.swift](Sakura%20Guitar/Core/AcousticSampleBank.swift), [PracticeSound.swift](Sakura%20Guitar/Core/PracticeSound.swift), [AudioDSPChecks.swift](Tests/AudioDSPChecks.swift))**:
  - Hỗ trợ phát đầy độ ngân tự nhiên (`loopMode == 0`) với sai số cao độ `< 8 cents`, bổ sung `renderFretSqueak(...)`, `PracticeSound.fretSlide(...)` và `PracticeSound.chordWithSlide(...)` (chỉ phát tiếng trượt dây quấn trên dây `6..3` Acoustic / `6..4` Classic khi dịch phím `>= 0.5`, không rít trên dây treble nylon).
  - Tích hợp tự động vào `PracticeSound.render`, `PracticeSound.backingLoop` (`ScaleJamView`), `ChordLibraryView`, `ChordTrainerView` và `Hand3DCoachView` mỗi khi đổi thế tay hoặc dịch phím `>= 2` ngăn trên dây trầm.
- **Tư thế bàn tay V9 ngửa cổ tay tự nhiên & Ánh sáng da studio ([SakuraGuitarHandRig.blend](StoreAssets/3D-Source/SakuraGuitarHandRig.blend), [SakuraGuitarHandRig.usdz](StoreAssets/3D-Source/SakuraGuitarHandRig.usdz), [guitar-hand-rig.json](Sakura%20Guitar/Resources/guitar-hand-rig.json), [Hand3DCoachView.swift](Sakura%20Guitar/Views/Hand3D/Hand3DCoachView.swift))**:
  - Giải lại toàn bộ 18 hợp âm và 231 thế bấm với tư thế V9 ôm cần đàn tự nhiên (cẳng tay chéo về thân đàn, lòng bàn tay đỡ dưới cạnh cần, ngón rảnh khum gọn dưới dây 1) cùng vật liệu da `#DC9E76` (`keyLight = 720`, `fillLight = 250`, `backRimLight = 340`, `ambient = 250`) hết cháy sáng trắng.

### Lệnh & Kết quả kiểm tra
- `./Tools/run_checks.sh`:
  - `PASS: curriculum, catalog, tuner, instruments, quiz, skills, fretmapper, playalong, placement, program, tabomr, coach, model integration, score timing, audio mix, highway3d, audiodsp, studio, lessonart, progression, hand3d` (đủ 21 bộ kiểm thử).
- `Tools/.venv/bin/python Tools/melody_check/check_melodies.py --no-wav`:
  - `12/12 passed`, mã thoát `0`.
- Build Simulator `iPhone 17` (`34988FC2-9DB8-47DE-9B22-A0E203E769D2`) và `iPad Pro 11-inch (M5)` (`2FBE55C4-6BC0-4F6B-AA0B-83E65981A554`) với `-derivedDataPath /tmp/sakura-dd-qa CODE_SIGNING_ALLOWED=NO build`:
  - Cả hai đều `** BUILD SUCCEEDED **`, kích thước `.app` **`104M`**, xác nhận có `acoustic-guitar-bank.bin` (`4.5M`) và `guitar-hand-rig.json` (`1.2M`) trong bundle.
- Kiểm thử Simulator (`iPhone 17`, `iPad Pro 13-inch (M5)`): kiểm định toàn bộ 8 hợp âm chuẩn (`C, G, E, Em, D, Dm, A, Am`) + `F·chặn` ở góc `front` và `side3D` xác nhận màu da tự nhiên có khối 3D, móng tay, đai màu rõ nét và tư thế V9 chuẩn giải phẫu.

## Phase 17 — CC0 Artist-Sculpted Anatomical 3D Human Hand & Biomechanical IK Solver (11/12/2026)

### Đã hoàn tất
- **Lưới bàn tay giải phẫu người thật `CC0-1.0` & Bộ xương 22 khớp sơn trọng số thủ công ([SakuraGuitarHandRig.blend](StoreAssets/3D-Source/SakuraGuitarHandRig.blend), [SakuraGuitarHandRig.usdz](StoreAssets/3D-Source/SakuraGuitarHandRig.usdz), [guitar-hand-rig.json](Sakura%20Guitar/Resources/guitar-hand-rig.json), [export_anatomical_hand_rig.py](Tools/export_anatomical_hand_rig.py))**:
  - Thay thế bàn tay ống trụ bằng lưới bàn tay trái + cẳng tay giải phẫu điêu khắc chuẩn `MakeHuman / MPFB2` (`CC0-1.0 Universal Public Domain`, `7.720` đỉnh mịn Subdivision, móng tay 3D lõm khoé, khớp xương MCP/PIP/DIP, nếp lòng bàn tay, đai màu 1 vòng sát gốc ngón `Mat_Band1_Sky..Mat_Band4_Coral`) và bộ xương 22 khớp (`forearm_L`, `forearm_twist_L` xoay ngửa xương quay/trụ, `wrist_L`, `index..pinky`, `thumb`) chuẩn hoá top-4 weight đạt sai số `SCNSkinner` LBS `0.000026`.
  - Xuất `guitar-hand-rig.json` (`1.67 MB`) gồm đủ 18 hợp âm + `open_idle` + 231 thế bấm đơn/đa nốt giải bằng bộ giải IK cơ sinh học Levenberg–Marquardt có giới hạn khớp bản lề PIP/DIP, chống xuyên mặt phím/cần đàn, tách va chạm giữa ngón liền kề và so le ngón thế bấm rộng.
- **Tinh chỉnh SceneKit, Ánh sáng da Studio & Kiểm thử (`Hand3DTests`) ([Hand3DCoachView.swift](Sakura%20Guitar/Views/Hand3D/Hand3DCoachView.swift), [Hand3DTests.swift](Tests/Hand3DTests.swift))**:
  - Tinh chỉnh 4 góc máy (`playerPOV`, `side3D`, `tunnelArch`, `front`), chất liệu da `#DC9C77` (`roughness = 0.58`), móng sừng `#F8E4DA` (`roughness = 0.20`), ánh sáng studio (`keyLight = 590`, `fillLight = 210`, `ambient = 205`) và pha mờ đai màu ngón rảnh (`fraction: 0.16`).
  - Cập nhật `Hand3DTests.swift` kiểm định `vertexCount == 7720` và đầy đủ tên 22 xương giải phẫu.

### Lệnh & Kết quả kiểm tra
- `./Tools/run_checks.sh`:
  - `PASS: curriculum, catalog, tuner, instruments, quiz, skills, fretmapper, playalong, placement, program, tabomr, coach, model integration, score timing, audio mix, highway3d, audiodsp, studio, lessonart, progression, hand3d` (đủ 21 bộ kiểm thử).
- `Tools/.venv/bin/python Tools/melody_check/check_melodies.py --no-wav`:
  - `12/12 passed`, mã thoát `0`.
- Build Simulator `iPad Pro 13-inch (M5)` (`CCD92471-56A4-468A-8F8B-84C0735CBC07`) và `iPhone 17` (`34988FC2-9DB8-47DE-9B22-A0E203E769D2`) với `-derivedDataPath /tmp/sakura-dd-qa CODE_SIGNING_ALLOWED=NO build`:
  - Cả hai đều `** BUILD SUCCEEDED **`, kích thước `.app` **`104M`**, xác nhận `guitar-hand-rig.json` (`1.7M`) và `acoustic-guitar-bank.bin` (`4.5M`) trong bundle.
- Kiểm thử Simulator (`iPad Pro 13-inch (M5)`, `iPhone 17`): kiểm định đủ 8 hợp âm (`C, G, E, Em, D, Dm, A, Am`) + `F·chặn` trên cả 4 góc máy (`front`, `playerPOV`, `side3D`, `tunnelArch`), xác nhận giải phẫu ngón tay thật, móng tay, khớp gập tự nhiên và không cắt chữ trên cả iPad lẫn iPhone Landscape.

## Phase 18 — Sub-0.2mm 2-Stage Biomechanical Pose Training, Colored Fingertip Caps & Full All-String 3D Barre Clamp (11/12/2026)

### Đã hoàn tất
- **Lưới 10 phân vùng màu đầu ngón & Huấn luyện tư thế 2 giai đoạn chuẩn `< 0.2 mm` ([export_anatomical_hand_rig.py](Tools/export_anatomical_hand_rig.py), [SakuraGuitarHandRig.blend](StoreAssets/3D-Source/SakuraGuitarHandRig.blend), [SakuraGuitarHandRig.usdz](StoreAssets/3D-Source/SakuraGuitarHandRig.usdz), [guitar-hand-rig.json](Sakura%20Guitar/Resources/guitar-hand-rig.json))**:
  - Mở rộng `LeftHand_Mesh` lên 10 submesh (`Mat_HumanSkin`, `Mat_Fingernail`, `Mat_Band1..4` đai gốc ngón, `Mat_Tip1..4` mũ đầu ngón + móng 3D), chạy bộ huấn luyện Levenberg–Marquardt 2 giai đoạn đa khởi tạo đạt **`max_chord_err = 0.17 mm`** trên đủ 18 hợp âm (`C=0.01mm, G=0.03mm, D=0.01mm, A=0.00mm, Am=0.00mm, F·chặn=0.08mm, Bm=0.03mm, F#m=0.01mm, G7=0.01mm`) và **`max_grip_err = 0.42 mm`** trên toàn bộ `249` thế bấm đơn (`6×9×4 = 216`) & đa nốt, kèm gập gọn ngón rảnh dưới Dây 1 và sai số `SCNSkinner` LBS `0.000025`.
- **Hiển thị Mũ đầu ngón, Ngón nghỉ không nhuộm màu & Thanh kẹp Chặn 3D xuyên dây ([Hand3DCoachView.swift](Sakura%20Guitar/Views/Hand3D/Hand3DCoachView.swift), [Hand3DPoseEngine.swift](Sakura%20Guitar/Core/Hand3DPoseEngine.swift))**:
  - Gắn `tipMaterials[1...4]` + `bandMaterials[1...4]` tô màu nổi bật chỉ trên các ngón đang bấm và giữ `100%` màu da/móng tự nhiên (`0%` ám màu) trên ngón rảnh kèm chú thích `Màu da = Ngón nghỉ`.
  - Dựng cụm **Thanh kẹp Chặn 3D (`barreClampRailNode` + `barreStringClampNodes[1...6]`)** xuyên đồng thời qua mọi dây chặn (`D6–D1` ở `F·chặn`/`F#m`, `D5–D1` ở `Bm`, `D2–D1` ở `F`), ấn lún toàn bộ dây chặn trong `updateStrings`, đồng bộ nhãn `B1: Ngón 1 · Chặn D6–D1 P1` và huy hiệu `CHẶN HẾT D6–D1`.
- **Kiểm định Động học thuận 3D `simd_float4x4` ([Hand3DTests.swift](Tests/Hand3DTests.swift))**:
  - Kiểm định đủ 10 submesh, `249` `gripPoses`, toàn bộ 18 hợp âm + 249 thế bấm có sai số đầu ngón FK `< 0.03` đơn vị (`< 0.7 mm`) và khoảng trải ngón chặn `F·chặn`, `Bm`, `F#m`.

### Lệnh & Kết quả kiểm tra
- `./Tools/run_checks.sh`:
  - `PASS: curriculum, catalog, tuner, instruments, quiz, skills, fretmapper, playalong, placement, program, tabomr, coach, model integration, score timing, audio mix, highway3d, audiodsp, studio, lessonart, progression, hand3d` (đủ 21 bộ kiểm thử).
- `Tools/.venv/bin/python Tools/melody_check/check_melodies.py --no-wav`:
  - `12/12 passed`, mã thoát `0`.
- Build Simulator `iPad Pro 13-inch (M5)` (`CCD92471-56A4-468A-8F8B-84C0735CBC07`) và `iPhone 17` (`34988FC2-9DB8-47DE-9B22-A0E203E769D2`) với `-derivedDataPath /tmp/sakura-dd-qa CODE_SIGNING_ALLOWED=NO build`:
  - Cả hai đều `** BUILD SUCCEEDED **`, kích thước `.app` **`104M`**, xác nhận `guitar-hand-rig.json` (`1.7M`) và `acoustic-guitar-bank.bin` (`4.5M`) trong bundle.
- Kiểm thử Simulator Landscape chuẩn đứng (`iPad Pro 13-inch (M5)`, `iPhone 17`): xác nhận hợp âm mở (`C, G, D, A, Am, Em`) khớp tâm đầu ngón + ngón nghỉ màu da tự nhiên, và hợp âm chặn (`F·chặn`, `Bm`, `F`) hiển thị thanh kẹp xanh xuyên đủ các dây chặn + nhãn `B1: Ngón 1 · Chặn D…` không cắt chữ.

## Phase 19 — Dân ca Việt Nam & Nhạc Tết, Tương tác Tay 3D Micro / Capo Ảo 3D, Ôn bài Mỗi ngày & Tối ưu App Store (-31 MB CoreML) (15/12/2026)

### Đã hoàn tất
- **Tuyển tập Dân ca Việt Nam, Nhạc Tết / Mùa Xuân & Bộ Tranh Bảo tàng Đông Hồ ([build_curriculum.py](Tools/curriculum/build_curriculum.py), [guitar-curriculum.json](Sakura%20Guitar/Resources/guitar-curriculum.json), [LessonArtwork.swift](Sakura%20Guitar/Core/LessonArtwork.swift), [CourseProgression.swift](Sakura%20Guitar/Core/CourseProgression.swift), [LibraryView.swift](Sakura%20Guitar/Views/Library/LibraryView.swift))**:
  - Mở rộng giáo trình từ `48` lên **`59` bài học**, `18` thẻ lý thuyết, `15` bài trắc nghiệm và **`27` bài hát Public Domain** (kiểm định `20/20 passed` qua `Tools/melody_check/check_melodies.py`): *Bèo Dạt Mây Trôi*, *Trống Cơm (Hội Xuân)*, *Lý Cây Bông*, *Cây Trúc Xinh*, *Lý Ngựa Ô (Du Xuân)*, *Khúc Hội Xuân & Múa Lân*, *Khúc Giao Mùa Xuân (Vivaldi RV 269)*, *Vũ Khúc Đón Xuân (Strauss Op. 314)*, cùng các bài học kỹ thuật mới (*Chuyển nhanh Ngón trụ C–Am–Dm–G7*, *Điệu Quạt Hội Xuân & Nhạc Tết*, *Ngũ Cung Dân Ca Việt Nam*, *Kẹp Capo & Nâng tông*).
  - Bổ sung 8 tranh khắc gỗ dân gian Đông Hồ / ảnh lịch sử `Public Domain / CC0` (`480×480` JPG trong `Assets.xcassets/Composers`), vector Capo vàng trong `EasyKit.swift`, và bộ lọc **"Dân ca & Tết"** trong `LibraryView.swift`.
- **Tương tác Bàn tay 3D Micro, Thanh Kẹp Capo Ảo 3D (Phím 0–7), Ngón trụ & Tay 3D Live ([Hand3DCoachView.swift](Sakura%20Guitar/Views/Hand3D/Hand3DCoachView.swift), [Hand3DPoseEngine.swift](Sakura%20Guitar/Core/Hand3DPoseEngine.swift), [ChordTrainerView.swift](Sakura%20Guitar/Views/Studio/ChordTrainerView.swift), [PlayAlongView.swift](Sakura%20Guitar/Views/PlayAlong/PlayAlongView.swift), [PlayAlongScorer.swift](Sakura%20Guitar/Core/PlayAlongScorer.swift))**:
  - Chế độ **"Bấm thử đàn thật"** (`isMicChecking`) trực tiếp trong `Hand3DCoachView` & `SubLessonRunnerView`, đối chiếu đa âm `ChordRecognizer` / đơn âm `PitchDetector` và phát sáng dây xanh ngọc khi bấm chuẩn.
  - Mô hình **Thanh Kẹp Capo Ảo 3D (`PhysicalCapo3D`)** từ phím `0..7`, đồng bộ tịnh tiến bàn tay 3D, nâng cao độ âm thanh thật (`PracticeSound`) và dịch hệ quy chiếu chấm điểm Micro (`PlayAlongScorer`, `ChordTrainerView`).
  - Bộ giải **Ngón trụ (`Hand3DPoseEngine.anchorFingers`)** + chế độ Tay 3D trực tiếp trong **Đổi hợp âm 60s**, cửa sổ **Tay 3D dẫn đường (PiP)** và chấm điểm **chiều quạt `↓/↑`** trong `PlayAlongView`.
- **Ôn Bài Mỗi Ngày, Radar Điểm Yếu AI & Xuất Gói Dữ liệu Train AI ([WarmupEngine.swift](Sakura%20Guitar/Core/WarmupEngine.swift), [WarmupStore.swift](Sakura%20Guitar/Views/Warmup/WarmupStore.swift), [LearnGuitarView.swift](Sakura%20Guitar/Views/LearnGuitarView.swift), [StudioHubView.swift](Sakura%20Guitar/Views/Studio/StudioHubView.swift), [SettingsSheet.swift](Sakura%20Guitar/Views/SettingsSheet.swift))**:
  - Nâng cấp thẻ **Ôn bài mỗi ngày** trên màn hình chính, bảng **7 ngày & Radar Điểm yếu AI** trong mục Công cụ, và mục **Xuất gói dữ liệu Train AI (`.json` / `review-events.jsonl` / `placement-results.jsonl`)** trong Cài đặt.
- **Tối ưu CoreML 8-bit (-30.88 MB), StoreKit 2 & Privacy Manifest ([quantize_coreml_fp16.py](Tools/quantize_coreml_fp16.py), [StoreKitManager.swift](Sakura%20Guitar/Views/Subscription/StoreKitManager.swift), [SakuraGuitar.storekit](SakuraGuitar.storekit), [PrivacyInfo.xcprivacy](Sakura%20Guitar/PrivacyInfo.xcprivacy))**:
  - Nén `TabSymbols.mlmodel` + `MusicSymbols.mlmodel` từ `61.85 MB` xuống **`30.97 MB`** (giảm `30.88 MB` dung lượng gói ứng dụng, giữ nguyên phát hiện OMR), tích hợp `StoreKit 2` thật kèm Khôi phục giao dịch và `PrivacyInfo.xcprivacy`.

## Phase 20 — Bản Mở rộng Tết Tây (iOS + Android) & Port 100% Native Android (Kotlin + Compose + OpenGL ES 3.0) (15/12/2026)

### Đã hoàn tất
- **Tuyển tập Tết Tây (Đêm Giao Thừa Quốc tế 1/1) & Chân dung Lịch sử ([build_curriculum.py](Tools/curriculum/build_curriculum.py), [guitar-curriculum.json](Sakura%20Guitar/Resources/guitar-curriculum.json), [LessonArtwork.swift](Sakura%20Guitar/Core/LessonArtwork.swift), [CourseProgression.swift](Sakura%20Guitar/Core/CourseProgression.swift), [LibraryView.swift](Sakura%20Guitar/Views/Library/LibraryView.swift))**:
  - Mở rộng giáo trình lên **`62` bài học**, `18` thẻ lý thuyết, `15` bài trắc nghiệm, `12` chặng lộ trình và **`29` bài hát Public Domain** (kiểm định `22/22 passed` qua `Tools/melody_check/check_melodies.py`): thêm *Hành Khúc Năm Mới (Radetzky March, Op. 228 — Johann Strauss I, 1848)*, *Pháo Hoa Giao Thừa (Royal Fireworks HWV 351 — George Frideric Handel, 1749)*, *Điệu Quạt Countdown Tết Tây* (`G–D–Em–C`), và cập nhật *Auld Lang Syne (Khúc Giao Thừa Tết Tây, 1788)* đứng đầu chuyên đề `songs`.
  - Bổ sung 2 chân dung bảo tàng Public Domain (`composer_strauss_sr_1848`, `composer_handel_1749`, nâng tổng số lên `29` chân dung `480×480` JPG) và đổi bộ lọc thư viện thành **"Năm mới · Tết & Dân ca"** trên cả iOS và Android.
- **Port 100% Native Android — Kiến trúc MVI, OpenGL ES 3.0 22-Xương, Âm thanh Phòng thu & Chuẩn Google Play 16 KB (`android/`, [sync_android_assets.py](Tools/sync_android_assets.py))**:
  - `Tools/sync_android_assets.py` đồng bộ 1 lệnh toàn bộ `guitar-curriculum.json` (62 bài / 29 ca khúc), `guitar-hand-rig.json` (7.720 đỉnh / 22 xương / 10 submesh / 19 hợp âm / 249 thế bấm), `acoustic-guitar-bank.bin` (40 vùng thu âm thật + tiếng trượt dây quấn), 3 model JSON AI (`placement`, `review`, `coach`), `29` chân dung nhạc sĩ/tranh Đông Hồ và `15` icon mipmap adaptive/legacy sang `android/app/src/main/`.
  - `core/` (`core.model`, `core.audio`, `core.progression`) + `di/SakuraGuitarContainer.kt`: port đầy đủ `Curriculum`, `Hand3DPoseEngine` (`anchorFingers`, `Capo 0..7`), `AcousticSampleBank` + `PracticeSoundEngine` (`AudioTrack` 44.1 kHz + reverb + tiếng rít trượt phím), `PitchDetector` (YIN) + `ChordRecognizer` (12-bin chroma + chiều quạt `↓/↑`) + `GuitarAudioEngine` (`AudioRecord`), `CourseProgression` (`3★` + `5/5 ❤️`), `PlayAlongScorer`, `WarmupEngine` + Radar Điểm yếu AI, `PlacementModel`, `ReviewModel`, `TabOmrScanner` (quét Tab/Sheet từ Ảnh & `PdfRenderer` offline), và `BillingManager` (Google Play Billing KTX `7.1.1`).
  - `gl3d/`: trình dựng **OpenGL ES 3.0 (`GLES30` + `GLSurfaceView`)** thuần GPU (`#version 300 es` 4-bone Linear Blend Skinning `uBoneMatrices[22]` + PBR 4 nguồn sáng + SLERP 60 FPS) cho bàn tay giải phẫu 22 xương, thanh kẹp chặn 3D xuyên dây, **Thanh Kẹp Capo Ảo 3D Vàng xước (Phím 1–7)**, kiểm định micro trực tiếp **`🎙 Bấm thử đàn thật`**, và đường chạy nốt 3D phối cảnh `Highway3DCanvas`.
  - `ui/` & `feature/`: giao diện ngang Warm Daylight Jetpack Compose MVI đầy đủ 4 tab (`Học`, `Bài hát`, `Lên dây`, `Công cụ`), `SubLessonRunnerScreen` 5 bước, `PlayAlongScreen` kèm cửa sổ **Tay 3D dẫn đường (PiP)**, `LibraryScreen` (`Năm mới · Tết & Dân ca`), `TunerScreen`, `ChordTrainerScreen` (`Ngón trụ`), `MetronomeScreen`, `ScaleJamScreen`, `EarTrainerScreen`, `ChordLibrary3DScreen`, gia sư giọng nói `TextToSpeech` `vi-VN`, và xuất gói dữ liệu Train AI JSON/JSONL qua `FileProvider`.

### Lệnh & Kết quả kiểm tra
- Đồng bộ tài nguyên & Kiểm định iOS:
  - `Tools/.venv/bin/python Tools/sync_android_assets.py`: đồng bộ 7 tài nguyên lõi, 29 chân dung, 15 icon mipmap.
  - `Tools/.venv/bin/python Tools/melody_check/check_melodies.py --no-wav`: **`22/22 passed`**.
  - `./Tools/run_checks.sh`: **`21/21 PASS`** (`curriculum, catalog, tuner, instruments, quiz, skills, fretmapper, playalong, placement, program, tabomr, coach, model integration, score timing, audio mix, highway3d, audiodsp, studio, lessonart, progression, hand3d`).
- Kiểm định Android, Chuẩn 16 KB Google Play & Visual QA (`Medium_Tablet`):
  - `./gradlew testDebugUnitTest assembleDebug assembleRelease bundleRelease --max-workers=4 --no-daemon`: **`BUILD SUCCESSFUL`**, **`7/7` JUnit tests PASS** (`CoreParityTest`), 0 cảnh báo Kotlin.
  - Kiểm định **Google Play 16 KB Page Size** (`zipalign -c -P 16 -v 4 Build/SakuraGuitar-Android.apk`): **`Verification successful`** (`0` tệp `.so` lệch trang; mọi kiến trúc `arm64-v8a`, `armeabi-v7a`, `x86`, `x86_64` đều đạt chuẩn `16 KB`), chữ ký APK v2+v3 `Verifies`.
  - Visual QA trên máy tính bảng `Medium_Tablet` (Landscape): xác nhận 5 màn hình (`LearnScreen`, `LibraryScreen` lọc `Năm mới · Tết & Dân ca`, `SubLessonRunnerScreen` Tay 3D + Capo vàng + `Bấm thử đàn thật`, `ChordTrainerScreen` Tay 3D + `Ngón trụ`, `PlayAlongScreen` Note Highway 3D + Tay 3D PiP) sắc nét, không cắt chữ, đã tắt hoàn toàn `Medium_Tablet` ngay sau khi chụp.
- Gói phát hành tại `Build/`:
  - `Build/SakuraGuitar-Android.apk`: **`19 MB`** (Signed Release APK v2+v3, chuẩn trang 16 KB)
  - `Build/SakuraGuitar-Android-PlayStore.aab`: **`18 MB`** (Signed Google Play App Bundle)
  - `Build/Sakura Guitar.ipa`: **`44 MB`** (Signed iOS Release IPA, Team `NDHU92Q9K8`)
  - `Build/Sakura Guitar-Unsigned.ipa`: **`44 MB`** (Clean Unsigned iOS Release IPA)

## Phase 21 — Chế độ Ảnh Tay Thật `CC BY-SA 3.0` (`🖐 Tay 3D | 📷 Ảnh thật`), Khung Cần Đàn PiP Tinh Gọn & Đồng bộ Kiểm toán 37 Hạng mục iOS + Android (16/12/2026)

### Đã hoàn tất
- **19 Ảnh Chụp Tay Bấm Hợp Âm Thật Thương mại Miễn phí (`CC BY-SA 3.0`) & Đồng bộ Đa nền tảng ([fetch_chord_photos.py](Tools/fetch_chord_photos.py), [sync_android_assets.py](Tools/sync_android_assets.py), [CONTENT_LICENSES.md](Docs/CONTENT_LICENSES.md), [SongCreditsView.swift](Sakura%20Guitar/Views/Songs/SongCreditsView.swift), [SettingsDialog.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/feature/settings/SettingsDialog.kt))**:
  - Tuyển chọn và cắt khung chuẩn `16:9` (`800×450` JPEG, tập trung sát mặt phím + thế ngón tay + đầu cần đàn) cho đủ **19 hợp âm** (`em`, `e`, `am`, `a`, `c`, `g`, `d`, `dm`, `e7`, `a7`, `d7`, `g7`, `f`, `f_barre`, `bm`, `cadd9`, `b7`, `fsharp_m`, `am7`) từ Wikimedia Commons (`© Alexander Mikhalenko & Elenaf — CC BY-SA 3.0`).
  - Đóng gói vào `Sakura Guitar/Assets.xcassets/ChordPhotos/chord_photo_<slug>.imageset/`, đồng bộ tự động sang `android/app/src/main/assets/chord_photos/<slug>.jpg` qua `Tools/sync_android_assets.py`, và bổ sung ghi công giấy phép `CC BY-SA 3.0` đầy đủ trong `Docs/CONTENT_LICENSES.md`, `SongCreditsView.swift` (iOS) và `SettingsDialog.kt` (Android).
- **Tuỳ chọn `🖐 Tay 3D | 📷 Ảnh thật` Ngoài Màn Đàn & Khung Cần Đàn Tay 3D Tinh Gọn Khi Đang Đàn ([Hand3DPoseEngine.swift](Sakura%20Guitar/Core/Hand3DPoseEngine.swift), [Hand3DCoachView.swift](Sakura%20Guitar/Views/Hand3D/Hand3DCoachView.swift), [Hand3DPoseEngine.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/core/model/Hand3DPoseEngine.kt), [Hand3DGlRenderer.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/gl3d/Hand3DGlRenderer.kt), [Hand3DCoachComposable.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/gl3d/Hand3DCoachComposable.kt))**:
  - **Trong lúc đàn (`PlayAlong` PiP, `minimalOverlay == true`)**: Thu hẹp góc máy `SceneKit` (iOS) và `OpenGL ES 3.0` (Android) ôm sát khung cần đàn phím `0..5`, ẩn thân đàn/pickguard và cắt gọn phần cẳng tay/cổ tay dưới mép cần đàn để chỉ hiển thị cần đàn và các ngón bấm gọn trong khung PiP.
  - **Ngoài lúc đàn (`SubLesson` Bước 1, `Thư viện hợp âm`, `Đổi hợp âm 60s`, `minimalOverlay == false`)**: Bổ sung thanh chuyển đổi `44pt/44dp` lưu trạng thái `guitar.chordVisualMode` (**`🖐 Tay 3D` | `📷 Ảnh thật`**, tự động chuyển về 3D ở các bài nốt đơn/dây buông), giữ hoạt động đầy đủ cho chọn hợp âm, kẹp `Capo 0–7`, kiểm âm trực tiếp **`🎙 Bấm thử đàn thật`** và **`🔊 Gảy thử`**.
- **Chuẩn hoá Phối cảnh Đường chạy Nốt 3D, Mũi tên Quạt Vector `∨`/`∧` & Bóng Nhịp ([Highway3DCanvas.swift](Sakura%20Guitar/Views/PlayAlong/Highway3DCanvas.swift), [Highway3DCanvas.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/gl3d/Highway3DCanvas.kt))**:
  - Tính hình học mặt trên phối cảnh `SlabTopFace` để đặt tên hợp âm, số phím và mũi tên quạt vector 2 nét bo tròn (`52%` bề rộng khối tại vị trí `t`, xoay theo góc nghiêng phối cảnh `alongDown`, kèm viền tương phản) nằm chính giữa trục tâm từng khối 3D.
  - Đưa nhãn `"Ô nhịp N"` lên trên đỉnh khối hợp âm dây 1 và tách riêng dải hiển thị `"Tuyệt!"` / `"Tốt!"` / `"Trượt"` phía trên `"Ô nhịp N"` (không chồng chữ), khớp quỹ đạo bóng trắng nhảy parabol lên đúng tâm mặt khối `GroupHitSpec`.
- **Đồng bộ 37 Hạng mục Kiểm toán Tính năng, Âm thanh, Chấm điểm & Hiệu năng trên cả iOS và Android**:
  - **PlayAlong**: Chấm điểm `0 ms` chính xác khi dừng đợi ở chế độ `Chờ` (`songTimeForBeat(pendingBeat)`), mở cuộn mượt ở chế độ Xem khi không có quyền micro, tự tắt huy hiệu `"↓/↑ Đúng/Ngược chiều quạt"` sau `1.5s`, và đồng bộ tần số chuẩn `A4 (435–445 Hz)`.
  - **Tiến trình Học, Trắc nghiệm & Ôn mỗi ngày**: Thẻ lý thuyết chỉ hoàn tất khi bấm `"Hiểu rồi! ✓"` ở trang cuối; khoá chọn đáp án và không lộ đáp án xanh khi chạm `0/5 ❤️`; tính điểm trung bình từng bước `stepAccuracies`, cập nhật `SkillTracker` và chỉ đánh dấu hoàn thành khi đạt `≥ 1★`; bổ sung bộ câu hỏi khởi đầu cho `"Ôn mỗi ngày"` trên máy mới cài và bảo toàn *Bèo Dạt Mây Trôi* / *Trống Cơm* trong `CourseProgression`.
  - **Hiệu năng GPU, Bảo mật Gói Pro, Vòng đời TTS ↔ Micro & Công cụ**: Dừng vòng lặp lửa `StreakFlame` sau `1.8s` và giới hạn nhịp thở nút Play còn `4` chu kỳ; khoá chế độ mở thử Pro ngoại tuyến chỉ trong `DEBUG` (`#if DEBUG` / `BuildConfig.DEBUG`); tự ngắt giọng đọc `VoiceTutor` ngay khi mở micro hoặc đóng màn hình; mở rộng bắt kim Lên dây tới `±400 cents`, ngẫu nhiên hoá Trưởng/Thứ ở Luyện tai, gảy đè nốt trên nền nhạc ở Ngũ cung & Jam, và chuẩn hoá nhịp `6/8` ở Máy đếm nhịp.

### Lệnh & Kết quả kiểm tra
- Đồng bộ tài nguyên & Kiểm định iOS:
  - `Tools/.venv/bin/python Tools/sync_android_assets.py`: đồng bộ 7 tài nguyên lõi, 29 chân dung, **19 ảnh hợp âm thật**, 15 icon mipmap.
  - `Tools/.venv/bin/python Tools/melody_check/check_melodies.py --no-wav`: **`22/22 passed`**.
  - `./Tools/run_checks.sh`: **`21/21 PASS`** (`curriculum, catalog, tuner, instruments, quiz, skills, fretmapper, playalong, placement, program, tabomr, coach, model integration, score timing, audio mix, highway3d, audiodsp, studio, lessonart, progression, hand3d`).
  - Build iOS Simulator (`iPad Pro 11-inch (M5)`, `-jobs 4`) & iOS Release (`-jobs 4`): **`** BUILD SUCCEEDED **`**, kiểm định trực quan chế độ `📷 Ảnh thật` và khung `Tay 3D PiP` trên iPad Pro 11-inch Landscape rồi tắt hoàn toàn Simulator (`0` thiết bị chạy).
- Kiểm định Android, Chuẩn 16 KB Google Play & Visual QA (`Medium_Tablet`):
  - `./gradlew testDebugUnitTest assembleDebug assembleRelease bundleRelease --max-workers=4 --no-daemon`: **`BUILD SUCCESSFUL`**, **`11/11` JUnit tests PASS** (`CoreParityTest`).
  - Kiểm định **Google Play 16 KB Page Size** (`zipalign -c -P 16 -v 4 Build/SakuraGuitar-Android.apk`): **`Verification successful`**, chữ ký `apksigner` v2+v3 **`Verifies`**.
  - Visual QA trên `Medium_Tablet` (Landscape): kiểm định trực quan 3 màn hình (`PlayAlong` Note Highway 3D với mũi tên vector `∨`/`∧` + `"Tuyệt!"` tách trên `"Ô nhịp 2"` + khung cần đàn Tay 3D PiP, `Cẩm nang Hợp âm` chế độ `📷 Ảnh thật`, `Đổi hợp âm 60s` chế độ `🖐 Tay 3D`) rồi tắt hoàn toàn `Medium_Tablet` (`0` thiết bị chạy).
- Gói phát hành đã làm mới tại `Build/`:
  - `Build/SakuraGuitar-Android.apk`: **`20 MB`** (Signed Release APK v2+v3, chuẩn trang 16 KB)
  - `Build/SakuraGuitar-Android-PlayStore.aab`: **`19 MB`** (Signed Google Play App Bundle)
  - `Build/Sakura Guitar.ipa`: **`47 MB`** (Signed iOS Release IPA, Team `NDHU92Q9K8`)
  - `Build/Sakura Guitar-Unsigned.ipa`: **`47 MB`** (Clean Unsigned iOS Release IPA)

## Phase 22 — Bàn tay 3D Cơ Sinh Học Cắt Mặt Phẳng Mịn (`98.1%` Realism) & Động học Chuyển Hợp Âm 3 Giai Đoạn Minimum-Jerk (iOS + Android) (16/12/2026)

### Đã hoàn tất
- **Cắt Mặt Phẳng `bmesh.ops.bisect_plane` Chống Răng Cưa (`"Không bị vỡ"`) & Huấn luyện Cơ Sinh Học 5 Ngón `98.1%` Realism ([export_anatomical_hand_rig.py](Tools/export_anatomical_hand_rig.py), [validate_hand_rig_biomechanics.py](Tools/validate_hand_rig_biomechanics.py), [SakuraGuitarHandRig.blend](StoreAssets/3D-Source/SakuraGuitarHandRig.blend), [SakuraGuitarHandRig.usdz](StoreAssets/3D-Source/SakuraGuitarHandRig.usdz), [guitar-hand-rig.json](Sakura%20Guitar/Resources/guitar-hand-rig.json))**:
  - Thực hiện 14 mặt cắt vòng khép kín `bmesh.ops.bisect_plane` vuông góc trục xương nghỉ cho `Mat_Band1..4` (đai gốc ngón), `Mat_Tip1..4` (mũ đầu ngón, bảo toàn nguyên vẹn `Mat_Fingernail`) và mặt cắt cổ tay phẳng tuyệt đối tại `bind_z = 0.78` cho khung PiP (`8.235` đỉnh `<= 11.500`, độ lệch chuẩn mặt phẳng đường nối `0.000006`, làm mượt trọng số geodesic quanh khớp đạt sai số 4-bone LBS `0.000025` so với Blender depsgraph, cơ chế idempotent qua `LeftHand_BaseClean` + `p22_bisected=True`).
  - Huấn luyện toàn bộ **`19` `chordPoses`** và **`261` `gripPoses`** (`1.79 MB`, `schemaVersion: 1`, đồng bộ byte-for-byte sang Android) với giới hạn góc khớp sinh lý vòm chữ C cổ điển (`pip_flex <= 92°`, `mcp_flex 8°..76°`, khớp gân `dip_flex ≈ 0.65 * pip_flex`), đẩy lùi tự va chạm hình viên nang 3D giữa đủ **5 ngón (ngón bấm + ngón nghỉ + ngón cái)**, khoảng hở vòm dây buông `>= 2.23 mm`, so le vị trí trong ô phím cho hợp âm chồng cùng phím (`A`, `E`, `Am`, `Em`, `D`, `B7`), ngón cái tựa sát sống lưng cần đàn C-profile và tư thế `hoverBoneOrientations` nhấc sạch `+6.4..10.6 mm` cùng bán cầu quaternion (`dot(q_pressed, q_hover) > 0`).
  - Bộ kiểm định độc lập `Tools/validate_hand_rig_biomechanics.py` xác nhận điểm chân thực cơ sinh học **`98.1%`** (`>= 92%`): sai số tâm đầu ngón tối đa **`0.088 mm`** trên 19 hợp âm (`< 0.35 mm`) và **`0.202 mm`** trên 261 thế bấm (`< 0.45 mm`), **`0`** va chạm viên nang 3D giữa các ngón, **`0`** xuyên mặt phím/gỗ cần đàn, **`0`** lật xương trên toàn bộ `18×18` cặp chuyển hợp âm (góc bước tối đa `17.83° < 25°`).
- **Động học Chuyển Hợp Âm 3 Giai Đoạn Minimum-Jerk, Ghim Ngón Trụ & Ấn Lún Dây 3D Thời gian thực trên iOS SceneKit & Android OpenGL ES 3.0 ([Hand3DPoseEngine.swift](Sakura%20Guitar/Core/Hand3DPoseEngine.swift), [Hand3DCoachView.swift](Sakura%20Guitar/Views/Hand3D/Hand3DCoachView.swift), [Hand3DTests.swift](Tests/Hand3DTests.swift), [GuitarHandRigAsset.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/gl3d/GuitarHandRigAsset.kt), [Hand3DGlRenderer.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/gl3d/Hand3DGlRenderer.kt), [CoreParityTest.kt](android/app/src/test/java/com/locnguyen/sakuraguitar/CoreParityTest.kt))**:
  - Thay thế nội suy tuyến tính phẳng bằng quỹ đạo con người 3 giai đoạn bậc 5 `minJerk` (`0.42s` khi đổi hợp âm/Capo, `0.26s` khi đặt từng ngón): **Pha 1 (`0.00..0.30`)** nhả lực dây & nhấc vòm `fromPressed -> fromHover`; **Pha 2 (`0.30..0.72`)** tạo hình hợp âm đích trên không `fromHover -> toHover` kèm cung nâng pháp tuyến `+Z` tránh cắt ngang dây thép/thanh phím; **Pha 3 (`0.72..1.00`)** hạ ngón lệch pha tự nhiên (`ngón dẫn/ngón trỏ chạm sớm ~0.07 pha so với ngón áp/út`) `toHover -> toPressed`, bảo vệ bán cầu `shortestSlerp` (`0` lần xoay lật `360°`).
  - **Ghim Ngón Trụ (`anchoredFingers`)**: Tự động giữ nguyên `contactWeight = 1.0` và `liftWeight = 0` cho mọi ngón giữ cùng `(string, fret + capo)` (`C ↔ Am` ngón 1 & 2, `D ↔ Dm` ngón 3, `E ↔ Em` ngón 2 & 3).
  - **Ấn Lún Dây Đàn 3D Theo Trọng Số Tiếp Xúc & Tiết Kiệm Pin 60/120 FPS**: Nội suy độ lún dây 3D theo `stringContactWeights[1..4]` và độ mờ thanh kẹp chặn 3D trực tiếp trong `SCNSceneRendererDelegate` (iOS, tự tắt `rendersContinuously` sau `1.6s` nhịp thở vi mô `~0.22°` khi đã yên vị) và `Hand3DGlRenderer.onDrawFrame` (Android OpenGL ES 3.0 cấp phát trước mảng đệm — `0` cấp phát heap mỗi khung hình), đồng bộ ngưỡng cắt phẳng cổ tay PiP `bind_z >= 0.78`.

### Lệnh & Kết quả kiểm tra
- Kiểm định Cơ Sinh Học & Bộ Test Lõi iOS:
  - `Tools/.venv/bin/python Tools/sync_android_assets.py`: đồng bộ `guitar-hand-rig.json` khớp tuyệt đối SHA256 (`679b7fee71295569863b5c025409dfc424f7cba154f91169df322dd04a20c32d`) giữa iOS và Android.
  - `Tools/.venv/bin/python Tools/validate_hand_rig_biomechanics.py`: **`ALL PHASE 22 BIOMECHANICAL & MESH CHECKS PASSED`** (`98.1%` realism, `8.235` đỉnh, `0.088 mm` max chord error, `0.202 mm` max grip error, `2.23 mm` min open-string clearance, `0` capsule collisions, `0` wood penetrations, `0` bone flips).
  - `./Tools/run_checks.sh`: **`21/21 PASS`** (bao gồm bộ kiểm thử quỹ đạo `18×18 = 324` cặp chuyển hợp âm, ghim ngón trụ, nhấc ngón giữa không trung và độ lệch pha ngón dẫn trong `Hand3DTests.swift`).
  - Build iOS Simulator (`iPad Pro 11-inch (M5)`, `-jobs 4`) & iOS Release (`-jobs 4`): **`** BUILD SUCCEEDED **`**, kiểm định trực quan hợp âm mở `C`, hợp âm chặn `F·chặn` và khung `PlayAlong Tay 3D PiP` trên iPad Pro 11-inch Landscape xác nhận đai màu & mũ đầu ngón tròn mịn tuyệt đối, vòm ngón tự nhiên không va chạm, rồi tắt ngay Simulator (`0` thiết bị chạy).
- Kiểm định Android, Chuẩn 16 KB Google Play & Visual QA (`Medium_Tablet`):
  - `./gradlew testDebugUnitTest assembleDebug assembleRelease bundleRelease --max-workers=4 --no-daemon`: **`BUILD SUCCESSFUL`**, **`13/13` JUnit tests PASS** (`CoreParityTest`, gồm kiểm thử `324` cặp chuyển hợp âm `18×18`, ghim ngón trụ và chống lật antipodal quaternion).
  - Kiểm định **Google Play 16 KB Page Size** (`zipalign -c -P 16 -v 4 Build/SakuraGuitar-Android.apk`): **`Verification successful`**, chữ ký `apksigner` v2+v3 **`Verifies`**.
  - Visual QA trên `Medium_Tablet` (`2560×1600` Landscape): kiểm định trực quan `C` và chuyển động trực tiếp sang `F·chặn` trong `Cẩm nang 18 Hợp âm 3D` cùng `Đổi hợp âm 60s` (`C ↔ Am Ngón trụ`) ở chế độ `🖐 Tay 3D`, xác nhận đường cắt đai màu/mũ đầu ngón tròn mịn không răng cưa và vòm ngón tay chuẩn, rồi tắt ngay `Medium_Tablet` (`0` thiết bị chạy).
- Gói phát hành đã làm mới tại `Build/`:
  - `Build/SakuraGuitar-Android.apk`: **`20 MB`** (`20.844.481` bytes — Signed Release APK v2+v3, chuẩn trang 16 KB)
  - `Build/SakuraGuitar-Android-PlayStore.aab`: **`19 MB`** (`20.413.950` bytes — Signed Google Play App Bundle)
  - `Build/Sakura Guitar.ipa`: **`47 MB`** (`49.134.720` bytes — Signed iOS Release IPA, Team `NDHU92Q9K8`)
  - `Build/Sakura Guitar-Unsigned.ipa`: **`47 MB`** (`49.074.336` bytes — Clean Unsigned iOS Release IPA)

## Phase 23 — Tinh gọn Giao diện Trực quan "1 Bức Ảnh Hơn Vạn Lời Nói" (Picture-First Anti-AI-Slop UI Declutter — iOS + Android) (16/12/2026)

### Đã hoàn tất
- **Loại bỏ Chữ Thừa AI-Slop & Ưu tiên Trực quan Sơ đồ / 3D / Ảnh Thật 1:1 Đa Nền tảng ([Hand3DCoachView.swift](Sakura%20Guitar/Views/Hand3D/Hand3DCoachView.swift), [SubLessonRunnerView.swift](Sakura%20Guitar/Views/SubLesson/SubLessonRunnerView.swift), [ChordLibraryView.swift](Sakura%20Guitar/Views/ChordLibraryView.swift), [Hand3DCoachComposable.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/gl3d/Hand3DCoachComposable.kt), [SubLessonRunnerScreen.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/feature/sublesson/SubLessonRunnerScreen.kt), [ChordLibrary3DScreen.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/feature/studio/ChordLibrary3DScreen.kt))**:
  - **Khung Huấn luyện Tay 3D & Ảnh Thật**: Rút gọn toàn bộ thanh công cụ trên xuống nhãn 1 từ sắc nét không bị cắt chữ (`🖐 3D` | `📷 Ảnh`, `Góc nhìn` · `Nghiêng` · `Vòm` · `Thẳng`, nút ghim `📎` / `Capo N` và bật/tắt đai màu `🎨`); gỡ huy hiệu tĩnh `"Kéo xoay 360°"` và dòng ghi công đè ảnh `"Ảnh tay thật · CC BY-SA 3.0"` (đã có trong Cài đặt); rút gọn nút hành động còn `🎙 Thử đàn`, `▶ Từng ngón`, `🔊 Nghe`; xoá hoàn toàn đoạn văn dài mô tả ngón và chú giải `"1 Trỏ · 2 Giữa..."` ở chân thẻ, chỉ giữ **1 hàng chip màu trực quan bấm được** (`① D2·P1`, `② D4·P2`, `③ D5·P3`, hoặc `① Chặn D6–D1 · P1`, tự ẩn khi `steps` rỗng).
  - **Bước 1 Bài học con (`SubLessonRunner`)**: Xoá toàn bộ đoạn văn lặp lại và 3–4 câu chữ dài ở cột phải, thay bằng **thẻ sơ đồ thế bấm trực quan cỡ lớn** (`ChordDiagramView` / `ChordDiagramComposable` `234pt` đồng bộ nút chọn hợp âm `C / G / D`, hoặc cần đàn `FretboardView` / `FretboardDiagramComposable` cho bài nốt đơn/dây buông) kèm nút lớn **`Tiếp tục →`**; thu gọn dải tiến độ đầu trang thành viên biểu tượng + số (`1 🖐`, `2 💡`, `3 ❓`, `4 🎸`, `5 🔄`).
  - **Thư viện Hợp âm**: Rút gọn tiêu đề thành **`Hợp âm`**, xoá lưới chữ `"Ngón bấm"` lặp lần 3, dòng `"Nốt cấu thành"` và chú giải `"1 Trỏ · 2 Giữa..."` để khung Tay 3D / Ảnh thật cùng sơ đồ 2D và 6 ô nốt gảy mẫu chiếm trọn không gian hiển thị.
- **Màn hình Học, Bài hát, Lên dây & Phòng Công cụ Tinh gọn ([LearnGuitarView.swift](Sakura%20Guitar/Views/LearnGuitarView.swift), [UnitView.swift](Sakura%20Guitar/Views/UnitView.swift), [LibraryView.swift](Sakura%20Guitar/Views/Library/LibraryView.swift), [TunerView.swift](Sakura%20Guitar/Views/TunerView.swift), [ChordTrainerView.swift](Sakura%20Guitar/Views/Studio/ChordTrainerView.swift), [StudioHubView.swift](Sakura%20Guitar/Views/Studio/StudioHubView.swift), [LearnScreen.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/feature/learn/LearnScreen.kt), [LibraryScreen.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/feature/library/LibraryScreen.kt), [TunerScreen.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/feature/tuner/TunerScreen.kt), [ChordTrainerScreen.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/feature/studio/ChordTrainerScreen.kt), [StudioHubScreen.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/feature/studio/StudioHubScreen.kt), [PlayAlongScreen.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/feature/playalong/PlayAlongScreen.kt))**:
  - **Trang Học (`Learn`)**: Xoá dòng buzzword `"Hợp âm · Tay 3D · Ghi nhớ · Kiểm tra"`, mở rộng tranh minh hoạ thẻ Hero kèm nút **`HỌC NGAY ▶`**; gom thẻ ôn hàng ngày thành 1 dòng trực quan (`🔥 N ngày` + chip trọng tâm + **`Ôn →`**); rút gọn bộ lọc cấp độ (`Tất cả · Nhập môn · Cơ bản · Trung cấp · Nâng cao`) và xoá nhãn thừa `"CHƯƠNG N"` / `"Cấp N"` / `"6 bài · 15 phần"` trên các thẻ Bento để tranh bìa chương học cao thoáng hơn.
  - **Thư viện Bài hát (`Library`)**: Xoá dải băng chữ trắng lớn nhắc quét ảnh/PDF phía trên danh sách bài hát (đã có nút xanh **`📷 Quét Tab`** trên thanh trên cùng; chỉ hiện thẻ thả ảnh trong mục `Đã quét` khi trống); xoá hộp mẹo `💡` 2 dòng và gộp hộp `🏛` thành 1 dòng phụ đề gọn (`Robert Burns · 1788 · 88 BPM`) giúp **khung bản nhạc Tab / Khuông xem trước** cao rộng hơn hẳn.
  - **Lên dây, Đổi hợp âm 60s, Phòng Công cụ & Chơi theo**: Thay hộp văn bản 3 bước ở Lên dây bằng huy hiệu hướng vặn trực quan (`↺ Vặn căng` / `↻ Nới dây` / `✓ Đã chuẩn` + `D6 · E2`); rút gọn mẹo ngón trụ ở Đổi hợp âm 60s thành chip `📌 Ngón trụ: ① ②`, phóng lớn sơ đồ hợp âm kế tiếp (`Tiếp → Am`) cạnh vòng đếm `60s / CPM` kèm nút **`Đổi → Am`** & **`▶ Bắt đầu 60s`**; thay mô tả dài ở 4 thẻ Công cụ bằng huy hiệu ngắn (`60s · Tay 3D`, `30–220 BPM`, `Ngũ cung · Jam`, `Nghe & Đoán`) và gỡ nhãn thừa `"● Demo tự chơi"` ở thanh dưới `PlayAlong`.

### Lệnh & Kết quả kiểm tra
- Kiểm định Bộ Test Lõi, Build & Visual QA iOS (`-jobs 4`, tuần tự):
  - `./Tools/run_checks.sh`: **`21/21 PASS`** (`curriculum, catalog, tuner, instruments, quiz, skills, fretmapper, playalong, placement, program, tabomr, coach, model integration, score timing, audio mix, highway3d, audiodsp, studio, lessonart, progression, hand3d`).
  - `xcodebuild -project "Sakura Guitar.xcodeproj" -scheme "Sakura Guitar" -destination 'generic/platform=iOS Simulator' -jobs 4 build` & Release (`generic/platform=iOS`, `-jobs 4`): **`** BUILD SUCCEEDED **`**.
  - Visual QA trên `iPad Pro 11-inch (M5)` Landscape (`1668×1150` full-bleed): kiểm định trực quan 3 màn hình (`Learn Home`, `SubLesson Step 1 — Bộ hợp âm mở C – G – D` với 4 nút camera 1 từ không cắt chữ & sơ đồ `ChordDiagramView` lớn ở cột phải, và `Library — Năm mới · Tết & Dân ca` không còn băng chữ trắng & bản Tab xem trước cao rộng), tắt toàn bộ Simulator ngay sau khi chụp (`0` Simulator chạy).
- Kiểm định Android, Chuẩn 16 KB Google Play & Visual QA (`--max-workers=4 --no-daemon`, tuần tự):
  - `./gradlew testDebugUnitTest assembleDebug assembleRelease bundleRelease --max-workers=4 --no-daemon`: **`BUILD SUCCESSFUL`**, **`13/13` JUnit tests PASS** (`CoreParityTest`).
  - Kiểm định **Google Play 16 KB Page Size** (`zipalign -c -P 16 -v 4 Build/SakuraGuitar-Android.apk`): **`Verification successful`**, chữ ký `apksigner` v2+v3 **`Verifies`**.
  - Visual QA trên `Medium_Tablet` (`2560×1600` Landscape): kiểm định trực quan 4 màn hình (`LearnScreen`, `SubLesson Step 1 — Bộ hợp âm mở C – G – D`, `ChordTrainerScreen — Đổi hợp âm 60s` với `📌 Ngón trụ: ① ②` & sơ đồ `Tiếp → Am` lớn, và `ChordLibrary3DScreen — Hợp âm`), tắt ngay `emulator-5554` (`0` Emulator chạy).
- Gói phát hành đã làm mới tại `Build/` (chưa `git push` theo quy tắc):
  - `Build/SakuraGuitar-Android.apk`: **`20 MB`** (`20.844.476` bytes — Signed Release APK v2+v3, chuẩn trang 16 KB)
  - `Build/SakuraGuitar-Android-PlayStore.aab`: **`19 MB`** (`20.404.628` bytes — Signed Google Play App Bundle)
  - `Build/Sakura Guitar.ipa`: **`47 MB`** (`49.079.331` bytes — Signed iOS Release IPA, Team `NDHU92Q9K8`)
  - `Build/Sakura Guitar-Unsigned.ipa`: **`47 MB`** (`49.020.354` bytes — Clean Unsigned iOS Release IPA)

## Phase 24 — Bộ Vector Thiết Kế Độc Lập Tái Sử Dụng `SakuraIconKit` (44 Icon SVG/PNG/iOS/Android), Giao diện Clean Modern US Daylight & Tái Huấn Luyện Hiệu Chuẩn 3 Model AI Offline (16/12/2026)

### Đã hoàn tất
- **Bộ Biểu tượng Vector Hình học Tái sử dụng `DesignSystem/SakuraIconKit` (0% AI Raster, 0% Emoji Thô) ([build_sakura_icon_kit.py](Tools/build_sakura_icon_kit.py), [README.md](DesignSystem/SakuraIconKit/README.md), [ICON_CATALOG.html](DesignSystem/SakuraIconKit/ICON_CATALOG.html), [SakuraIcon.swift](Sakura%20Guitar/Views/SakuraIcon.swift), [SakuraIcon.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/ui/SakuraIcon.kt))**:
  - Thiết kế toán học thuần hình học trên lưới quang học chuẩn Mỹ `24×24` (`2px` padding, nét đều `2px`, bo đầu/góc `round`, `stroke="currentColor"`) cho đủ **44 biểu tượng** thuộc 4 nhóm (`learn`, `songs`, `tuner`, `studio`, `settings`, `back`, `close`, `flame`, `star`, `starFilled`, `heart`, `heartFilled`, `trophy`, `crown`, `check`, `lock`, `hand3d`, `cameraPhoto`, `capo`, `anchorPin`, `guitar`, `chordGrid`, `tabStaff`, `scanTab`, `metronome`, `ear`, `rotateCw`, `rotateCcw`, `speed`, `mic`, `micOff`, `speaker`, `play`, `pause`, `refresh`, `quiz`, `theory`, `eyePov`, `cubeAngle`, `archTunnel`, `targetFront`, `paletteBand`, `calendarPlan`, `sparkles`).
  - Xuất đồng bộ 100% từ một nguồn vector duy nhất ra bộ thư viện độc lập `DesignSystem/SakuraIconKit/` (**`44` tệp `.svg`**, **`132` tệp `.png`** khử răng cưa supersampling tại `png/24`, `png/48`, `png/96`, trang tra cứu tương tác `ICON_CATALOG.html`, `manifest.json` và hướng dẫn tích hợp đa nền tảng `README.md` cho Web/React, iOS SwiftUI, Android Compose, Flutter, React Native — sẵn sàng chép thẳng sang *Piano for Free* hoặc dự án mới), kèm `44` `.imageset` template `1x/2x/3x` trong `Sakura Guitar/Assets.xcassets/SakuraIcons/` và `44` `VectorDrawable` gốc `android/app/src/main/res/drawable/ic_sakura_*.xml`.
- **Nâng cấp Giao diện Clean Modern US Product Aesthetic 1:1 trên iOS & Android ([GuitarTheme.swift](Sakura%20Guitar/Views/GuitarTheme.swift), [EasyKit.swift](Sakura%20Guitar/Views/EasyKit.swift), [SubLessonRunnerView.swift](Sakura%20Guitar/Views/SubLesson/SubLessonRunnerView.swift), [Hand3DCoachView.swift](Sakura%20Guitar/Views/Hand3D/Hand3DCoachView.swift), [GuitarTheme.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/ui/GuitarTheme.kt), [SakuraGuitarAppRoot.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/feature/navigation/SakuraGuitarAppRoot.kt), [SubLessonRunnerScreen.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/feature/sublesson/SubLessonRunnerScreen.kt), [Hand3DCoachComposable.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/gl3d/Hand3DCoachComposable.kt))**:
  - **Bề mặt Alabaster & Viền mảnh Hairline chuẩn Mỹ**: Chuyển nền từ màu kem ngả vàng và gờ 3D nâu dày trên mọi hộp tĩnh sang nền studio sáng trung tính **`#F6F7F9`**, thẻ trắng tinh khiết **`#FFFFFF`** viền mảnh `1pt/1dp` `#E5E7EB` + bóng khuếch tán mềm; giữ độ nổi 3D xúc giác **chỉ riêng cho nút hành động chính màu xanh lục bảo (`#16A34A` / `#15803D`)** (`HỌC NGAY`, `Tiếp tục`, `Chơi ngay`, `Quét Tab`, `Bắt đầu 60s`).
  - **Kỷ luật màu sắc & Segmented Capsules**: Xoá bỏ "súp chip cầu vồng" bằng thanh lọc đơn sắc Slate (`#0F172A` chữ trắng khi chọn, `#FFFFFF` viền `#E5E7EB` chữ `#475569` khi chưa chọn); đồng bộ thanh chuyển đổi dạng viên thuốc chuẩn Mỹ (`#F1F3F6` rãnh ngoài + `#FFFFFF` nút nổi kèm `SakuraIcon`) cho `3D | Ảnh`, `Tab | Khuông`, `Classic | Acoustic`, `Tay 3D | Sơ đồ`; thay thế **100% emoji Unicode thô** trên toàn bộ thanh điều hướng, viên bước `1..5`, nút công cụ và huy hiệu bằng `SakuraIcon`.
- **Tái huấn luyện, Chống Overfitting & Hiệu chuẩn Xác suất 3 Model AI Offline Đa Nền tảng ([train.py](Tools/review/train.py), [train_placement.py](Tools/placement/train_placement.py), [train_acoustic_coach.py](Tools/train_acoustic_coach.py), [REVIEW_MODEL.md](Docs/REVIEW_MODEL.md), [PLACEMENT_MODEL.md](Docs/PLACEMENT_MODEL.md), [AI_TRAINING_GUIDE.md](Docs/AI_TRAINING_GUIDE.md))**:
  - **`review-model.json` (Ôn tập ngắt quãng 10 đặc trưng)**: Mô phỏng `2.400` người học trên giáo trình mở rộng 62 bài học / 8 kỹ năng (`1.800` Train / `600` Test hoàn toàn tách biệt, `0` rò rỉ người học), lọc nhiễu 4 tầng `L1–L4` (`L3 F1 = 0.9812` bắt `button_masher` & `AFK`, `L4 StratifiedGroupKFold(5)`) + `LogReg(C=1.0) + Platt OOF`. Trên tập Test độc lập (`n = 46.507`): **`ROC-AUC = 0.7651`** (`|gap| = 0.0054`), **`F1 = 0.7473`**, **`Brier = 0.1946`**, **`ECE = 0.0132`** (`< 0.025`; Shift Test `ECE = 0.0179`).
  - **`placement-model.json` (Đánh giá đầu vào 14 đặc trưng 2PL-IRT)**: Huấn luyện trên `30.000` hồ sơ 2PL-IRT (`19.200` Train / `4.800` Val / `6.000` Test) bao phủ cả `micTaken = 1` (`65%`) & `micTaken = 0` (`35%`) cùng `22%` hồ sơ tự khai báo mâu thuẫn để chống học vẹt tự khai báo, chọn L2 `C = 0.3`. Trên tập Test (`n = 6.000`): **`Macro OvR ROC-AUC = 0.9335`**, **`Accuracy = 0.7533`** (`0.7856` khi có mic, `|gap| = 0.0048`), **`Macro-F1 = 0.7388`** (`0.7716` khi có mic), **`Within-One = 0.9973`**, **`Brier = 0.3391`**, **`ECE = 0.0126`** (`< 0.025`).
  - **`coach-model.json` (Phân tích âm chồng 96 dải tần Micro)**: Giải nén trực tiếp 40 zone PCM16 phòng thu từ `acoustic-guitar-bank.bin` (`SGAB` v1) thành `15.000` khung 12 kHz đa điều kiện tách biệt nghiêm ngặt theo bản thu gốc (`Train P00..P03 = 10.000`, `Val P04 = 2.500`, `Test P05 = 2.500`, `0` trùng zone), huấn luyện `MLP (96 → 64 → 24 → 1, alpha = 0.25)` + hiệu chuẩn nhiệt độ. Trên tập Val (`P04`): `ROC-AUC = 0.9896`, `ECE = 0.0121`; trên tập Test (`P05` bản thu chưa từng thấy): **`ROC-AUC = 0.9786`**, **`PR-AUC = 0.9826`**, **`F1 = 0.9062`**, **`Brier = 0.0565`**, **`One-Note FPR = 0.0080`**.

### Lệnh & Kết quả kiểm tra
- Kiểm định Icon Kit, Đồng bộ Tài nguyên & 21 Bộ Test Lõi:
  - `DesignSystem/SakuraIconKit/`: đủ **`44`** `.svg`, **`44`** `png/24`, **`44`** `png/48`, **`44`** `png/96`, `ICON_CATALOG.html`, `README.md`, `manifest.json`, **`44`** iOS `.imageset` và **`44`** Android `ic_sakura_*.xml`.
  - `Tools/.venv/bin/python Tools/sync_android_assets.py`: đồng bộ khớp SHA-256 toàn bộ 7 tài nguyên lõi (gồm 3 model AI mới), 29 chân dung, 19 ảnh hợp âm thật và 15 icon mipmap.
  - `./Tools/run_checks.sh`: **`21/21 PASS`** (`curriculum, catalog, tuner, instruments, quiz, skills, fretmapper, playalong, placement, program, tabomr, coach, model integration, score timing, audio mix, highway3d, audiodsp, studio, lessonart, progression, hand3d`).
- Kiểm định Build, Visual QA US-Clean & Gói IPA iOS (`-jobs 4`, tuần tự):
  - `xcodebuild -project "Sakura Guitar.xcodeproj" -scheme "Sakura Guitar" -destination 'generic/platform=iOS Simulator' -jobs 4 build` & Release (`generic/platform=iOS`, `-jobs 4`): **`** BUILD SUCCEEDED **`**.
  - Visual QA trên `iPad Pro 11-inch (M5)` Landscape (`1668×1150`): kiểm định trực quan `Learn Home`, `SubLesson Step 1 — Bộ hợp âm mở C – G – D`, `Library` và `ChordLibrary` xác nhận `0` emoji Unicode thô, vector `SakuraIcon` sắc nét, thẻ trắng hairline `#FFFFFF` trên nền `#F6F7F9`, không cắt chữ ở thanh 4 góc máy 3D lẫn thẻ sơ đồ phải, tắt hoàn toàn Simulator ngay sau khi chụp (`0` Simulator chạy).
- Kiểm định JUnit, Chuẩn 16 KB Google Play, Visual QA & APK/AAB Android (`--max-workers=4 --no-daemon`, tuần tự):
  - `./gradlew testDebugUnitTest assembleDebug assembleRelease bundleRelease --max-workers=4 --no-daemon`: **`BUILD SUCCESSFUL`**, **`13/13` JUnit tests PASS** (`CoreParityTest`).
  - Kiểm định **Google Play 16 KB Page Size** (`zipalign -c -P 16 -v 4 Build/SakuraGuitar-Android.apk`): **`Verification successful`**, chữ ký `apksigner` v2+v3 **`Verifies`**.
  - Visual QA trên `Medium_Tablet` (`2560×1600` Landscape): kiểm định trực quan `LearnScreen`, `SubLesson Step 1`, `ChordTrainerScreen` (`Đổi hợp âm 60s`) và `ChordLibrary3DScreen` xác nhận `0` emoji thô, `SakuraIcon` VectorDrawables sắc nét và đồng bộ 1:1 với iOS, tắt ngay `emulator-5554` (`0` Emulator chạy).
- Gói phát hành đã làm mới tại `Build/` (chưa `git push` theo quy tắc):
  - `Build/SakuraGuitar-Android.apk`: **`20 MB`** (`20.875.145` bytes — Signed Release APK v2+v3, chuẩn trang 16 KB)
  - `Build/SakuraGuitar-Android-PlayStore.aab`: **`20 MB`** (`20.449.556` bytes — Signed Google Play App Bundle)
  - `Build/Sakura Guitar.ipa`: **`47 MB`** (`49.179.892` bytes — Signed iOS Release IPA, Team `NDHU92Q9K8`)
  - `Build/Sakura Guitar-Unsigned.ipa`: **`47 MB`** (`49.120.675` bytes — Clean Unsigned iOS Release IPA)

## Phase 25 — Gia sư Nghe Trực Tiếp Chẩn Đoán Lỗi Từng Dây / Ngón (`LiveTutorEngine`) & Chế Độ Hướng Dẫn Tập Chậm Từng Câu 2 Ô Nhịp (iOS + Android) (16/12/2026)

### Đã hoàn tất
- **Engine Chẩn Đoán Âm Thanh Guitar Thời Gian Thực `LiveTutorEngine` 1:1 Đa Nền tảng ([LiveTutorEngine.swift](Sakura%20Guitar/Core/LiveTutorEngine.swift), [ChordRecognizer.swift](Sakura%20Guitar/Core/ChordRecognizer.swift), [GuitarAudio.swift](Sakura%20Guitar/Core/GuitarAudio.swift), [CoachSession.swift](Sakura%20Guitar/Core/CoachSession.swift), [TutorScript.swift](Sakura%20Guitar/Core/TutorScript.swift), [LiveTutorEngine.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/core/audio/LiveTutorEngine.kt), [ChordRecognizer.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/core/audio/ChordRecognizer.kt), [GuitarAudioEngine.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/core/audio/GuitarAudioEngine.kt))**:
  - **Phân tách năng lượng từng nốt MIDI `40..76` (`analyzeNoteEnergies` / `analyzeWithNoteEnergies`)**: Kết hợp lược hài có cổng tần số cơ bản (`k = 1..9`), bù suy hao bức xạ thùng đàn dưới tần số Helmholtz `≤ 105 Hz` (`× 2.85` cho `E2..G#2`), và triệt tiêu bóng hài quãng 8 / quãng 12 từ các hài lẻ (`1, 3, 5, 7, 9`) để phân biệt chính xác dây bấm thực sự ngân vang với dây bị tịt dù trùng tên nốt ở quãng tám thấp hơn (ví dụ tách bạch `C4` trên `D2·P1` với hài bậc 2 của `C3` trên `D5·P3` trong hợp âm `C`); bổ sung bộ đệm âm thanh trượt `0.28s` (`recentSamples`, `recentSampleRate`, `lastOverlapProbability`) trực tiếp từ micro.
  - **Chẩn đoán chính xác 10 nhóm lỗi thực tế (`TutorMistakeKind` & `TutorDiagnosis`, chip US-clean `≤ 6` từ)**:
    1. **Tịt dây bấm trong hợp âm (`mutedChordString`)**: Chỉ đích danh dây tịt & ngón cần dựng cong (`"Tịt D2·P1 · Cong Ngón ①"`) kèm bản đồ trạng thái 6 dây `stringStatuses[1..6]`.
    2. **Quạt phạm dây câm `×` (`struckMutedBass`)**: Phát hiện dây trầm `×` bị gảy vang trên `C`, `Am`, `D`, `Dm` (`"Phạm D6(×) · Quạt từ D5"`).
    3. **Bấm nhầm hợp âm lân cận (`wrongChord`)**: Nhận diện hợp âm thực tế người học đang bấm và chỉ đúng ngón cần đổi (`"Nghe Am → đổi sang C"`).
    4. **Quạt ngược chiều (`wrongStrumStroke`)**: Giữ điểm hợp âm đúng nhưng nhắc nhẹ chiều quạt (`"Ngược chiều · Quạt Xuống ↓"` / `"Quạt Lên ↑"`).
    5. **Gảy nhầm dây (`wrongString`)**: Đối chiếu dây buông & cùng ngăn trên các dây lân cận (`"Nhầm D3 → gảy D4"`).
    6. **Bấm lệch ngăn / quên bấm dây buông (`wrongFret`)**: Chỉ rõ ngăn đang nghe được và ngăn đích (`"D2 đang buông → bấm P1"`, `"Lệch ngăn D5: P2 → P3"`).
    7. **Dính tiếng ngân chồng dây (`stringOverlap`)**: Kết hợp xác suất `CoachAudioModel ≥ 0.70` (`"Dính dây bên · Ngắt ngón"`).
    8. **Lệch cao độ dây đàn (`outOfTune`)**: Nhắc lên dây khi đúng nốt nhưng lệch `> 32 cents` (`"D2 hơi thấp (-42c)"`).
    9. **Gảy sớm / trễ nhịp (`timingEarly` `< -110 ms`, `timingLate` `> +130 ms`)**: Phản hồi nhịp độ tinh gọn trong `PlayAlong` mà không làm ngắt luồng thu micro.
- **Chỉ Điểm Lỗi Trực Quan Coral `#F43F5E` Đồng Bộ Tay 3D + Sơ Đồ 2D + Đường Chạy 3D & Tập Chậm Từng Câu 2 Ô Nhịp ([Hand3DCoachView.swift](Sakura%20Guitar/Views/Hand3D/Hand3DCoachView.swift), [ChordDiagramView.swift](Sakura%20Guitar/Views/Diagrams/ChordDiagramView.swift), [FretboardView.swift](Sakura%20Guitar/Views/Diagrams/FretboardView.swift), [SubLessonRunnerView.swift](Sakura%20Guitar/Views/SubLesson/SubLessonRunnerView.swift), [LessonPracticeView.swift](Sakura%20Guitar/Views/LessonPracticeView.swift), [PlayAlongView.swift](Sakura%20Guitar/Views/PlayAlong/PlayAlongView.swift), [Highway3DCanvas.swift](Sakura%20Guitar/Views/PlayAlong/Highway3DCanvas.swift), [Hand3DGlRenderer.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/gl3d/Hand3DGlRenderer.kt), [Hand3DCoachComposable.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/gl3d/Hand3DCoachComposable.kt), [LessonArtComposable.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/ui/LessonArtComposable.kt), [SubLessonRunnerScreen.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/feature/sublesson/SubLessonRunnerScreen.kt), [PlayAlongScreen.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/feature/playalong/PlayAlongScreen.kt), [Highway3DCanvas.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/gl3d/Highway3DCanvas.kt))**:
  - **Bước 1 Bài học con & Khung Tay 3D (`Thử đàn`)**: Đổi màu đỏ san hô `#F43F5E` trực tiếp trên dây đàn 3D (`SceneKit` & `OpenGL ES 3.0`), nhấp nháy ngón bấm sai, hiển thị viên thuốc chẩn đoán US-clean kèm thanh 6 chấm dây trực tiếp `D6..D1` (xanh ngọc = ngân sạch, đỏ san hô = tịt/sai) và **đồng bộ tức thì sang sơ đồ hợp âm / cần đàn 2D bên phải** (vòng cảnh báo coral quanh ngón sai + dấu tick xanh trên các dây đã vang chuẩn); tự động chuyển mượt qua chuỗi hợp âm `C → G → D` sau `0.9s` kèm dấu kiểm xanh khi bấm đạt từng hợp âm.
  - **Chế độ Hướng dẫn từng câu (`[Từng câu | Cả bài]` / `[Từng câu 2 ô | Cả bài]`) & Luyện lại đoạn sai**: Chia bài thực hành thành từng câu ngắn **2 ô nhịp** ở tốc độ thoải mái `75%` kèm `Chờ nốt`, tự tiến sang câu kế tiếp khi đạt `≥ 70%`; nháy đỏ làn dây lỗi trên `Highway3DCanvas` đồng bộ cửa sổ `Tay 3D PiP` + sơ đồ hợp âm mini + viên thuốc **Live Tutor** nổi giữa đỉnh màn hình (tự xoá sau `2.2s` hoặc ngay khi đánh trúng `"Tuyệt!"`); tổng kết cuối bài hiển thị tối đa 2 chip **`"Điểm cần sửa"`** theo ô nhịp kèm nút 1 chạm **`"Tập lại ô nhịp sai"`**.
- **3 Thẻ Kỹ Thuật Tư Thế Trực Quan "1 Bức Ảnh Hơn Vạn Lời Nói" ([build_curriculum.py](Tools/curriculum/build_curriculum.py), [CourseProgression.swift](Sakura%20Guitar/Core/CourseProgression.swift), [TheoryVisual.swift](Sakura%20Guitar/Views/Diagrams/TheoryVisual.swift), [CourseProgression.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/core/progression/CourseProgression.kt))**:
  - Bổ sung 3 thẻ hướng dẫn tư thế bằng sơ đồ vector đối chiếu Đúng (xanh) vs Sai (đỏ san hô) kèm đúng 1 câu chú thích súc tích (`21` thẻ lý thuyết toàn giáo trình): **`th-arch-no-mute`** (*Vòm ngón chữ C — Không tịt dây*, `fingerArchTunnel` trong `sub-notes-3`), **`th-thumb-neck`** (*Điểm tựa Ngón cái sau cần đàn*, `thumbNeckPivot` trong `sub-notes-2`), và **`th-strum-wrist`** (*Thả lỏng cổ tay khi quạt ↓ ↑*, `wristStrumArc` trong `sub-chords-2`).

### Lệnh & Kết quả kiểm tra
- Đồng bộ Tài nguyên & 22 Bộ Kiểm thử Lõi + Sóng Âm Chẩn Đoán (`LiveTutorChecks`):
  - `Tools/.venv/bin/python Tools/sync_android_assets.py`: đồng bộ 7 tài nguyên lõi (gồm `guitar-curriculum.json` 21 thẻ lý thuyết), 29 chân dung, 19 ảnh hợp âm thật và 15 icon mipmap.
  - `Tools/.venv/bin/python Tools/melody_check/check_melodies.py --no-wav`: **`22/22 passed`**.
  - `./Tools/run_checks.sh`: **`22/22 PASS`** (`curriculum, catalog, tuner, instruments, quiz, skills, fretmapper, playalong, placement, program, tabomr, coach, model integration, score timing, audio mix, highway3d, audiodsp, studio, lessonart, progression, hand3d, livetutor` — kiểm định sóng âm tổng hợp cho toàn bộ 18 hợp âm chuẩn, tịt `D2·P1` trên `C` ở cả `44.1 kHz` & `14.7 kHz`, phạm `D6 (×)` trên `D` & `C`, nhầm `Am` vs `C`, ngược chiều quạt, nhầm ngăn, nhầm dây, lệch `-42 cents`, chồng dây và sớm/trễ nhịp).
- Kiểm định Build, Visual QA iPad Pro 11-inch & Gói IPA iOS (`-jobs 4`, tuần tự):
  - `xcodebuild -project "Sakura Guitar.xcodeproj" -scheme "Sakura Guitar" -destination 'generic/platform=iOS Simulator' -jobs 4 build` & Release (`generic/platform=iOS`, `-jobs 4`): **`** BUILD SUCCEEDED **`**.
  - Visual QA trên `iPad Pro 11-inch (M5)` Landscape (`1668×1150`): kiểm định trực quan 3 màn hình (`PlayAlong 3D Highway` với pill `Tịt D2·P1 · Cong Ngón ①`, dây `D2` đỏ san hô, khung `Tay 3D PiP` + sơ đồ mini & thanh `[Từng câu | Cả bài]`; `SubLesson Step 1 — Bộ hợp âm mở C – G – D` đồng bộ dây `D2` đỏ san hô trên Tay 3D + chấm `D5..D1` + vòng cảnh báo ngón `①` trên sơ đồ 2D; và thẻ tư thế vector `th-arch-no-mute` *Vòm ngón chữ C — Không tịt dây*), xác nhận `0` emoji thô, `0` cắt chữ, tắt ngay Simulator (`0` Simulator chạy).
- Kiểm định JUnit Sóng Âm, Chuẩn 16 KB Google Play, Visual QA `Medium_Tablet` & APK/AAB Android (`--max-workers=4 --no-daemon`, tuần tự):
  - `./gradlew testDebugUnitTest assembleDebug assembleRelease bundleRelease --max-workers=4 --no-daemon`: **`BUILD SUCCESSFUL`** (`0` cảnh báo Kotlin), **`14/14` JUnit tests PASS** (`CoreParityTest`, gồm `liveTutorEngine_syntheticGuitarWaveformsAndPostureGuides_pinpointsAllMistakesDeterministically` trên mẫu thu thật `AcousticSampleBank`).
  - Kiểm định **Google Play 16 KB Page Size** (`zipalign -c -P 16 -v 4 Build/SakuraGuitar-Android.apk`): **`Verification successful`**, chữ ký `apksigner` v2+v3 **`Verifies`**.
  - Visual QA trên `Medium_Tablet` (`2560×1600` Landscape): kiểm định trực quan 3 màn hình tương ứng 1:1 với iOS (`PlayAlongScreen` chế độ `Từng câu 2 ô` + pill `Tịt D2·P1 · Cong Ngón ①` + dây `D2` đỏ san hô + `Tay 3D PiP`; `SubLesson Step 1` đồng bộ Tay 3D OpenGL ES 3.0 & sơ đồ 2D; và Bước 2 `th-arch-no-mute` *Vòm ngón chữ C — Không tịt dây*), tắt ngay `emulator-5554` (`0` Emulator chạy).
- Gói phát hành đã làm mới tại `Build/` (chưa `git push` theo quy tắc):
  - `Build/SakuraGuitar-Android.apk`: **`20 MB`** (`20.940.981` bytes — Signed Release APK v2+v3, chuẩn trang 16 KB)
  - `Build/SakuraGuitar-Android-PlayStore.aab`: **`20 MB`** (`20.515.348` bytes — Signed Google Play App Bundle)
  - `Build/Sakura Guitar.ipa`: **`47 MB`** (`49.361.958` bytes — Signed iOS Release IPA, Team `NDHU92Q9K8`)
  - `Build/Sakura Guitar-Unsigned.ipa`: **`47 MB`** (`49.298.686` bytes — Clean Unsigned iOS Release IPA)

## Phase 26 — Bản Phát Hành Google Play `2.0.1` (`versionCode 21`, API 36, Billing v8), Đầu Đàn Luthier Vector (Acoustic & Classical), Mô Hình Freemium Kiểu Piano & Song Ngữ Việt – Anh (iOS + Android) (17/12/2026)

### Đã hoàn tất
- **Thiết kế mới Đầu đàn Luthier Vector (Acoustic & Classical) & Bộ Lên dây Điện thoại / Máy tính bảng 1:1 Đa nền tảng ([TunerScreen.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/feature/tuner/TunerScreen.kt), [QuickTuner.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/feature/tuner/QuickTuner.kt), [HeadstockView.swift](Sakura%20Guitar/Views/HeadstockView.swift), [QuickTunerView.swift](Sakura%20Guitar/Views/QuickTunerView.swift))**:
  - **Khung vẽ khóa tỷ lệ (`headW = min(w * 0.44f, h * 0.72f)`)**: Loại bỏ hoàn toàn hiện tượng kéo giãn biến dạng trên điện thoại dọc; bố cục lại `PhoneTunerPanel` để đồng hồ Cent Meter, trọn bộ đầu đàn Luthier 6 khóa, lược đàn xương (Bone Nut), mặt phím gỗ mun + phím 1 và dải 6 nút gảy mẫu `D6..D1` hiển thị trọn vẹn 100% trên một màn hình dọc (`1080×2400`) không bị cắt gấu.
  - **Chi tiết chế tác đàn thật**: Dáng eo chữ S uyển chuyển nối lên đỉnh **Dreadnought/Taylor open-book** (`Acoustic`, gỗ gụ/cẩm lai 3 dải màu + vân gỗ dọc + viền purfling gỗ thích `1.5dp`) hoặc **Spanish double-arch** (`Classical`, rãnh đôi khoét sâu có bóng đổ + 3 trục ngà pearloid quấn dây nylon/bạc + nẹp đồng khắc ốc + tay vặn oval ngà); khóa **tulip mạ crôm** + vòng đệm lục giác + trụ chẻ quấn dây đồng/thép căn tiếp tuyến Euclid chính xác (`acos` kẹp biên an toàn) cho `Acoustic`; khảm hoa anh đào 5 cánh + chữ `SAKURA` và 6 huy hiệu nốt `D/D4, A/D5, E/D6, G/D3, B/D2, E/D1` tương phản cao kèm cung mũi tên hướng vặn căng/nới theo từng bờ khóa.
  - **Tuân thủ quyền riêng tư Micro Google Play**: Tự động ngắt `AudioRecord` & âm mẫu ngay tại sự kiện `Lifecycle.Event.ON_STOP` ở cả `TunerScreen` và `QuickTuner`; tự dừng sau `20s` im lặng (kiểm tra tham chiếu mẫu mới chống kẹt giá trị cũ) và hiển thị nút mở thẳng `Settings.ACTION_APPLICATION_DETAILS_SETTINGS` khi người dùng từ chối quyền Micro vĩnh viễn.
- **Google Play Billing v8 (`8.0.0`), StoreKit 2 & Mô Hình Freemium Đồng Bộ *Piano for Free* ([BillingManager.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/core/progression/BillingManager.kt), [SubscriptionPaywallDialog.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/feature/paywall/SubscriptionPaywallDialog.kt), [CourseProgression.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/core/progression/CourseProgression.kt), [TabScannerDialog.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/feature/library/TabScannerDialog.kt), [SakuraGuitarAppRoot.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/feature/navigation/SakuraGuitarAppRoot.kt), [SettingsDialog.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/feature/settings/SettingsDialog.kt), [StoreKitManager.swift](Sakura%20Guitar/Views/Subscription/StoreKitManager.swift), [SubscriptionPaywallSheet.swift](Sakura%20Guitar/Views/Subscription/SubscriptionPaywallSheet.swift), [CourseProgression.swift](Sakura%20Guitar/Core/CourseProgression.swift))**:
  - **2 gói thuê bao chuẩn hóa**: `sakura_guitar_pro_monthly` (`monthly` = **`29.000₫ / tháng`**) và `sakura_guitar_pro_yearly` (`yearly` = **`290.000₫ / năm`** · **Tiết kiệm nhất · Giảm 17%**), gỡ bỏ hoàn toàn gói Lifetime/INAPP cũ.
  - **Gia cố Play Billing v8 & Offline Grace 7 ngày**: Bật `.enableAutoServiceReconnection()` & `.enablePendingPurchases(...)`, khóa `Mutex` chống đua luồng cho `ensureConnected()` và `purchase()` kèm `invokeOnCancellation`, trích xuất đầy đủ các pha giá dùng thử/ưu đãi/gia hạn (`ProPlanOffer`), xác nhận `acknowledgePurchase` có thử lại 3 lần trên toàn bộ giao dịch mua, lưu bộ đệm quyền Pro ngoại tuyến 7 ngày chống lùi đồng hồ (`sakura_pro_billing_cache`, chỉ thu hồi khi Google Play trả về `OK` với `0` gói `PURCHASED`) và phân loại rõ `RestoreOutcome` (`Found`, `NoneFound`, `OfflineUnavailable`).
  - **Hồi tim 30 phút (`1.800s`), Thưởng `+1` tim khi luyện tập & Hạn mức 3 lượt quét TAB/ngày**: Giảm chu kỳ hồi tim từ 3 giờ xuống **30 phút** (đếm ngược `MM:SS`), thưởng ngay **`+1` tim** (`earnHeart()`) khi người học miễn phí hoàn thành bài Drill/Ghi nhớ/Ôn tập lúc `< 5` tim, và bổ sung `TabScanQuotaStore` (`FREE_DAILY_LIMIT = 3` lượt quét thành công/ngày, chống lùi ngày hệ thống, chỉ trừ lượt khi `ScanSuccess`).
  - **Paywall chuẩn chính sách Google Play & Clean US Daylight**: Tự bóc `ContextWrapper.findActivity()`, cập nhật ngôn ngữ Việt ⇄ Anh tức thời trong `@Composable`, bảng so sánh **Miễn phí vs Sakura Pro**, nút **`Tải lại giá Google Play`**, liên kết **Khôi phục giao dịch**, **Quản lý gói trên Google Play**, **Chính sách quyền riêng tư** và điều khoản tự động gia hạn (`100%` vector `SakuraIcon`, `0` emoji thô, `0` nút debug lộ trên giao diện).
- **Sửa lỗi DSP, Chấm điểm Hợp âm Lặp, Nhịp & Kỹ thuật TAB ([CapturePipeline.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/core/audio/CapturePipeline.kt), [RhythmPractice.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/core/audio/RhythmPractice.kt), [AttemptGate.kt](android/app/src/main/java/com/locnguyen/sakuraguitar/core/progression/AttemptGate.kt), [GuitarPracticePatterns.swift](Sakura%20Guitar/Core/GuitarPracticePatterns.swift), [AttemptGate.swift](Sakura%20Guitar/Core/AttemptGate.swift))**:
  - Giữ khoảng chờ ổn định `+ 2 * ENVELOPE` ngay cả khi `inputStart == 0L` trong `CapturePipeline.reset` để bộ lọc FIR khởi tạo không bắn nhầm onset ở mẫu 0; dùng `Math.floorMod` / modulo dương cho `BeatClock.stepAt` khi bù trễ âm; cho phép hợp âm lặp liên tiếp (`previous == target`) qua cổng `TrainerTransitionGate` với `attackId` mới; và biên soạn tài liệu hướng dẫn xuất bản chi tiết tại [GOOGLE_PLAY_UPLOAD_TODAY.md](Docs/GOOGLE_PLAY_UPLOAD_TODAY.md).

### Lệnh & Kết quả kiểm tra
- Kiểm định Android (`versionCode = 21`, `versionName = "2.0.1"`, `targetSdk = 36`, `billing-ktx:8.0.0`, `--max-workers=4 --no-daemon`):
  - `./gradlew testDebugUnitTest lintVitalRelease assembleDebug assembleRelease bundleRelease --max-workers=4 --no-daemon`: **`BUILD SUCCESSFUL`**, **`0` cảnh báo Kotlin**, **`27/27` JUnit tests PASS** (`CoreParityTest: 18`, `CapturePipelineTest: 4`, `PhonePracticeTest: 3`, `TabTechniqueTest: 2`) và `lintVitalRelease` sạch lỗi.
  - Kiểm định **Google Play 16 KB Page Size** (`zipalign -c -P 16 -v 4 Build/SakuraGuitar-Android.apk`): **`Verification successful`**; chữ ký `apksigner verify` v2 + v3: **`Verifies`**.
  - Visual QA trên duy nhất 1 máy ảo `Medium_Phone_API_36.1` (`1080×2400` / `2400×1080`, API 36.1) và xuất 5 ảnh cửa hàng chuẩn vào `StoreAssets/Google-PlayStore/Screenshots/` (`01-Learn-Home-QuickTuner`, `02-PlayAlong-3D-Highway-Hand3D`, `03-Tuner-Acoustic-Luthier-Headstock`, `04-Tuner-Classical-Slotted-Headstock`, `05-Sakura-Guitar-Pro-Paywall`), tắt hoàn toàn máy ảo ngay sau khi chụp (`0` thiết bị chạy ngầm).
- Kiểm định Bộ Test Lõi & Làm mới IPA iOS (`-jobs 4`, tuần tự):
  - `./Tools/run_checks.sh`: **`23/23 PASS`** (`curriculum, catalog, tuner, instruments, quiz, skills, fretmapper, playalong, placement, program, tabomr, coach, model integration, score timing, audio mix, highway3d, audiodsp, studio, lessonart, progression, hand3d, livetutor, monetization`).
  - `xcodebuild -project "Sakura Guitar.xcodeproj" -scheme "Sakura Guitar" -configuration Release -destination 'generic/platform=iOS' -jobs 4 build`: **`** BUILD SUCCEEDED **`**, `codesign --verify --deep --strict` đạt chuẩn.
- Gói phát hành đã làm mới tại `Build/` (chưa `git push` theo quy tắc):
  - `Build/SakuraGuitar-Android.apk`: **`20.2 MB`** (`21.194.361` bytes — Signed Release APK v2+v3, chuẩn trang 16 KB, `2.0.1` Build `21`, API 36)
  - `Build/SakuraGuitar-Android-PlayStore.aab`: **`19.8 MB`** (`20.757.736` bytes — Signed Google Play App Bundle, Play Billing v8)
  - `Build/Sakura Guitar.ipa`: **`47.3 MB`** (`49.628.675` bytes — Signed iOS Release IPA, Team `NDHU92Q9K8`)
  - `Build/Sakura Guitar-Unsigned.ipa`: **`47.3 MB`** (`49.630.053` bytes — Clean Unsigned iOS Release IPA)

## 17/12/2026 · Phase 27 · Android 2.0.2 (22)

Kết quả này thay thế thông tin về bản 21 ở trên. Đọc `Docs/GOOGLE_PLAY_UPLOAD_TODAY.md` trước khi mở Play Console. Chưa tải lên cửa hàng, chưa công khai video hoặc chính sách, chưa push.

- Google Play dùng `Build/Sakura-Guitar-Google-Play-2.0.2-22.zip`. Giải nén để lấy AAB. Đã kiểm tra 49 tệp bằng `python3 Tools/store/verify_delivery.py`. Tệp APK cho máy Android nằm riêng tại `Build/SakuraGuitar-Android.apk`. Không chia sẻ cả thư mục Build vì chứa khóa ký.
- 27/27 kiểm thử Android, lintVitalRelease, chữ ký APK v2/v3, jarsigner AAB và căn chỉnh 16 KB đều đạt. Cài đè phiên bản 21 thành 22 thành công trên Pixel 10 trong phiên tạm. So với HEAD trước chỉnh sửa, 62 ID bài và sự kiện nốt còn nguyên, thêm ba bài tám ô nhịp Nắng sớm, Dòng sông êm và Sao chiều. Có 65 bài học, trong đó 32 bản nhạc. Đã so sánh dữ liệu trong từng gói với kho nguồn.
- Thẻ nhắc tập nằm trong màn Học. Gia sư dùng giọng cài trên máy Việt hoặc Anh, không đọc nếu thiếu giọng thích hợp. Không huấn luyện lại mô hình trong đợt này. Cần thử giọng, độ chính xác mic với đàn thật, nhắc qua đêm, lưu tiến độ thực tế, mua và khôi phục thuê bao từ Play.
- 34 ảnh Play chụp trên Pixel 10 và Medium Tablet với hai cấu hình 7 và 10 inch mô phỏng. Ảnh Play Along điện thoại là khung hình từ video thao tác thật. Hai MP4 H.264/AAC 36 giây định dạng 1080p30 có nhạc gốc, nguồn ở Tools/store và StoreAssets/Master/TrailerSources.
- iOS 1.0 (2) dựng được cả simulator và Release chưa ký. Bộ kiểm thử lõi Swift đã chạy thành công. `Build/Sakura Guitar-Unsigned.ipa` chỉ dùng kiểm tra, chưa có profile Apple phù hợp. Tệp `Build/Sakura Guitar.ipa` là bản 1 cũ, không tải lên.
- 24 ảnh Apple trong `Build/Sakura-Guitar-Apple-Screenshots.zip` là ảnh kiểm tra trên iPhone 17 Pro Max và iPad Pro 13 inch. Một số ảnh EN được chụp trước khi sửa nhãn hợp âm, cấp độ, thành tích và chế độ tập. Chụp lại các màn đó trước khi gửi Apple, loại ảnh báo thiếu đầu vào micro. Lần chụp lại cuối đã dừng khi phát hiện một phiên Pixel 6a của công việc khác. Không tắt phiên đó.
- Trang công khai tại URL chính sách hiện chỉ nói về Sakura Piano. Bản dự thảo dùng chung `StoreAssets/Privacy/index.html` cần được kiểm tra và công khai tại URL này trước khi gửi duyệt.
