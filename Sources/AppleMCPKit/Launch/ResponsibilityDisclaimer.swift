import Darwin
import MachO

/// Makes the server responsible for itself in the eyes of macOS privacy controls.
///
/// macOS attributes privacy permissions such as Reminders access to the *responsible* process, which
/// is normally the app that launched this one: Claude, Terminal or another agent. That would mean a
/// separate grant per app, and apps without the right usage text would be denied silently.
///
/// Re-executing in place with responsibility disclaimed makes this binary its own responsible
/// process. The prompt then shows the binary's own embedded Info.plist text, and one grant works
/// whichever app starts it. The process keeps its id and standard streams, and no helper process
/// stays behind.
public enum ResponsibilityDisclaimer {
    private static let marker = "APPLE_MCP_RESPONSIBILITY_DISCLAIMED"

    /// Re-executes the process once with responsibility disclaimed. Returns only when that isn't
    /// possible; the server then carries on with the launching app as the responsible process.
    public static func reexecuteIfNeeded() {
        guard getenv(marker) == nil else { return }
        guard let setDisclaim = loadSetDisclaim(), let path = executablePath() else {
            StandardError.write("Responsibility disclaim is unavailable; privacy prompts will name the launching app.")
            return
        }

        var attributes: posix_spawnattr_t?
        guard posix_spawnattr_init(&attributes) == 0 else { return }
        defer { posix_spawnattr_destroy(&attributes) }
        guard posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETEXEC)) == 0,
            setDisclaim(&attributes, 1) == 0
        else { return }

        setenv(marker, "1", 1)
        // With POSIX_SPAWN_SETEXEC this call replaces the current process and returns only on failure.
        let status = posix_spawn(nil, path, nil, &attributes, CommandLine.unsafeArgv, environ)
        unsetenv(marker)
        StandardError.write("Could not re-execute with responsibility disclaimed (error \(status)); continuing.")
    }

    private typealias SetDisclaim = @convention(c) (UnsafeMutablePointer<posix_spawnattr_t?>, Int32) -> Int32

    /// `responsibility_spawnattrs_setdisclaim` lives in libSystem but has no public header.
    private static func loadSetDisclaim() -> SetDisclaim? {
        let defaultHandle = UnsafeMutableRawPointer(bitPattern: -2)  // RTLD_DEFAULT
        guard let symbol = dlsym(defaultHandle, "responsibility_spawnattrs_setdisclaim") else { return nil }
        return unsafeBitCast(symbol, to: SetDisclaim.self)
    }

    private static func executablePath() -> String? {
        var size: UInt32 = 0
        _ = _NSGetExecutablePath(nil, &size)
        var buffer = [CChar](repeating: 0, count: Int(size))
        guard _NSGetExecutablePath(&buffer, &size) == 0 else { return nil }
        return buffer.withUnsafeBufferPointer { pointer in
            pointer.baseAddress.map { String(cString: $0) }
        }
    }
}
