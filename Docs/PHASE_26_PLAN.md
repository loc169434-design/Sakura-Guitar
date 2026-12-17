---
RequestFeedback: true
UserFacing: true
Status: "Đã duyệt 26A–26F, ưu tiên Android"
Date: 2026-12-17
Baseline: "4900052"
---

# Sakura Guitar · Kế hoạch Phase 26

**Đề nghị duyệt 26A trước.** Mục tiêu là người học gảy một lần thì ứng dụng chỉ ghi nhận tối đa một lần, nghe và chấm nhất quán trên iPhone và Android. Khi micro gián đoạn, app phải ngừng chấm và cho phép thử lại hoặc nghe mẫu. Các đợt tiếp theo có tiêu chí duyệt riêng.

## Những điểm thay đổi sau khi đối chiếu Claude với mã nguồn

Cơ sở đối chiếu gồm hai phần audit Opus, bản tổng hợp Phase 26 ngày 17/12, [bàn giao Phase 25](HANDOFF.md) và mã ở commit trên. Bản audit có 40 mục B1–B28 và N1–N12, gồm cả giả thuyết và yêu cầu mở rộng. Chưa có thay đổi mã app sau commit này trong cây làm việc lúc rà soát.

Kiểm tra trực tiếp cho thấy 7 tài nguyên chung ở thư mục gốc có cùng nội dung trên hai nền tảng, gồm giáo trình, ba mô hình, ngân hàng âm, dữ liệu tay 3D và giấy phép GeneralUser. Giáo trình có 62 bài v2, 18 hợp âm, 7 chương, 15 bài luyện và 21 thẻ lý thuyết. Cả 62 bài đều dùng EADGBE. Cần thêm ca thử Drop D riêng để phát hiện lỗi bị che khuất khi chỉ chạy giáo trình.

| Phát hiện | Bằng chứng và quyết định |
|---|---|
| **Chấm hợp âm thiếu dữ liệu** · bổ sung sau audit | [Scorer iOS](../Sakura%20Guitar/Core/PlayAlongScorer.swift) cho qua khi có tín hiệu bắt đầu tiếng gảy nhưng cả MIDI lẫn chroma đều trống. [Test iOS](../Tests/GuitarCoreChecks.swift) còn yêu cầu kết quả Perfect. Android bỏ qua trường hợp này. Cả hai có thể cho qua cả hợp âm chỉ vì một nốt thuộc hợp âm. Tách chế độ chấm cao độ, tập nhịp và nghe mẫu, sửa cả bài kiểm thử cũ. |
| **Đầu vào mô hình chồng nốt** · bổ sung cho B8 | [Script huấn luyện](../Tools/train_acoustic_coach.py) dùng 840 mẫu ở 12 kHz, tức 70 ms. iOS lấy khoảng 70 ms, Android lấy khoảng 85 ms rồi co về 840 mẫu. Dùng cửa sổ riêng 70 ms ở cả hai nền tảng. Đề xuất 80 ms của Claude chỉ thử cho YIN. Mô hình hiện tại dùng dữ liệu tổng hợp SGAB, cần đo lại trên bản thu thật. |
| **Mất mẫu và vòng đời micro** · B1–B8 | [iOS](../Sakura%20Guitar/Core/GuitarAudio.swift) có thể bỏ cả khối khi hàng đợi đầy. [Android](../android/app/src/main/java/com/locnguyen/sakuraguitar/core/audio/GuitarAudioEngine.kt) dịch mảng mỗi mẫu, lặp tiếp khi đọc lỗi và giải phóng máy thu trước khi tác vụ kết thúc. Ở 44,1 kHz, khối 2.048 mẫu chia nhóm 3 dư 2 mẫu trên cả hai. Đây là rủi ro đọc được từ code. Chưa có số đo CPU hay bằng chứng crash trên máy thật. |
| **Lệch A4 và thời điểm** · B8, B20 | iOS gọi phân tích chroma với mặc định 440 Hz dù tuner có tùy chọn A4. PlayAlong bù cố định 60 ms trên iOS và 55 ms trên Android. iOS còn lọc theo trị tuyệt đối trên 120 ms trước khi áp ngưỡng sớm 110 ms và trễ 130 ms. Ví dụ sớm 115 ms có thể cho kết quả khác Android. |
| **Trainer 60 giây** · B23–B27 | Hai bản dựa trên độ khớp hợp âm và khoảng chờ 380 ms. Cần kiểm chứng bằng âm ngân và cú quạt lặp. Android còn có thể chuyển mục tiêu khi vòng chưa chạy. iOS ghi các cặp tự chọn vào cùng khóa, Android đang hiển thị kỷ lục chung. |
| **Capo** · B21, N7–N8 | Cả hai hàm tạo PlayTrack lấy MIDI từ dây và phím trước capo. Chưa thấy cộng hai lần trong nhánh này. Có lệch thực tế về nguồn tuning và capo giữa thư viện, bài và gia sư. Cần kiểm thử trước khi đổi cách biểu diễn MIDI. |
| **Schema, âm mẫu và Home** · B28, N1–N2, N10 | Bộ đọc đã lưu ID bài lỗi. Dữ liệu đóng gói dùng p/i/m/a, chưa có bài bị loại vì X. Cả 40 vùng âm hiện có đều tắt loop. iOS chỉ hạ đỉnh vượt 0,72. Chưa có căn cứ kết luận mất mọi mức lực gảy. Android kẹp số bài ôn ở 4–8, còn kho sao trả bản sao mới khi ghi điểm nên cần tái hiện lỗi sao cũ trước khi sửa. |

