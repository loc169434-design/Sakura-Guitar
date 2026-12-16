import SwiftUI
import UIKit

struct SubscriptionPaywallSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    let heartsState: HeartsState
    let onActivatePro: (String) -> Void
    var onDeactivateProForTesting: (() -> Void)? = nil
    var onRefillHeartsForTesting: (() -> Void)? = nil

    @State private var selectedPlan: String = "year"
    @State private var unlockedBanner = false
    @State private var storeKit = StoreKitManager.shared

    private struct PlanOption: Identifiable {
        let id: String
        let title: String
        let price: String
        let subtitle: String
        let badge: String?
    }

    private let plans: [PlanOption] = [
        PlanOption(id: "month", title: "Gói Tháng", price: "79.000đ", subtitle: "Gia hạn hàng tháng", badge: nil),
        PlanOption(id: "year", title: "Gói Năm", price: "499.000đ", subtitle: "Chỉ ~41.500đ / tháng", badge: "Tiết kiệm 47%"),
        PlanOption(id: "lifetime", title: "Trọn đời", price: "999.000đ", subtitle: "Thanh toán 1 lần · Dùng mãi mãi", badge: "Ưu đãi")
    ]

    var body: some View {
        let compact = verticalSizeClass == .compact

        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date.timeIntervalSince1970
            var refreshed = heartsState
            let _ = refreshed.refreshRegeneration(now: now)
            let countdown = refreshed.nextHeartCountdownText(now: now)
            let outOfHearts = !refreshed.isSubscriber && refreshed.hearts <= 0

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: compact ? 10 : 16) {
                    headerRow(refreshed: refreshed, outOfHearts: outOfHearts, countdown: countdown, compact: compact)

                    HStack(alignment: .top, spacing: compact ? 14 : 20) {
                        benefitsColumn(compact: compact)
                            .frame(maxWidth: .infinity)

                        plansColumn(refreshed: refreshed, compact: compact)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(compact ? 14 : 24)
                .frame(maxWidth: 1020, alignment: .top)
                .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(GuitarTheme.background.ignoresSafeArea())
            .foregroundStyle(GuitarTheme.ink)
        }
        .preferredColorScheme(.light)
        .task {
            await storeKit.loadProducts()
            if !heartsState.isSubscriber, let existing = await storeKit.currentActivePlanKey() {
                onActivatePro(existing)
                unlockedBanner = true
            }
        }
    }

    // MARK: - Header

    private func headerRow(
        refreshed: HeartsState,
        outOfHearts: Bool,
        countdown: String?,
        compact: Bool
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: refreshed.isSubscriber ? "crown.fill" : (outOfHearts ? "heart.slash.fill" : "heart.fill"))
                .font(.system(size: compact ? 18 : 22, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: compact ? 40 : 48, height: compact ? 40 : 48)
                .background(
                    refreshed.isSubscriber ? GuitarTheme.gold : GuitarTheme.pink,
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )

            VStack(alignment: .leading, spacing: 2) {
                if refreshed.isSubscriber {
                    Text("Sakura Guitar Pro đã kích hoạt (❤️∞)")
                        .font(.system(compact ? .headline : .title2, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.mint)
                    Text("Bạn đang học không giới hạn mạng và mở khoá toàn bộ 4 cấp độ.")
                        .font(.system(compact ? .caption : .subheadline, design: .rounded, weight: .medium))
                        .foregroundStyle(GuitarTheme.muted)
                } else if outOfHearts {
                    HStack(spacing: 8) {
                        Text("Hết mạng rồi! (0/5 ❤️)")
                            .font(.system(compact ? .headline : .title2, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.pink)
                        if let countdown {
                            Text("Hồi +1 ❤️ sau \(countdown)")
                                .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                                .foregroundStyle(GuitarTheme.gold)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 3)
                                .background(GuitarTheme.starGold.opacity(0.24), in: Capsule())
                        }
                    }
                    Text("Nâng cấp Sakura Pro để học liên tục không giới hạn!")
                        .font(.system(compact ? .caption : .subheadline, design: .rounded, weight: .medium))
                        .foregroundStyle(GuitarTheme.muted)
                } else {
                    HStack(spacing: 8) {
                        Text("Sakura Guitar Pro")
                            .font(.system(compact ? .headline : .title2, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)
                        Text("Hiện có \(refreshed.hearts)/5 ❤️")
                            .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.pink)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3)
                            .background(GuitarTheme.pink.opacity(0.12), in: Capsule())
                    }
                    Text(countdown.map { "Hồi +1 ❤️ sau \($0) · Hoặc mở khoá mạng vô hạn" } ?? "Mở khoá mạng vô hạn & bàn tay 3D toàn diện")
                        .font(.system(compact ? .caption : .subheadline, design: .rounded, weight: .medium))
                        .foregroundStyle(GuitarTheme.muted)
                }
            }

            Spacer(minLength: 8)

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
            }
            .buttonStyle(CircleIconButtonStyle(fill: GuitarTheme.surface, foreground: GuitarTheme.ink, size: 44))
            .accessibilityLabel("Đóng")
        }
    }

    // MARK: - Left Column: 4 Benefits

    private func benefitsColumn(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 12) {
            Text("QUYỀN LỢI SAKURA PRO")
                .font(.system(.caption2, design: .rounded, weight: .bold))
                .foregroundStyle(GuitarTheme.mint)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(GuitarTheme.mintSoft, in: Capsule())

            benefitRow(
                icon: "heart.fill",
                tint: GuitarTheme.pink,
                title: "Mạng vô hạn (❤️∞)",
                subtitle: "Sai không lo mất tim hay bị ngắt mạch học",
                compact: compact
            )
            benefitRow(
                icon: "hand.raised.fill",
                tint: GuitarTheme.teal,
                title: "Mô phỏng Bàn tay 3D 360°",
                subtitle: "Xoay mọi góc & xem đặt từng ngón 1–2–3–4",
                compact: compact
            )
            benefitRow(
                icon: "star.fill",
                tint: GuitarTheme.gold,
                title: "Trọn bộ 4 Cấp độ & Ôn mỗi ngày",
                subtitle: "Lộ trình Nhập môn tới Lead & 27 bài Dân ca, Nhạc Tết, Cổ điển",
                compact: compact
            )
            benefitRow(
                icon: "checkmark.shield.fill",
                tint: GuitarTheme.mint,
                title: "100% Không quảng cáo",
                subtitle: "Trải nghiệm học đàn tập trung, mượt mà",
                compact: compact
            )

            #if DEBUG
            if onDeactivateProForTesting != nil || onRefillHeartsForTesting != nil {
                HStack(spacing: 8) {
                    if let onRefillHeartsForTesting, !heartsState.isSubscriber {
                        Button("Debug: +5 ❤️") {
                            onRefillHeartsForTesting()
                            dismiss()
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(GuitarTheme.teal)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(GuitarTheme.raised, in: Capsule())
                    }
                    if let onDeactivateProForTesting, heartsState.isSubscriber {
                        Button("Debug: Về bản Free") {
                            onDeactivateProForTesting()
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(GuitarTheme.pink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(GuitarTheme.raised, in: Capsule())
                    }
                }
                .padding(.top, 2)
            }
            #endif
        }
        .guitarCard(padding: compact ? 12 : 16, radius: 20)
    }

    private func benefitRow(
        icon: String,
        tint: Color,
        title: String,
        subtitle: String,
        compact: Bool
    ) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: compact ? 14 : 16, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: compact ? 32 : 38, height: compact ? 32 : 38)
                .background(tint, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(compact ? .caption : .subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
                Text(subtitle)
                    .font(.system(compact ? .caption2 : .caption, design: .rounded, weight: .medium))
                    .foregroundStyle(GuitarTheme.muted)
                    .lineLimit(2)
            }
        }
    }

    // MARK: - Right Column: 3 Tactile Plans + CTA

    private func plansColumn(refreshed: HeartsState, compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 11) {
            ForEach(plans) { plan in
                let isSelected = selectedPlan == plan.id
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    selectedPlan = plan.id
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: compact ? 18 : 21, weight: .bold))
                            .foregroundStyle(isSelected ? GuitarTheme.primary : GuitarTheme.lip)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(plan.title)
                                    .font(.system(compact ? .subheadline : .headline, design: .rounded, weight: .bold))
                                    .foregroundStyle(GuitarTheme.ink)
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                                if let badge = plan.badge {
                                    Text(badge)
                                        .font(.system(size: 10, weight: .bold, design: .rounded))
                                        .foregroundStyle(plan.id == "year" ? .white : GuitarTheme.gold)
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(
                                            plan.id == "year" ? GuitarTheme.tangerine : GuitarTheme.starGold.opacity(0.24),
                                            in: Capsule()
                                        )
                                }
                            }
                            Text(plan.subtitle)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(GuitarTheme.muted)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 4)

                        Text(storeKit.displayPrice(forPlanKey: plan.id, fallback: plan.price))
                            .font(.system(compact ? .subheadline : .headline, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.ink)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .guitarCard(
                        padding: compact ? 10 : 13,
                        radius: 16,
                        fill: isSelected ? GuitarTheme.mintSoft.opacity(0.45) : GuitarTheme.surface,
                        border: isSelected ? GuitarTheme.primary : GuitarTheme.border,
                        lip: isSelected ? GuitarTheme.primaryDeep : GuitarTheme.lip,
                        lipHeight: 3
                    )
                }
                .buttonStyle(TactileCardButtonStyle(radius: 16, lipDepth: 3))
            }

            if unlockedBanner || refreshed.isSubscriber {
                Button {
                    dismiss()
                } label: {
                    Text("Tiếp tục học ngay ▶")
                }
                .buttonStyle(GuitarButtonStyle(primary: true, minHeight: compact ? 44 : 54, radius: 15))
            } else {
                Button {
                    Task {
                        let outcome = await storeKit.purchase(planKey: selectedPlan)
                        switch outcome {
                        case .purchased(let planKey):
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                            onActivatePro(planKey)
                            unlockedBanner = true
                            try? await Task.sleep(for: .milliseconds(450))
                            dismiss()
                        case .fallbackLocal(let planKey):
                            #if DEBUG
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                            onActivatePro(planKey)
                            unlockedBanner = true
                            try? await Task.sleep(for: .milliseconds(450))
                            dismiss()
                            #else
                            break
                            #endif
                        case .cancelled, .pending:
                            break
                        }
                    }
                } label: {
                    HStack(spacing: 8) {
                        if storeKit.isPurchasing {
                            ProgressView()
                                .tint(.white)
                        }
                        Text(storeKit.isPurchasing ? "Đang xử lý App Store..." : "Đăng ký Sakura Pro — Mở khoá ❤️∞")
                            .lineLimit(1)
                            .minimumScaleFactor(0.82)
                    }
                }
                .disabled(storeKit.isPurchasing || storeKit.isRestoring)
                .buttonStyle(GuitarButtonStyle(primary: true, minHeight: compact ? 44 : 54, radius: 15))
            }

            if let msg = storeKit.statusMessage {
                Text(msg)
                    .font(.system(.caption2, design: .rounded, weight: .semibold))
                    .foregroundStyle(storeKit.isStatusError ? GuitarTheme.warning : GuitarTheme.teal)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, alignment: .center)
            }

            HStack(spacing: 16) {
                Spacer()
                Button {
                    Task {
                        if let restoredPlan = await storeKit.restorePurchases() {
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                            onActivatePro(restoredPlan)
                            unlockedBanner = true
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        if storeKit.isRestoring {
                            ProgressView().controlSize(.mini)
                        }
                        Text("Khôi phục giao dịch đã mua")
                    }
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.teal)
                    .padding(.horizontal, 4)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .disabled(storeKit.isPurchasing || storeKit.isRestoring)

                Text("·")
                    .foregroundStyle(GuitarTheme.muted)

                Button {
                    dismiss()
                } label: {
                    Text("Để sau")
                        .font(.system(.caption, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.muted)
                        .padding(.horizontal, 6)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                Spacer()
            }
        }
    }
}
