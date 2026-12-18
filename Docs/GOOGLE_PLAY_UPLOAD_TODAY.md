# Hướng Dẫn Tải `Sakura Guitar` Lên Google Play Console Hôm Nay (18/12/2026)

Tài liệu này tổng hợp đầy đủ từng bước cấu hình gói thuê bao **Google Play Billing v8**, nội dung cửa hàng song ngữ **Tiếng Việt (`vi`) + Tiếng Anh (`en-US`)** đúng chuẩn ký tự Google Play, câu trả lời biểu mẫu **An toàn dữ liệu (Data Safety) & Nội dung ứng dụng (App Content)**, và quy trình tải gói **`Build/SakuraGuitar-Android-PlayStore.aab`** lên Play Console.

---

## 1. Bản Android đã kiểm tra

Gói `Build/Sakura-Guitar-Google-Play-1.0-1.zip` gồm AAB đã ký, hai bộ listing (`vi` + `en-US`), biểu tượng `512×512`, ảnh bìa `1024×500`, **40 ảnh chụp cửa hàng** (`8` Phone + `6` Tablet 7-inch + `6` Tablet 10-inch cho mỗi ngôn ngữ), **2 video quảng cáo 1080p60 Stereo có lồng tiếng** kèm phụ đề `.srt` + ảnh bìa YouTube `1280×720`, và bản chính sách quyền riêng tư đã công khai. Giải nén trước khi dùng. Play Console nhận tệp AAB bên trong. Đường dẫn dưới đây theo dự án, còn trong ZIP, AAB nằm ở thư mục gốc và tài sản nằm dưới `Google-PlayStore/`.


| Hạng mục | Giá trị hiện tại |
|---|---|
| **AAB trên máy** | `Build/SakuraGuitar-Android-PlayStore.aab` · `1.0` (`versionCode 1`), đã ký và xác minh |
| **APK trên máy** | `Build/SakuraGuitar-Android.apk` · `1.0` (`versionCode 1`), đã xác minh v2/v3 & căn chỉnh 16 KB |
| **`applicationId`** | `com.loctandev.sakuraguitar` |
| **Phiên bản trong `android/app/build.gradle.kts`** | `versionCode 1` / `versionName 1.0` |
| **`minSdk` / `compileSdk` / `targetSdk`** | `26` / `36` / `36` |
| **Thư viện thanh toán** | `com.android.billingclient:billing-ktx:8.0.0` |
| **Quyền trong mã nguồn** | `RECORD_AUDIO`, `MODIFY_AUDIO_SETTINGS`, `com.android.vending.BILLING`, `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED` |
| **Quyền bổ sung sau khi đóng gói** | APK có INTERNET và ACCESS_NETWORK_STATE, không khai báo AD_ID. Xử lý nốt nhạc không phụ thuộc máy chủ. |
| **Micro** | `android.hardware.microphone` khai báo `required="false"`; micro được xin quyền khi dùng tính năng liên quan |
| **Thông báo** | Android 13 trở lên cần runtime permission `POST_NOTIFICATIONS`; lịch nhắc được lưu cục bộ và khôi phục sau reboot / đổi múi giờ |

**Dùng bản `1.0` (`versionCode 1`) cho bản phát hành đầu tiên trên Internal testing.** Toàn bộ kiểm thử JUnit Android (gồm `PlayFeedbackTest` chấm nhịp 4 mức, Độ mượt & 3 màu đường đàn 3D) và `lintVitalRelease` đều đạt. Đã kiểm tra chữ ký APK v2/v3, `jarsigner` AAB và căn chỉnh trang APK `16 KB`. Việc cài qua Play và giao dịch thật vẫn cần kiểm tra qua Play Console.

**Chính sách quyền riêng tư đã được công khai trực tiếp** tại `https://loc169434-design.github.io/piano-for-free-privacy/` (mục 5). Tài khoản Play phải có quyền phát hành và `versionCode 1` dành cho lần tải lên đầu tiên của ứng dụng.

---

## 2. Bước 1 — Tải Bản AAB Nháp Đầu Tiên Lên `Internal testing` (Để Mở Mục Subscriptions)

> **Lưu ý quan trọng của Play Console**: Nếu ứng dụng mới tạo trên Play Console chưa từng có bản AAB nào khai báo quyền `com.android.vending.BILLING`, mục **Monetize with Play > Products > Subscriptions** sẽ khóa cho đến khi bạn tải file AAB đầu tiên lên bản nháp **Internal testing**.

