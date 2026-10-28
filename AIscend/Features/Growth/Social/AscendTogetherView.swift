//
//  AscendTogetherView.swift
//  AIscend
//

import SwiftUI

@MainActor
final class AscendTogetherViewModel: ObservableObject {
    @Published var partnerships: [GrowthPartnershipDTO] = []
    @Published var inbox: [GrowthEncouragementDTO] = []
    @Published var challenges: [GrowthChallengeDTO] = []
    @Published var invite: GrowthInviteDTO?
    @Published var inviteCode = ""
    @Published var isLoading = false
    @Published var message: String?

    private let api = AscendTogetherAPI()

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            async let partnerships = api.partnerships()
            async let inbox = api.inbox()
            async let challenges = api.challenges()
            self.partnerships = try await partnerships
            self.inbox = try await inbox
            self.challenges = try await challenges
            message = nil
        } catch {
            message = "Accountability could not refresh. Check your connection and try again."
        }
    }

    func createInvite() async {
        do { invite = try await api.createInvite(); message = nil }
        catch { message = "The invite could not be created." }
    }

    func acceptInvite() async {
        let code = inviteCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty else { return }
        do { _ = try await api.acceptInvite(code: code); inviteCode = ""; await load() }
        catch { message = "That invite is invalid, expired, already used, or unavailable." }
    }

    func savePermissions(_ permissions: PartnerSharePermissions, partnershipID: String) async {
        do { try await api.updatePermissions(partnershipID: partnershipID, permissions: permissions); await load() }
        catch { message = "Sharing permissions could not be updated." }
    }

    func encourage(_ recipient: String) async {
        do { try await api.sendEncouragement(recipientUserID: recipient); message = "Encouragement sent to their in-app inbox." }
        catch { message = "Only one encouragement can be sent to this partner each day." }
    }

    func leave(_ partnershipID: String) async {
        do { try await api.leave(partnershipID: partnershipID); await load() }
        catch { message = "The partnership could not be ended." }
    }

    func block(_ userID: String) async {
        do { try await api.block(userID: userID); await load() }
        catch { message = "The block could not be completed." }
    }

    func createChallenge(participantUserIDs: [String], title: String, weekStartKey: String) async {
        guard !participantUserIDs.isEmpty else { return }
        do {
            _ = try await api.createChallenge(
                participantUserIDs: Array(participantUserIDs.prefix(3)),
                title: title,
                target: 3,
                weekStartKey: weekStartKey
            )
            message = "Cooperative challenge created."
            await load()
        } catch {
            message = "The challenge could not be created. Choose one to three active partners."
        }
    }

    func recordProgress(challengeID: String, dateKey: String) async {
        do {
            try await api.recordChallengeProgress(challengeID: challengeID, dateKey: dateKey)
            await load()
        } catch {
            message = "Challenge progress could not be confirmed."
        }
    }
}

