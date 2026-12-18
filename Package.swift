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
            url: "https://github.com/almedia-tm/ios-sdk/releases/download/2.0.1/AlmediaSDK.xcframework.zip",
            checksum: "be60bb07486c95e6e510f9e7c26d2e20be56df87f16049970bf923e95b32b60d"
        )
    ]
)
