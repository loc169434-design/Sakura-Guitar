---
RequestFeedback: true
UserFacing: true
Date: 2026-12-17
Status: Đã duyệt, đang kiểm tra bản Play
---

# Sakura Guitar · Android trước, Google Play ngày 17/12

**Mục tiêu hôm nay** là tạo bản AAB có chữ ký để chủ tài khoản tự tải lên Internal testing, kèm ảnh chụp điện thoại, logo và nội dung cửa hàng tiếng Việt, tiếng Anh. Chỉ chuyển sang Production khi đủ điều kiện tài khoản, chính sách và QA. Không tự tải lên, không thay khóa ký và không đẩy Git.

## Chia việc

[Phase 26](PHASE_26_PLAN.md) đã được duyệt cả sáu phần, đổi ưu tiên sang Android. Ba agent GPT-6 Luna phụ trách thu âm, chấm điểm và TAB. Agent chính tích hợp Quick Tuner, công cụ tập, đồng bộ capo, bản phát hành, kiểm tra điện thoại, ký và bàn giao. Khi hoàn tất từng nhánh công việc, phân công tiếp phần dịch và kiểm thử. Các agent không tự bật máy ảo hay chạy build song song.

## Phần bổ sung xin duyệt

1. **P1 · Điều kiện tải lên.** Bản cũ mã 20 dùng API 35, Billing 7.1.1. Nâng compile/target 36, Billing 8.x và công cụ build tương thích, dự kiến 2.0.1 (21) nếu mã chưa được dùng. Giữ nguyên application ID và khóa. Rà lại giá, gói mua, khôi phục, hủy và quyền Pro ở release. Kiểm tra đường dẫn chính sách trong Cài đặt. Không tạo URL giả. Xác nhận lại quyền riêng tư, SDK, giấy phép trước khi phát hành công khai. Xem [API](https://support.google.com/googleplay/android-developer/answer/11926878), [Billing](https://developer.android.com/google/play/billing/deprecation-faq) và [yêu cầu duyệt](https://support.google.com/googleplay/android-developer/answer/9859455).
2. **P2 · Tiếng Việt và Anh.** Theo ngôn ngữ máy, giữ tiếng Việt cho bản gốc và dùng tiếng Anh cho ngôn ngữ khác khi đã đủ bản dịch. Tách chuỗi hiển thị khỏi mã, ưu tiên điều hướng, Học, tuner, thư viện, Studio, cài đặt, quyền micro, trợ năng và thanh toán. Dịch riêng nội dung giáo trình, lời gia sư, TTS và lỗi. ID bài, hợp âm, thời điểm, nhãn kỹ thuật, mã ngôn ngữ nội bộ và dữ liệu tiến độ phải ổn định. So sánh từng khóa và biến định dạng. Không ghi hỗ trợ đầy đủ một ngôn ngữ khi còn màn hình chưa dịch. Claude Bridge đã tham vấn về ID và tài nguyên theo locale. Âm thanh và suy luận vẫn chạy trên máy.
3. **P3 · Giao diện và ảnh.** Giữ logo đồng bộ Piano. Chụp ít nhất bốn màn thật trên một điện thoại Android, ưu tiên 1920×1080 ngang, kiểm tra cạnh an toàn, cắt chữ và nội dung. Tôn trọng giao diện Daylight, dùng SakuraIconKit. Thử màn nhỏ, bố cục dọc và ngang. Chỉ mở hướng dọc trên màn đã kiểm tra. Xuất mô tả VI và EN, icon 512, banner 1024×500, ghi rõ ngôn ngữ từng bộ ảnh. [Quy cách Google Play](https://support.google.com/googleplay/android-developer/answer/9866151?hl=en).
4. **P4 · Kiểm chứng.** Chạy unit tests, lint, kiểm tra bản release, cài APK cùng nguồn và xác minh chữ ký AAB, mã phiên bản, SDK, Billing trong gói. Một máy ảo tại một thời điểm và tắt sau khi chụp. Kiểm tra từ chối mic, rời màn, đổi ngôn ngữ không mất tiến độ và khôi phục mua hàng trên track test. Ghi rõ các ca cần máy thật. Tài khoản cá nhân mới thuộc diện áp dụng cần [thử nghiệm kín với ≥12 người liên tục ≥14 ngày](https://support.google.com/googleplay/android-developer/answer/14151465) trước khi xin quyền Production.

| Đầu việc | Android dưới android/ | iOS dưới Sakura Guitar/ |
|---|---|---|
| Đóng gói | build.gradle.kts, app/build.gradle.kts, app/src/main/AndroidManifest.xml, core/progression/BillingManager.kt, feature/paywall/SubscriptionPaywallDialog.kt | Không đổi ký hay StoreKit trong đợt Play |
| Ngôn ngữ | app/src/main/res/values*/strings.xml, res/xml/locales_config.xml, MainActivity.kt, feature/*, ui/*, core/model/Curriculum.kt, assets/guitar-curriculum*.json và các bộ phản hồi | Localizable.xcstrings, InfoPlist.xcstrings, Views/*, Core/Curriculum.swift, Resources/guitar-curriculum*.json và lời gia sư |
| Bàn giao | StoreAssets/Google-PlayStore, Build/ (bỏ qua Git), Docs/PLAY_RELEASE_PLAN.md | Kiểm tra hồi quy iOS sau Android, giữ StoreAssets/Apple-AppStore |

**[ Proceed / Duyệt P1–P4 ]** · Trả lời trong chat để duyệt phần phát hành và đa ngôn ngữ. Công việc Phase 26 tiếp tục độc lập.