struct AscendTogetherView: View {
    let userID: String
    @StateObject private var viewModel = AscendTogetherViewModel()
    @State private var challengeTitle = "Show up together"
    @State private var selectedChallengePartners: Set<String> = []

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                privacyNotice
                inviteSection
                partnershipsSection
                challengesSection
                inboxSection
                if let message = viewModel.message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .accessibilityLabel("Ascend Together status: \(message)")
                }
            }
            .padding(AIscendTheme.Spacing.screenInset)
        }
        .background(AIscendBackdrop())
        .navigationTitle("Ascend Together")
        .navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.load() }
    }

    @ViewBuilder
    private var challengesSection: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text("Cooperative challenges")
                .font(.headline)
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            Text("Two to four people contribute toward one aggregate target. There is no leaderboard.")
                .font(.subheadline)
                .foregroundStyle(AIscendTheme.Colors.textSecondary)

            if !availablePartnerIDs.isEmpty {
                TextField("Challenge title", text: $challengeTitle)
                    .padding(12)
                    .background(AIscendTheme.Colors.surfaceGlass, in: RoundedRectangle(cornerRadius: 12))
                ForEach(availablePartnerIDs, id: \.self) { partnerID in
                    Button {
                        if selectedChallengePartners.contains(partnerID) {
                            selectedChallengePartners.remove(partnerID)
                        } else if selectedChallengePartners.count < 3 {
                            selectedChallengePartners.insert(partnerID)
                        }
                    } label: {
                        Label(
                            partnerID,
                            systemImage: selectedChallengePartners.contains(partnerID) ? "checkmark.circle.fill" : "circle"
                        )
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue(selectedChallengePartners.contains(partnerID) ? "Selected" : "Not selected")
                }
                Button("Create challenge") {
                    Task {
                        await viewModel.createChallenge(
                            participantUserIDs: Array(selectedChallengePartners),
                            title: challengeTitle.trimmingCharacters(in: .whitespacesAndNewlines),
                            weekStartKey: currentWeekStartKey
                        )
                    }
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .frame(minHeight: 44)
                .disabled(selectedChallengePartners.isEmpty || challengeTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            ForEach(viewModel.challenges) { challenge in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(challenge.title).font(.subheadline.weight(.bold))
                        Spacer()
                        Text(challenge.completedAt == nil ? "Active" : "Complete")
                            .font(.caption.weight(.bold))
                    }
                    SwiftUI.ProgressView(value: Double(challenge.combinedProgress), total: Double(max(challenge.combinedTarget, 1)))
                        .tint(AIscendTheme.Colors.accentMint)
                        .accessibilityValue("\(challenge.combinedProgress) of \(challenge.combinedTarget) combined meaningful days")
                    Text("\(challenge.combinedProgress) of \(challenge.combinedTarget) combined meaningful days")
                        .font(.caption)
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                    if challenge.completedAt == nil {
                        Button("Count today after my meaningful action") {
                            Task {
                                await viewModel.recordProgress(
                                    challengeID: challenge.id,
                                    dateKey: GrowthCalendar(timeZoneIdentifier: TimeZone.current.identifier).dateKey(for: .now)
                                )
                            }
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .secondary))
                        .frame(minHeight: 44)
                    }
                }
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .padding(AIscendTheme.Spacing.medium)
                .aiscendPanel(.standard)
            }
        }
    }

    private var availablePartnerIDs: [String] {
        Array(Set(viewModel.partnerships
            .filter { $0.status == "active" }
            .flatMap(\.memberUserIds)
            .filter { $0 != userID })).sorted()
    }

    private var currentWeekStartKey: String {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .current
        let components = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: .now)
        let start = calendar.date(from: components) ?? .now
        return GrowthCalendar(timeZoneIdentifier: TimeZone.current.identifier).dateKey(for: start)
    }

    private var privacyNotice: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Private and cooperative", systemImage: "lock.shield.fill")
                .font(.headline)
            Text("You decide what each partner sees. AIscend never shares photos, raw scans, sensitive scores, replacement-plan text, or private analysis. There are no leaderboards.")
                .font(.subheadline)
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
        }
        .foregroundStyle(AIscendTheme.Colors.textPrimary)
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.hero)
    }

    private var inviteSection: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text("Invite a partner").font(.headline).foregroundStyle(AIscendTheme.Colors.textPrimary)
            if let invite = viewModel.invite {
                Text(invite.code)
                    .font(.system(.body, design: .monospaced, weight: .bold))
                    .textSelection(.enabled)
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                ShareLink(item: invite.shareLink) {
                    Label("Share private invite", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
            } else {
                Button("Create expiring invite") { Task { await viewModel.createInvite() } }
                    .buttonStyle(AIscendButtonStyle(variant: .primary))
                    .frame(minHeight: 44)
            }
            TextField("Paste invite code", text: $viewModel.inviteCode)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(12)
                .background(AIscendTheme.Colors.surfaceGlass, in: RoundedRectangle(cornerRadius: 12))
            Button("Accept invite") { Task { await viewModel.acceptInvite() } }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
                .disabled(viewModel.inviteCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .frame(minHeight: 44)
        }
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.standard)
    }

    @ViewBuilder
    private var partnershipsSection: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text("Partners").font(.headline).foregroundStyle(AIscendTheme.Colors.textPrimary)
            if viewModel.partnerships.isEmpty {
                Text("No active partners yet.").font(.subheadline).foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            ForEach(viewModel.partnerships.filter { $0.status == "active" }) { partnership in
                let partnerID = partnership.memberUserIds.first(where: { $0 != userID }) ?? "Partner"
                PartnerPermissionCard(
                    partnerLabel: partnerID,
                    initial: partnership.permissionsByUserId[userID] ?? PartnerSharePermissions(),
                    onSave: { value in Task { await viewModel.savePermissions(value, partnershipID: partnership.id) } },
                    onEncourage: { Task { await viewModel.encourage(partnerID) } },
                    onLeave: { Task { await viewModel.leave(partnership.id) } },
                    onBlock: { Task { await viewModel.block(partnerID) } }
                )
            }
        }
    }

    @ViewBuilder
    private var inboxSection: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text("Encouragement inbox").font(.headline).foregroundStyle(AIscendTheme.Colors.textPrimary)
            if viewModel.inbox.isEmpty {
                Text("No encouragements yet.").font(.subheadline).foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            ForEach(viewModel.inbox) { value in
                Label(encouragementTitle(value.kind), systemImage: "hand.thumbsup.fill")
                    .font(.subheadline)
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .padding(AIscendTheme.Spacing.medium)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .aiscendPanel(.standard)
            }
        }
    }

    private func encouragementTitle(_ kind: String) -> String {
        switch kind {
        case "nice_work": "A partner noticed your effort."
        case "here_with_you": "A partner is here with you."
        default: "A partner sent encouragement."
        }
    }
}

private struct PartnerPermissionCard: View {
    let partnerLabel: String
    let onSave: (PartnerSharePermissions) -> Void
    let onEncourage: () -> Void
    let onLeave: () -> Void
    let onBlock: () -> Void

    @State private var permissions: PartnerSharePermissions

    init(
        partnerLabel: String,
        initial: PartnerSharePermissions,
        onSave: @escaping (PartnerSharePermissions) -> Void,
        onEncourage: @escaping () -> Void,
        onLeave: @escaping () -> Void,
        onBlock: @escaping () -> Void
    ) {
        self.partnerLabel = partnerLabel
        self.onSave = onSave
        self.onEncourage = onEncourage
        self.onLeave = onLeave
        self.onBlock = onBlock
        _permissions = State(initialValue: initial)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(partnerLabel).font(.subheadline.weight(.bold)).foregroundStyle(AIscendTheme.Colors.textPrimary)
            Toggle("Show that I showed up today", isOn: $permissions.showUpToday)
            Toggle("Share consistency percentage", isOn: $permissions.consistency)
            Toggle("Share routine completion", isOn: $permissions.routineCompletion)
            Button("Save sharing choices") { onSave(permissions) }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
                .frame(minHeight: 44)
            Button("Send encouragement") { onEncourage() }
                .frame(minHeight: 44)
            Menu("Partnership controls") {
                Button("Leave partnership", role: .destructive, action: onLeave)
                Button("Block partner", role: .destructive, action: onBlock)
            }
            .frame(minHeight: 44)
        }
        .tint(AIscendTheme.Colors.accentGlow)
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.standard)
    }
}
