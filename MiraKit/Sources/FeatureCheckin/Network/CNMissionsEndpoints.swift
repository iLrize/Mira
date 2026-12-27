import Foundation
import MiraDomain
import MiraNetwork

nonisolated enum CNMissionsEndpoints {
    static func missionState() -> EndpointSpec<CNMissionStateDTO> {
        EndpointSpec(
            region: .cn,
            host: .bbs,
            path: "/apihub/sapi/getUserMissionsState",
            method: .get,
            profile: .appNative
        )
    }

    /// 讨论区打卡属 CN 原生 DS2 白名单，需显式覆写为 `.appDS2`。
    static func forumSignIn(gids: String) throws -> EndpointSpec<EmptyDTO> {
        let body = try EndpointSpec<EmptyDTO>.encodeJSONBody(["gids": gids])
        return EndpointSpec(
            region: .cn,
            host: .bbs,
            path: "/apihub/app/api/signIn",
            method: .post,
            bodyData: body,
            profile: .appNative,
            overrides: RequestOverrides(signMode: .appDS2)
        )
    }

    static func forumPostList(forumID: Int, pageSize: Int = 20) -> EndpointSpec<CNForumPostListDTO> {
        EndpointSpec(
            region: .cn,
            host: .bbs,
            path: "/post/api/getForumPostList",
            method: .get,
            queryItems: [
                URLQueryItem(name: "forum_id", value: String(forumID)),
                URLQueryItem(name: "page_size", value: String(pageSize)),
                URLQueryItem(name: "sort_type", value: "1"),
            ],
            profile: .appNative
        )
    }

    static func postDetail(postID: String) -> EndpointSpec<EmptyDTO> {
        EndpointSpec(
            region: .cn,
            host: .bbs,
            path: "/post/api/getPostFull",
            method: .get,
            queryItems: [URLQueryItem(name: "post_id", value: postID)],
            profile: .appNative
        )
    }

    static func sharePost(postID: String) -> EndpointSpec<EmptyDTO> {
        EndpointSpec(
            region: .cn,
            host: .bbs,
            path: "/apihub/api/getShareConf",
            method: .get,
            queryItems: [
                URLQueryItem(name: "entity_type", value: "1"),
                URLQueryItem(name: "entity_id", value: postID),
            ],
            profile: .appNative
        )
    }

    static func upvotePost(postID: String, isCancel: Bool) throws -> EndpointSpec<EmptyDTO> {
        let body = try EndpointSpec<EmptyDTO>.encodeJSONBody(
            CNUpvoteBodyDTO(
                postID: postID,
                isCancel: isCancel,
                upvoteType: "1",
                csmSource: "",
                gameUID: "",
                region: ""
            )
        )
        return EndpointSpec(
            region: .cn,
            host: .bbs,
            path: "/post/api/post/upvote",
            method: .post,
            bodyData: body,
            profile: .appNative
        )
    }
}

nonisolated struct CNMissionStateDTO: Decodable, Sendable {
    let totalPoints: Int
    let todayTotalPoints: Int
    let alreadyReceivedPoints: Int
    let canGetPoints: Int

    enum CodingKeys: String, CodingKey {
        case totalPoints = "total_points"
        case todayTotalPoints = "today_total_points"
        case alreadyReceivedPoints = "already_received_points"
        case canGetPoints = "can_get_points"
    }
}

nonisolated struct CNForumPostListDTO: Decodable, Sendable {
    nonisolated struct Entry: Decodable, Sendable {
        nonisolated struct Post: Decodable, Sendable {
            let postID: String

            enum CodingKeys: String, CodingKey {
                case postID = "post_id"
            }
        }

        let post: Post
    }

    let list: [Entry]
}

private nonisolated struct CNUpvoteBodyDTO: Encodable {
    let postID: String
    let isCancel: Bool
    let upvoteType: String
    let csmSource: String
    let gameUID: String
    let region: String

    enum CodingKeys: String, CodingKey {
        case postID = "post_id"
        case isCancel = "is_cancel"
        case upvoteType = "upvote_type"
        case csmSource = "csm_source"
        case gameUID = "game_uid"
        case region
    }
}
