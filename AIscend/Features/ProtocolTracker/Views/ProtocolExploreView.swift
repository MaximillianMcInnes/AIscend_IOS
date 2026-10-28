//
//  ProtocolExploreView.swift
//  AIscend
//

import SwiftUI

private enum ProtocolExploreSegment: String, CaseIterable, Identifiable {
    case stacks
    case peptides

    var id: String { rawValue }

    var title: String {
        switch self {
        case .stacks:
            "Stacks"
        case .peptides:
            "Peptides"
        }
    }
}

struct ProtocolExploreView: View {
    @ObservedObject var service: ProtocolTrackerService
    @ObservedObject var stackStore: ProtocolStackPreferenceStore
    @State private var selectedSegment: ProtocolExploreSegment = .stacks

    var body: some View {
        VStack(spacing: 0) {
            ProtocolTrackerSlidingPill(
                items: ProtocolExploreSegment.allCases,
                selection: $selectedSegment,
                title: \.title
            )
            .padding(4)
            .background(Capsule(style: .continuous).fill(Color.white.opacity(0.05)))
            .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
            .padding(.horizontal, 22)
            .padding(.top, 18)
            .padding(.bottom, 8)

            ZStack {
                switch selectedSegment {
                case .stacks:
                    ProtocolStackLibraryView(service: service, stackStore: stackStore)
                        .transition(.opacity.combined(with: .offset(x: -24)))
                case .peptides:
                    PeptideLibraryView(service: service)
                        .transition(.opacity.combined(with: .offset(x: 24)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(ProtocolTrackerMotion.spring, value: selectedSegment)
        }
    }
}

private struct ProtocolStackLibraryView: View {
    @ObservedObject var service: ProtocolTrackerService
    @ObservedObject var stackStore: ProtocolStackPreferenceStore

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                header
                    .staggeredAppear(index: 0)

                if !stackStore.followedStacks.isEmpty {
                    followedStrip
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
                }

                LazyVStack(spacing: 12) {
                    ForEach(Array(ProtocolStackTemplate.all.enumerated()), id: \.element.id) { index, template in
                        NavigationLink {
                            ProtocolStackDetailView(
                                service: service,
                                stackStore: stackStore,
                                template: template
                            )
                        } label: {
                            stackCard(template)
                        }
                        .buttonStyle(.pressable)
                        .staggeredAppear(index: index + 1)
                    }
                }
                .animation(ProtocolTrackerMotion.spring, value: stackStore.followedStackIDs)

                ProtocolTrackerSafetyCard(
                    title: "Tracking Library",
                    bodyText: "Stacks are educational tracking templates. They do not recommend, prescribe, validate, or dose any compound."
                )
            }
            .padding(.horizontal, 22)
            .padding(.top, 20)
            .padding(.bottom, ProtocolTrackerTheme.tabBarClearance)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Stack Library")
                .font(.system(size: 12, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textSecondary)

            Text("Choose what to track.")
                .font(.system(size: 29, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)

            Text("Follow a stack to add its signals to your daily checklist.")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(ProtocolTrackerTheme.textSecondary)
        }
    }

    private var followedStrip: some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 12) {
                Text("Following")
                    .font(.system(size: 12, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textMuted)

                FlowLayout(spacing: 8) {
                    ForEach(stackStore.followedStacks) { template in
                        Label(template.goal.title, systemImage: template.symbol)
                            .font(.system(size: 11, weight: .black))
                            .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(Capsule(style: .continuous).fill(stackTint(for: template).opacity(0.16)))
                    }
                }
            }
        }
    }

    private func stackCard(_ template: ProtocolStackTemplate) -> some View {
        ProtocolTrackerHeroCard(accent: stackTint(for: template)) {
            VStack(alignment: .leading, spacing: 15) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: template.symbol)
                        .font(.system(size: 19, weight: .black))
                        .foregroundStyle(stackTint(for: template))
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(stackTint(for: template).opacity(0.14)))

                    VStack(alignment: .leading, spacing: 5) {
                        Text(template.title)
                            .font(.system(size: 19, weight: .black))
                            .foregroundStyle(ProtocolTrackerTheme.textPrimary)

                        Text(template.overview)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                            .lineLimit(3)
                    }

                    Spacer(minLength: 8)

                    Image(systemName: stackStore.isFollowing(template) ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 18, weight: .black))
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.bounce, value: stackStore.isFollowing(template))
                        .foregroundStyle(stackStore.isFollowing(template) ? stackTint(for: template) : ProtocolTrackerTheme.textMuted)
                }

                FlowLayout(spacing: 7) {
                    ForEach(template.tags, id: \.self) { tag in
                        Text(tag)
                            .font(.system(size: 10, weight: .black))
                            .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(Capsule(style: .continuous).fill(Color.white.opacity(0.06)))
                    }
                }
            }
        }
    }
}

private struct ProtocolStackDetailView: View {
    @ObservedObject var service: ProtocolTrackerService
    @ObservedObject var stackStore: ProtocolStackPreferenceStore
    let template: ProtocolStackTemplate

