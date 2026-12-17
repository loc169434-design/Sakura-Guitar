# Sakura Guitar · Hợp âm đầu tiên

Bộ dựng quảng cáo 48 giây. Các cảnh quay và ảnh ứng dụng dùng trực tiếp từ StoreAssets/Master trong repository. Không cần tài khoản hoặc dịch vụ tạo giọng.

## Chỉnh âm thanh trong phần mềm dựng phim

Đặt guitar.wav và vi-voice.wav hoặc en-voice.wav cùng bắt đầu ở 00:00. Mỗi tệp dài 48 giây. Giảm nhạc dưới giọng nói khoảng 11 dB. Hai bản phối sẵn là vi-mix.wav và en-mix.wav. Tên ứng dụng ở câu 12 dùng cùng một giọng tiếng Anh trong cả hai bản. Giọng Việt tổng hợp bằng Piper VAIS 1000. Giọng Anh dùng Kokoro. Xem thông tin ghi nguồn trong youtube-metadata.md.

## Dựng bằng Python

Dùng Python 3.12 với FFmpeg có libx264 trong PATH. Chạy từ thư mục Tools/store/studio trong repository. Các lệnh xuất phim sẽ ghi đè bản xuất cùng tên ở đây.

    cd Tools/store/studio
    python -m pip install -r requirements.txt
    python film.py vi full
    python film.py en full
    python cover.py

Bỏ đối số full để xuất bảng xem thử. Đổi bố cục và chữ trong film.py. Các hình minh họa có sẵn, có thể dựng lại bằng python art.py. Ảnh ứng dụng và cảnh quay màn hình lấy từ dự án Sakura Guitar.

Để sửa phần tiếng, thay các tệp WAV từng câu (mono PCM 16 bit, đánh số từ 0), cập nhật thời gian và phụ đề trong cues.py rồi chạy python mix.py trước khi dựng. Hệ số cuối trong mỗi bộ dữ liệu là thông số tạo giọng ban đầu, không dùng khi trộn. Hai bản dùng chung en11.wav để đọc tên ứng dụng. Tệp mix.py tự căn nền nhạc theo thời lượng giọng và kiểm tra khoảng cách giữa các câu. Đầu ra vi.srt và en.srt là phụ đề rời.

Phông chữ Be Vietnam Pro và Lora được kèm theo cùng giấy phép OFL.

## Tệp để đăng

Video chất lượng cao, phụ đề và thumbnail nằm ở StoreAssets/Google-PlayStore/Video tính từ gốc repository. Thư mục Preview bên trong chứa hai bản nhẹ dưới 48 MB để xem trước. Dùng các bản MP4 ở thư mục Video khi đăng YouTube. youtube-metadata.md chứa nội dung mô tả và ghi nguồn giọng đọc.
