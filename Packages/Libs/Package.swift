// swift-tools-version: 5.9
import PackageDescription

// Ba thư viện dựng sẵn, gom vào một gói để khỏi phải tải cả lịch sử của từng repo:
// sherpa-onnx 2.0.4 và onnxruntime 1.28.2 (nghe tiếng ra chữ), TDLib 1.8.71 (Telegram).
let package = Package(
    name: "Libs",
    platforms: [.iOS(.v17)],
    products: [.library(name: "Libs", targets: ["Libs"])],
    targets: [
        .binaryTarget(
            name: "SherpaOnnxC",
            url: "https://github.com/k2-fsa/sherpa-onnx/releases/download/xcframework/sherpa-onnx-v2.0.4-ios-static.xcframework.zip",
            checksum: "4a4e58ea56acfb240003cb2fcf15c88117b3afbc75e779ab7fa12c7a005c8979"
        ),
        .binaryTarget(
            name: "OnnxRuntime",
            url: "https://github.com/csukuangfj/onnxruntime-libs/releases/download/v1.28.2/onnxruntime-ios-static-xcframework-1.28.2.xcframework.zip",
            checksum: "2c2299acbb461d26d4bac4bc85985d40e7c7177ed6072703ae0846d88b0b4599"
        ),
        .binaryTarget(
            name: "TDLibFramework",
            url: "https://github.com/Swiftgram/TDLibFramework/releases/download/1.8.71-96f502d3/TDLibFramework.zip",
            checksum: "f5e7e8f6345ede186ceaf7881cc4f06955d3344e819e76f4179a142d2a7eb131"
        ),
        .target(
            name: "Libs",
            dependencies: ["SherpaOnnxC", "OnnxRuntime", "TDLibFramework"],
            linkerSettings: [
                .linkedFramework("CoreML"), .linkedFramework("Foundation"), .linkedFramework("Accelerate"),
                .linkedLibrary("c++"), .linkedLibrary("z"),
            ]
        ),
    ]
)