## 26A · Phạm vi xin duyệt

Thực hiện từng bước trên cùng bộ dữ liệu thử. Viết và kiểm tra hành vi chuẩn trên iOS trước, sau đó đối chiếu Android cho từng bước. Lỗi riêng của Android có bài thử độc lập. Mỗi bước có thể hoàn tác riêng.

### A1. Khóa hành vi chấm và quản lý phiên thu

1. Tạo bộ ca thử dùng chung cho hợp âm đủ nốt, một nốt thuộc hợp âm, tiếng gõ, âm ngân, hai lần gảy cùng nốt, mất tín hiệu, đổi bài và quyền micro trả về muộn. Tách mục tiêu của bài kiểm tra nhịp trong Placement khỏi chấm hợp âm PlayAlong. Demo tạo sự kiện riêng và giữ nguyên khả năng tự chạy, kể cả khi tắt mic.
2. Mỗi phiên có mã riêng. Chỉ một tác vụ sở hữu máy thu. Trên Android, hủy hiệu lực phiên rồi dừng đọc, đợi tác vụ kết thúc ngoài luồng UI, giải phóng đúng một lần. Khi đọc trả số âm, thoát và báo lỗi. Khi liên tục trả 0, giới hạn lần thử và thời gian chờ. Giữ thao tác ngắt giọng hướng dẫn trước khi thu, chỉ báo đang nghe khi thiết bị đã bắt đầu ghi.
3. Phiên cũ, kết quả xin quyền muộn, bộ đếm reset và âm mẫu từ loa đều không được sinh lượt chấm. Rời màn hình, vào nền hoặc mất đường thu phải xóa tín hiệu cũ. Giữ chế độ nghe mẫu và nút thử lại. Giữ cùng cấu hình khi tiếp tục sau gián đoạn.

### A2. Đồng bộ đường thu và mô hình

- Ghi PCM liên tục vào bộ đệm vòng đã cấp phát. Luồng phân tích đọc theo chỉ số mẫu. Khi quá tải, bỏ lượt phân tích và báo khoảng đứt nếu dữ liệu bị ghi đè. Khởi động lại cửa sổ sau khoảng đứt để tránh nhận tiếng gảy giả.
- Lọc chống chồng phổ trước khi hạ tần, giữ pha và mẫu dư xuyên khối. Từ 44,1 kHz xuống 12 kHz dùng tỉ lệ 40/147, từ 48 kHz dùng 1/4. Đo trễ bộ lọc và kiểm tra tần số thực tế của thiết bị. Duy trì cửa sổ mô hình 840 mẫu, tính xác suất một lần mỗi lượt. So sánh YIN 70/80 ms và chroma 240/260/280 ms trên cùng tập mẫu trước khi chọn cấu hình chung.
- Truyền A4 từ cài đặt đến mọi đường phân tích đang hoạt động. Mỗi kết quả mang mã phiên, chỉ số mẫu, thời điểm thu, A4, cao độ nếu có, chroma, xác suất chồng nốt và mã lần gảy. Công việc FFT và nhận dạng chạy ngoài luồng UI. Dữ liệu thu chỉ nằm trong bộ nhớ thiết bị.

### A3. Chấm theo từng lần gảy

- Ghép thời điểm bắt đầu tiếng gảy với kết quả cao độ và chroma của chính lần đó. Cho phép đợi bằng chứng trong khoảng hữu hạn, giữ thời điểm gảy ban đầu. Chỉ chấm một lần theo cặp mã phiên và mã lần gảy. Khi chưa đủ tín hiệu, hiện “Chưa nghe rõ” và cho thử lại. Chế độ chờ tiếp tục giữ đúng mục tiêu.
- Trainer chỉ tự đếm trong vòng đang chạy. Đối chiếu cả hợp âm trước và đích, thử ngưỡng chênh 0,08 trên C–Am, Em–G và các cặp ít nốt chung. Đảm bảo một lượt quạt hợp lệ tiếp theo vẫn được nhận. Tách chế độ bấm tay và giữ hành vi luyện ngoài vòng tính điểm.
- Cùng quy tắc sớm/trễ cho hai nền tảng. Phân biệt cú gảy mới với nốt đang ngân, kể cả hai nốt liên tiếp cùng MIDI. Với hợp âm hoặc nhiều nốt gảy đồng thời, cần bằng chứng phù hợp với nhóm nốt. Khi không xác định được dây, chỉ phản hồi ở mức nốt hoặc hợp âm.

