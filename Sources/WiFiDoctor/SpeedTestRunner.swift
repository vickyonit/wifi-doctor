import Foundation
import WiFiDoctorCore

/// Runs macOS's built-in speed test. It talks to Apple's test servers, nothing else.
enum SpeedTestRunner {
    static func run() async throws -> SpeedResult {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/networkQuality")
                // -s: download then upload, one at a time, for cleaner numbers. -c: JSON.
                process.arguments = ["-s", "-c"]
                let out = Pipe()
                process.standardOutput = out
                process.standardError = FileHandle.nullDevice
                do {
                    try process.run()
                    let data = out.fileHandleForReading.readDataToEndOfFile()
                    process.waitUntilExit()
                    continuation.resume(with: Result { try SpeedTestParser.parse(data) })
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}
