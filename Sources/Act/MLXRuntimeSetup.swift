import ActCore
import Foundation

@MainActor
final class MLXRuntimeSetup: ObservableObject {
    static let shared = MLXRuntimeSetup()
    @Published private(set) var isInstalling = false
    @Published private(set) var executable: URL?
    @Published private(set) var failure: String?
    private var task: Task<Void, Never>?
    private let defaults: UserDefaults
    private let helper: URL
    private let discover: () -> URL?
    private let directory: URL

    init(defaults: UserDefaults = .standard, helper: URL? = nil, directory: URL? = nil,
         discover: @escaping () -> URL? = { MLXExtractionConfiguration.discoveredExecutable }) {
        self.defaults = defaults
        self.discover = discover
        self.helper = helper ?? Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/act-runtime")
        self.directory = directory ?? FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Act/Runtime")
    }

    func startIfNeeded() {
        guard !isInstalling else { return }
        if let configured = defaults.string(forKey: "Act.characterMLXExecutable"),
           FileManager.default.isExecutableFile(atPath: configured) {
            executable = URL(fileURLWithPath: configured)
            return
        }
        if let discovered = discover() {
            executable = discovered
            defaults.set(discovered.path, forKey: "Act.characterMLXExecutable")
            return
        }
        if defaults.bool(forKey: "Act.mlxInstallationAttempted") {
            failure = defaults.string(forKey: "Act.mlxInstallationFailure")
                ?? L10n.string("MLX setup did not finish. Retry when you are online.", table: "Characters")
            return
        }
        install()
    }

    func install() {
        guard !isInstalling else { return }
        defaults.set(true, forKey: "Act.mlxInstallationAttempted")
        failure = nil
        defaults.removeObject(forKey: "Act.mlxInstallationFailure")
        isInstalling = true
        task = Task {
            defer { isInstalling = false; task = nil }
            let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("Act-runtime-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: scratch) }
            do {
                let output = try await BackgroundCommand().run(executable: helper, arguments: [directory.path], directory: scratch, timeout: 600)
                let path = output.trimmingCharacters(in: .whitespacesAndNewlines)
                let expected = directory.appendingPathComponent("venv/bin/mlx_lm.generate").path
                guard path == expected, FileManager.default.isExecutableFile(atPath: path) else {
                    throw CharacterSheetError.operation(L10n.string("MLX setup did not return a working runtime.", table: "Characters"))
                }
                // A manual selection made during installation takes precedence.
                if let configured = defaults.string(forKey: "Act.characterMLXExecutable"),
                   FileManager.default.isExecutableFile(atPath: configured) {
                    executable = URL(fileURLWithPath: configured)
                } else {
                    defaults.set(path, forKey: "Act.characterMLXExecutable")
                    executable = URL(fileURLWithPath: path)
                }
            } catch {
                failure = error is CancellationError
                    ? L10n.string("MLX setup cancelled. Retry when you are ready.", table: "Characters")
                    : error.localizedDescription
                defaults.set(failure, forKey: "Act.mlxInstallationFailure")
            }
        }
    }

    func cancel() { task?.cancel() }
}
