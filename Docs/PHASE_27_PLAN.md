---
RequestFeedback: true
UserFacing: true
---

# Sakura Guitar · Bản học trên đàn thật
**[ Proceed / Duyệt ]** — Người dùng đã yêu cầu triển khai ngay ngày 17/12/2026, gồm cả widget, hiệu ứng, bài nhạc và video. Ưu tiên Google Play, chủ ứng dụng tự tải lên.

## Khảo sát
Piano dùng cảnh thiên thạch nở hoa Fire Blossom. Guitar có biến thể sáng trên iOS. Đã có lưu chuỗi ngày, lịch chương trình iOS, thư viện JSON song ngữ và 5 ảnh Android cũ. Phải đối chiếu lại bằng bản build mới. Claude Bridge đã được gọi và trả HTTP 400 do hết tín dụng. Không chuyển mã hay khóa ra ứng dụng.

## Thứ tự thực hiện
1. Rà mã, kiểm tra build và luồng học bằng mic. Giữ DSP cục bộ, không thêm đàn ảo. Giữ ID bài, dữ liệu cũ, quyền mua và khóa lưu. Nội dung bổ sung dùng cùng lược đồ và đồng bộ hai ngôn ngữ.
2. Chuyển cảnh Piano sang Guitar với chạm bỏ qua và giảm chuyển động. Điện thoại dọc gọn, thao tác một tay. Tablet có hai vùng nội dung và nhiều không gian đọc nhạc, theo chiều rộng thực. Widget trong trang Học cho phép chọn giờ nhắc, hiển thị chuỗi ngày từ lượt tập thật, có phản hồi chuyển động. Thông báo cục bộ chỉ sau khi đồng ý, hủy được và không nhân đôi.
3. Gia sư theo ngôn ngữ thiết bị, vi dùng Việt, còn lại Anh. Không tự tải giọng hoặc gửi âm thanh. Agent nhẹ kiểm kê, rà dữ liệu hoặc kiểm thử nếu còn hạn mức. Người phụ trách chính thực hiện thiết kế và dựng phim.
4. Chụp thật hai ngôn ngữ cho điện thoại Android, tablet mô phỏng 7 và 10 inch, iPhone, iPad. Dựng video 30–60 giây, phụ đề ngắn, nhạc tự soạn. Kiểm tra chữ, ảnh, âm thanh, thời lượng, không tự đăng.

## Phạm vi tệp
- Android trong android/app/src/main gồm AndroidManifest.xml, MainActivity.kt, feature/navigation/SakuraGuitarAppRoot.kt, feature/learn/LearnScreen.kt, feature/library/LibraryScreen.kt, feature/studio, ui, tệp nhắc lịch, res và assets.
- iOS gồm Sakura Guitar/SakuraGuitarApp.swift, Views/StudioSplash.swift, LearnGuitarView.swift, Library/LibraryView.swift, Program/ProgramReminders.swift, Tutor/VoiceTutor.swift, Streak, Resources/*lproj và bộ bài học.
- Dữ liệu và phát hành gồm Tools/curriculum, Tools/sync_android_assets.py, Tests, StoreAssets, Build và Docs.

## Điều kiện kiểm tra
So ID và nốt VI/EN, thử nâng cấp giữ tiến độ nếu có bản cũ. Kiểm tra từ chối quyền, lặp trong ngày, đổi ngày, tắt nhắc, chữ dài và xoay màn hình. Chạy Gradle, kiểm chữ ký, Swift checks và Xcode tuần tự, tối đa bốn worker. Một máy ảo mỗi lần, tắt ngay sau khi chụp. Đo hiệu quả sau phát hành qua lượt xem trang, lượt cài và tỷ lệ quay lại trong Play Console. Không cam kết traffic hoặc công khai khi chưa duyệt.
