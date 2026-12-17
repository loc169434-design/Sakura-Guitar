---
description: Mandatory Plan-First workflow, Developer Claude API Bridge rules, Clean US UI standards, and Mac Zero-Lag hardware guardrails for Sakura Guitar (iOS + Android).
---

# Sakura Guitar — Mandatory Workspace Rules (`AGENTS.md`)

## 1. Bắt Buộc Lên Plan Trước Khi Code ("Không Làm Ngang")
- **TUYỆT ĐỐI KHÔNG code ngang (ad-hoc coding)** khi người dùng yêu cầu tính năng mới, nâng cấp giao diện, chỉnh sửa DSP/AI hoặc tái cấu trúc.
- Quy trình bắt buộc cho mọi hạng mục phát triển:
  1. **Khảo sát & Tham vấn Kiến trúc**: Đọc kỹ các file liên quan trong codebase để phân tích kiến trúc & edge cases (lưu ý: API key `claude-bridge` hiện đã hết token nên **tự dùng trực tiếp năng lực của Agent**, không gọi `claude-bridge` trừ khi người dùng nạp thêm token và yêu cầu đích danh).
  2. **Xuất bản Artifact Kế Hoạch (`RequestFeedback: true`, `UserFacing: true`)**: Viết file kế hoạch `.md` rõ ràng (mục tiêu, kiến trúc DSP/UI, danh sách file iOS + Android sẽ sửa, tiêu chí kiểm thử) kèm nút **Proceed / Duyệt**.
  3. **DỪNG LẠI CHỜ DUYỆT**: Chỉ bắt đầu sửa code ứng dụng sau khi người dùng đã duyệt bản Plan.
- *Ngoại lệ duy nhất được chạy ngay*: Các lệnh thao tác trực tiếp người dùng gọi đích danh như `push`, `git pull`, xuất file `ipa`/`apk`, hoặc nạp API key vào macOS Keychain.

## 2. Cầu Nối Claude API Toàn Cục Chỉ Dành Cho Dev & Code Review (`claude-bridge`)
- Global plugin `~/.gemini/config/plugins/claude-bridge/` (MCP `claude-bridge` + CLI `/usr/bin/python3 ~/.gemini/config/plugins/claude-bridge/bin/claude_bridge_mcp.py`) là công cụ **nội bộ trên máy Mac của Developer** dùng chung cho mọi project để lên kiến trúc, hỗ trợ viết tính năng và **review code** trước khi đóng gói.
- **CẤM TUYỆT ĐỐI**:
  - Không bao giờ nhúng `ANTHROPIC_API_KEY` vào mã nguồn, tài nguyên (`Assets`, `res`, `Info.plist`, `BuildConfig`) hay gói cài đặt iOS/Android cho người dùng cuối.
  - Không bao giờ in full key ra terminal/chat hoặc commit `.env*` lên Git (chỉ đọc/ghi qua **macOS Keychain** service `antigravity.claude-bridge.api-key`).
  - Toàn bộ AI bắt tiếng đàn trong ứng dụng thương mại là **100% Offline Local DSP + On-Device Models**.

## 3. Chuẩn Giao Diện & Đồng Bộ Đa Nền Tảng (iOS + Android)
- Mọi tính năng (Tuner, Capo/Transpose, Metronome, Tiết tấu tay phải Rải/Quạt + Chặt `X`, Thế bấm dễ & Thử thách chuyển hợp âm 60s, Fingerstyle TAB 6 dây `/ H P Slap`, Per-String Voice Stealing 6 kênh, AI Local Chromagram + Tịt dây/Rè phím, Đàn Guitar Ảo, Tay 3D) phải đồng bộ 1:1 giữa **iOS (SwiftUI)** và **Android (Kotlin + Jetpack Compose MVI + OpenGL ES 3.0)**.
- Phong cách **Clean US Minimalist Daylight**: nền `#F6F7F9`, thẻ `#FFFFFF` viền mảnh `1px #E5E7EB`, **"1 bức ảnh hơn vạn lời nói"** (ưu tiên hình vẽ vector / sơ đồ trực quan, cắt bỏ chữ dài dòng kiểu AI slop), dùng 100% icon vector từ `DesignSystem/SakuraIconKit/` (**0 emoji hệ điều hành** trên UI).

## 4. Quy Tắc Bảo Vệ Máy Mac & Git
- Build tuần tự (`-jobs 4` cho Xcode, `--max-workers=4 --no-daemon` cho Gradle), không chạy song song Xcode và Gradle.
- Tối đa **1 máy ảo** bật tại một thời điểm để chụp QA, chụp xong phải tắt ngay (`xcrun simctl shutdown all` / `adb emu kill`) để luôn giữ `0` máy ảo chạy ngầm.
- Không tự ý `git push` khi người dùng chưa yêu cầu.
