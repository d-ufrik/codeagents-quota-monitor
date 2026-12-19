// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "codeagents-quota-monitor",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "QuotaMonitorCore",
            targets: ["QuotaMonitorCore"]
        ),
        .executable(
            name: "codeagents-quota-monitor",
            targets: ["CodeAgentsQuotaMonitorApp"]
        )
    ],
    targets: [
        .target(
            name: "QuotaMonitorCore",
            path: "Sources/QuotaMonitorCore"
        ),
        .executableTarget(
            name: "CodeAgentsQuotaMonitorApp",
            dependencies: ["QuotaMonitorCore"],
            path: "Sources/CodeAgentsQuotaMonitorApp"
        ),
        .testTarget(
            name: "QuotaMonitorCoreTests",
            dependencies: ["QuotaMonitorCore"],
            path: "Tests/QuotaMonitorCoreTests"
        )
    ]
)
