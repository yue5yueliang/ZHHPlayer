// swift-tools-version:5.5
import PackageDescription

let package = Package(
    name: "ZHHPlayer",
    platforms: [
        .iOS(.v15)
    ],
    products: [
        .library(name: "ZHHPlayer", targets: ["ZHHPlayer"])
    ],
    targets: [
        .target(
            name: "ZHHPlayer",
            path: "ZHHPlayer",
            sources: ["Classes"],
            resources: [
                .process("Assets"),
                .copy("PrivacyInfo.xcprivacy")
            ]
        )
    ]
)
