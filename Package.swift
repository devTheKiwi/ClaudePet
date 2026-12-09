// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ClaudePet",
    platforms: [.macOS(.v13)],
    targets: [
        // 화면과 무관한 순수 로직(설정값 해석 등). 앱과 시험이 함께 쓴다.
        .target(
            name: "ClaudePetCore",
            path: "Sources/ClaudePetCore"
        ),
        .executableTarget(
            name: "ClaudePet",
            dependencies: ["ClaudePetCore"],
            path: "Sources/ClaudePet"
        ),
        .testTarget(
            name: "ClaudePetCoreTests",
            dependencies: ["ClaudePetCore"],
            path: "Tests/ClaudePetCoreTests"
        ),
    ]
)
