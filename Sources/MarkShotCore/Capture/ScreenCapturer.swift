import Foundation

public protocol ProcessRunning: Sendable {
    func run(_ executable: URL, _ arguments: [String]) async throws -> Int32
}

public struct SystemProcessRunner: ProcessRunning {
    public init() {}

    public func run(_ executable: URL, _ arguments: [String]) async throws -> Int32 {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = executable
            process.arguments = arguments
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
            do {
                try process.run()
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }
}

public enum CaptureError: Error, Equatable {
    case failed(exitCode: Int32)
}

public struct ScreenCapturer: Sendable {
    private let runner: ProcessRunning
    private let directory: URL

    public init(runner: ProcessRunning = SystemProcessRunner(),
                directory: URL = FileManager.default.temporaryDirectory) {
        self.runner = runner
        self.directory = directory
    }

    /// Returns the captured PNG, or nil if the user cancelled. `display`: see `CaptureMode.arguments`.
    /// A Full Screen capture of a `display` that writes nothing (a number `screencapture` doesn't know) is
    /// retried once on the main display, so it never fails silently; Full Screen can't be cancelled.
    public func capture(_ mode: CaptureMode, display: Int? = nil) async throws -> URL? {
        let output = directory.appendingPathComponent("\(TempCaptures.prefix)\(UUID().uuidString).png")
        let code = try await runner.run(URL(fileURLWithPath: "/usr/sbin/screencapture"),
                                        mode.arguments(output: output, display: display))
        if FileManager.default.fileExists(atPath: output.path) { return output }
        if mode == .fullScreen, display != nil { return try await capture(mode, display: nil) }
        if code == 0 || code == 1 { return nil }
        throw CaptureError.failed(exitCode: code)
    }
}
