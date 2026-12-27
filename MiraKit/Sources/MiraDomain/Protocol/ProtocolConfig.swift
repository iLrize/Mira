import Foundation

/// 原子绑定的协议版本与签名盐组合：CN 动态 DS1 盐（`K2`/`CN_IOS_DS1`/`LK2`）必须随 `appVersion` 同步轮换，
/// 若版本号与盐失配会直接触发 `-10001` 验签失败。
public struct ProtocolVersionBundle: Sendable, Codable, Equatable, Hashable {
    public let region: AccountRegion
    public let appVersion: String
    /// OS 原生已移除 DS1，此处为 `nil`。
    public let iosDS1Salt: String?
    public let androidDS1Salt: String?
    public let webviewDS1Salt: String?
    public let iosDS2Salt: String
    public let androidDS2Salt: String
    public let h5DS2Salt: String
    public let iosPorteSalt: String
    public let androidPorteSalt: String
    public let porteAppID: String

    public init(
        region: AccountRegion,
        appVersion: String,
        iosDS1Salt: String?,
        androidDS1Salt: String?,
        webviewDS1Salt: String?,
        iosDS2Salt: String,
        androidDS2Salt: String,
        h5DS2Salt: String,
        iosPorteSalt: String,
        androidPorteSalt: String,
        porteAppID: String
    ) {
        self.region = region
        self.appVersion = appVersion
        self.iosDS1Salt = iosDS1Salt
        self.androidDS1Salt = androidDS1Salt
        self.webviewDS1Salt = webviewDS1Salt
        self.iosDS2Salt = iosDS2Salt
        self.androidDS2Salt = androidDS2Salt
        self.h5DS2Salt = h5DS2Salt
        self.iosPorteSalt = iosPorteSalt
        self.androidPorteSalt = androidPorteSalt
        self.porteAppID = porteAppID
    }
}

/// 协议版本、签名盐与常驻名单提供者。
public protocol ProtocolConfigProviding: Sendable {
    var configVersion: String { get async }
    func currentBundle(for region: AccountRegion) async -> ProtocolVersionBundle
    func checkinActID(game: GameID, region: AccountRegion) async -> String?
}

/// 内置协议基线（CN `2.121.0` / OS `4.27.0`）。
public struct BundledProtocolConfig: ProtocolConfigProviding {
    public static let cnBundle = ProtocolVersionBundle(
        region: .cn,
        appVersion: "2.121.0",
        iosDS1Salt: "19639ee2ebad83a070abe5da463d7dcb",
        androidDS1Salt: "7844220d13c4e77bdbe154d95147d8d6",
        webviewDS1Salt: "d07ea534b4de60624e6fdeaab893c2f6",
        iosDS2Salt: "MnaPsJ3cN4HDNGHkJsTJvAbfK6DtvklZ",
        androidDS2Salt: "t0qEgfub6cvueAPgR5m9aQWWVciEer7v",
        h5DS2Salt: "xV8v4Qu54lUKrEYFZkJhB8cuOh9Asafs",
        iosPorteSalt: "ZGqwULimvKdWoTurDHunFjrWJnzsIbfV",
        androidPorteSalt: "JwYDpKvLj6MrMqqYU6jTKF17KNO2PXoS",
        porteAppID: "bll8iq97cem8"
    )

    public static let osBundle = ProtocolVersionBundle(
        region: .os,
        appVersion: "4.27.0",
        iosDS1Salt: nil,
        androidDS1Salt: nil,
        webviewDS1Salt: "rk4xg2hakoi26nljpr099fv9fck1ah10",
        iosDS2Salt: "fynkr8mlaj3y6ifg5c0qebr5fx0uh3uv",
        androidDS2Salt: "okr4obncj8bw5a65hbnn5oo6ixjc3l9w",
        h5DS2Salt: "h4c1d6ywfq5bsbnbhm1bzq7bxzzv6srt",
        iosPorteSalt: "7S1LuNQjuzPCUdIpZwwBM0Gb3tlyvWo6",
        androidPorteSalt: "IZPgfb0dRPtBeLuFkdDznSZ6f4wWt6y2",
        porteAppID: "c9oqaq3s3gu8"
    )

    public init() {}

    public var configVersion: String {
        get async { "bundled-cn-2.121.0-os-4.27.0" }
    }

    public func currentBundle(for region: AccountRegion) async -> ProtocolVersionBundle {
        switch region {
        case .cn: Self.cnBundle
        case .os: Self.osBundle
        }
    }

    public func checkinActID(game: GameID, region: AccountRegion) async -> String? {
        switch (game, region) {
        case (.honkai2, .cn): "e202203291431091"
        case (.honkai2, .os): nil
        case (.honkai3, .cn): "e202306201626331"
        case (.honkai3, .os): "e202110291205111"
        case (.tearsOfThemis, .cn): "e202202251749321"
        case (.tearsOfThemis, .os): "e202202281857121"
        case (.genshin, .cn): "e202311201442471"
        case (.genshin, .os): "e202102251931481"
        case (.starRail, .cn): "e202304121516551"
        case (.starRail, .os): "e202303301540311"
        case (.zzz, .cn): "e202406242138391"
        case (.zzz, .os): "e202406031448091"
        case (.petitPlanet, .cn): "e202611241658231"
        case (.petitPlanet, .os): "e202611201450041"
        }
    }
}
