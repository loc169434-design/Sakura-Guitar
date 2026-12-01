# Model ước tính trình độ đầu vào (`placement-model.json`)

## Nguồn dữ liệu & cách huấn luyện

- Model hiện tại là **Logistic Regression đa lớp** (4 mức: `Mới bắt đầu`, `Cơ bản`, `Trung cấp`, `Khá`) kết hợp chuẩn hoá `StandardScaler`.
- **Dữ liệu huấn luyện là dữ liệu mô phỏng (synthetic)** gồm 40.000 người học giả lập bằng mô hình IRT (Item Response Theory) với seed `2026`, dựa trên độ khó các câu hỏi và bài tập micro trong `Sakura Guitar/Resources/guitar-curriculum.json`.
- Chưa có tập dữ liệu thu từ người dùng thật, nên kết quả hiển thị trong app được gọi là **ước tính** trình độ để gợi ý điểm bắt đầu lộ trình phù hợp.

## 14 đặc trưng đầu vào

1. `experience` (tự khai báo kinh nghiệm, chuẩn hoá `[0, 1]`)
2. `chordsKnown` (số hợp âm biết, chuẩn hoá `[0, 1]`)
3. `readsTab` (biết đọc tab, `0` hoặc `1`)
4. `quizFret`, `quizTab`, `quizStaff`, `quizChord`, `quizRhythm` (tỷ lệ đúng từng nhóm, 3 câu/nhóm)
5. `responseTime` (thời gian trả lời trung bình chuẩn hoá `[0, 1]`)
6. `micOpenStrings`, `micFretted`, `micMelody`, `micStrum` (độ chính xác thu âm micro, bằng `0` khi bỏ qua micro)
7. `micTaken` (`1` nếu có làm ít nhất 1 bài micro, `0` nếu bỏ qua)

## Chỉ số đánh giá trên tập kiểm thử mô phỏng (8.000 mẫu, 20%)

- **Accuracy**: `0.8385`
- **Macro-F1**: `0.8193`
- **Within-one accuracy** (lệch tối đa 1 bậc): `0.9999`

Ma trận nhầm lẫn (hàng = thực tế, cột = dự đoán):

```
[[2955,  270,    0,   0],
 [ 307, 1914,  171,   1],
 [   0,  215, 1186, 174],
 [   0,    0,  154, 653]]
```

## Huấn luyện lại với dữ liệu thật

Người dùng có thể xuất file `placement-results.jsonl` từ mục **Cài đặt → Xuất kết quả kiểm tra** (hoàn toàn cục bộ trên máy). Để gộp thêm dữ liệu thật (trọng số gấp 3 lần mẫu mô phỏng):

```sh
Tools/.venv/bin/python Tools/placement/train_placement.py --real path/to/placement-results.jsonl
```
