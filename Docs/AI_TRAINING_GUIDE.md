# Hướng dẫn Huấn luyện AI / ML & Bộ giải Bàn tay 3D (`Sakura Guitar`)

Tài liệu tổng hợp bản chất từng mô hình AI đang chạy **100% offline trên thiết bị (On-Device)** trên cả **iOS** và **Android** trong **Sakura Guitar** (với giáo trình mở rộng **62 bài học / 29 bài hát / 15 bài luyện phản xạ**), cùng hướng dẫn chi tiết từng lệnh Terminal để huấn luyện lại, hiệu chuẩn xác suất và đồng bộ tài nguyên đa nền tảng.

---

## 1. Phân loại các Model & Chỉ số Kiểm thử Độc lập (Held-Out Metrics)

| Thành phần | File xuất (iOS & Android) | Kiến trúc & Chống Overfitting | Chỉ số Held-Out Test mới nhất | Script nguồn |
| --- | --- | --- | --- | --- |
| **1. AI Đánh giá trình độ đầu vào** | `Sakura Guitar/Resources/placement-model.json` | `StandardScaler` + `Multinomial LogReg (C=0.3)` trên **30.000 hồ sơ 2PL-IRT** (có `micTaken=0/1` & 22% hồ sơ tự khai báo mâu thuẫn) | `Macro-AUC = 0.9335`, `Acc = 0.7533` (`0.7856` có mic), `Within-1 = 0.9973`, **`ECE = 0.0126`** | `Tools/placement/train_placement.py` |
| **2. AI Ôn bài & Dự đoán trí nhớ** | `Sakura Guitar/Resources/review-model.json` | Lọc nhiễu 4 tầng (`L1–L4`) + `StratifiedGroupKFold(5)` chống rò rỉ người học (`2.400` người học trên 62 bài học) + `LogReg + Platt OOF` | `ROC-AUC = 0.7651`, `F1 = 0.7473`, `Brier = 0.1946`, **`ECE = 0.0132`** (`\|AUC gap\| = 0.0054`) | `Tools/review/simulate.py`, `filters.py`, `train.py` |
| **3. AI Coach phân tích tiếng đàn Micro** | `Sakura Guitar/Resources/coach-model.json` | Mạng nơ-ron `MLP (96 → 64 → 24 → 1, alpha=0.25)` + hiệu chuẩn nhiệt độ trên `15.000` khung FFT 12 kHz tách biệt tuyệt đối theo zone thu âm `SGAB` (40 zone phòng thu) | Val `ROC-AUC = 0.9896` (`ECE = 0.0121`), Test **`ROC-AUC = 0.9786`**, `PR-AUC = 0.9826`, `F1 = 0.9062`, `FPR = 0.0080` | `Tools/train_acoustic_coach.py` *(và `Tools/train_coach.py` cho GuitarSet)* |
| **4. AI Đọc ảnh chụp Guitar TAB / Sheet** | `Sakura Guitar/MLModels/TabSymbols.mlmodel`, `MusicSymbols.mlmodel` | Apple Create ML `MLObjectDetector` (26 lớp `f0..f24`, `x`) + lọc thung lũng đa góc nghiêng + quy hoạch động **Viterbi** | Fine-tune trên 21.154 ô vuông TAB, nén trọng số FP16/8-bit | `Tools/TabOMRDataGen`, `Tools/TabOMRTrain/train.swift` |
| **5. Bộ huấn luyện tư thế bàn tay 3D** | `Sakura Guitar/Resources/guitar-hand-rig.json` | Tối ưu động học ngược sinh học 2 tầng (`Levenberg-Marquardt`) cho 22 xương giải phẫu | Sai số đầu ngón `< 0.17 mm`, chuyển mượt 18×18 hợp âm | `Tools/export_anatomical_hand_rig.py` |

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

### A. Train Model Đánh giá trình độ đầu vào 14 đặc trưng (`placement-model.json`)

- **Train chuẩn từ 30.000 hồ sơ người học 2PL-IRT (tự động quét lưới L2 `C` trên tập Validation độc lập và kiểm tra 7 cổng biên `PlacementChecks`)**:
  ```bash
  Tools/.venv/bin/python Tools/placement/train_placement.py \
    --n 30000 \
    --seed 2026 \
    --out "Sakura Guitar/Resources/placement-model.json"
  ```
- **Train nâng cấp khi có dữ liệu người dùng thật** (`placement-results.jsonl`, trọng số `3x`):
  ```bash
  Tools/.venv/bin/python Tools/placement/train_placement.py \
    --n 30000 \
    --seed 2026 \
    --real /duong/dan/toi/placement-results.jsonl \
    --out "Sakura Guitar/Resources/placement-model.json"
  ```

---

### B. Lọc dữ liệu bẩn 4 tầng (`L1–L4`) & Train Model Ôn bài (`review-model.json`)

