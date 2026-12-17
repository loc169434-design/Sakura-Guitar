# Chơi theo trên Android · Độ mượt và ô nhịp cần chú ý

RequestFeedback: false
UserFacing: true

Mục tiêu là giúp người tập biết mình vào nhịp đều đến đâu và có thể sửa gì ở lần sau. Chỉ đưa thông tin, không ép tập lại hay tự đổi tốc độ theo điểm mới.

## Khi chơi

- Dùng mốc gảy từ micro và độ trễ phân tích đang có. Một lần gảy chỉ khớp một mục tiêu. Khi các cửa sổ giao nhau, chọn nốt hoặc hợp âm hợp lệ gần nhất. Giữ kiểm tra cao độ, capo và bằng chứng hợp âm. Không hạ ngưỡng bắt tiếng để lấy điểm.
- Trong chế độ Nhịp, Perfect khi lệch dưới 80 ms. Good từ đó đến sớm 110 ms hoặc trễ 130 ms. Near Miss khi đúng nốt nhưng lệch hơn, trong giới hạn sớm 150 ms hoặc trễ 250 ms. Miss khi hết thời gian mà chưa khớp. Đây là ngưỡng khởi điểm lấy từ bộ chấm và gia sư hiện tại. Luôn chờ đủ thời gian phân tích trước khi kết luận trượt.
- Dùng lại vị trí nhãn “Tuyệt!” trên đường đàn. Vạch nhịp sáng nhẹ một lần, nhãn hiện rồi mờ đi, kèm sớm/trễ khi đo được. Lượt tiếp theo thay nhãn cũ. Không chồng chữ, không tung hạt che nốt, không rung màn hình. Vẫn đọc được kết quả khi tắt chuyển động hoặc khó phân biệt màu.
- Chế độ Chờ dừng đồng hồ nên không dùng để kết luận độ mượt. Bản diễn mẫu không được dùng để nhận xét người chơi.

## Cuối bài

- Đếm một lần cho mỗi lượt gảy, kể cả hợp âm nhiều dây. Độ mượt dựa trên độ đều của khoảng thời gian giữa các lượt gảy so với tiết tấu bài, có tính tới các lượt trượt. Không gộp lệch sớm và trễ thành một số trung bình dễ triệt tiêu. Thiếu dữ liệu thì không hiện điểm giả. Giữ riêng điểm sao và tiến độ học hiện có.
- Tối đa ba ô nhịp cần chú ý, ghi đúng số ô của bài gốc khi tập từng câu. Ví dụ “Ô 8 · trễ 3/4 lần · Thử vào sớm hơn một chút”. Chỉ dùng lỗi có bằng chứng, không suy đoán cách đặt tay từ một lần không bắt được tiếng. Không thêm lời khen mẫu hoặc hộp thoại chen giữa lúc đàn.

## Giao diện Android

- Giữ nền xanh lá mặc định. Thêm hai lựa chọn màu cho đường chạy nốt 3D, Hoa anh đào và Đêm xanh, lưu lựa chọn trên thiết bị. Đặt trong cài đặt để không thêm nút trên thanh công cụ khi chơi.
- Kiểm tra độ tương phản của chữ trên cả ba nền. Cho cuộn phần tổng kết khi màn hình ngang hẹp để vẫn dùng được nút chơi lại và kết thúc.

## Phạm vi và kiểm tra

- Android · core/progression/{PlayAlongScorer,PlayFeedback}.kt, feature/playalong/PlayAlongScreen.kt, gl3d/Highway3DCanvas.kt, feature/settings/SettingsDialog.kt, ui/HighwayTheme.kt và kiểm thử JUnit.
- Kiểm tra biên thời gian, nốt lặp sát nhau (Rumba cách nhau khoảng 156 ms), hợp âm, capo, im lặng, micro gửi trễ, đổi tốc độ, tập từng câu, Chờ và Demo. So sánh đánh đều với lệch xen kẽ. Kiểm tra báo cáo tiếng Việt/Anh, màn nhỏ và lựa chọn màu. Build debug Android và chạy test với tối đa 4 worker. Độ nhạy micro thực tế cần thiết bị.

## iOS còn thiếu · Chỉ bắt đầu sau khi phát hành phiên bản Android

Không sửa mã iOS đợt này. Sau khi Android lên phiên bản mới, cần đồng bộ cách khớp lượt gảy, bốn mức chấm và hiệu ứng, điểm độ mượt, báo cáo theo ô nhịp, hai nền 3D và tuỳ chọn lưu màu. Các tệp dự kiến gồm Core/PlayAlongScorer.swift, Views/PlayAlong/{PlayAlongView,Highway3DCanvas}.swift, Views/{SettingsSheet,GuitarTheme}.swift, chuỗi dịch và Tests/GuitarCoreChecks.swift. Đối chiếu cùng bộ tình huống chấm trên Android rồi kiểm tra bằng Xcode và thiết bị thật.

**Đã duyệt / Proceed** · Chỉ Android.

## Ghi chú triển khai để đối chiếu khi làm iOS

- Điểm độ mượt dùng độ lệch tuyệt đối giữa hai khoảng thời gian, một khoảng đo được và một khoảng theo bài. Mỗi cặp nhận tối đa 1 điểm, giảm tuyến tính tới 0 khi lệch 160 ms. Lấy trung bình rồi nhân tỷ lệ lượt khớp trong chế độ Nhịp và quy về thang 100. Cần ít nhất hai khoảng hợp lệ. Bỏ qua ranh giới câu, tạm dừng, đổi tốc độ, đổi chế độ và các cặp có lượt trượt.
- Giữ trọng số tiến độ cũ theo nốt. Near Miss vẫn nhận 0,7 như vùng Good trước đây. Các số đếm hiển thị theo lượt gảy. Với chế độ Chờ, tách số lượt khớp khỏi bốn mức thời gian. Bản mẫu không ghi tiến độ. Khi chơi từng câu, chỉ lấy lượt đã qua của mỗi câu.
- Khi các dây cùng tên nốt khác quãng tám, bộ phân tích phổ gộp chúng vào một nhóm. Chỉ chấm lượt gảy khi cao độ thuộc nhóm dây viết trong bài sau capo và đỉnh phổ khớp. Không thể xác nhận riêng từng dây bằng dữ liệu này.
- Trước khi phát hành, thử trên điện thoại thật với “Bass và giai điệu”, Rumba và một bài quạt hợp âm. Kiểm tra tiếng đầu sau đếm ngược, tiếng cuối, đổi tốc độ, phông chữ lớn khi xoay ngang, lưu màu qua lần mở lại và tiếng Việt/Anh. Đối chiếu micro trong phòng yên và phòng có tạp âm.
