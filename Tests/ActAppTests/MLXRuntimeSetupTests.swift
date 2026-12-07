import Foundation
import Testing
@testable import Act

@Suite(.serialized) @MainActor
struct MLXRuntimeSetupTests {
    @Test func existingRuntimeSkipsInstallation() throws {
        let defaults = UserDefaults(suiteName: "ActRuntimeTests-\(UUID().uuidString)")!
        defaults.set("/bin/sh", forKey: "Act.characterMLXExecutable")
        let setup = MLXRuntimeSetup(defaults: defaults, discover: { nil })

        setup.startIfNeeded()

        #expect(setup.executable?.path == "/bin/sh")
        #expect(!setup.isInstalling)
        #expect(!defaults.bool(forKey: "Act.mlxInstallationAttempted"))
    }

    @Test func failedFirstAttemptWaitsForExplicitRetry() async throws {
        let defaults = UserDefaults(suiteName: "ActRuntimeTests-\(UUID().uuidString)")!
        let setup = MLXRuntimeSetup(defaults: defaults, helper: URL(fileURLWithPath: "/missing/act-runtime"), discover: { nil })

        setup.startIfNeeded()
        try await finish(setup)
        setup.startIfNeeded()

        #expect(defaults.bool(forKey: "Act.mlxInstallationAttempted"))
        #expect(setup.failure != nil)
        #expect(!setup.isInstalling)
        #expect(setup.executable == nil)
    }

    @Test func successfulSetupPublishesRuntimeAndSurvivesReopening() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("ActRuntimeTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let helper = directory.appendingPathComponent("installer")
        try Data("""
        #!/bin/sh
        mkdir -p "$1/venv/bin"
        printf '#!/bin/sh\\nexit 0\\n' > "$1/venv/bin/mlx_lm.generate"
        chmod 700 "$1/venv/bin/mlx_lm.generate"
        printf '%s\\n' "$1/venv/bin/mlx_lm.generate"
        """.utf8).write(to: helper)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: helper.path)
        let defaults = UserDefaults(suiteName: "ActRuntimeTests-\(UUID().uuidString)")!
        let setup = MLXRuntimeSetup(defaults: defaults, helper: helper, directory: directory, discover: { nil })

        setup.startIfNeeded()
        try await finish(setup)
        let reopened = MLXRuntimeSetup(defaults: defaults, discover: { nil })
        reopened.startIfNeeded()

        #expect(setup.failure == nil)
        #expect(setup.executable?.path == directory.appendingPathComponent("venv/bin/mlx_lm.generate").path)
        #expect(reopened.executable == setup.executable)
        #expect(!reopened.isInstalling)
    }

    private func finish(_ setup: MLXRuntimeSetup) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while setup.isInstalling && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        #expect(!setup.isInstalling)
    }
}
