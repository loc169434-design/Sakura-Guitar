# Hướng dẫn Huấn luyện AI / ML & Bộ giải Bàn tay 3D (`Sakura Guitar`)

Tài liệu tổng hợp bản chất từng mô hình AI đang chạy **100% offline trên thiết bị (On-Device)** trong **Sakura Guitar** và hướng dẫn chi tiết từng lệnh Terminal để huấn luyện mới hoặc huấn luyện nâng cấp khi có thêm dữ liệu người dùng thật.

---

## 1. Phân loại các Model trong hệ thống (Train từ đầu vs. Fine-tune)

| Thành phần | File xuất trong App | Kiến trúc / Thuật toán | Bản chất huấn luyện | Script nguồn |
| --- | --- | --- | --- | --- |
| **1. AI Đánh giá trình độ đầu vào** | `Sakura Guitar/Resources/placement-model.json` | `StandardScaler` + `Multinomial Logistic Regression` (14 đặc trưng → 4 cấp độ) | **Train từ đầu (From Scratch)** trên 40.000 hồ sơ IRT + hỗ trợ gộp dữ liệu thật (`--real`, trọng số `3x`) | `Tools/placement/train_placement.py` |
| **2. AI Ôn bài & Dự đoán trí nhớ** | `Sakura Guitar/Resources/review-model.json` | Lọc nhiễu 4 tầng (`L1–L4`) + `GroupKFold(5)` chọn `1-SE` giữa `LogReg` & `MLP(16×8)` + `online userBias` | **Train từ đầu (From Scratch)** chống học vẹt + hỗ trợ gộp log thật (`--real`, trọng số `3x`) | `Tools/review/train.py`, `Tools/review/filters.py` |
| **3. AI Coach phân tích tiếng đàn Micro** | `Sakura Guitar/Resources/coach-model.json` | Mạng nơ-ron `MLP (96 → 64 → 24 → 1)` trên 96 dải tần FFT (`60–5.200 Hz`) | **Train từ đầu (From Scratch)** trên bộ thu âm thật **GuitarSet v1.1.0** (CC BY 4.0) | `Tools/train_coach.py` |
| **4. AI Đọc ảnh chụp Guitar TAB / Sheet** | `Sakura Guitar/MLModels/TabSymbols.mlmodel`, `MusicSymbols.mlmodel` | Apple Create ML `MLObjectDetector` (26 lớp `f0..f24`, `x`) + lọc thung lũng đa góc nghiêng + quy hoạch động **Viterbi** | **Fine-tune / Transfer Learning** trên backbone thị giác Apple Silicon với 21.154 ảnh ô vuông TAB | `Tools/TabOMRDataGen`, `Tools/TabOMRTrain/train.swift` |
| **5. Bộ huấn luyện tư thế bàn tay 3D** | `Sakura Guitar/Resources/guitar-hand-rig.json` | Tối ưu động học ngược sinh học 2 tầng (`Levenberg-Marquardt`) cho 22 xương giải phẫu (`< 0.17 mm`) | **Tự giải tối ưu từ đầu** trực tiếp trong nhân Python của **Blender 5.2.2 LTS** | `Tools/export_anatomical_hand_rig.py` |

---

## 2. Bước 0 — Chuẩn bị môi trường Terminal

Mở **Terminal** và di chuyển vào thư mục gốc của dự án:

```bash
cd "/Users/loc.nguyen2/Desktop/Sakura Guitar"
```

Nếu chuyển sang máy Mac mới chưa có môi trường ảo Python `Tools/.venv`, khởi tạo nhanh bằng `uv` (hoặc `python3 -m venv`):

```bash
uv venv Tools/.venv
uv pip install --python Tools/.venv/bin/python numpy scipy scikit-learn
```

Kiểm tra môi trường đã sẵn sàng:

```bash
Tools/.venv/bin/python -c "import numpy, scipy, sklearn; print('Ready!', numpy.__version__, scipy.__version__, sklearn.__version__)"
```

---

## 3. Lệnh Train chi tiết cho từng Model

### A. Train Model Đánh giá trình độ đầu vào (`placement-model.json`)

- **Train mặc định từ bộ mô phỏng 40.000 người học IRT**:
  ```bash
  Tools/.venv/bin/python Tools/placement/train_placement.py \
    --n 40000 \
    --seed 2026 \
    --out "Sakura Guitar/Resources/placement-model.json"
  ```
- **Train nâng cấp khi có dữ liệu người dùng thật** (xuất file `placement-results.jsonl` từ mục *Cài đặt → Xuất kết quả kiểm tra*, dữ liệu thật được nhân trọng số `3x`):
  ```bash
  Tools/.venv/bin/python Tools/placement/train_placement.py \
    --real /duong/dan/toi/placement-results.jsonl \
    --out "Sakura Guitar/Resources/placement-model.json"
  ```

---

### B. Lọc dữ liệu bẩn 4 tầng & Train Model Ôn bài (`review-model.json`)

- **Train từ bộ mô phỏng hành vi & quên lãng (800 người học, tự động lọc `L1–L4` và chọn model theo quy tắc `1-SE`)**:
  ```bash
  Tools/.venv/bin/python Tools/review/train.py \
    --n-learners 800 \
    --seed 2026 \
    --out "Sakura Guitar/Resources/review-model.json"
  ```
