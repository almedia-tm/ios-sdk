// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "AlmediaSDK",
    platforms: [
        .iOS(.v13)
    ],
    products: [
        .library(name: "AlmediaSDK", targets: ["AlmediaSDK"])
    ],
    targets: [
        .binaryTarget(
            name: "AlmediaSDK",
            url: "https://github.com/almedia-tm/ios-sdk/releases/download/2.0.0/AlmediaSDK.xcframework.zip",
            checksum: "55ce13eb55992e1137b93e5ec6140a6fc150878844e89c12672126ddcac39ba0"
        )
    ]
)
