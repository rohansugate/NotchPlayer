import AppKit
import NotchPlayerCore

if CommandLine.arguments.contains("--fontcheck") {
    exit(NotchPlayerApp.fontCheck() ? 0 : 1)
}

if CommandLine.arguments.contains("--selftest") {
    // The checks are their own binary, so the command is handed over to it
    // rather than shipping the checks inside the app.
    let bundle = URL(fileURLWithPath: CommandLine.arguments[0])
        .resolvingSymlinksInPath()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
    let candidates = [
        // The checks built beside the app bundle, as the build script does.
        bundle.deletingLastPathComponent()
            .appendingPathComponent("selftest/NotchPlayerChecks"),
        // The checks of the project the app is run from.
        URL(fileURLWithPath: "build/selftest/NotchPlayerChecks"),
    ]
    guard let checks = candidates.first(where: {
        FileManager.default.isExecutableFile(atPath: $0.path)
    }) else {
        print("selftest: build/selftest/NotchPlayerChecks is missing; run scripts/build-app.sh")
        exit(2)
    }
    let process = Process()
    process.executableURL = checks
    try? process.run()
    process.waitUntilExit()
    exit(process.terminationStatus)
}

NotchPlayerApp.run()
