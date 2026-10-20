// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DesktopPet",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "DesktopPetApp", targets: ["DesktopPetApp"])],
    targets: [
        .target(name: "DesktopPetCore"),
        .executableTarget(name: "DesktopPetApp", dependencies: ["DesktopPetCore"]),
        .testTarget(name: "DesktopPetCoreTests", dependencies: ["DesktopPetCore"])
    ]
)
