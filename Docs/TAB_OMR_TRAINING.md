# Guitar TAB Symbol Detector Training (`TabSymbols.mlmodel`)

Tài liệu mô tả quy trình tạo dữ liệu tổng hợp, huấn luyện model Core ML (`MLObjectDetector`) nhận dạng ký hiệu trên guitar TAB (`f0`…`f24` và `x`), đánh giá các checkpoint trên bộ test 200 ảnh, và những giới hạn hiện tại.

## 1. Dữ liệu huấn luyện & kiểm thử

- **Bộ sinh dữ liệu**: `Tools/TabOMRDataGen` (`swift-tools-version: 6.0`, macOS 14).
- **Lớp nhãn (26 lớp)**: `f0`…`f24` (số ngăn phím) và `x` (chặn tiếng / muted).
- **Cửa sổ trượt (sliding window)**: chiều cao dải khuông `H = 11 * spacing` (~154–286 px, gồm 6 dây + lề `3s` trên/dưới), cắt thành các ô vuông `H × H` chồng lấn với bước `0.6 * H`. Hộp nhãn bị cắt ở mép chỉ giữ lại khi còn `>= 65%` diện tích.
- **Đa dạng tổng hợp**: 8 font chữ in/sans/monospace (`Helvetica-Bold`, `Helvetica`, `Arial-BoldMT`, `ArialMT`, `Menlo-Bold`, `CourierNewPS-BoldMT`, `AvenirNext-DemiBold`, `Georgia-Bold`), kiểu che nền dòng (knockout 75%) và đè trực tiếp lên dòng kẻ (25%), dấu nhiễu nền (`T A B`, ký hiệu hợp âm `Am`/`C`/`G`/`D7`, ký hiệu kỹ thuật `h`/`p`/`/`/`~`/`b`, nhịp `4/4`/`3/4`/`6/8`, gạch nhịp + vạch chân), góc xoay ±0.022 rad, nhiễu cảm biến, làm mờ Gaussian, và độ dốc ánh sáng.
- **Chia train / validation theo dải nguồn (`seed = 501`, `--validation 0.12`, 3.000 dải)**:
  - Tổng ảnh ô vuông: **18.629 ảnh train** (từ 2.641 dải nguồn, gồm 1.364 ảnh âm tính không có số tab) và **2.525 ảnh validation** (từ 359 dải nguồn, gồm 201 ảnh âm tính).
  - Rò rỉ dải nguồn (`sourceLeakage`): **false** (`validate_dataset.py`).
  - Phân bố nhãn trên tập validation + train (tổng `labelCounts`):
    - `f0`: 3.973 train / 485 val (tổng 4.458)
    - `f1`: 3.977 train / 519 val (tổng 4.496)
    - `f2`: 3.741 train / 534 val (tổng 4.275)
    - `f3`: 3.708 train / 489 val (tổng 4.197)
    - `f4`: 3.839 train / 536 val (tổng 4.375)
    - `f5`: 3.754 train / 544 val (tổng 4.298)
    - `f6`: 3.825 train / 502 val (tổng 4.327)
    - `f7`: 3.706 train / 488 val (tổng 4.194)
    - `f8`: 3.793 train / 488 val (tổng 4.281)
    - `f9`: 3.787 train / 512 val (tổng 4.299)
    - `f10`: 3.835 train / 526 val (tổng 4.361)
    - `f11`: 3.650 train / 518 val (tổng 4.168)
    - `f12`: 3.817 train / 548 val (tổng 4.365)
    - `f13`: 3.987 train / 523 val (tổng 4.510)
    - `f14`: 3.855 train / 562 val (tổng 4.417)
    - `f15`: 4.050 train / 513 val (tổng 4.563)
    - `f16`: 4.013 train / 611 val (tổng 4.624)
    - `f17`: 3.867 train / 552 val (tổng 4.419)
    - `f18`: 4.145 train / 515 val (tổng 4.660)
    - `f19`: 3.976 train / 560 val (tổng 4.536)
    - `f20`: 3.870 train / 560 val (tổng 4.430)
    - `f21`: 3.986 train / 495 val (tổng 4.481)
    - `f22`: 4.046 train / 557 val (tổng 4.603)
    - `f23`: 4.032 train / 546 val (tổng 4.578)
    - `f24`: 3.946 train / 539 val (tổng 4.485)
    - `x`: 7.434 train / 992 val (tổng 8.426)