### File dự kiến cho 26A

Đường dẫn iOS tính từ `Sakura Guitar/`, Android từ `android/app/src/main/java/com/locnguyen/sakuraguitar/`. Dấu **mới** chỉ file dự kiến tạo.

| Phần | iOS | Android |
|---|---|---|
| Thu và phân tích | `Core/GuitarAudio.swift`, `Core/CoachAudioModel.swift`, `Core/ChordRecognizer.swift`, `Core/CapturePipeline.swift` **mới** | `core/audio/GuitarAudioEngine.kt`, `core/audio/CoachAudioModel.kt`, `core/audio/ChordRecognizer.kt`, `core/audio/CapturePipeline.kt` **mới** |
| Chấm điểm | `Core/PlayAlongScorer.swift`, `Core/LiveTutorEngine.swift`, `Core/AttemptGate.swift` **mới** | `core/progression/PlayAlongScorer.kt`, `core/audio/LiveTutorEngine.kt`, `core/progression/AttemptGate.kt` **mới** |
| Màn hình và phiên | `SakuraGuitarApp.swift`, `Views/PlayAlong/PlayAlongView.swift`, `Views/Studio/ChordTrainerView.swift`, `Views/Placement/PlacementTestView.swift`, `Views/LessonPracticeView.swift`, `Views/TunerView.swift` | `feature/navigation/SakuraGuitarAppRoot.kt`, `feature/playalong/PlayAlongScreen.kt`, `feature/studio/ChordTrainerScreen.kt`, `feature/placement/PlacementScreen.kt`, `feature/sublesson/SubLessonRunnerScreen.kt`, `feature/tuner/TunerScreen.kt` |

Kiểm thử tại `Tests/GuitarCoreChecks.swift`, `Tests/AudioDSPChecks.swift`, `Tests/LiveTutorChecks.swift`, `Tests/StudioChecks.swift`, `android/app/src/test/java/com/locnguyen/sakuraguitar/CoreParityTest.kt`. Thêm dữ liệu dùng chung trong `shared/fixtures/phase26/` và bài thử vòng đời thiết bị riêng cho mỗi nền tảng. Script `Tools/run_checks.sh` hiện loại `GuitarAudio.swift` nên cần tách logic thu thuần túy để kiểm thử và chạy thêm ca tích hợp native.

### Điều kiện nghiệm thu 26A

| Ca thử | Kết quả cần đạt trên cả hai nền tảng |
|---|---|
| Cùng PCM ở 44,1 và 48 kHz, chia khối 1, 127, 256, 2.048 và ngẫu nhiên | So với xử lý liền mạch trên từng nền tảng, lệch tối đa 1 mẫu sau bù trễ và sai số biên độ tối đa 0,00001. Không trôi sau 10 phút. Đo suy giảm dải chặn từ 7 đến 20 kHz với mục tiêu ít nhất 60 dB. |
| Tuner và mô hình | Thử sáu dây, A4 435/440/445 Hz, âm chuẩn, lệch ±20 cent, họa âm mạnh và im lặng. Tín hiệu chuẩn sai số tối đa 5 cent. Cùng đầu vào 840 mẫu cho xác suất hai nền tảng lệch tối đa 0,001. Báo riêng kết quả trên bản thu thật. |
| Phiên thu | 200 chu kỳ bật/tắt, thu lỗi, thu 0 mẫu, đổi màn hình, vào nền và cấp quyền muộn. Không treo, không công bố dữ liệu cũ, không còn máy thu hoạt động sau khi dừng. |
| Chấm điểm | Tiếng gõ không có MIDI/chroma và một nốt đơn không được tính trọn hợp âm trong chế độ chấm hòa âm. Giữ C 5 giây không tăng thêm điểm. Chuỗi 10 lần chuyển C–Am hợp lệ sau khi thiết lập hợp âm đầu phải ghi đúng 10. Cả hai bản thống nhất ở −115, −110, +130 và +135 ms. Demo, chờ nốt, kiểm tra nhịp và tự tập đều đi hết luồng. |
| Hồi quy và QA | Chạy lại các kiểm thử lõi, kiểm thử Android và build tuần tự. Thử trực tiếp bằng đàn acoustic và classical trên ít nhất một iPhone và một máy Android. Ghi riêng các ca chưa có thiết bị. Đối chiếu kết quả chấm với người chơi trên cùng bản thu. |

## Các đợt sau 26A

