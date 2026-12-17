import Foundation

enum ActResources {
    static let bundle: Bundle = {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return .module }
        // Older SwiftPM accessors look beside the executable or at the original build path.
        // The distributable app always puts its resource bundle in Contents/Resources.
        let url = Bundle.main.resourceURL?.appendingPathComponent("Act_ActCore.bundle", isDirectory: true)
        return url.flatMap(Bundle.init(url:)) ?? .main
    }()
}
