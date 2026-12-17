import SwiftUI
import UIKit

struct SubscriptionPaywallSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.openURL) private var openURL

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
        let fallbackPrice: String
        let subtitle: String
        let badge: String?
    }

    private var planOptions: [PlanOption] {
        let savings = storeKit.computeYearlySavingsPercent()
        let yearlyTrial = storeKit.introTrialBadge(forPlanKey: "year")
        let monthlyTrial = storeKit.introTrialBadge(forPlanKey: "month")
        return [
            PlanOption(
                id: "year",
                title: "Gói Năm",
                fallbackPrice: SakuraProCatalog.referenceYearlyPriceText,
                subtitle: yearlyTrial.map { "\($0) · Chỉ ~24.100₫/tháng (Tặng 2 tháng)" }
                    ?? "Tiết kiệm nhất · Chỉ ~24.100₫/tháng (Tặng 2 tháng)",
                badge: "Tiết kiệm nhất · Giảm \(savings)%"
            ),
            PlanOption(
                id: "month",
                title: "Gói Tháng",
                fallbackPrice: SakuraProCatalog.referenceMonthlyPriceText,
                subtitle: monthlyTrial.map { "\($0) · Gia hạn hàng tháng" }
                    ?? "Gia hạn hàng tháng · Huỷ bất cứ lúc nào",
                badge: monthlyTrial
            )
        ]
    }

    var body: some View {
        let compact = verticalSizeClass == .compact

        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date.timeIntervalSince1970
            var refreshed = heartsState
            let _ = refreshed.refreshRegeneration(now: now)
            let countdown = refreshed.nextHeartCountdownText(now: now)
            let outOfHearts = !refreshed.isSubscriber && refreshed.hearts <= 0

            GeometryReader { proxy in
                let wideTwoColumn = proxy.size.width >= 680

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: compact ? 10 : 16) {
                        headerRow(refreshed: refreshed, outOfHearts: outOfHearts, countdown: countdown, compact: compact)

                        if wideTwoColumn {
                            HStack(alignment: .top, spacing: compact ? 14 : 20) {
                                comparisonAndBenefitsColumn(compact: compact)
                                    .frame(maxWidth: .infinity)

                                plansColumn(refreshed: refreshed, compact: compact)
                                    .frame(maxWidth: .infinity)
                            }
                        } else {
                            VStack(spacing: 14) {
                                plansColumn(refreshed: refreshed, compact: compact)
                                comparisonAndBenefitsColumn(compact: compact)
                            }
                        }
                    }
                    .padding(compact ? 14 : 22)
                    .frame(maxWidth: 1060, alignment: .top)
                    .frame(maxWidth: .infinity)
                }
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

    // MARK: - Header (100% Vector SakuraIcon, Zero Raw Emojis)

    private func headerRow(
        refreshed: HeartsState,
        outOfHearts: Bool,
        countdown: String?,
        compact: Bool
    ) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(refreshed.isSubscriber ? GuitarTheme.starGold : GuitarTheme.pink)
                    .frame(width: compact ? 40 : 48, height: compact ? 40 : 48)
                SakuraIcon(
                    refreshed.isSubscriber ? .crown : (outOfHearts ? .heart : .heartFilled),
                    size: compact ? 20 : 24,
                    color: .white
                )
            }

            VStack(alignment: .leading, spacing: 3) {
                if refreshed.isSubscriber {
                    HStack(spacing: 8) {
                        Text("Sakura Guitar Pro đã kích hoạt")
                            .font(.system(compact ? .headline : .title2, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.mint)

                        HStack(spacing: 4) {
                            SakuraIcon(.heartFilled, size: 11, color: GuitarTheme.primary)
                            Text("Vô hạn ∞")
                                .font(.system(.caption2, design: .rounded, weight: .bold))
                                .foregroundStyle(GuitarTheme.primary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(GuitarTheme.mintSoft, in: Capsule())
                    }
                    Text("Tim học bài không giới hạn, quét Ảnh/PDF TAB không giới hạn và mở toàn bộ 4 cấp độ.")
                        .font(.system(compact ? .caption : .subheadline, design: .rounded, weight: .medium))
                        .foregroundStyle(GuitarTheme.muted)
                } else if outOfHearts {
                    HStack(spacing: 8) {
                        Text("Hết tim học bài (0/\(HeartsState.maxFreeHearts))")
                            .font(.system(compact ? .headline : .title2, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.pink)
                        if let countdown {
                            HStack(spacing: 4) {
                                SakuraIcon(.heartFilled, size: 11, color: GuitarTheme.gold)
                                Text("+1 sau \(countdown)")
                                    .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                                    .foregroundStyle(GuitarTheme.gold)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3)
                            .background(GuitarTheme.amberSoft, in: Capsule())
                        }
                    }
                    Text("Hồi +1 tim mỗi 30 phút, tập Drill nhận +1 tim, hoặc mở khoá Sakura Pro không giới hạn.")
                        .font(.system(compact ? .caption : .subheadline, design: .rounded, weight: .medium))
                        .foregroundStyle(GuitarTheme.muted)
                } else {
                    HStack(spacing: 8) {
                        Text("Sakura Guitar Pro")
                            .font(.system(compact ? .headline : .title2, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)

                        HStack(spacing: 4) {
                            SakuraIcon(.heartFilled, size: 11, color: GuitarTheme.pink)
                            Text("\(refreshed.hearts)/\(HeartsState.maxFreeHearts) tim")
                                .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                                .foregroundStyle(GuitarTheme.pink)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(GuitarTheme.roseSoft, in: Capsule())
                    }
                    Text(
                        countdown.map { "Hồi +1 tim sau \($0) · Mở khoá tim vô hạn & quét TAB không giới hạn" }
                            ?? "Mở khoá tim vô hạn, quét Ảnh/PDF TAB không giới hạn & Bàn tay 3D toàn diện"
                    )
                    .font(.system(compact ? .caption : .subheadline, design: .rounded, weight: .medium))
                    .foregroundStyle(GuitarTheme.muted)
                }
            }

            Spacer(minLength: 8)

            Button {
                dismiss()
            } label: {
                SakuraIcon(.close, size: 16, color: GuitarTheme.ink)
            }
            .buttonStyle(CircleIconButtonStyle(fill: GuitarTheme.surface, foreground: GuitarTheme.ink, size: 44))
            .accessibilityLabel("Đóng")
        }
    }

    // MARK: - Left Column: Free vs Sakura Pro Comparison + Key Highlights

    private func comparisonAndBenefitsColumn(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 11) {
            HStack {
                Text("SO SÁNH MIỄN PHÍ & SAKURA PRO")
                    .font(.system(.caption2, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.mint)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(GuitarTheme.mintSoft, in: Capsule())

                Spacer(minLength: 4)
            }

            VStack(spacing: 0) {
                // Table header
                HStack(spacing: 8) {
                    Text("Tính năng")
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.inkSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Text("Miễn phí")
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.inkSecondary)
                        .frame(width: compact ? 92 : 108, alignment: .center)

                    HStack(spacing: 3) {
                        SakuraIcon(.crown, size: 11, color: GuitarTheme.starGold)
                        Text("Pro")
                            .font(.system(.caption2, design: .rounded, weight: .heavy))
                            .foregroundStyle(GuitarTheme.primary)
                    }
                    .frame(width: compact ? 88 : 102, alignment: .center)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(GuitarTheme.surfaceMuted)

                Divider().overlay(GuitarTheme.border)

                comparisonRow(
                    icon: .tuner,
                    tint: GuitarTheme.teal,
                    feature: "Tuner 6 dây & Điệu quạt",
                    freeText: "Đầy đủ",
                    freeHasCheck: true,
                    proText: "Đầy đủ",
                    proHasCheck: true,
                    compact: compact
                )

                Divider().overlay(GuitarTheme.border)

                comparisonRow(
                    icon: .heartFilled,
                    tint: GuitarTheme.pink,
                    feature: "Tim học bài",
                    freeText: "5 tim (30p/tim, tập Drill +1)",
                    freeHasCheck: false,
                    proText: "Vô hạn ∞",
                    proHasCheck: true,
                    compact: compact
                )

                Divider().overlay(GuitarTheme.border)

                comparisonRow(
                    icon: .scanTab,
                    tint: GuitarTheme.primary,
                    feature: "Quét Ảnh/PDF TAB",
                    freeText: "3 lượt/ngày",
                    freeHasCheck: false,
                    proText: "Không giới hạn",
                    proHasCheck: true,
                    compact: compact
                )

                Divider().overlay(GuitarTheme.border)

                comparisonRow(
                    icon: .hand3d,
                    tint: GuitarTheme.starGold,
                    feature: "Tay 3D 360° & 4 Cấp độ",
                    freeText: "Cơ bản",
                    freeHasCheck: false,
                    proText: "Toàn diện",
                    proHasCheck: true,
                    compact: compact
                )
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(GuitarTheme.border, lineWidth: 1)
            )

            HStack(spacing: 8) {
                SakuraIcon(.sparkles, size: 14, color: GuitarTheme.primary)
                Text("100% Không quảng cáo · Nhận dạng hợp âm & gia sư AI hoạt động Offline ngay trên máy.")
                    .font(.system(.caption2, design: .rounded, weight: .medium))
                    .foregroundStyle(GuitarTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 2)

            #if DEBUG
            if onDeactivateProForTesting != nil || onRefillHeartsForTesting != nil {
                HStack(spacing: 8) {
                    if let onRefillHeartsForTesting, !heartsState.isSubscriber {
                        Button("Debug: +5 Tim") {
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

    private func comparisonRow(
        icon: SakuraIconName,
        tint: Color,
        feature: String,
        freeText: String,
        freeHasCheck: Bool,
        proText: String,
        proHasCheck: Bool,
        compact: Bool
    ) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 7) {
                SakuraIcon(icon, size: 13, color: tint)
                    .frame(width: 24, height: 24)
                    .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

                Text(feature)
                    .font(.system(compact ? .caption2 : .caption, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 3) {
                if freeHasCheck {
                    SakuraIcon(.check, size: 11, color: GuitarTheme.primary)
                }
                Text(freeText)
                    .font(.system(size: compact ? 10.5 : 11, weight: .medium, design: .rounded))
                    .foregroundStyle(GuitarTheme.inkSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .frame(width: compact ? 92 : 108, alignment: .center)

            HStack(spacing: 3) {
                if proHasCheck {
                    SakuraIcon(.check, size: 11, color: GuitarTheme.primary)
                }
                Text(proText)
                    .font(.system(size: compact ? 10.5 : 11, weight: .bold, design: .rounded))
                    .foregroundStyle(GuitarTheme.primary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .padding(.vertical, 3)
            .padding(.horizontal, 5)
            .frame(width: compact ? 88 : 102, alignment: .center)
            .background(GuitarTheme.mintSoft.opacity(0.65), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, compact ? 7 : 9)
        .background(GuitarTheme.surface)
    }

    // MARK: - Right Column: 2 Subscription Plans (Yearly 290k + Monthly 29k) + CTA + Compliance Links

    private func plansColumn(refreshed: HeartsState, compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 11) {
            HStack {
                Text("CHỌN GÓI SAKURA PRO")
                    .font(.system(.caption2, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.chipInactiveText)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(GuitarTheme.surfaceMuted, in: Capsule())

                Spacer(minLength: 4)

                if storeKit.productsByID.isEmpty {
                    Button {
                        Task { await storeKit.loadProducts() }
                    } label: {
                        HStack(spacing: 4) {
                            if storeKit.isLoadingProducts {
                                ProgressView().controlSize(.mini)
                            } else {
                                SakuraIcon(.refresh, size: 11, color: GuitarTheme.teal)
                            }
                            Text("Tải lại giá App Store")
                                .font(.system(.caption2, design: .rounded, weight: .bold))
                                .foregroundStyle(GuitarTheme.teal)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(GuitarTheme.surface, in: Capsule())
                        .overlay(Capsule().stroke(GuitarTheme.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .disabled(storeKit.isLoadingProducts)
                }
            }

            ForEach(planOptions) { plan in
                let isSelected = selectedPlan == plan.id
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    selectedPlan = plan.id
                } label: {
                    HStack(spacing: 10) {
                        ZStack {
                            Circle()
                                .stroke(isSelected ? GuitarTheme.primary : GuitarTheme.lip, lineWidth: 2)
                                .frame(width: 22, height: 22)
                            if isSelected {
                                Circle()
                                    .fill(GuitarTheme.primary)
                                    .frame(width: 22, height: 22)
                                SakuraIcon(.check, size: 11, color: .white)
                            }
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(plan.title)
                                    .font(.system(compact ? .subheadline : .headline, design: .rounded, weight: .bold))
                                    .foregroundStyle(GuitarTheme.ink)
                                    .lineLimit(1)

                                if let badge = plan.badge {
                                    Text(badge)
                                        .font(.system(size: 10, weight: .bold, design: .rounded))
                                        .foregroundStyle(plan.id == "year" ? .white : GuitarTheme.gold)
                                        .lineLimit(1)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(
                                            plan.id == "year" ? GuitarTheme.primary : GuitarTheme.amberSoft,
                                            in: Capsule()
                                        )
                                }
                            }
                            Text(plan.subtitle)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(GuitarTheme.muted)
                                .lineLimit(2)
                        }

                        Spacer(minLength: 4)

                        Text(storeKit.displayPrice(forPlanKey: plan.id, fallback: plan.fallbackPrice))
                            .font(.system(compact ? .subheadline : .headline, design: .rounded, weight: .heavy).monospacedDigit())
                            .foregroundStyle(isSelected ? GuitarTheme.primaryDeep : GuitarTheme.ink)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .guitarCard(
                        padding: compact ? 11 : 14,
                        radius: 16,
                        fill: isSelected ? GuitarTheme.mintSoft.opacity(0.50) : GuitarTheme.surface,
                        border: isSelected ? GuitarTheme.primary : GuitarTheme.border,
                        lip: isSelected ? GuitarTheme.primaryDeep : GuitarTheme.lip,
                        lipHeight: 0
                    )
                }
                .buttonStyle(TactileCardButtonStyle(radius: 16, lipDepth: 0))
            }

            if unlockedBanner || refreshed.isSubscriber {
                Button {
                    dismiss()
                } label: {
                    HStack(spacing: 7) {
                        Text("Tiếp tục học ngay")
                        SakuraIcon(.play, size: 13, color: .white)
                    }
                }
                .buttonStyle(GuitarButtonStyle(primary: true, minHeight: compact ? 46 : 52, radius: 15))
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
                        } else {
                            SakuraIcon(.crown, size: 16, color: .white)
                        }
                        Text(
                            storeKit.isPurchasing
                                ? "Đang xử lý App Store..."
                                : "Đăng ký Sakura Pro — Mở khoá Không Giới Hạn"
                        )
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                    }
                }
                .disabled(storeKit.isPurchasing || storeKit.isRestoring)
                .buttonStyle(GuitarButtonStyle(primary: true, minHeight: compact ? 46 : 52, radius: 15))
            }

            if let msg = storeKit.statusMessage {
                Text(msg)
                    .font(.system(.caption2, design: .rounded, weight: .semibold))
                    .foregroundStyle(storeKit.isStatusError ? GuitarTheme.warning : GuitarTheme.teal)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, alignment: .center)
            }

            Text("Gói tự động gia hạn (29.000₫/tháng hoặc 290.000₫/năm) qua tài khoản Apple ID trừ khi bạn huỷ ít nhất 24 giờ trước khi kết thúc chu kỳ hiện tại.")
                .font(.system(size: 10.5, weight: .regular, design: .rounded))
                .foregroundStyle(GuitarTheme.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)

            // Compliance Footer Links: Restore, Manage Subscription, Privacy Policy, Dismiss
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    Spacer(minLength: 0)
                    restoreButton
                    dotSeparator
                    manageSubscriptionButton
                    dotSeparator
                    privacyPolicyButton
                    dotSeparator
                    laterButton
                    Spacer(minLength: 0)
                }

                VStack(spacing: 2) {
                    HStack(spacing: 12) {
                        restoreButton
                        dotSeparator
                        manageSubscriptionButton
                    }
                    HStack(spacing: 12) {
                        privacyPolicyButton
                        dotSeparator
                        laterButton
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var dotSeparator: some View {
        Text("·")
            .font(.caption.weight(.bold))
            .foregroundStyle(GuitarTheme.muted)
    }

    private var restoreButton: some View {
        Button {
            Task {
                if let restoredPlan = await storeKit.restorePurchases() {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    onActivatePro(restoredPlan)
                    unlockedBanner = true
                }
            }
        } label: {
            HStack(spacing: 4) {
                if storeKit.isRestoring {
                    ProgressView().controlSize(.mini)
                }
                Text("Khôi phục")
            }
            .font(.system(.caption2, design: .rounded, weight: .bold))
            .foregroundStyle(GuitarTheme.teal)
            .padding(.horizontal, 4)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(storeKit.isPurchasing || storeKit.isRestoring)
    }

    private var manageSubscriptionButton: some View {
        Button {
            Task { await storeKit.openManageSubscriptions() }
        } label: {
            Text("Quản lý gói")
                .font(.system(.caption2, design: .rounded, weight: .bold))
                .foregroundStyle(GuitarTheme.inkSecondary)
                .padding(.horizontal, 4)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var privacyPolicyButton: some View {
        Button {
            openURL(StoreKitManager.privacyPolicyURL)
        } label: {
            Text("Quyền riêng tư")
                .font(.system(.caption2, design: .rounded, weight: .bold))
                .foregroundStyle(GuitarTheme.inkSecondary)
                .padding(.horizontal, 4)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var laterButton: some View {
        Button {
            dismiss()
        } label: {
            Text("Để sau")
                .font(.system(.caption2, design: .rounded, weight: .bold))
                .foregroundStyle(GuitarTheme.muted)
                .padding(.horizontal, 4)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
