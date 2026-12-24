// swift-tools-version:6.1
import PackageDescription

// Every dependency is named by `exact:` or `revision:`; the suite idd-binary-release checks it. There is none yet, so
// the package builds without a network.
let package = Package(
    name: "idd",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "idd", targets: ["idd"])],
    targets: [
        .target(
            name: "CPCRE2",
            exclude: ["LICENCE.md", "UPSTREAM.md"],
            cSettings: [
                .define("HAVE_CONFIG_H"),
                .define("PCRE2_CODE_UNIT_WIDTH", to: "8"),
                .define("SUPPORT_PCRE2_8", to: "1"),
                .define("SUPPORT_UNICODE", to: "1"),
                .define("PCRE2_STATIC"),
                .headerSearchPath("."),
            ]
        ),
        .target(name: "IDDText", dependencies: ["CPCRE2"]),
        // What a program needs from Python's standard library: files, paths, processes, JSON.
        .target(name: "IDDSystem", dependencies: ["IDDText"]),
        .target(name: "IDDSpecChange", dependencies: ["IDDText", "IDDSystem"]),
        .executableTarget(name: "idd", dependencies: ["IDDText", "IDDSystem", "IDDSpecChange"]),
        .testTarget(name: "IDDTextTests", dependencies: ["IDDText"]),
        .testTarget(name: "IDDSystemTests", dependencies: ["IDDText", "IDDSystem"]),
        .testTarget(name: "IDDSpecChangeTests", dependencies: ["IDDText", "IDDSystem", "IDDSpecChange"]),
    ]
)
