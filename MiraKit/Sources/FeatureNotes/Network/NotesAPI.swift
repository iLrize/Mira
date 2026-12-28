import Foundation
import MiraDomain
import MiraNetwork

/// 三游戏实时便笺服务：CN 完整授权默认角色优先走原生 Widget 通道（零风控），否则降级 H5；OS 走 HoYoLAB 小组件通道并自动写入快照缓存。
public nonisolated final class NotesAPI: NotesServing, Sendable {
    private let pipeline: RequestPipeline
    private let snapshotCache: (any NoteSnapshotCaching)?
    private let timeoutSeconds: TimeInterval?

    public init(
        pipeline: RequestPipeline,
        snapshotCache: (any NoteSnapshotCaching)? = nil,
        timeoutSeconds: TimeInterval? = nil
    ) {
        self.pipeline = pipeline
        self.snapshotCache = snapshotCache
        self.timeoutSeconds = timeoutSeconds
    }

    public func fetchNote(for role: GameRole, session: AccountSession) async throws -> GameNoteSnapshot {
        let now = Date()
        let snapshot: GameNoteSnapshot

        switch role.accountRegion {
        case .cn:
            snapshot = try await fetchCNNote(role: role, session: session, now: now)
        case .os:
            snapshot = try await fetchOSNote(role: role, session: session, now: now)
        }

        snapshotCache?.save(snapshot)
        MiraLog.notes.info(
            "Fetched real-time note game=\(role.game.rawValue, privacy: .public) region=\(role.accountRegion.rawValue, privacy: .public) native=\(snapshot.isFromNativeWidget, privacy: .public)"
        )
        return snapshot
    }

    private func fetchCNNote(role: GameRole, session: AccountSession, now: Date) async throws -> GameNoteSnapshot {
        let canUseNativeWidget = session.credentialTier == .fullSToken && role.isChosen
        let auth = RequestAuthContext.account(role.accountID)

        switch role.game {
        case .genshin:
            return try await fetchCNWithNativeFallback(
                game: .genshin,
                canUseNativeWidget: canUseNativeWidget,
                nativeSpec: NotesEndpoints.cnGenshinWidget(timeoutSeconds: timeoutSeconds),
                h5Spec: NotesEndpoints.cnGenshinDailyNote(
                    roleUID: role.uid,
                    server: role.regionCode,
                    timeoutSeconds: timeoutSeconds
                ),
                auth: auth,
                map: { .genshin($0.toDomain(role: role, fetchedAt: now, isNative: $1)) }
            )

        case .starRail:
            return try await fetchCNWithNativeFallback(
                game: .starRail,
                canUseNativeWidget: canUseNativeWidget,
                nativeSpec: NotesEndpoints.cnStarRailWidget(timeoutSeconds: timeoutSeconds),
                h5Spec: NotesEndpoints.cnStarRailNote(
                    roleUID: role.uid,
                    server: role.regionCode,
                    timeoutSeconds: timeoutSeconds
                ),
                auth: auth,
                map: { .starRail($0.toDomain(role: role, fetchedAt: now, isNative: $1)) }
            )

        case .zzz:
            return try await fetchCNWithNativeFallback(
                game: .zzz,
                canUseNativeWidget: canUseNativeWidget,
                nativeSpec: NotesEndpoints.cnZZZWidget(timeoutSeconds: timeoutSeconds),
                h5Spec: NotesEndpoints.cnZZZNote(
                    roleUID: role.uid,
                    server: role.regionCode,
                    timeoutSeconds: timeoutSeconds
                ),
                auth: auth,
                map: { .zzz($0.toDomain(role: role, fetchedAt: now, isNative: $1)) }
            )

        default:
            throw MiraError.noGameRole
        }
    }

    private func fetchCNWithNativeFallback<DTO: Decodable & Sendable>(
        game: GameID,
        canUseNativeWidget: Bool,
        nativeSpec: EndpointSpec<DTO>,
        h5Spec: EndpointSpec<DTO>,
        auth: RequestAuthContext,
        map: (DTO, Bool) -> GameNoteSnapshot
    ) async throws -> GameNoteSnapshot {
        if canUseNativeWidget {
            do {
                let dto = try await pipeline.execute(nativeSpec, auth: auth)
                return map(dto, true)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                MiraLog.notes.notice(
                    "CN \(game.rawValue, privacy: .public) native widget failed, falling back to H5 note: \(error.localizedDescription, privacy: .public)"
                )
            }
        }
        let dto = try await pipeline.execute(h5Spec, auth: auth)
        return map(dto, false)
    }

    private func fetchOSNote(role: GameRole, session: AccountSession, now: Date) async throws -> GameNoteSnapshot {
        let authMode: AuthMode = session.credentialTier == .fullSToken ? .appSToken : .webCookie
        let auth = RequestAuthContext.account(role.accountID)

        switch role.game {
        case .genshin:
            let dto = try await pipeline.execute(
                NotesEndpoints.osGenshinWidgetV2(authMode: authMode, timeoutSeconds: timeoutSeconds),
                auth: auth
            )
            return .genshin(dto.toDomain(role: role, fetchedAt: now))

        case .starRail:
            let dto = try await pipeline.execute(
                NotesEndpoints.osStarRailWidget(authMode: authMode, timeoutSeconds: timeoutSeconds),
                auth: auth
            )
            return .starRail(dto.toDomain(role: role, fetchedAt: now))

        case .zzz:
            let dto = try await pipeline.execute(
                NotesEndpoints.osZZZWidget(authMode: authMode, timeoutSeconds: timeoutSeconds),
                auth: auth
            )
            return .zzz(dto.toDomain(role: role, fetchedAt: now, isNative: true))

        default:
            throw MiraError.noGameRole
        }
    }
}
