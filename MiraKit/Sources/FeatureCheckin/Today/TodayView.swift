import Foundation
import MiraDomain
import MiraUI
import SwiftUI

/// 「今日」主视图：承载异常提醒、签到队列与 CN 社区任务，已签条目默认折叠归档。
public struct TodayView<HeaderAccessory: View>: View {
    @Bindable var viewModel: TodayViewModel
    let onReloginRequested: (AccountRegion) -> Void
    let onRefreshAccessory: (@MainActor () async -> Void)?
    private let headerAccessory: HeaderAccessory

    @State private var isSignedSectionExpanded = false

    public init(
        viewModel: TodayViewModel,
        onReloginRequested: @escaping (AccountRegion) -> Void,
        onRefreshAccessory: (@MainActor () async -> Void)? = nil,
        @ViewBuilder headerAccessory: () -> HeaderAccessory
    ) {
        self.viewModel = viewModel
        self.onReloginRequested = onReloginRequested
        self.onRefreshAccessory = onRefreshAccessory
        self.headerAccessory = headerAccessory()
    }

    public init(
        viewModel: TodayViewModel,
        onReloginRequested: @escaping (AccountRegion) -> Void
    ) where HeaderAccessory == EmptyView {
        self.init(
            viewModel: viewModel,
            onReloginRequested: onReloginRequested,
            onRefreshAccessory: nil,
            headerAccessory: { EmptyView() }
        )
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: MiraSpacing.medium) {
                    expiredAccountsSection
                    errorBannerSection
                    headerAccessory
                    checkinQueueSection
                    cnMissionsSection
                }
                .padding(MiraSpacing.medium)
            }
            .background(MiraSurface.canvas)
            .miraCompactTabTitle(String(localized: .todayTitle))
            .refreshable {
                await viewModel.reload(force: true)
                await onRefreshAccessory?()
            }
            .task {
                await viewModel.reload(force: false)
            }
        }
    }

    @ViewBuilder
    private var expiredAccountsSection: some View {
        let expiredSessions = viewModel.sessions.filter { viewModel.expiredAccountIDs.contains($0.id) }
        if !expiredSessions.isEmpty {
            ForEach(expiredSessions) { session in
                SurfaceCard {
                    HStack(spacing: MiraSpacing.small) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .foregroundStyle(MiraSemanticColor.error)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(
                                String(
                                    localized: .todayAccountLabel(
                                        DomainDisplayFormatter.regionName(session.region), session.effectiveDisplayName)
                                )
                            )
                            .font(.subheadline.weight(.medium))
                            Text(.todaySessionExpired)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(.todayRelogin) {
                            onReloginRequested(session.region)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var errorBannerSection: some View {
        if let error = viewModel.lastError {
            SurfaceCard {
                HStack(alignment: .top, spacing: MiraSpacing.small) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(MiraSemanticColor.warning)
                        .padding(.top, 2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(error.title)
                            .font(.subheadline.weight(.medium))
                        Text(error.message)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    Button {
                        viewModel.lastError = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var checkinQueueSection: some View {
        VStack(alignment: .leading, spacing: MiraSpacing.xSmall) {
            HStack(spacing: MiraSpacing.small) {
                Text(.checkinHeaderProgress(viewModel.completedCount, viewModel.items.count))
                    .font(.headline)
                    .miraMonospacedMetric()
                Spacer()
                NavigationLink {
                    CheckinLogListView(loadLogs: { await viewModel.recentLogs() })
                } label: {
                    Label(.checkinLogsButton, systemImage: "calendar")
                        .font(.subheadline.weight(.medium))
                }
                .foregroundStyle(MiraSemanticColor.accent)

                if !viewModel.activePendingItems.isEmpty || viewModel.isRunningBatch {
                    Button {
                        Task { await viewModel.runAllCheckins() }
                    } label: {
                        if viewModel.isRunningBatch {
                            ProgressView()
                                .controlSize(.mini)
                        } else {
                            Text(.checkinRunAll)
                                .font(.caption.weight(.semibold))
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.mini)
                    .disabled(viewModel.isRunningBatch)
                }
            }

            if viewModel.items.isEmpty {
                SurfaceCard {
                    Text(viewModel.isLoading ? String(localized: .checkinLoading) : String(localized: .checkinEmpty))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, MiraSpacing.small)
                }
            } else {
                let pending = viewModel.activePendingItems
                let completed = viewModel.collapsibleSignedItems

                if !pending.isEmpty {
                    checkinGroupCard(items: pending)
                }

                if !completed.isEmpty {
                    SurfaceCard(padding: 0) {
                        VStack(spacing: 0) {
                            Button {
                                withAnimation(.snappy) {
                                    isSignedSectionExpanded.toggle()
                                }
                            } label: {
                                HStack(spacing: MiraSpacing.xSmall) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(MiraSemanticColor.success)
                                    Text(
                                        pending.isEmpty
                                            ? String(localized: .checkinAllCompleted(completed.count))
                                            : String(localized: .checkinPartialCompleted(completed.count))
                                    )
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                                    if viewModel.collapsibleResignableCount > 0 {
                                        Text(verbatim: "· \(String(localized: .checkinMakeupAvailable))")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: isSignedSectionExpanded ? "chevron.up" : "chevron.down")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, MiraSpacing.medium)
                                .padding(.vertical, MiraSpacing.small)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if isSignedSectionExpanded {
                                Divider().overlay(MiraSurface.hairline)
                                ForEach(Array(completed.enumerated()), id: \.element.id) { index, item in
                                    checkinRow(item)
                                        .padding(.horizontal, MiraSpacing.medium)
                                        .padding(.vertical, MiraSpacing.small)
                                    if index + 1 < completed.count {
                                        Divider().overlay(MiraSurface.hairline)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func checkinGroupCard(items: [CheckinQueueItem]) -> some View {
        SurfaceCard(padding: 0) {
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    checkinRow(item)
                        .padding(.horizontal, MiraSpacing.medium)
                        .padding(.vertical, MiraSpacing.small)
                    if index + 1 < items.count {
                        Divider().overlay(MiraSurface.hairline)
                    }
                }
            }
        }
    }

    private func checkinRow(_ item: CheckinQueueItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: MiraSpacing.small) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(MiraSemanticColor.gameAccent(for: item.target.game))
                    .frame(width: 3, height: 28)

                VStack(alignment: .leading, spacing: 2) {
                    let gameName = DomainDisplayFormatter.gameName(item.target.game)
                    let title =
                        if let nickname = item.target.roleNickname {
                            "\(gameName) · \(nickname)"
                        } else {
                            "\(gameName) · \(item.accountDisplayName)"
                        }
                    Text(title)
                        .font(.subheadline.weight(.medium))
                    Text(statusSubtitle(for: item))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .miraMonospacedMetric()
                }
                Spacer()
                actionControl(for: item)
            }

            if let status = item.status, status.canResign, let resign = status.resign, let missed = status.missedDays {
                HStack {
                    Text(.checkinMakeupSummary(missed, resign.effectiveRemaining))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .miraMonospacedMetric()
                    Spacer()
                    Button(.checkinMakeupAction) {
                        Task { await viewModel.performResign(item) }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
                .padding(.leading, 15)
            }
        }
    }

    private func statusSubtitle(for item: CheckinQueueItem) -> String {
        let regionText = DomainDisplayFormatter.regionName(item.target.region)
        let detail: String
        switch item.runState {
        case .running:
            detail = String(localized: .checkinStatusRunning)
        case .queued:
            detail = String(localized: .checkinStatusQueued)
        case .needsCaptcha:
            detail = String(localized: .checkinStatusNeedsCaptcha)
        case .failed:
            detail = String(localized: .checkinStatusFailed)
        case .succeeded(let totalDays, _):
            let days = totalDays ?? item.status?.totalSignDays ?? 0
            detail = String(localized: .checkinStatusSignedTotal(days))
        case .idle:
            if let status = item.status {
                detail =
                    status.isSignedToday
                    ? String(localized: .checkinStatusSignedTotal(status.totalSignDays))
                    : String(localized: .checkinStatusUnsignedTotal(status.totalSignDays))
            } else {
                detail = String(localized: .checkinStatusUnsigned)
            }
        }
        return "\(regionText) · \(detail)"
    }

    @ViewBuilder
    private func actionControl(for item: CheckinQueueItem) -> some View {
        switch item.runState {
        case .running, .queued:
            ProgressView()
                .controlSize(.small)
        case .succeeded:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(MiraSemanticColor.success)
        case .needsCaptcha:
            Button(.checkinVerifyAction) {
                Task { await viewModel.runSingleCheckin(item) }
            }
            .buttonStyle(.borderedProminent)
            .tint(MiraSemanticColor.warning)
            .controlSize(.small)
        case .idle, .failed:
            Button(.checkinSingleAction) {
                Task { await viewModel.runSingleCheckin(item) }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    @ViewBuilder
    private var cnMissionsSection: some View {
        let cnSessions = viewModel.sessions.filter { $0.region == .cn }
        if !cnSessions.isEmpty {
            VStack(alignment: .leading, spacing: MiraSpacing.xSmall) {
                Text(.missionsTitle)
                    .font(.headline)
                ForEach(cnSessions) { session in
                    let availability = CNMissionsAvailabilityEvaluator.evaluate(session: session)
                    SurfaceCard {
                        switch availability {
                        case .available:
                            let summary = viewModel.cnMissionSummaries[session.id]
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(session.effectiveDisplayName)
                                        .font(.subheadline.weight(.medium))
                                    if let summary {
                                        Text(
                                            String(
                                                localized: .missionsProgress(
                                                    summary.alreadyReceivedPoints, summary.todayTotalPoints))
                                        )
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .miraMonospacedMetric()
                                    } else {
                                        Text(.missionsSubtitle)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Button(.missionsRunAll) {
                                    Task { await viewModel.runCNMissions(for: session.id) }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .disabled(
                                    summary?.canGetPoints == 0
                                        || viewModel.runningMissionAccountIDs.contains(session.id)
                                )
                            }
                        case .degraded(let reason, _), .unavailable(let reason, _):
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(session.effectiveDisplayName)
                                        .font(.subheadline.weight(.medium))
                                    Text(reason.localizedMessage)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                        }
                    }
                }
            }
        }
    }
}