- **Train chuẩn trên 2.400 người học đa dạng xuyên suốt 62 bài học / 8 nhóm kỹ năng** (`1.800` người học Train / `600` người học Test hoàn toàn tách biệt — 0% rò rỉ người học, lọc sạch chuỗi bấm loạn `rapid_guess_burst`, `button_masher`, `AFK`, hiệu chuẩn `ECE < 0.025`):
  ```bash
  Tools/.venv/bin/python Tools/review/train.py \
    --n-learners 2400 \
    --seed 2026 \
    --reference-day 150 \
    --out "Sakura Guitar/Resources/review-model.json" \
    --metrics-out "Tools/review/metrics-report.json"
  ```
- **Sinh file sự kiện mô phỏng độc lập & kiểm tra riêng bộ lọc 4 tầng (`L1–L4`) hoặc gộp log người dùng thật (`review-events.jsonl`)**:
  ```bash
  # 1. Sinh sự kiện mô phỏng hoặc kiểm tra thống kê lọc 4 tầng trên log bất kỳ
  Tools/.venv/bin/python Tools/review/simulate.py --n-learners 2400 --seed 2026 --out Tools/review/sim-events.jsonl
  Tools/.venv/bin/python Tools/review/filters.py --input Tools/review/sim-events.jsonl

  # 2. Huấn luyện gộp log người dùng thật đã qua lọc sạch (trọng số 3x)
  Tools/.venv/bin/python Tools/review/train.py \
    --n-learners 2400 \
    --seed 2026 \
    --real /duong/dan/toi/review-events.jsonl \
    --out "Sakura Guitar/Resources/review-model.json"
  ```

---

### C. Train AI Coach phân tích tiếng đàn chạm dây / chồng âm (`coach-model.json`)

Hệ thống cung cấp **2 quy trình huấn luyện tương thích 100%** với bộ giải mã `CoachAudioModel` (`96 → 64 → 24 → 1` trên iOS `vDSP` và Android `FftDsp`):

1. **Huấn luyện tái lập trực tiếp từ ngân hàng âm thanh phòng thu nội bộ `SGAB` (`acoustic-guitar-bank.bin` — không cần tải file ngoài)**:
   Giải nén trực tiếp 40 zone PCM16 phòng thu (17 dây sắt Acoustic + 17 dây nylon Classical + 6 tiếng miết dây thật), chia tách nghiêm ngặt các bản thu gốc thành 3 tập không giao nhau (`Train 10.000` / `Val 2.500` / `Test 2.500` khung 12 kHz đa điều kiện EQ, vang phòng, nhiễu micro, ngân chồng 2–4 dây & rè phím), quét L2 `alpha` và hiệu chuẩn nhiệt độ:
   ```bash
   Tools/.venv/bin/python Tools/train_acoustic_coach.py \
     --bank "Sakura Guitar/Resources/acoustic-guitar-bank.bin" \
     --train-frames 10000 \
     --val-frames 2500 \
     --test-frames 2500 \
     --seed 2026 \
     --out "Sakura Guitar/Resources/coach-model.json"
   ```
2. **Huấn luyện từ bộ dữ liệu mở GuitarSet v1.1.0** (khi tải `annotation.zip` & `audio_mono-mic.zip` tại https://doi.org/10.5281/zenodo.3371780):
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
- **Chấm điểm Precision / Recall / F1 trên tập test độc lập & nén trọng số**:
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

  cp .build/tab-omr/TabSymbols-new.mlmodel "Sakura Guitar/MLModels/TabSymbols.mlmodel"
  Tools/.venv/bin/python Tools/quantize_coreml_fp16.py
  ```

> **Mẹo xuất dữ liệu thực tế từ iPad / iPhone / Android để Train lại**: Mở ứng dụng **Sakura Guitar → Cài đặt → Dữ liệu Huấn luyện AI (JSONL)** để xuất trực tiếp `review-events.jsonl`, `placement-results.jsonl`, hoặc gói tổng hợp `sakura-guitar-ai-training-bundle.json`.

---

### E. Giải lại Tư thế Bàn tay 3D Sinh học (`guitar-hand-rig.json`) qua Blender CLI

```bash
/Applications/Blender.app/Contents/MacOS/Blender -b \
  "StoreAssets/3D-Source/SakuraGuitarHandRig.blend" \
  -P Tools/export_anatomical_hand_rig.py
```

---

## 4. Đồng bộ Model sang Android & Kiểm định tự động 21 cổng chất lượng

Sau mỗi lần huấn luyện bất kỳ model `.json` nào ở trên, luôn đồng bộ tài nguyên sang Android (`android/app/src/main/assets/`) và chạy trọn bộ 21 cổng kiểm thử toán học & DSP:

```bash
Tools/.venv/bin/python Tools/sync_android_assets.py
./Tools/run_checks.sh
```
