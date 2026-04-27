// swift-tools-version:5.10
import PackageDescription

// Architecture note:
//   • SoundTempleCore — the audio engine library (DSP, capture sources, output,
//     real-time primitives). Builds anywhere with the Swift toolchain.
//   • SoundTempleSelfTest — runnable engine self-test. Builds & runs without Xcode.
//   • SoundTempleApp — the SwiftUI app. Source lives in App/ but is NOT in the
//     default products list because Swift Package Manager + CommandLineTools-only
//     can't link SwiftUICore. To run the app: open this folder in Xcode (which
//     handles the SwiftUI link automatically) and use the SoundTemple scheme,
//     OR uncomment the App target below if you have full Xcode installed.

let package = Package(
    name: "SoundTemple",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "SoundTempleCore", targets: ["SoundTempleCore"]),
        .executable(name: "SoundTempleSelfTest", targets: ["SoundTempleSelfTest"]),
        // .executable(name: "SoundTemple", targets: ["SoundTempleApp"]),  // Requires Xcode
    ],
    dependencies: [],
    targets: [
        .target(
            name: "SoundTempleCore",
            path: "SoundTemple",
            exclude: ["Audio/RealTime/README.md"]
        ),
        .executableTarget(
            name: "SoundTempleSelfTest",
            dependencies: ["SoundTempleCore"],
            path: "SelfTest"
        ),
        // SwiftUI app target — only buildable with full Xcode (CLT can't link SwiftUICore)
        .executableTarget(
            name: "SoundTempleApp",
            dependencies: ["SoundTempleCore"],
            path: "App"
        ),
    ]
)