## 2. Lệnh thực thi đầy đủ

```bash
# 1. Sinh 3.000 dải tab tổng hợp (21.154 ô vuông)
swift run --package-path Tools/TabOMRDataGen -c release tab-datagen \
  --out .build/tab-omr-data --count 3000 --seed 501 --validation 0.12

# 2. Kiểm tra tính toàn vẹn & rò rỉ dữ liệu
Tools/.venv/bin/python Tools/TabOMRTrain/validate_dataset.py .build/tab-omr-data

# 3. Huấn luyện Create ML (2.000 vòng, checkpoint mỗi 250 vòng)
swift Tools/TabOMRTrain/train.swift \
  .build/tab-omr-data 2000 .build/tab-omr/TabSymbols-v1.mlmodel .build/tab-omr/session

# 4. Sinh 200 dải test độc lập (trộn nền sáng & nền tối)
swift run --package-path Tools/TabOMRDataGen -c release tab-datagen \
  --test --out .build/tab-omr-test --count 200 --seed 777

# 5. Xuất các checkpoint trung gian để so sánh
swift Tools/TabOMRTrain/export_checkpoint.swift \
  .build/tab-omr/session 1500 .build/tab-omr/TabSymbols-ckpt-1500.mlmodel
swift Tools/TabOMRTrain/export_checkpoint.swift \
  .build/tab-omr/session 1750 .build/tab-omr/TabSymbols-ckpt-1750.mlmodel

# 6. Biên dịch model và chạy đánh giá end-to-end (TabStaffFinder + TabSymbolDetector + TabAssembler)
xcrun coremlcompiler compile .build/tab-omr/TabSymbols-ckpt-1500.mlmodel .build/tab-omr/compiled-1500
xcrun coremlcompiler compile .build/tab-omr/TabSymbols-ckpt-1750.mlmodel .build/tab-omr/compiled-1750
xcrun coremlcompiler compile .build/tab-omr/TabSymbols-v1.mlmodel .build/tab-omr/compiled-2000

/tmp/tab-eval .build/tab-omr/compiled-1500/TabSymbols-ckpt-1500.mlmodelc .build/tab-omr-test
/tmp/tab-eval .build/tab-omr/compiled-1750/TabSymbols-ckpt-1750.mlmodelc .build/tab-omr-test
/tmp/tab-eval .build/tab-omr/compiled-2000/TabSymbols-v1.mlmodelc .build/tab-omr-test
```

## 3. Quá trình huấn luyện & lịch sử cải thiện pipeline

- Thời gian train: **3.191 giây** (~53 phút) cho **2.000 iterations** (`batchSize = 16`).
- Kết quả nội tại Create ML ở vòng 2000:
  - Train: `mAP50 = 0.9876`, `mAP50_95 = 0.6289`
  - Validation: `mAP50 = 0.9873`, `mAP50_95 = 0.6280` (26/26 lớp có AP50 trong khoảng `0.9519` (`f1`) đến `0.9987` (`f24`)).