    @Environment(\.dismiss) private var dismiss
    @State private var selectedIdea: ProtocolIdeaSelection?

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                topBar
                hero
                trackingSection
                checklistSection
                ideasSection
                safetySection
                PeptideSourcesCard(
                    sources: template.protocolIdeaNames
                        .filter { PeptideSourceLibrary.catalogueID(matching: $0) != nil }
                        .flatMap { PeptideSourceLibrary.sources(forName: $0) }
                        .reduce(into: [PeptideSource]()) { result, source in
                            if !result.contains(source) { result.append(source) }
                        }
                        + PeptideSourceLibrary.general
                )
            }
            .padding(.horizontal, 22)
            .padding(.top, 26)
            .padding(.bottom, ProtocolTrackerTheme.tabBarClearance)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $selectedIdea) { idea in
            AddProtocolView(
                service: service,
                initialSearchText: idea.name,
                initialCategory: categoryHint
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
    }

    private var topBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                withAnimation(ProtocolTrackerMotion.snappy) {
                    stackStore.toggle(template)
                }
            } label: {
                Label(stackStore.isFollowing(template) ? "Following" : "Follow", systemImage: stackStore.isFollowing(template) ? "checkmark.circle.fill" : "plus.circle.fill")
                    .font(.system(size: 13, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                    .padding(.horizontal, 13)
                    .frame(height: 38)
                    .background(Capsule(style: .continuous).fill(stackTint(for: template).opacity(0.16)))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.pressable)
            .sensoryFeedback(.success, trigger: stackStore.isFollowing(template))
        }
    }

    private var hero: some View {
        ProtocolTrackerHeroCard(accent: stackTint(for: template)) {
            VStack(alignment: .leading, spacing: 14) {
                Image(systemName: template.symbol)
                    .font(.system(size: 23, weight: .black))
                    .foregroundStyle(stackTint(for: template))
                    .frame(width: 48, height: 48)
                    .background(Circle().fill(stackTint(for: template).opacity(0.14)))

                VStack(alignment: .leading, spacing: 5) {
                    Text(template.goal.title)
                        .font(.system(size: 12, weight: .black))
                        .foregroundStyle(stackTint(for: template))

                    Text(template.title)
                        .font(.system(size: 30, weight: .black))
                        .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(template.overview)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var trackingSection: some View {
        detailCard(title: "What To Track", symbol: "waveform.path.ecg") {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(template.trackingSignals) { signal in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(signal.title)
                            .font(.system(size: 13, weight: .black))
                            .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                        Text(signal.prompt)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, minHeight: 86, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.045)))
                }
            }
        }
    }

    private var checklistSection: some View {
        detailCard(title: "Daily Checklist", symbol: "checklist.checked") {
            VStack(spacing: 10) {
                ForEach(template.checklistItems, id: \.self) { item in
                    HStack(spacing: 10) {
                        Image(systemName: "circle")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(stackTint(for: template))
                        Text(item)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                        Spacer()
                    }
                }
            }
        }
    }

    private var ideasSection: some View {
        detailCard(title: "Related Ideas", symbol: "lightbulb.fill") {
            FlowLayout(spacing: 9) {
                ForEach(template.protocolIdeaNames, id: \.self) { idea in
                    Button {
                        selectedIdea = ProtocolIdeaSelection(name: idea)
                    } label: {
                        Text(idea)
                            .font(.system(size: 12, weight: .black))
                            .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(Capsule(style: .continuous).fill(stackTint(for: template).opacity(0.16)))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var safetySection: some View {
        ProtocolTrackerSafetyCard(
            title: "Safety Boundary",
            bodyText: template.safetyNotes.joined(separator: " ")
        )
    }

    private func detailCard<Content: View>(
        title: String,
        symbol: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        ProtocolTrackerGlassCard {
            VStack(alignment: .leading, spacing: 14) {
                Label(title, systemImage: symbol)
                    .font(.system(size: 13, weight: .black))
                    .foregroundStyle(stackTint(for: template))

                content()
            }
        }
    }

    private var categoryHint: ProtocolCategory? {
        switch template.goal {
        case .weightLoss:
            .glp1
        case .cognition, .muscleGrowth:
            .supplement
        case .tanning, .skinGlow:
            .skincare
        case .recovery:
            .recovery
        }
    }
}

private struct ProtocolIdeaSelection: Identifiable {
    var id: String { name }
    var name: String
}

private struct FlowLayout<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: Content

    init(spacing: CGFloat = 8, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: spacing)], alignment: .leading, spacing: spacing) {
            content
        }
    }
}

private func stackTint(for template: ProtocolStackTemplate) -> Color {
    template.accent.tint
}

#Preview {
    NavigationStack {
        ProtocolExploreView(
            service: ProtocolTrackerService(),
            stackStore: ProtocolStackPreferenceStore(userId: "preview")
        )
    }
}
