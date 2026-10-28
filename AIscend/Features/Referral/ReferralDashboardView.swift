//
//  ReferralDashboardView.swift
//  AIscend
//

import SwiftUI
import UIKit

struct ReferralDashboardView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel = ReferralViewModel()
    @AppStorage("aiscend.referrals.hasSeenReferralPage") private var hasSeenReferralPage = false
    @AppStorage("aiscend.referrals.lastCopiedReferralCode") private var lastCopiedReferralCode = ""
    @State private var ringPulse = false
    @State private var showRewardBurst = false
    @State private var toastID = UUID()

    var body: some View {
        ZStack {
            referralBackground

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    topBar
                    header
                    codeHeroCard
                    referralInputCard
                    statsGrid
                    progressCard
                    milestoneLadder
                    redeemSection
                    infoCard
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
            }

            if showRewardBurst {
                ReferralRewardBurst()
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }

            toastOverlay
        }
        .preferredColorScheme(.dark)
        .task {
            hasSeenReferralPage = true
            await viewModel.loadReferralDashboard()
        }
        .onChange(of: viewModel.enteredReferralCode) { _, newValue in
            let cleaned = cleanedReferralInput(newValue)
            if cleaned != newValue {
                viewModel.enteredReferralCode = cleaned
            }
        }
        .onChange(of: viewModel.successMessage) { _, newValue in
            guard newValue != nil else {
                return
            }
            toastID = UUID()
            scheduleToastClear()
        }
        .onChange(of: viewModel.errorMessage) { _, newValue in
            guard newValue != nil else {
                return
            }
            toastID = UUID()
            scheduleToastClear()
        }
        .onChange(of: viewModel.lastRedeemResult) { _, result in
            guard let result, !(result.newMilestones ?? []).isEmpty else {
                return
            }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) {
                showRewardBurst = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                withAnimation(.easeOut(duration: 0.35)) {
                    showRewardBurst = false
                }
            }
        }
        .sheet(
            isPresented: Binding(
                get: { viewModel.shareItems != nil },
                set: { isPresented in
                    if !isPresented {
                        viewModel.shareItems = nil
                    }
                }
            )
        ) {
            ShareSheet(activityItems: viewModel.shareItems ?? [])
                .presentationDetents([.medium, .large])
        }
    }

    private var referralBackground: some View {
        LinearGradient(
            colors: [
                AIscendTheme.Colors.appBackground,
                AIscendTheme.Colors.accentDeep.opacity(0.56),
                AIscendTheme.Colors.canvasBottom
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
        .overlay {
            ZStack {
                Circle()
                    .fill(AIscendTheme.Colors.accentGlow.opacity(0.16))
                    .blur(radius: 64)
                    .frame(width: 260, height: 260)
                    .offset(x: 122, y: -210)

                Circle()
                    .fill(AIscendTheme.Colors.accentCyan.opacity(0.11))
                    .blur(radius: 72)
                    .frame(width: 260, height: 260)
                    .offset(x: -150, y: 210)
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(AIscendTheme.Colors.surfaceGlass))
                    .overlay(Circle().stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(.plain)

            Spacer()

            Text(viewModel.hasPremium ? "Premium Active" : "Earn Premium")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
                .padding(.horizontal, AIscendTheme.Spacing.medium)
                .padding(.vertical, AIscendTheme.Spacing.xSmall)
                .background(Capsule().fill(AIscendTheme.Colors.surfaceGlass))
                .overlay(Capsule().stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1))
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text("Invite Friends")
                .font(.system(size: 40, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)

            Text("Unlock premium, badges, themes and lifetime AIscend.")
                .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var codeHeroCard: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    Text("Your invite code")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)

                    if viewModel.isLoading && viewModel.referralCode == nil {
                        ReferralShimmerBlock(width: 190, height: 42)
                    } else {
                        Text(viewModel.referralCode ?? "CREATING")
                            .font(.system(size: 36, weight: .heavy, design: .monospaced))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .minimumScaleFactor(0.56)
                            .lineLimit(1)
                            .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.42), radius: 18)
                    }
                }

                Spacer(minLength: AIscendTheme.Spacing.small)

                Image(systemName: "sparkles")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .padding(14)
                    .background(Circle().fill(AIscendTheme.Colors.surfaceHighlight))
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    copyButton
                    shareButton
                }

                VStack(spacing: AIscendTheme.Spacing.small) {
                    copyButton
                    shareButton
                }
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.surfaceGlass.opacity(0.98),
                            AIscendTheme.Colors.accentDeep.opacity(0.38)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.26), lineWidth: 1)
        )
        .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.18), radius: 34, y: 16)
    }

    private var copyButton: some View {
        Button {
            viewModel.copyReferralCode()
            lastCopiedReferralCode = viewModel.referralCode ?? lastCopiedReferralCode
        } label: {
            AIscendButtonLabel(title: "Copy Code", leadingSymbol: "doc.on.doc.fill")
        }
        .buttonStyle(AIscendButtonStyle(variant: .primary))
        .disabled(viewModel.isLoading || viewModel.referralCode == nil)
    }

    private var shareButton: some View {
        Button {
            viewModel.shareReferralCode()
        } label: {
            AIscendButtonLabel(title: "Share Invite", leadingSymbol: "square.and.arrow.up.fill")
        }
        .buttonStyle(AIscendButtonStyle(variant: .secondary))
        .disabled(viewModel.isLoading || viewModel.referralCode == nil)
    }

    private var referralInputCard: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            Text("Have a code?")
                .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)

            HStack(spacing: AIscendTheme.Spacing.small) {
                TextField("FRIEND-CODE", text: $viewModel.enteredReferralCode)
                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .padding(.horizontal, AIscendTheme.Spacing.medium)
                    .frame(height: 52)
                    .background(
                        RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                            .fill(AIscendTheme.Colors.fieldFill)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                            .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                    )

                Button {
                    Task { await viewModel.submitReferralCode() }
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 27, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .frame(width: 52, height: 52)
                        .background(Circle().fill(AIscendTheme.Colors.surfaceHighlight))
                }
                .buttonStyle(.plain)
                .disabled(viewModel.enteredReferralCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || viewModel.isLoading)
            }

            Text("Save it now. It activates after your first completed AI chat.")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.muted)
    }

    private var statsGrid: some View {
        LazyVGrid(
            columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())],
            spacing: AIscendTheme.Spacing.small
        ) {
            ReferralStatTile(title: "Qualified Referrals", value: "\(viewModel.qualifiedCount)", symbol: "person.2.fill")
            ReferralStatTile(title: "Next Reward", value: viewModel.nextMilestone.map { "\($0.count)" } ?? "Max", symbol: "gift.fill")
            ReferralStatTile(title: "Premium Status", value: viewModel.hasPremium ? "Active" : "Free", symbol: "crown.fill")
        }
    }

    private var progressCard: some View {
        HStack(spacing: AIscendTheme.Spacing.large) {
            ZStack {
                Circle()
                    .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 10)

                Circle()
                    .trim(from: 0, to: viewModel.progressTowardNextMilestone)
                    .stroke(
                        AngularGradient(
                            colors: [
                                AIscendTheme.Colors.accentGlow,
                                AIscendTheme.Colors.accentCyan,
                                AIscendTheme.Colors.accentGlow
                            ],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 10, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .scaleEffect(ringPulse ? 1.02 : 0.98)
                    .animation(.easeInOut(duration: 1.25).repeatForever(autoreverses: true), value: ringPulse)

                Text("\(Int(viewModel.progressTowardNextMilestone * 100))%")
                    .font(.system(size: 21, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
            }
            .frame(width: 92, height: 92)
            .onAppear { ringPulse = true }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                Text(progressTitle)
                    .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)

                Text(viewModel.nextRewardText)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.standard)
    }

    private var progressTitle: String {
        guard let next = viewModel.nextMilestone else {
            return "\(viewModel.qualifiedCount) referrals"
        }

        return "\(viewModel.qualifiedCount) / \(next.count) referrals"
    }

    private var milestoneLadder: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            Text("Reward Ladder")
                .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)

            VStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(ReferralMilestone.all) { milestone in
                    ReferralMilestoneRow(
                        milestone: milestone,
                        qualifiedCount: viewModel.qualifiedCount,
                        unlockedMilestones: viewModel.unlockedMilestones
                    )
                }
            }
        }
    }

    private var redeemSection: some View {
        Button {
            Task { await viewModel.redeemRewards() }
        } label: {
            HStack {
                Image(systemName: viewModel.isLoading ? "hourglass" : "gift.fill")
                Text(viewModel.isLoading ? "Checking Rewards" : "Redeem Rewards")
                Spacer()
                Image(systemName: "arrow.right")
            }
            .font(.system(size: 16, weight: .bold))
            .foregroundStyle(AIscendTheme.Colors.textPrimary)
            .padding(AIscendTheme.Spacing.large)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [AIscendTheme.Colors.accentPrimary, AIscendTheme.Colors.accentDeep],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.32), radius: 24, y: 12)
        }
        .buttonStyle(.plain)
        .disabled(viewModel.isLoading)
    }

    private var infoCard: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            Image(systemName: "info.circle.fill")
                .foregroundStyle(AIscendTheme.Colors.accentCyan)

            Text("Referrals count after your friend creates an account and completes their first AI chat.")
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.muted)
    }

    @ViewBuilder
    private var toastOverlay: some View {
        if let message = viewModel.errorMessage ?? viewModel.successMessage {
            VStack {
                Spacer()

                Text(message)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, AIscendTheme.Spacing.medium)
                    .padding(.vertical, AIscendTheme.Spacing.small)
                    .background(
                        Capsule()
                            .fill((viewModel.errorMessage == nil ? AIscendTheme.Colors.success : AIscendTheme.Colors.error).opacity(0.92))
                    )
                    .id(toastID)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .padding(.bottom, 34)
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.82), value: toastID)
        }
    }

    private func scheduleToastClear() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
            viewModel.clearToast()
        }
    }

    private func cleanedReferralInput(_ value: String) -> String {
        value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
            .filter { $0.isLetter || $0.isNumber || $0 == "-" }
    }
}

