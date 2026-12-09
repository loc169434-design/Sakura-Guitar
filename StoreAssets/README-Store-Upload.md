# Sakura Guitar — Bộ tài nguyên tải lên App Store & Google Play

Biểu tượng đồng bộ hệ sinh thái với **Piano for Free** (đàn guitar xanh lam có cánh phát sáng trên nền xanh hải quân đậm).

## 1. Apple App Store (`StoreAssets/Apple-AppStore/`)
- **`AppIcon-1024x1024-iOS.png`**: `1024×1024 px`, PNG 24-bit RGB, **không có kênh alpha** (`hasAlpha: no`, đúng chuẩn App Store Connect).
- Biểu tượng ứng dụng trong project Xcode (`Sakura Guitar/Assets.xcassets/AppIcon.appiconset/Guitar.png` và `GuitarDark.png`) cũng đã được cập nhật đồng bộ.
- Khi đẩy bản build lên App Store Connect qua Xcode Organizer hoặc Transporter, icon 1024×1024 trong bundle được nhận tự động. Nếu cần tải thủ công trong phần App Store icon preview, dùng `AppIcon-1024x1024-iOS.png`.

## 2. Google Play Console (`StoreAssets/Google-PlayStore/`)
- **App icon (`PlayStore-Icon-512x512.png`)**: `512×512 px`, PNG 32/24-bit (`< 1 MB`), tải vào mục *Store listing → App icon*.
- **Feature graphic (`PlayStore-FeatureGraphic-1024x500.png`)**: `1024×500 px`, PNG, tải vào mục *Store listing → Feature graphic*.

## 3. Master (`StoreAssets/Master/`)
- **`SakuraGuitar-Icon-1024x1024.png`**: Ảnh gốc độ phân giải chuẩn `1024×1024 px` sau khi căn tỉ lệ khung 82% khớp với **Piano for Free**.
