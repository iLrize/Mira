import Foundation
import MiraDomain
import MiraNetwork

/// CN 米游社讨论区打卡与米游币任务服务（需 `fullSToken`）。
public nonisolated final class CNMissionsAPI: CNMissionsServing, Sendable {
    private let pipeline: RequestPipeline

    public init(pipeline: RequestPipeline) {
        self.pipeline = pipeline
    }

    public func fetchSummary(accountID: UUID) async throws -> CNMissionSummary {
        let dto = try await pipeline.execute(CNMissionsEndpoints.missionState(), auth: .account(accountID))
        return CNMissionSummary(
            totalPoints: dto.totalPoints,
            todayTotalPoints: dto.todayTotalPoints,
            alreadyReceivedPoints: dto.alreadyReceivedPoints,
            canGetPoints: dto.canGetPoints
        )
    }

    public func runDailyMissions(
        accountID: UUID,
        forumID: Int,
        gids: String,
        cancelUpvoteAfter: Bool
    ) async throws -> CNMissionSummary {
        let initial = try await fetchSummary(accountID: accountID)
        guard initial.canGetPoints > 0 else {
            return initial
        }

        let signSpec = try CNMissionsEndpoints.forumSignIn(gids: gids)
        _ = try? await pipeline.execute(signSpec, auth: .account(accountID))

        let posts = try await pipeline.execute(
            CNMissionsEndpoints.forumPostList(forumID: forumID),
            auth: .account(accountID)
        ).list.prefix(5)

        for (index, item) in posts.enumerated() {
            try Task.checkCancellation()
            let postID = item.post.postID

            if index < 3 {
                _ = try await pipeline.execute(
                    CNMissionsEndpoints.postDetail(postID: postID), auth: .account(accountID))
                try await Task.sleep(for: .milliseconds(900))
            }

            let upvoteSpec = try CNMissionsEndpoints.upvotePost(postID: postID, isCancel: false)
            _ = try await pipeline.execute(upvoteSpec, auth: .account(accountID))

            if cancelUpvoteAfter {
                try await Task.sleep(for: .milliseconds(1_000))
                let cancelSpec = try CNMissionsEndpoints.upvotePost(postID: postID, isCancel: true)
                _ = try await pipeline.execute(cancelSpec, auth: .account(accountID))
            }

            if index == 0 {
                _ = try await pipeline.execute(CNMissionsEndpoints.sharePost(postID: postID), auth: .account(accountID))
            }
            try await Task.sleep(for: .milliseconds(900))
        }

        return try await fetchSummary(accountID: accountID)
    }
}