- **Kiểm tra bộ lọc 4 tầng & train gộp log người dùng thật (`review-events.jsonl`)**:
  ```bash
  # 1. Kiểm tra thống kê lọc spam bấm bừa (button_masher), treo máy (AFK), trùng lặp
  Tools/.venv/bin/python Tools/review/filters.py --input /duong/dan/toi/review-events.jsonl

  # 2. Huấn luyện gộp log thật đã qua lọc sạch (trọng số 3x)
  Tools/.venv/bin/python Tools/review/train.py \
    --real /duong/dan/toi/review-events.jsonl \
    --out "Sakura Guitar/Resources/review-model.json"
  ```

---

### C. Train AI Coach phân tích tiếng đàn Micro (`coach-model.json`)

1. Tải 2 gói dữ liệu gốc **GuitarSet v1.1.0** tại https://doi.org/10.5281/zenodo.3371780:
   - `annotation.zip`
   - `audio_mono-mic.zip`
2. Chạy lệnh huấn luyện mạng nơ-ron `MLP (64, 24)`:
   ```bash
   Tools/.venv/bin/python Tools/train_coach.py \
     ~/Downloads/annotation.zip \
     ~/Downloads/audio_mono-mic.zip \
     "Sakura Guitar/Resources/coach-model.json"
   ```

---

### D. Sinh dữ liệu & Fine-tune Model Đọc Ảnh Chụp Guitar TAB (`TabSymbols.mlmodel`)

```bash
# 1. Sinh 3.000 dải ảnh TAB tổng hợp (~21.154 ô vuông train + validation)
swift run --package-path Tools/TabOMRDataGen -c release tab-datagen \
  --out .build/tab-omr-data --count 3000 --seed 501 --validation 0.12

# 2. Kiểm tra toàn vẹn & không rò rỉ dữ liệu giữa train và validation
Tools/.venv/bin/python Tools/TabOMRTrain/validate_dataset.py .build/tab-omr-data

# 3. Chạy train Create ML 2.000 vòng (lưu checkpoint mỗi 250 vòng vào .build/tab-omr/session)
swift Tools/TabOMRTrain/train.swift \
  .build/tab-omr-data 2000 .build/tab-omr/TabSymbols-new.mlmodel .build/tab-omr/session
```

- **Chạy tiếp (`--resume`) nếu bị ngắt giữa chừng**:
  ```bash
  swift Tools/TabOMRTrain/train.swift \
    .build/tab-omr-data 2000 .build/tab-omr/TabSymbols-new.mlmodel .build/tab-omr/session --resume
  ```
- **Chấm điểm Precision / Recall / F1 trên tập test độc lập trước khi cập nhật vào App**:
  ```bash
  swift run --package-path Tools/TabOMRDataGen -c release tab-datagen \
    --test --out .build/tab-omr-test --count 200 --seed 777

  xcrun coremlcompiler compile .build/tab-omr/TabSymbols-new.mlmodel .build/tab-omr/compiled
  swiftc -O \
    "Sakura Guitar/Core/GuitarMusic.swift" \
    "Sakura Guitar/Core/TabStaffFinder.swift" \
    "Sakura Guitar/Core/TabAssembler.swift" \
    "Sakura Guitar/TabOMR/TabSymbolDetector.swift" \
    Tools/TabOMRTrain/evaluate.swift \
    -o .build/tab-eval
  .build/tab-eval .build/tab-omr/compiled/TabSymbols-new.mlmodelc .build/tab-omr-test

  # Cập nhật model mới vào ứng dụng khi đạt chuẩn F1 rồi nén trọng số sang 8-bit tuyến tính (tiết kiệm ~31 MB IPA)
  cp .build/tab-omr/TabSymbols-new.mlmodel "Sakura Guitar/MLModels/TabSymbols.mlmodel"
  Tools/.venv/bin/python Tools/quantize_coreml_fp16.py
  ```

> **Mẹo xuất dữ liệu thực tế từ iPad / iPhone để Train lại**: Mở ứng dụng **Sakura Guitar → Cài đặt (⚙️) → Dữ liệu Huấn luyện AI (JSONL)** để xuất trực tiếp `review-events.jsonl`, `placement-results.jsonl`, hoặc gói tổng hợp `sakura-guitar-ai-training-bundle.json` sang máy Mac qua AirDrop.

---

### E. Giải lại Tư thế Bàn tay 3D Sinh học (`guitar-hand-rig.json`) qua Blender CLI

Khi cập nhật thêm hợp âm hoặc bài học mới trong `guitar-curriculum.json`, chạy Blender ở chế độ ngầm (`-b`) để giải lại toàn bộ tư thế 22 xương bàn tay:

```bash
/Applications/Blender.app/Contents/MacOS/Blender -b \
  "StoreAssets/3D-Source/SakuraGuitarHandRig.blend" \
  -P Tools/export_anatomical_hand_rig.py
```

---

## 4. Kiểm định tự động toàn bộ 21 cổng chất lượng sau khi Train

Sau bất kỳ lần train nào ở trên, luôn chạy lệnh kiểm tra tổng thể để xác nhận toàn bộ model nạp đúng định dạng và vượt qua các ngưỡng kiểm thử toán học:

```bash
./Tools/run_checks.sh
```
