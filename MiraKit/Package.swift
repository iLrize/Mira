// swift-tools-version: 6.4
import PackageDescription

/// L0/L1 层保持 nonisolated + Sendable，避免网络、存储与测试代码隐式绑死在主线程；
/// 配合 NonisolatedNonsendingByDefault 减少不必要的线程切换，重计算由调用点显式标 @concurrent。
let coreSettings: [SwiftSetting] = [
    .swiftLanguageMode(.v6),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
]

/// L2/L3 UI 与 Feature 层默认隔离到 MainActor，降低 SwiftUI 视图与状态模型的并发样板代码。
let uiSettings: [SwiftSetting] = [
    .swiftLanguageMode(.v6),
    .defaultIsolation(MainActor.self),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
]

let package = Package(
    name: "MiraKit",
    defaultLocalization: "zh-Hans",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "MiraDomain", targets: ["MiraDomain"]),
        .library(name: "MiraNetwork", targets: ["MiraNetwork"]),
        .library(name: "MiraStorage", targets: ["MiraStorage"]),
        .library(name: "MiraDemo", targets: ["MiraDemo"]),
        .library(name: "MiraUI", targets: ["MiraUI"]),
        .library(name: "MiraAuthDirect", targets: ["MiraAuthDirect"]),
        .library(name: "FeatureAccounts", targets: ["FeatureAccounts"]),
        .library(name: "FeatureCheckin", targets: ["FeatureCheckin"]),
        .library(name: "FeatureGacha", targets: ["FeatureGacha"]),
        .library(name: "FeatureLedger", targets: ["FeatureLedger"]),
        .library(name: "FeatureNotes", targets: ["FeatureNotes"]),
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.0.0")
    ],
    targets: [
        .target(name: "MiraDomain", swiftSettings: coreSettings),
        .target(name: "MiraNetwork", dependencies: ["MiraDomain"], swiftSettings: coreSettings),
        .target(
            name: "MiraStorage",
            dependencies: ["MiraDomain", .product(name: "GRDB", package: "GRDB.swift")],
            swiftSettings: coreSettings
        ),
        .target(
            name: "MiraDemo",
            dependencies: ["MiraDomain"],
            resources: [.process("Resources")],
            swiftSettings: coreSettings
        ),
        .target(
            name: "MiraUI",
            dependencies: ["MiraDomain"],
            resources: [.process("Resources")],
            swiftSettings: uiSettings
        ),
        // 仅 MiraDirect App Target 链接本插件，确保 App Store 构建物理不含账密与纯 HTTP 二验符号。
        .target(
            name: "MiraAuthDirect",
            dependencies: ["MiraDomain", "MiraNetwork", "MiraUI"],
            resources: [.process("Resources")],
            swiftSettings: uiSettings
        ),
        .target(
            name: "FeatureAccounts",
            dependencies: ["MiraDomain", "MiraNetwork", "MiraUI"],
            resources: [.process("Resources")],
            swiftSettings: uiSettings
        ),
        .target(
            name: "FeatureCheckin",
            dependencies: ["MiraDomain", "MiraNetwork", "MiraUI"],
            resources: [.process("Resources")],
            swiftSettings: uiSettings
        ),
        .target(
            name: "FeatureGacha",
            dependencies: ["MiraDomain", "MiraNetwork", "MiraUI"],
            resources: [.process("Resources")],
            swiftSettings: uiSettings
        ),
        .target(
            name: "FeatureLedger",
            dependencies: ["MiraDomain", "MiraNetwork", "MiraUI"],
            resources: [.process("Resources")],
            swiftSettings: uiSettings
        ),
        .target(
            name: "FeatureNotes",
            dependencies: ["MiraDomain", "MiraNetwork", "MiraUI"],
            resources: [.process("Resources")],
            swiftSettings: uiSettings
        ),
        .testTarget(
            name: "MiraDomainTests",
            dependencies: ["MiraDomain"],
            swiftSettings: coreSettings
        ),
        .testTarget(
            name: "MiraStorageTests",
            dependencies: ["MiraDomain", "MiraStorage"],
            swiftSettings: coreSettings
        ),
        .testTarget(
            name: "MiraNetworkTests",
            dependencies: ["MiraDomain", "MiraNetwork", "MiraStorage"],
            swiftSettings: coreSettings
        ),
        .testTarget(
            name: "MiraAuthDirectTests",
            dependencies: ["MiraDomain", "MiraNetwork", "MiraAuthDirect"],
            swiftSettings: coreSettings
        ),
        .testTarget(
            name: "FeatureCheckinTests",
            dependencies: ["MiraDomain", "MiraDemo", "MiraUI", "FeatureCheckin"],
            swiftSettings: coreSettings
        ),
        .testTarget(
            name: "FeatureGachaTests",
            dependencies: ["MiraDomain", "MiraNetwork", "MiraStorage", "MiraDemo", "MiraUI", "FeatureGacha"],
            swiftSettings: coreSettings
        ),
        .testTarget(
            name: "FeatureLedgerTests",
            dependencies: ["MiraDomain", "MiraNetwork", "MiraDemo", "MiraUI", "FeatureLedger"],
            swiftSettings: coreSettings
        ),
        .testTarget(
            name: "FeatureNotesTests",
            dependencies: ["MiraDomain", "MiraNetwork", "MiraDemo", "MiraUI", "FeatureNotes"],
            swiftSettings: coreSettings
        ),
    ]
)