private struct ReferralStatTile: View {
    let title: String
    let value: String
    let symbol: String

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)

            Text(value)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.62)

            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .lineLimit(2)
                .minimumScaleFactor(0.78)
        }
        .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.muted)
    }
}

private struct ReferralMilestoneRow: View {
    let milestone: ReferralMilestone
    let qualifiedCount: Int
    let unlockedMilestones: [Int]

    private var isUnlocked: Bool {
        unlockedMilestones.contains(milestone.count) || qualifiedCount >= milestone.count
    }

    private var isCurrent: Bool {
        qualifiedCount < milestone.count
            && (ReferralMilestone.all.first { qualifiedCount < $0.count }?.count == milestone.count)
    }

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            ZStack {
                Circle()
                    .fill(statusColor.opacity(isUnlocked ? 0.28 : 0.14))
                    .frame(width: 46, height: 46)

                Text("\(milestone.count)")
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(isUnlocked ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textMuted)
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    Text(milestone.title)
                        .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.76)

                    Spacer(minLength: 0)

                    Image(systemName: statusSymbol)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(statusColor)
                }

                Text(milestone.description)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(isCurrent ? AIscendTheme.Colors.surfaceInteractive : AIscendTheme.Colors.surfaceGlass)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(isCurrent ? AIscendTheme.Colors.accentGlow.opacity(0.38) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }

    private var statusSymbol: String {
        if isUnlocked {
            return "checkmark.seal.fill"
        }

        return isCurrent ? "sparkles" : "lock.fill"
    }

    private var statusColor: Color {
        if isUnlocked {
            return AIscendTheme.Colors.success
        }

        return isCurrent ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted
    }
}

