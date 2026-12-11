// swift-tools-version: 6.0

import PackageDescription

/// Embeds a server's Info.plist into its executable so macOS can show a privacy prompt
/// (and remember the grant) for the binary itself rather than for the app that launched it.
func embeddedInfoPlist(for executable: String) -> [LinkerSetting] {
    let plist = "\(Context.packageDirectory)/Sources/\(executable)/Info.plist"
    return [
        .unsafeFlags(["-Xlinker", "-sectcreate", "-Xlinker", "__TEXT", "-Xlinker", "__info_plist", "-Xlinker", plist])
    ]
}

let strictSettings: [SwiftSetting] = [
    .enableUpcomingFeature("ExistentialAny")
]

let package = Package(
    name: "apple-mcp",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "reminders-mcp", targets: ["reminders-mcp"])
    ],
    targets: [
        // MARK: Shared

        .target(
            name: "MCPCore",
            swiftSettings: strictSettings
        ),
        .target(
            name: "AppleMCPKit",
            swiftSettings: strictSettings
        ),

        // MARK: Reminders

        .target(
            name: "RemindersCore",
            dependencies: ["AppleMCPKit"],
            swiftSettings: strictSettings,
            linkerSettings: [.linkedFramework("EventKit")]
        ),
        .target(
            name: "RemindersMCP",
            dependencies: ["MCPCore", "AppleMCPKit", "RemindersCore"],
            swiftSettings: strictSettings
        ),
        .executableTarget(
            name: "reminders-mcp",
            dependencies: ["MCPCore", "AppleMCPKit", "RemindersCore", "RemindersMCP"],
            exclude: ["Info.plist"],
            swiftSettings: strictSettings,
            linkerSettings: embeddedInfoPlist(for: "reminders-mcp")
        ),

        // MARK: Tests

        .testTarget(name: "MCPCoreTests", dependencies: ["MCPCore"]),
        .testTarget(name: "AppleMCPKitTests", dependencies: ["AppleMCPKit"]),
        .testTarget(name: "RemindersCoreTests", dependencies: ["RemindersCore", "AppleMCPKit"]),
        .testTarget(
            name: "RemindersMCPTests", dependencies: ["RemindersMCP", "RemindersCore", "AppleMCPKit", "MCPCore"]),
    ],
    swiftLanguageModes: [.v6]
)