| Đợt | Người học nhận được gì | Phạm vi file và tiêu chí chính |
|---|---|---|
| **26B · Chỉnh dây trước bài** | Quick Tuner ngay trang Học, chung trạng thái với tuner đầy đủ. Hiện dây, nốt, cent, hướng chỉnh và nút nghe mẫu. Chạm mới mở mic, ngắt sau 20 giây im lặng. | `LearnGuitarView.swift`, `TunerView.swift`, `LearnScreen.kt`, `TunerScreen.kt`, thêm model dùng chung trong mỗi app. Kiểm tra mất tín hiệu 150 ms, đổi dây, đổi A4, xoay máy và số bài ôn thực. N5, N6, N10. |
| **26C · Capo và hợp âm** | Thống nhất nốt nghe, thế bấm, âm mẫu, tay 3D, dịch giọng và kỷ lục từng cặp. Gợi ý thế dễ sau ba lần gặp khó. | `GuitarMusic.swift`, `CoreModels.kt`, hai bản `Hand3DPoseEngine`, `LiveTutorEngine`, `PlayAlongScorer`, thư viện hợp âm và Trainer. Thêm `TargetResolver`. Thử capo 0–7, Drop D và bài nhập. Giữ kỷ lục cũ không rõ cặp ở mục tổng. B21, B24–B27, N7–N8, N11. |
| **26D · Sáu dây và nhịp** | Gảy lại chỉ ngắt đúng dây, chặt X, sáu điệu đệm, metronome dùng chung đồng hồ với Spider Walk. | `GuitarAudio.swift`, `PracticeSound.swift`, `PracticeSoundEngine.kt`, hai bản `AcousticSampleBank`, màn metronome và Trainer. Thêm `VoiceMixer`, `BeatClock`. Thử 100 lần gảy lại, sáu dây đồng thời, 3/4, 4/4, 6/8, đổi BPM ở biên ô. Đo trễ trước khi quyết định thêm Oboe. B12–B20, B22, N1–N2, N9, N12. |
| **26E · TAB và fingerstyle** | TAB sáu dây cuộn theo nhịp, slide, hammer-on, pull-off, nốt câm và slap. | `GuitarScoreView.swift`, `GuitarMusic.swift`, `Curriculum.swift`, `CoreModels.kt`, `Curriculum.kt`, `LessonArtComposable.kt`, hai màn PlayAlong và công cụ tạo giáo trình. Đọc lại v1/v2, kiểm tra đủ 62 bài, phân biệt ngón gảy và kỹ thuật trong v3. Mốc 200 ô đòi hỏi xử lý giới hạn hiện tại 64 ô và 1.024 sự kiện. B28. |
| **26F · Phản hồi trên đàn thật** | Chỉ luyện với đàn thật. Theo yêu cầu mới ngày 17/12, bỏ chơi đàn trên màn hình, vuốt quạt và ghi TAB bằng chạm. Giữ âm mẫu và nhạc đệm cho bài học. | Chỉ bật cảnh báo rè sau khi thử trên đàn và người chơi độc lập đạt tỷ lệ phát hiện ≥80% và báo nhầm ≤5%. |

**Quy tắc áp dụng xuyên suốt**

- Nốt của thế bấm bằng cao độ dây buông cộng phím tương đối. Nốt vang cộng capo đúng một lần. Khi đổi giọng, tính cao độ mong muốn từ bài gốc rồi chọn lại thế bấm theo capo. Thử thế C kẹp 2 vang D và thế C kẹp 2 khi bài đã chuyển từ C sang D. Cả hai phải vang D. Với G/B, giữ bass B. Fmaj7 là lựa chọn thay thế có ghi nhãn khi bài cho phép.
- Giao diện ưu tiên màn hình 360 dp và iPhone nhỏ, cả dọc lẫn ngang. Dùng SakuraIconKit, nền `#F6F7F9`, thẻ trắng, viền `#E5E7EB` 1 px, kiểm tra chữ lớn, VoiceOver và TalkBack. Ưu tiên chỉ dẫn trực tiếp trên dây. Đo lệch đồng hồ âm thanh riêng với độ trễ khung hình hiển thị.
- Xcode `-jobs 4` và Gradle `--max-workers=4 --no-daemon` chạy tuần tự. Khi chụp QA chỉ bật một máy ảo và tắt ngay sau khi chụp. DSP và mô hình chạy offline. Claude Bridge chỉ dùng cho phát triển. Đánh giá kết quả sau từng đợt trước khi mở rộng phạm vi.

## Quyết định

**[ Proceed / Duyệt 26A ]** · Trả lời **Duyệt 26A** trong chat để bắt đầu A1–A3 trên cả hai nền tảng. Có thể chọn **Chỉ duyệt A1** nếu muốn xem kết quả kiểm thử chấm điểm và vòng đời micro trước.
