import Foundation

/// What the user asked the binary to do.
public enum LaunchCommand: Equatable, Sendable {
    /// Run the MCP server over stdio. This is what MCP clients launch.
    case serve
    /// Ask macOS for the server's privacy permission now, from a terminal.
    case authorize
    case version
    case help
    case unknown(String)

    public init(arguments: some Collection<String>) {
        guard let first = arguments.first else {
            self = .serve
            return
        }
        switch first {
        case "serve": self = .serve
        case "authorize": self = .authorize
        case "--version", "-v", "version": self = .version
        case "--help", "-h", "help": self = .help
        default: self = .unknown(first)
        }
    }
}

/// The command-line front end every server binary shares.
public struct ServerLauncher: Sendable {
    private let name: String
    private let version: String
    private let summary: String
    private let authorize: @Sendable () async throws -> String
    private let serve: @Sendable () async throws -> Void

    /// - Parameters:
    ///   - authorize: Requests the server's privacy permission and returns a status line for the user.
    ///   - serve: Runs the MCP server until the client disconnects.
    public init(
        name: String,
        version: String,
        summary: String,
        authorize: @escaping @Sendable () async throws -> String,
        serve: @escaping @Sendable () async throws -> Void
    ) {
        self.name = name
        self.version = version
        self.summary = summary
        self.authorize = authorize
        self.serve = serve
    }

    /// Runs the command in `arguments` (including the program name) and returns the exit status.
    public func run(arguments: [String]) async -> Int32 {
        switch LaunchCommand(arguments: arguments.dropFirst()) {
        case .serve:
            do {
                try await serve()
                return EXIT_SUCCESS
            } catch {
                StandardError.write("\(name) stopped: \(StandardError.describe(error))")
                return EXIT_FAILURE
            }
        case .authorize:
            do {
                print(try await authorize())
                return EXIT_SUCCESS
            } catch {
                StandardError.write(StandardError.describe(error))
                return EXIT_FAILURE
            }
        case .version:
            print("\(name) \(version)")
            return EXIT_SUCCESS
        case .help:
            print(usage)
            return EXIT_SUCCESS
        case .unknown(let argument):
            StandardError.write("Unknown argument '\(argument)'.\n\n\(usage)")
            return 64  // EX_USAGE
        }
    }

    private var usage: String {
        """
        \(name) \(version): \(summary)

        Usage:
          \(name)              Run the MCP server over stdio (MCP clients launch it this way).
          \(name) authorize    Ask macOS for access now. Run this once after installing.
          \(name) --version    Print the version.
          \(name) --help       Show this help.
        """
    }
}