1. Đăng nhập [Google Play Console](https://play.google.com/console) -> bấm **Create app (Tạo ứng dụng)**:
   - **App name**: `Sakura Guitar: Học Guitar`
   - **Default language**: `Tiếng Việt (vi)` (hoặc `English (United States) – en-US` nếu muốn mặc định quốc tế, sau đó thêm ngôn ngữ còn lại ở Store Listing)
   - **App or game**: `App (Ứng dụng)`
   - **Free or paid**: `Free (Miễn phí)` *(có gói mua trong ứng dụng)*
2. Vào **Test and release > Testing > Internal testing (Thử nghiệm nội bộ)** -> **Create new release**:
   - Mục **Play App Signing**: Chọn **Continue** để Google quản lý khóa phát hành (hoặc dùng khóa hiện tại nếu app đã tạo trước đó).
   - Tải tệp `Build/SakuraGuitar-Android-PlayStore.aab` (`versionCode 1` / `versionName 1.0`) lên để mở khóa mục tạo gói thuê bao.
   - Bấm **Save as draft (Lưu bản nháp)** nếu chỉ cần khởi tạo sản phẩm thuê bao.

---

## 3. Bước 2 — Tạo 2 Gói Thuê Bao `Sakura Guitar Pro` (Khớp Tuyệt Đối Mã Code)

Vào **Monetize with Play > Products > Subscriptions (Gói thuê bao)**. Tạo đúng **2 Subscription** với mã `Product ID` và `Base Plan ID` khớp chính xác từng ký tự dưới đây:

### 3.1. Gói Tháng (`29.000₫ / tháng`)
1. Bấm **Create subscription**:
   - **Product ID**: `sakura_guitar_pro_monthly`
   - **Name**: `Sakura Guitar Pro (Gói Tháng)`
2. Thiết lập **Tax, compliance, and programs**:
   - Phân loại: Digital content / Education / Music learning app (không phải streaming nhạc bản quyền thương mại).
3. Bấm **Add base plan (Thêm gói cơ bản)**:
   - **Base plan ID**: `monthly`
   - **Type**: `Auto-renewing (Tự động gia hạn)`
   - **Billing period**: `Monthly (Hằng tháng)`
   - **Grace period**: `3 days` (khuyến nghị) · **Account hold**: `30 days` · **Resubscribe**: `Allow`
   - **Price**: Bấm **Set price** -> chọn **Vietnam (`VN`)** nhập **`29000` VND** (`29.000₫`), sau đó chọn tất cả quốc gia còn lại bấm **Update prices** để Google tự quy đổi tỷ giá toàn cầu (khoảng `$1.49 – $1.99 USD/mo`).
   - Bấm **Save** -> **Activate (Kích hoạt)** gói cơ bản `monthly`! *(Bắt buộc bấm **Activate**, nếu để Draft thì ứng dụng sẽ không truy vấn được giá trực tiếp).*

### 3.2. Gói Năm (`290.000₫ / năm` + Tùy Chọn Dùng Thử Miễn Phí 7 Ngày)
1. Quay lại **Subscriptions** -> bấm **Create subscription**:
   - **Product ID**: `sakura_guitar_pro_yearly`
   - **Name**: `Sakura Guitar Pro (Gói Năm - Tiết kiệm 17%)`
2. Bấm **Add base plan (Thêm gói cơ bản)**:
   - **Base plan ID**: `yearly`
   - **Type**: `Auto-renewing (Tự động gia hạn)`
   - **Billing period**: `Yearly (Hằng năm)`
   - **Grace period**: `7 days` · **Account hold**: `30 days` · **Resubscribe**: `Allow`
   - **Price**: Chọn **Vietnam (`VN`)** nhập **`290000` VND** (`290.000₫`, tiết kiệm 17% tương đương tặng 2 tháng so với `29.000₫ × 12`), sau đó quy đổi cho các quốc gia còn lại (khoảng `$14.99 – $17.99 USD/yr`).
   - Bấm **Save** -> **Activate (Kích hoạt)** gói cơ bản `yearly`!
3. *(Tùy chọn khuyến khích tăng tỷ lệ chuyển đổi)* — **Thêm Ưu đãi Dùng thử miễn phí 7 ngày (7-Day Free Trial)**:
   - Trong `sakura_guitar_pro_yearly`, bấm **Add offer (Thêm ưu đãi)** -> chọn Base plan `yearly`:
   - **Offer ID**: `free-trial-7d`
   - **Eligibility criteria**: `New customer acquisition` (Người dùng chưa từng đăng ký)
   - **Phases**: Bấm **Add phase** -> **Type**: `Free trial` -> **Duration**: `7 days`.
   - Bấm **Save** -> **Activate (Kích hoạt)**!
   - *Lưu ý kỹ thuật*: `BillingManager.kt` đã tự động nhận diện pha `0₫` (`hasFreeTrial = true`, `freeTrialPeriodIso = "P7D"`) và hiển thị minh bạch huy hiệu **`Dùng thử miễn phí 7 ngày`** kèm đầy đủ điều khoản *"Miễn phí 7 ngày, sau đó tự động gia hạn 290.000₫/năm · Huỷ bất cứ lúc nào"* đúng chính sách Subscriptions của Google Play.

---

## 4. Bước 3 — Nội Dung Cửa Hàng Sẵn Sàng Dán (Tiếng Việt `vi` & Tiếng Anh `en-US`)

Vào **Grow users > Store presence > Main store listing**.

### 4.1. Bản Tiếng Việt (`vi`)

Nội dung nằm trong `StoreAssets/Google-PlayStore/Listing/vi/`. Dùng nguyên văn các tệp `title.txt`, `short.txt`, `full.txt` và `release-notes.txt`.

### 4.2. Bản Tiếng Anh (`en-US`)

Nội dung nằm trong `StoreAssets/Google-PlayStore/Listing/en-US/`. Dùng nguyên văn các tệp `title.txt`, `short.txt`, `full.txt` và `release-notes.txt`.

Listing nêu 65 bài học guitar và 32 bài hát theo dữ liệu curriculum hiện tại. Tuner, phản hồi âm thanh và nhắc tập xử lý cục bộ. Mua và quản lý thuê bao cần Google Play.

### 4.3. Tài Nguyên Hình Ảnh Cửa Hàng (`StoreAssets/Google-PlayStore/`)

| Mục trên Play Console | Đường dẫn tệp sẵn sàng tải lên | Kích thước |
|---|---|---|
| **App icon** | `StoreAssets/Google-PlayStore/PlayStore-Icon-512x512.png` | `512 × 512` PNG |
| **Feature graphic** | `StoreAssets/Google-PlayStore/PlayStore-FeatureGraphic-1024x500.png` | `1024 × 500` PNG |
| **Điện thoại (`Phone`)** | `Screenshots/{vi,en-US}/phone/` | **8 ảnh** (`01..04` dọc `1080 × 1920` + `05..08` ngang `1920 × 1080`, mỗi ảnh đúng 1 màn hình) |
| **Tablet 7 inch (`7-inch tablet`)** | `Screenshots/{vi,en-US}/tablet-7/` | **6 ảnh** `1920 × 1200` mỗi ngôn ngữ |
| **Tablet 10 inch (`10-inch tablet`)** | `Screenshots/{vi,en-US}/tablet-10/` | **6 ảnh** `2560 × 1600` mỗi ngôn ngữ |
| **Video quảng cáo có lồng tiếng** | `Video/Sakura-Guitar-{vi,en}.mp4` + `.srt` + `thumbnail-{vi,en}-1280x720.png` | **42 giây**, `1920 × 1080` @ **60 fps**, Stereo `48 kHz` |

Chọn đúng thư mục con theo từng ô thiết bị (`Phone`, `7-inch tablet`, `10-inch tablet`) và ngôn ngữ (`vi`, `en-US`) trên Play Console (bộ ảnh gốc full-screen không khung cũng được lưu dự phòng tại `StoreAssets/Master/RawCaptures/android/`). Video quảng cáo quay trực tiếp 60fps trên Android kết hợp nhạc guitar Stereo 3 chương và giọng lồng tiếng tự nhiên (tự động hạ nhạc nền khi có lời thoại). Đăng video lên YouTube ở chế độ **Public (Công khai)** hoặc **Unlisted (Không công khai)**, đính kèm phụ đề `.srt` và ảnh bìa `thumbnail-{vi,en}-1280x720.png` theo `Video/youtube-metadata.md`, tắt kiếm tiền/quảng cáo trên video, rồi dán URL xem YouTube vào ô **Video** của từng listing tương ứng. Không dùng video Android làm App Preview của Apple.

- **App category**: `App` -> Category: **`Education` (Giáo dục)** hoặc **`Music & Audio` (Nhạc và âm thanh)** · Tags: `Music`, `Learn music`, `Audio`.

---

## 5. Bước 4 — Biểu Mẫu `App Content` & `Data Safety`

Vào **Monitor and improve > Policy and programs > App content** và hoàn tất từng mục sau:

1. **Privacy policy (Chính sách quyền riêng tư)**:
   - Dán URL khớp với hằng số `BillingManager.PRIVACY_POLICY_URL` trong ứng dụng:
     `https://loc169434-design.github.io/piano-for-free-privacy/`
   - **Đã công khai ngày 18/12/2026 (`HTTP 200`)**: Trang công khai tại URL trên đã bao gồm đầy đủ chính sách song ngữ Việt + Anh của **Sakura Guitar** (`#guitar-vi`, `#guitar-en`) cùng với **Sakura Piano** (`#piano`), khớp với tệp `StoreAssets/Privacy/index.html`.

2. **Data safety (An toàn dữ liệu)**:
   - Trả lời theo đúng AAB sẽ phát hành và mọi SDK được gộp vào đó. Mã ứng dụng lưu tiến độ và lịch nhắc trên thiết bị, xử lý tiếng đàn và ảnh/PDF cục bộ, không tích hợp tài khoản, quảng cáo hay Analytics. Google Play Billing xử lý mua thuê bao. Rà soát SDK/Play Console Data safety trước khi chọn câu trả lời, không dùng câu trả lời cũ như xác nhận cho bản mới.
3. **Ads (Quảng cáo)**:
   - Chọn **No, my app does not contain ads**.
4. **App access (Quyền truy cập ứng dụng)**:
   - Chọn **All functionality is available without special access** (không có màn hình đăng nhập hay tài khoản khóa).
5. **Content ratings (Phân loại nội dung IARC)**:
   - Hoàn thành bảng hỏi theo âm nhạc, giáo dục, khả năng mua thuê bao và toàn bộ nội dung thực tế trong app. Không chốt trước mức tuổi hoặc câu trả lời khi chưa hoàn thành bảng hỏi.
6. **Target audience and content (Đối tượng mục tiêu)**:
   - Chọn nhóm tuổi thực tế mà ứng dụng hướng đến. Trả lời trung thực câu hỏi về mức độ thu hút trẻ em, không chọn độ tuổi chỉ để né quy trình đánh giá.
7. **Advertising ID (`AD_ID`)**:
   - Kiểm tra merged manifest của AAB trước khi trả lời về Advertising ID. Manifest ứng dụng hiện không khai báo trực tiếp quyền Advertising ID.
8. **Government apps / Financial features / Health apps / News apps**:
   - Chọn **No / None** cho tất cả các tuyên bố chuyên ngành này.

---

## 6. Bước 5 — Thử Nghiệm Và Phát Hành

1. **License testing**: Thêm tài khoản thử nghiệm tại **Settings > License testing** trong Play Console.

2. **Internal testing cho phiên bản 1.0 / versionCode 1**:
   - Dùng `Build/SakuraGuitar-Android-PlayStore.aab` đã ký phiên bản `1.0` (`versionCode 1`). Không tải APK thay AAB.
   - Tải AAB mới lên **Testing > Internal testing** và dán ghi chú từ listing vi/release-notes.txt và en-US/release-notes.txt.
   - Phát hành cho nhóm kiểm thử và cài bằng link opt-in của Play.

3. **Kiểm tra trên thiết bị**:
   - Thử đăng ký, khôi phục và quản lý thuê bao qua Google Play.
   - Kiểm tra tuner, phản hồi âm thanh, quét TAB, lưu tiến độ và nhắc tập.
   - Xác minh xin quyền micro và thông báo ở phiên bản mới.

4. **Production**:
   - Nếu tài khoản cá nhân thuộc diện kiểm thử bắt buộc của Play, hoàn tất yêu cầu Closed testing được hiển thị trong Play Console trước khi xin Production.
   - Nếu đã đủ điều kiện, chuyển bản Internal testing đã kiểm tra sang Production.


## 7. Tuần đầu sau khi phát hành

Theo dõi riêng listing vi và en-US trong Play Console. Ghi số lượt truy cập, số lượt cài đặt đầu tiên và tỷ lệ chuyển đổi theo nguồn tìm kiếm hoặc khám phá. Dùng Android vitals để theo dõi lỗi và treo ứng dụng. Khi đủ lượt truy cập, thử hoán đổi ảnh đầu giữa tuner và thế tay 3D, giữ nguyên mô tả để đo tác động của ảnh. Không có cam kết về lượng tải. Chưa thêm SDK phân tích hành vi.
