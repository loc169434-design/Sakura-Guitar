# Model ước tính trình độ đầu vào (`placement-model.json`)

## Nguồn dữ liệu, mô hình 2PL-IRT & chống học vẹt

- Model là **Multinomial Logistic Regression chuẩn hoá L2** (4 mức: `Mới bắt đầu`, `Cơ bản`, `Trung cấp`, `Khá`) kết hợp `StandardScaler` (chỉ khớp trên tập `Train` để chống rò rỉ thống kê), xuất đồng bộ sang cả iOS (`Sakura Guitar/Resources/placement-model.json`) và Android (`android/app/src/main/assets/placement-model.json`).
- **Dữ liệu huấn luyện mô phỏng 2PL-IRT (`30.000` hồ sơ, `seed=2026`)** dựa trên ngân hàng câu hỏi và bài tập micro của lộ trình 62 bài học / 29 bài hát trong `Sakura Guitar/Resources/guitar-curriculum.json`:
  - **Mô hình 2 tham số (2PL-IRT)**: mỗi câu hỏi lý thuyết (`fret`, `tab`, `staff`, `chord`, `rhythm`) và mỗi bài kiểm tra micro (`openStrings`, `fretted`, `melody`, `strum`) có cả độ khó $b_j$ lẫn độ phân biệt $a_j \in [1.25, 1.85]$, xác suất đoán mò `0.25` và xác suất trượt tay tự nhiên.
  - **Bao phủ đầy đủ người dùng bỏ qua Micro (`micTaken = 0`)**: `65%` hồ sơ có kiểm tra micro (`micTaken = 1`) và `35%` hồ sơ bỏ qua micro (`micTaken = 0`, toàn bộ `mic* = 0`) ở cả 4 cấp độ.
  - **Phân phối thời gian trả lời Log-Normal thực tế**: mô phỏng thời gian phản hồi theo phân phối `LogNormal` phụ thuộc năng lực tiềm ẩn $\theta$, giới hạn trong `[1, 15]` giây và chuẩn hoá về `[0, 1]`.
  - **Chống học vẹt tự khai báo (`22%` hồ sơ tự khai báo mâu thuẫn với năng lực thật)**: gồm `12%` người học tự đánh giá quá cao (`experience`, `chordsKnown`, `readsTab` cao nhưng làm bài quiz/mic thấp) và `10%` người học khiêm tốn (khai báo kinh nghiệm `0` nhưng đạt điểm quiz/mic xuất sắc), buộc model ưu tiên bằng chứng khách quan từ bài kiểm tra thay vì học vẹt câu tự khai báo.
- **Chia tách nghiêm ngặt & chọn siêu tham số L2**: `19.200` mẫu Train (`64%`) / `4.800` mẫu Validation (`16%`) / `6.000` mẫu Test độc lập (`20%`). Quét lưới `C` trên `[0.003 .. 10.0]` ở tập Validation chọn **`C = 0.3`**.

## 14 đặc trưng đầu vào

1. `experience` (tự khai báo kinh nghiệm, chuẩn hoá `[0, 1]`)
2. `chordsKnown` (số hợp âm biết, chuẩn hoá `[0, 1]`)
3. `readsTab` (biết đọc tab, `0` hoặc `1`)
4. `quizFret`, `quizTab`, `quizStaff`, `quizChord`, `quizRhythm` (tỷ lệ đúng từng nhóm, 3 câu/nhóm)
5. `responseTime` (thời gian trả lời trung bình theo phân phối log-normal chuẩn hoá `[0, 1]`)
6. `micOpenStrings`, `micFretted`, `micMelody`, `micStrum` (độ chính xác thu âm micro, bằng `0` khi bỏ qua micro)
7. `micTaken` (`1` nếu có làm kiểm tra micro, `0` nếu bỏ qua)

## Chỉ số đánh giá trên tập kiểm thử độc lập (`6.000` mẫu Test, 20%)

| Chỉ số / Lát cắt kiểm định | Giá trị | Ghi chú |
| --- | ---: | --- |
| **Macro OvR ROC-AUC** | **`0.9335`** | Phân tách đa lớp sắc nét trên cả 4 cấp độ |
| **Accuracy (Tổng thể / Có Micro)** | **`0.7533` / `0.7856`** | `Train Accuracy = 0.7485` (độ lệch `-0.0048`, 0% overfitting) |
| **Macro-F1 (Tổng thể / Có Micro)** | **`0.7388` / `0.7716`** | Cân bằng trên cả 4 bậc trình độ |
| **Within-One Accuracy** | **`0.9973`** | `99.85%` khi có micro, `99.52%` khi bỏ qua micro (`micTaken=0`) |
| **Hồ sơ tự khai báo mâu thuẫn (`n=1.330`)** | **`0.7150` Acc / `0.9940` ±1** | Không bị đánh lừa khi tự khai báo trái ngược điểm quiz/mic |
| **Multi-class Log-Loss / Brier** | **`0.5572` / `0.3391`** | Hàm hợp lý đa lớp ổn định |
| **Expected Calibration Error (ECE)** | **`0.0126`** | Đạt chuẩn hiệu chuẩn xác suất nghiêm ngặt (`< 0.025`) |

Ma trận nhầm lẫn trên `6.000` mẫu Test (hàng = thực tế, cột = dự đoán):

```
[[1900,  278,    4,    0],
 [ 350, 1236,  206,    1],
 [   5,  247,  791,  191],
 [   0,    6,  192,  593]]
```

**Các cổng kiểm thử biên (`PlacementChecks` & Anti-Memorization Contracts — 100% PASS):**
- `beginner` (`micTaken=1`) → bậc `0` (`Mới bắt đầu`); `advanced` (`micTaken=1`) → bậc `3` (`Khá`).
- `mic-skipped` (`micTaken=0`): người mới → bậc `0`; người làm đúng toàn bộ quiz nhanh → bậc `3` (`Khá`).
- Tự khai báo `100%` nhưng trượt quiz/mic → giữ ở bậc `0`; tự khai báo `0%` nhưng đạt `100%` quiz/mic → xếp lên bậc `3`.
- Tính đơn điệu (`monotonicQuizVerified = true`): điểm kỳ vọng tăng đơn điệu nghiêm ngặt theo điểm quiz ở cả hai chế độ `micTaken=0` và `micTaken=1`.

## Lệnh huấn luyện & đồng bộ đa nền tảng

```sh
# Train mặc định 30.000 hồ sơ 2PL-IRT
Tools/.venv/bin/python Tools/placement/train_placement.py \
  --n 30000 \
  --seed 2026 \
  --out "Sakura Guitar/Resources/placement-model.json"

# Gộp thêm dữ liệu người dùng thật xuất từ Cài đặt (trọng số 3x)
Tools/.venv/bin/python Tools/placement/train_placement.py \
  --n 30000 \
  --seed 2026 \
  --real path/to/placement-results.jsonl \
  --out "Sakura Guitar/Resources/placement-model.json"

# Đồng bộ sang Android & chạy 21 cổng kiểm định
Tools/.venv/bin/python Tools/sync_android_assets.py
./Tools/run_checks.sh
```