- Lịch sử đánh giá end-to-end trên 200 ảnh `--test` (`evaluate.swift`):
  1. **Lần chạy đầu (`TabStaffFinder` ngưỡng độ sáng toàn cục + quét ngang 0°)**: tìm được `170/200` khuông tab (`85.0%`), overall `F1 = 0.9123` (Light `0.8925`, Dark `0.9677`). Nguyên nhân chính: ảnh có độ nghiêng nhẹ làm 1 dòng kẻ bị trải lên nhiều hàng pixel.
  2. **Thêm quét đa góc nghiêng (shear projection)**: tăng lên `176/200` khuông (`88.0%`), overall `F1 = 0.9303` (Dark `0.9876`, Light `0.9100`). Kiểm tra các ảnh còn sót cho thấy gradient ánh sáng và giấy xám làm ngưỡng `lineThresh` gộp toàn bộ dòng nền thành một khối đặc.
  3. **Chuyển sang bộ lọc thung lũng hai phía (`above - p >= 9 && below - p >= 9`) + quét đa góc nghiêng**: tìm được **200/200 khuông (`100.0%`)**, đẩy F1 toàn cục lên **0.9911** mà không cần train lại model.

## 4. Bảng so sánh các checkpoint (trên 200 ảnh test với pipeline cuối)

| Checkpoint | Tìm khuông | Precision | Recall | F1 tổng | Light F1 | Dark F1 |
| --- | --- | --- | --- | --- | --- | --- |
| Iteration 1500 | 200/200 (100%) | 0.9872 | 0.9946 | 0.9909 | 0.9912 | 0.9898 |
| Iteration 1750 | 200/200 (100%) | 0.9844 | 0.9946 | 0.9894 | 0.9904 | 0.9865 |
| **Iteration 2000 (Final — được chọn)** | **200/200 (100%)** | **0.9870** | **0.9953** | **0.9911** | **0.9919** | **0.9887** |

- **Model triển khai**: `Sakura Guitar/MLModels/TabSymbols.mlmodel` (bản Final 2000, kích thước ~31 MB).
- **SHA256**: `074ee4f4257ed4ee65afa49cc8666ea83ebb8f68b385296549baa4f7d1ed03c5`.

## 5. Giới hạn & lưu ý trung thực

- **Cùng bộ sinh tổng hợp**: dữ liệu train, validation và test đều sinh từ `TabOMRDataGen` dùng các font hệ thống phổ biến; kết quả trên ảnh tổng hợp không đảm bảo độ chính xác tương đương trên ảnh chụp thật ngoài đời.
- **Bộ test được dùng để tinh chỉnh `TabStaffFinder`**: việc chuyển sang bộ lọc thung lũng được điều chỉnh sau khi kiểm tra các ảnh lỗi trong `.build/tab-omr-test`, nên các chỉ số đánh giá trên bộ này có tính lạc quan nhất định.
- **Chưa hỗ trợ chữ viết tay**: chỉ nhắm tới tab in/chụp màn hình (PDF, web, app học đàn), không hỗ trợ tab viết tay.
- **Độ dày dòng kẻ**: bộ lọc thung lũng (`probeOffset = 4`) giả định dòng kẻ mảnh hơn khoảng `~6 px` sau khi co ảnh về cạnh dài nhất tối đa `2.200 px`.
- **Trường độ ước lượng theo khoảng cách ngang**: `TabAssembler` ước lượng nhịp bằng tỉ lệ khoảng cách X so với `medianGap` và làm tròn về `[1, 2, 4, 6, 8, 12, 16]` ticks (`ticksPerBeat = 4`), chưa đọc trực tiếp hình dạng cờ móc/chấm dôi dưới khuông tab.
- **Nốt chặn tiếng (`x`)**: được nhận dạng, giữ lại trên lớp phủ kiểm tra và gắn cảnh báo, nhưng **không được đưa vào `TabEvent` để phát âm thanh** do `GuitarLesson.isValid` yêu cầu cao độ hợp lệ.
- **Chưa kiểm thử trên ảnh chụp camera điện thoại thực tế**: cần thu thập thêm ảnh chụp màn hình / giấy thật từ người dùng để đánh giá và fine-tune thế hệ model tiếp theo.
