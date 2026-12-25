// swift-tools-version: 5.9
import PackageDescription

// Written by sTwin's release. Documentation: https://open.superroute.ca/developer/stwin
let package = Package(
    name: "STwin",
    platforms: [.macOS(.v13), .iOS(.v16)],
    products: [.library(name: "STwin", targets: ["STwin"])],
    targets: [
        .target(
            name: "STwin",
            resources: [.copy("renderer.js"), .copy("three.LICENSE")])
    ]
)