private struct ReferralShimmerBlock: View {
    let width: CGFloat
    let height: CGFloat
    @State private var phase: CGFloat = -1

    var body: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(AIscendTheme.Colors.surfaceHighlight)
            .frame(width: width, height: height)
            .overlay(
                LinearGradient(
                    colors: [.clear, Color.white.opacity(0.22), .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .offset(x: phase * width)
            )
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .onAppear {
                withAnimation(.linear(duration: 1.1).repeatForever(autoreverses: false)) {
                    phase = 1
                }
            }
    }
}

private struct ReferralRewardBurst: View {
    private let colors: [Color] = [
        AIscendTheme.Colors.accentGlow,
        AIscendTheme.Colors.accentCyan,
        AIscendTheme.Colors.success,
        AIscendTheme.Colors.accentAmber
    ]

    @State private var expanded = false

    var body: some View {
        ZStack {
            ForEach(0..<28, id: \.self) { index in
                burstParticle(index)
            }

            Circle()
                .stroke(AIscendTheme.Colors.accentGlow.opacity(expanded ? 0 : 0.72), lineWidth: 3)
                .frame(width: expanded ? 260 : 20, height: expanded ? 260 : 20)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 1.25)) {
                expanded = true
            }
        }
    }

    private func burstParticle(_ index: Int) -> some View {
        let angle = Double(index) / 28 * Double.pi * 2
        let distance = CGFloat(90 + (index % 5) * 18)
        let size = CGFloat(6 + (index % 4) * 2)
        let xOffset = expanded ? CGFloat(cos(angle)) * distance : 0
        let yOffset = expanded ? CGFloat(sin(angle)) * distance : 0

        return Circle()
            .fill(colors[index % colors.count])
            .frame(width: size, height: size)
            .offset(x: xOffset, y: yOffset)
            .opacity(expanded ? 0 : 1)
    }
}

#Preview {
    ReferralDashboardView()
}
