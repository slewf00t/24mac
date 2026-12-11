// 24mac.app: a front end for the 24mac kit (setup.sh / play.sh), for people who don't use Terminal.
// It lives inside the kit folder and finds setup.sh, play.sh and engine/ next to itself.
// Build: see build-app.sh. Swift 6 toolchain, Swift 5 language mode, macOS 14+.
import AppKit
import CryptoKit
import SwiftUI

// MARK: - The kit folder

enum Kit {
    /// The folder 24mac.app is in.
    /// The folder 24mac.app is in. If macOS runs the app from a hidden copy (App Translocation, for
    /// downloaded files that are still quarantined), this is the real folder, not the hidden one.
    static let dir: URL = (Translocation.originalURL(of: Bundle.main.bundleURL) ?? Bundle.main.bundleURL)
        .deletingLastPathComponent()
    static var isTranslocated: Bool { Bundle.main.bundleURL.path.contains("/AppTranslocation/") }
    static func path(_ p: String) -> String { dir.appendingPathComponent(p).path }
    static var setupScript: String { path("setup.sh") }
    static var playScript: String { path("play.sh") }
    static var eboot: String { path("eboot.app/Contents/MacOS/eboot") }
    static var setupLog: String { path("setup.log") }
    static var logsDir: String { path("logs") }
    static var isComplete: Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: setupScript) && fm.fileExists(atPath: playScript)
            && fm.fileExists(atPath: path("engine/bin/ps4-recomp"))
    }
    static var version: String {
        ((try? String(contentsOfFile: path("VERSION"), encoding: .utf8)) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
    /// The game folder setup.sh built from (.game-folder), if any.
    static var savedGameFolder: String? {
        guard let s = try? String(contentsOfFile: path(".game-folder"), encoding: .utf8) else { return nil }
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
    static var isBuilt: Bool { FileManager.default.isExecutableFile(atPath: eboot) }
    static var hasHomebrew: Bool {
        ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"].contains { FileManager.default.isExecutableFile(atPath: $0) }
    }
}

// MARK: - App Translocation

/// macOS runs a quarantined app (downloaded or copied from a download, not yet moved by Finder) from a
/// hidden read-only copy under /private/var/folders/.../AppTranslocation/. 24mac then can't see the kit
/// files next to it. Security.framework can tell us the real location (these functions are public C
/// symbols without a header, so they are looked up at run time).
enum Translocation {
    private typealias IsFn = @convention(c) (CFURL, UnsafeMutablePointer<Bool>, UnsafeMutablePointer<Unmanaged<CFError>?>?) -> Bool
    private typealias OrigFn = @convention(c) (CFURL, UnsafeMutablePointer<Unmanaged<CFError>?>?) -> Unmanaged<CFURL>?
    private static let lib = dlopen("/System/Library/Frameworks/Security.framework/Security", RTLD_LAZY)

    static func originalURL(of url: URL) -> URL? {
        guard let lib, let isSym = dlsym(lib, "SecTranslocateIsTranslocatedURL"),
              let origSym = dlsym(lib, "SecTranslocateCreateOriginalPathForURL") else { return nil }
        let isFn = unsafeBitCast(isSym, to: IsFn.self)
        let origFn = unsafeBitCast(origSym, to: OrigFn.self)
        var translocated = false
        guard isFn(url as CFURL, &translocated, nil), translocated,
              let orig = origFn(url as CFURL, nil)?.takeRetainedValue() else { return nil }
        return orig as URL
    }

    /// If we run from a hidden copy: clear the quarantine mark on the real 24mac folder (setup.sh does
    /// the same) and reopen the app from there. Returns true if a relaunch was started (then quit).
    static func relaunchFromRealFolderIfNeeded() -> Bool {
        guard Kit.isTranslocated, let real = originalURL(of: Bundle.main.bundleURL) else { return false }
        let kit = real.deletingLastPathComponent().path
        run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", kit])
        // only relaunch when the mark is really gone, or macOS would translocate it again (a loop)
        guard getxattr(real.path, "com.apple.quarantine", nil, 0, 0, 0) < 0 else { return false }
        var args = ["-n", real.path]
        let mine = Array(CommandLine.arguments.dropFirst())
        if !mine.isEmpty { args += ["--args"] + mine }
        run("/usr/bin/open", args)
        return true
    }

    private static func run(_ exe: String, _ args: [String]) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run(); p.waitUntilExit() } catch {}
    }
}

/// APP_VER from <folder>/sce_sys/param.sfo (same parser as setup.sh).
func appVersion(of folder: String) -> String? {
    guard let d = FileManager.default.contents(atPath: folder + "/sce_sys/param.sfo"), d.count >= 20 else { return nil }
    let b = [UInt8](d)
    func u16(_ o: Int) -> Int { o + 2 <= b.count ? Int(b[o]) | Int(b[o + 1]) << 8 : 0 }
    func u32(_ o: Int) -> Int { o + 4 <= b.count ? Int(b[o]) | Int(b[o + 1]) << 8 | Int(b[o + 2]) << 16 | Int(b[o + 3]) << 24 : 0 }
    let kt = u32(8), dt = u32(12), n = u32(16)
    for i in 0..<min(n, 4096) {
        let e = 20 + 16 * i
        guard e + 16 <= b.count else { break }
        let ko = u16(e), ln = u32(e + 4), dof = u32(e + 12)
        var k = kt + ko, key = [UInt8]()
        while k < b.count, b[k] != 0 { key.append(b[k]); k += 1 }
        if String(decoding: key, as: UTF8.self) == "APP_VER" {
            let s = dt + dof
            guard s >= 0, s + ln <= b.count else { return nil }
            return String(decoding: b[s..<s + ln].filter { $0 != 0 }, as: UTF8.self)
        }
    }
    return nil
}

func gameIsRunning() -> Bool {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
    p.arguments = ["-f", "MacOS/eboot$"]
    p.standardOutput = FileHandle.nullDevice
    p.standardError = FileHandle.nullDevice
    do { try p.run() } catch { return false }
    p.waitUntilExit()
    return p.terminationStatus == 0
}

// MARK: - Updates

/// latest.json, uploaded with every GitHub release next to the zip:
/// {"version": "0.2", "notes": "...", "url": "https://github.com/OWNER/REPO/releases/download/v0.2/24mac-v0.2.zip",
///  "sha256": "<64 hex>", "size": 51118777, "signature": "<base64 Ed25519>"}
/// The signature is made on the maintainer's Mac (kit/signing, never shipped) over the version and the zip's
/// SHA-256, so a changed latest.json or zip is refused even if the GitHub account is taken over.
struct UpdateInfo: Decodable {
    let version: String
    let notes: String?
    let url: String
    let sha256: String
    let size: Int64?
    let signature: String?
    /// Fingerprint of the release's engine (Updates.engineID); nil in releases before 0.2.1.
    let engine: String?
    /// True when the update changes only the app, so the game needs no rebuild.
    var appOnly: Bool { engine != nil && engine == Updates.engineBuilt && engine == Updates.installedEngine }

    static let publicKey = "K6TLy/CW5OhIHeXCpgIZokb5w6Ld2xsxeOWCoQJ3aRU="
    var isSigned: Bool {
        guard let sig = signature.flatMap({ Data(base64Encoded: $0) }),
              let raw = Data(base64Encoded: UpdateInfo.publicKey),
              let key = try? Curve25519.Signing.PublicKey(rawRepresentation: raw),
              sha256.range(of: "^[0-9a-fA-F]{64}$", options: .regularExpression) != nil else { return false }
        let msg = Data("24mac update v1\n\(version)\n\(sha256.lowercased())\n".utf8)
        return key.isValidSignature(sig, for: msg)
    }
}

enum Updates {
    /// "owner/repo" from the kit's UPDATE_SOURCE file; nil turns updates off.
    static var source: String? {
        let s = ((try? String(contentsOfFile: Kit.path("UPDATE_SOURCE"), encoding: .utf8)) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return s.range(of: #"^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$"#, options: .regularExpression) != nil ? s : nil
    }
    /// Testing aid: 24mac.app --args --update-base http://127.0.0.1:8765/ (localhost only).
    static var testBase: String? {
        let a = CommandLine.arguments
        guard let i = a.firstIndex(of: "--update-base"), i + 1 < a.count,
              let u = URL(string: a[i + 1]), ["127.0.0.1", "localhost"].contains(u.host ?? "") else { return nil }
        return a[i + 1].hasSuffix("/") ? a[i + 1] : a[i + 1] + "/"
    }
    static var enabled: Bool { testBase != nil || source != nil }
    static var manifestURL: URL? {
        if let b = testBase { return URL(string: b + "latest.json") }
        guard let s = source else { return nil }
        return URL(string: "https://github.com/\(s)/releases/latest/download/latest.json")
    }
    /// Downloads are only taken from this project's own releases.
    static func allowed(_ url: URL) -> Bool {
        if let b = testBase { return url.absoluteString.hasPrefix(b) }
        guard let s = source else { return false }
        return url.absoluteString.hasPrefix("https://github.com/\(s)/releases/download/")
    }
    /// How a version is shown: releases are named by date, "YY.MM.DD rN" (VERSION and latest.json
    /// hold "YY.MM.DD.N", so every launcher, old ones included, compares them as numbers).
    static func shown(_ v: String) -> String {
        let p = v.split(separator: ".")
        guard p.count == 4, p.allSatisfy({ Int($0) != nil }) else { return v }
        return "\(p[0]).\(p[1]).\(p[2]) r\(p[3])"
    }
    static func isNewer(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
            if p != q { return p > q }
        }
        return false
    }
    /// Fingerprint of the engine (engine/ and the source archives in source/; not the app, not the docs).
    /// make-release.sh computes the same value for latest.json's "engine". When the engine that built the
    /// game (.engine-built) is the one installed, an update was app-only and the game needs no rebuild.
    static func engineID() -> String? {
        let fm = FileManager.default
        var files: [String] = []
        if let e = fm.enumerator(atPath: Kit.path("engine")) {
            while let rel = e.nextObject() as? String {
                if (rel as NSString).lastPathComponent.hasPrefix(".") { e.skipDescendants(); continue } // .DS_Store etc.
                if (e.fileAttributes?[.type] as? FileAttributeType) == .typeRegular { files.append("engine/" + rel) }
            }
        }
        guard !files.isEmpty else { return nil }
        for name in (try? fm.contentsOfDirectory(atPath: Kit.path("source"))) ?? [] where !name.hasSuffix(".txt") && !name.hasPrefix(".") {
            if let a = try? fm.attributesOfItem(atPath: Kit.path("source/" + name)),
               (a[.type] as? FileAttributeType) == .typeRegular { files.append("source/" + name) }
        }
        files.sort { Array($0.utf8).lexicographicallyPrecedes(Array($1.utf8)) }
        var list = ""
        for f in files {
            guard let h = sha256(of: URL(fileURLWithPath: Kit.path(f))) else { return nil }
            list += "\(f) \(h)\n"
        }
        return SHA256.hash(data: Data(list.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    /// engineID() of the installed kit, computed once (the engine only changes through an update, which relaunches).
    static let installedEngine: String? = engineID()
    /// The engine of 24mac 0.2, the last version that didn't record .engine-built.
    static let engineID_0_2 = "58a172cdf40f1d1f3d2d0071e954adab15ea990d29d8dbc5a4a0ef5465e5374a"
    static var engineBuiltFile: String { Kit.path(".engine-built") }
    /// The engine the current game build was made with.
    static var engineBuilt: String? {
        if let s = try? String(contentsOfFile: engineBuiltFile, encoding: .utf8) {
            return s.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        // built by 24mac 0.2, which had only its own engine
        return Kit.isBuilt ? engineID_0_2 : nil
    }
    static var stagingDir: String { Kit.path(".update") }
    static var rebuildMarker: String { Kit.path(".update-rebuild") }
    /// What an update replaces. Everything else (eboot.app, build/, logs/, .game-folder, data/ with the saves) stays.
    static let kitItems = ["engine", "source", "setup.sh", "play.sh", "Play 24mac.command", "README.txt",
                           "VERSION", "UPDATE_SOURCE", "24mac.app"]

    static func sha256(of url: URL) -> String? {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        var hasher = SHA256()
        while let d = try? h.read(upToCount: 1 << 20), !d.isEmpty { hasher.update(data: d) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func run(_ exe: String, _ args: [String]) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return -1 }
        p.waitUntilExit()
        return p.terminationStatus
    }

    struct InstallError: LocalizedError {
        let errorDescription: String?
        init(_ s: String) { errorDescription = s }
    }

    /// Unpacks the verified zip and swaps the kit's files for the new ones. On any error the old files
    /// are put back. Then leaves a marker so the relaunched app rebuilds the game.
    static func install(zip: URL, version: String) throws {
        let fm = FileManager.default
        try? fm.removeItem(atPath: stagingDir)
        let newDir = stagingDir + "/new", oldDir = stagingDir + "/old"
        try fm.createDirectory(atPath: newDir, withIntermediateDirectories: true)
        try fm.createDirectory(atPath: oldDir, withIntermediateDirectories: true)
        guard run("/usr/bin/ditto", ["-x", "-k", zip.path, newDir]) == 0 else { throw InstallError("Could not unpack the update.") }
        // the zip holds one folder (24mac/); use the one that has setup.sh in it
        var top = newDir
        if !fm.fileExists(atPath: top + "/setup.sh"),
           let sub = (try? fm.contentsOfDirectory(atPath: newDir))?.first(where: { fm.fileExists(atPath: newDir + "/" + $0 + "/setup.sh") }) {
            top = newDir + "/" + sub
        }
        let ver = ((try? String(contentsOfFile: top + "/VERSION", encoding: .utf8)) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard fm.isExecutableFile(atPath: top + "/24mac.app/Contents/MacOS/24mac"),
              fm.isExecutableFile(atPath: top + "/engine/bin/ps4-recomp"),
              fm.fileExists(atPath: top + "/setup.sh"), ver == version else {
            throw InstallError("The update is incomplete (expected 24mac \(version), found \(ver.isEmpty ? "nothing" : ver)).")
        }
        _ = run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", top])
        var moved: [String] = []
        do {
            for name in kitItems where fm.fileExists(atPath: top + "/" + name) {
                let cur = Kit.path(name)
                if fm.fileExists(atPath: cur) { try fm.moveItem(atPath: cur, toPath: oldDir + "/" + name) }
                try fm.moveItem(atPath: top + "/" + name, toPath: cur)
                moved.append(name)
            }
        } catch {
            for name in moved.reversed() {
                try? fm.removeItem(atPath: Kit.path(name))
                try? fm.moveItem(atPath: oldDir + "/" + name, toPath: Kit.path(name))
            }
            if let name = kitItems.first(where: { !moved.contains($0) && fm.fileExists(atPath: oldDir + "/" + $0) }) {
                try? fm.moveItem(atPath: oldDir + "/" + name, toPath: Kit.path(name))
            }
            throw InstallError("Could not install the update (\(error.localizedDescription)). Nothing was changed.")
        }
        // the launcher's old name (before 0.2)
        if fm.fileExists(atPath: Kit.path("Play NHL 24.command")) {
            try? fm.moveItem(atPath: Kit.path("Play NHL 24.command"), toPath: oldDir + "/Play NHL 24.command")
        }
        try? version.write(toFile: rebuildMarker, atomically: true, encoding: .utf8)
    }
}

/// Downloads one file with progress, into `dest`.
final class Downloader: NSObject, URLSessionDownloadDelegate {
    private let dest: URL
    private let onProgress: (Double) -> Void
    private var cont: CheckedContinuation<URL, Error>?
    private var result: Result<URL, Error>?

    init(dest: URL, onProgress: @escaping (Double) -> Void) {
        self.dest = dest
        self.onProgress = onProgress
    }

    func download(_ url: URL) async throws -> URL {
        let session = URLSession(configuration: .ephemeral, delegate: self, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        return try await withCheckedThrowingContinuation { c in
            cont = c
            session.downloadTask(with: url).resume()
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        if totalBytesExpectedToWrite > 0 { onProgress(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)) }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let code = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { result = .failure(Updates.InstallError("The download failed (HTTP \(code)).")); return }
        do {
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.moveItem(at: location, to: dest)
            result = .success(dest)
        } catch { result = .failure(error) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error { cont?.resume(throwing: error) }
        else { cont?.resume(with: result ?? .failure(Updates.InstallError("The download failed."))) }
        cont = nil
    }
}

// MARK: - Model

enum Screen: Equatable {
    case brokenKit
    case welcome
    case settingUp
    case failed
    case ready
    case gameMissing(String)
    case updating
}

struct FolderCheck {
    var ok = false
    var message = ""
}

@MainActor
final class Model: ObservableObject {
    static let shared = Model()

    @Published var screen: Screen = .welcome
    // welcome
    @Published var gameFolder: String?
    @Published var folderCheck = FolderCheck()
    @Published var useHomebrew = Kit.hasHomebrew
    // setup
    @Published var phase = ""
    @Published var detail = ""
    @Published var progress: Double?
    @Published var progressText = ""
    /// The newest build steps from setup.log, shown live during the build
    @Published var buildSteps: [String] = []
    @Published var elapsed: TimeInterval = 0
    @Published var failure = ""
    // play
    @Published var gameRunning = false
    @Published var note = ""
    @Published var justFinished = false
    // updates
    @Published var update: UpdateInfo?
    @Published var updateStatus = ""
    @Published var updateProgress: Double?
    @Published var failedUpdate = false
    @Published var updatedTo: String?
    /// The Changelog sheet (CHANGELOG.txt inside 24mac.app, so every update brings the new one)
    @Published var showChangelog = false
    /// The one-time "Before you play" sheet (shown on the first click of Play)
    @Published var showPlayIntro = false
    /// "Last session: 42 min, closed normally" under Play
    @Published var lastSession = UserDefaults.standard.string(forKey: Model.lastSessionKey) ?? ""
    static let introKey = "seenPlayIntro"
    static let lastSessionKey = "lastSession"
    private var playStarted = Date()
    private var stopRequested = false
    private var updateRebuild = false
    private var autoRebuildTried = false

    private var setupProc: Process?
    private var playProc: Process?
    private var setupStart = Date()
    private var outputBuffer = ""
    private var outputLines: [String] = []
    private var cancelled = false
    private var timer: Timer?

    var setupRunning: Bool { setupProc?.isRunning ?? false }

    init() {
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            Task { @MainActor in Model.shared.tick() }
        }
        // leftovers of an installed update (the old files) are no longer needed
        if !FileManager.default.fileExists(atPath: Updates.rebuildMarker) {
            try? FileManager.default.removeItem(atPath: Updates.stagingDir)
        }
        refresh()
        checkForUpdates(manual: false)
    }

    /// Decide which screen to show from the kit's state on disk.
    func refresh() {
        if !Kit.isComplete { screen = .brokenKit; return }
        if setupRunning { screen = .settingUp; return }
        if Kit.isBuilt, let g = Kit.savedGameFolder {
            if FileManager.default.fileExists(atPath: g + "/sce_sys") {
                screen = .ready
                if FileManager.default.fileExists(atPath: Updates.rebuildMarker) && !autoRebuildTried && !gameIsRunning() {
                    autoRebuildTried = true
                    if let built = Updates.engineBuilt, built == Updates.engineID() {
                        // app-only update: the game was already built with this engine
                        try? FileManager.default.removeItem(atPath: Updates.rebuildMarker)
                        try? FileManager.default.removeItem(atPath: Updates.stagingDir)
                        try? built.write(toFile: Updates.engineBuiltFile, atomically: true, encoding: .utf8)
                        updatedTo = Kit.version
                        justFinished = true
                    } else {
                        startUpdateRebuild(game: g)
                    }
                }
            } else {
                screen = .gameMissing(g)
            }
            return
        }
        if gameFolder == nil, let g = Kit.savedGameFolder { setFolder(g) }
        // testing aid: open 24mac.app --args --folder <path> pre-fills the folder (same checks as the picker)
        let args = CommandLine.arguments
        if gameFolder == nil, let i = args.firstIndex(of: "--folder"), i + 1 < args.count { setFolder(args[i + 1]) }
        screen = .welcome
    }

    /// After an update was installed: rebuild the game with the new engine (usually about a minute).
    func startUpdateRebuild(game: String) {
        setFolder(game)
        guard folderCheck.ok else { return }
        let mode = ((try? String(contentsOfFile: Kit.path(".engine-mode"), encoding: .utf8)) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        useHomebrew = mode == "homebrew" && Kit.hasHomebrew
        updateRebuild = true
        startSetup()
    }

    func goToSetup() {
        if gameFolder == nil, let g = Kit.savedGameFolder { setFolder(g) }
        screen = .welcome
    }

    // MARK: folder

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.title = "Choose your NHL 24 game folder"
        panel.message = "Choose the extracted NHL 24 folder (CUSA37933, version 1.60): the one with eboot.bin and sce_sys inside."
        panel.prompt = "Choose"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        if let g = gameFolder { panel.directoryURL = URL(fileURLWithPath: g).deletingLastPathComponent() }
        if panel.runModal() == .OK, let url = panel.url { setFolder(url.path) }
    }

    func setFolder(_ path: String) {
        gameFolder = path
        let fm = FileManager.default
        if !fm.fileExists(atPath: path + "/eboot.bin") || !fm.fileExists(atPath: path + "/sce_sys/param.sfo") {
            folderCheck = FolderCheck(ok: false, message: "This folder has no eboot.bin and sce_sys inside. Choose the extracted game folder itself (usually named CUSA37933…).")
            return
        }
        let v = appVersion(of: path)
        if v == "01.60" {
            folderCheck = FolderCheck(ok: true, message: "NHL 24, version 1.60")
        } else {
            folderCheck = FolderCheck(ok: false, message: "This is version \(v ?? "unknown"). 24mac needs NHL 24 version 1.60 (the base game with the 1.60 update merged in).")
        }
    }

    // MARK: setup

    func startSetup() {
        guard let game = gameFolder, folderCheck.ok, !setupRunning else { return }
        if gameIsRunning() {
            failure = "NHL 24 is running. Quit it first, then set up again."
            screen = .failed
            return
        }
        phase = "Starting…"; detail = ""; progress = nil; progressText = ""; buildSteps = []
        failure = ""; outputBuffer = ""; outputLines = []; cancelled = false
        setupStart = Date(); elapsed = 0

        let p = Process()
        // perl setpgrp: setup.sh and everything it starts (ninja, clang) get their own process group,
        // so Cancel can stop all of them at once.
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = ["-e", "setpgrp(0,0); exec @ARGV or die", "/bin/bash", Kit.setupScript,
                       useHomebrew ? "--homebrew" : "--supplied", game]
        p.currentDirectoryURL = Kit.dir
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/usr/bin:/bin:/usr/sbin:/sbin"
        p.environment = env
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        p.standardInput = FileHandle.nullDevice
        pipe.fileHandleForReading.readabilityHandler = { h in
            let data = h.availableData
            guard !data.isEmpty else { return }
            let text = String(decoding: data, as: UTF8.self)
            Task { @MainActor in Model.shared.consume(text) }
        }
        p.terminationHandler = { proc in
            let status = proc.terminationStatus
            Task { @MainActor in Model.shared.setupEnded(status) }
        }
        do {
            try p.run()
        } catch {
            failure = "Could not start setup: \(error.localizedDescription)"
            screen = .failed
            return
        }
        setupProc = p
        screen = .settingUp
    }

    func cancelSetup() {
        guard let p = setupProc, p.isRunning else { return }
        cancelled = true
        kill(-p.processIdentifier, SIGTERM)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            if p.isRunning { kill(-p.processIdentifier, SIGKILL) }
        }
    }

    private func consume(_ text: String) {
        outputBuffer += text
        while let nl = outputBuffer.firstIndex(of: "\n") {
            let line = String(outputBuffer[..<nl])
            outputBuffer.removeSubrange(...nl)
            outputLines.append(line)
            if outputLines.count > 400 { outputLines.removeFirst(100) }
            if line.hasPrefix("==> ") {
                phase = friendlyPhase(String(line.dropFirst(4)))
                detail = ""
                progress = nil
                progressText = ""
            } else if line.hasPrefix("ok: ") {
                detail = String(line.dropFirst(4))
            }
        }
    }

    private func friendlyPhase(_ p: String) -> String {
        if p.hasPrefix("Checking") { return "Checking this Mac" }
        if p.hasPrefix("Building PS4Recomp") { return "Building PS4Recomp with Homebrew (a few minutes)" }
        if p.hasPrefix("Finding") { return "Checking your game folder" }
        if p.hasPrefix("Recompiling") {
            return p.contains("an update") ? "Updating NHL 24 for this Mac (usually about a minute)"
                                           : "Recompiling NHL 24 for this Mac (about 10 minutes)"
        }
        if p.hasPrefix("Done") { return "Done" }
        return p
    }

    private func setupEnded(_ status: Int32) {
        outputLines.append(outputBuffer)
        outputBuffer = ""
        setupProc = nil
        if status == 0 && Kit.isBuilt {
            if let id = Updates.engineID() { try? id.write(toFile: Updates.engineBuiltFile, atomically: true, encoding: .utf8) }
            try? FileManager.default.removeItem(atPath: Updates.rebuildMarker)
            try? FileManager.default.removeItem(atPath: Updates.stagingDir)
            if updateRebuild { updatedTo = Kit.version }
            updateRebuild = false
            justFinished = true
            note = ""
            NSSound(named: "Glass")?.play()
            NSApp.requestUserAttention(.criticalRequest)
            refresh()
            return
        }
        updateRebuild = false
        failedUpdate = false
        if cancelled {
            screen = .welcome
            note = ""
            return
        }
        let all = outputLines.joined(separator: "\n")
        if let r = all.range(of: "SETUP STOPPED: ") {
            failure = String(all[r.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            failure = "Setup stopped unexpectedly (code \(status)). The details are in setup.log."
        }
        screen = .failed
    }

    /// Every second: elapsed time, build progress from setup.log, and whether the game runs.
    func tick() {
        if setupRunning {
            elapsed = Date().timeIntervalSince(setupStart)
            if phase.contains("NHL 24 for this Mac") { readProgress() }
        }
        let running = (playProc?.isRunning ?? false) || ((tickCount % 3 == 0) ? gameIsRunning() : gameRunning)
        tickCount += 1
        if running != gameRunning { gameRunning = running }
    }
    private var tickCount = 0

    private func readProgress() {
        guard let fh = FileHandle(forReadingAtPath: Kit.setupLog) else { return }
        defer { try? fh.close() }
        let end = (try? fh.seekToEnd()) ?? 0
        let start = end > 16384 ? end - 16384 : 0
        try? fh.seek(toOffset: start)
        guard let data = try? fh.readToEnd() else { return }
        let tail = String(decoding: data, as: UTF8.self)
        if tail.contains("compiling with clang directly") {
            progress = nil
            progressText = "Still working (a slower way, this can take a while)…"
            return
        }
        guard let re = try? NSRegularExpression(pattern: #"\[(\d+)/(\d+)\]"#) else { return }
        let ns = tail as NSString
        // the newest build steps, shown live under the progress bar ("Compiling code_0042.s")
        var steps: [String] = []
        for raw in tail.split(separator: "\n").suffix(400) {
            let line = String(raw)
            guard line.hasPrefix("["), let close = line.firstIndex(of: "]") else { continue }
            let rest = line[line.index(after: close)...].split(separator: " ", maxSplits: 1)
            guard rest.count == 2 else { continue }
            let file = (String(rest[1]).split(separator: " ").last.map(String.init) ?? "") as NSString
            // what the step does, in plain words
            let name = file.lastPathComponent
            let dir = file.deletingLastPathComponent
            let what: String
            if rest[0] == "LINK" {
                what = "Putting it all together into the Mac app"
            } else if name.hasPrefix("code_") || name.hasPrefix("data_") {
                what = "Recompiling PS4 game code to ARM (Apple Silicon)"
            } else if dir.contains("GnmDriver") || dir.contains("Gnm") {
                what = "Building the engine: graphics (PS4 GPU to Metal)"
            } else if dir.contains("Audio") || dir.contains("Ajm") || dir.contains("Ngs") {
                what = "Building the engine: sound"
            } else if dir.contains("Pad") || dir.contains("UserService") {
                what = "Building the engine: controllers"
            } else if dir.contains("runtime") || dir.contains("modules") || dir.contains("core") {
                what = "Building the engine: PS4 system emulation"
            } else {
                what = "Building"
            }
            let step = "\(line[...close]) \(what): \(name)"
            if steps.last != step { steps.append(step) }
        }
        let recent = Array(steps.suffix(6))
        if recent != buildSteps { buildSteps = recent }
        if let m = re.matches(in: tail, range: NSRange(location: 0, length: ns.length)).last,
           let a = Double(ns.substring(with: m.range(at: 1))), let b = Double(ns.substring(with: m.range(at: 2))), b > 0 {
            progress = min(1, a / b)
            progressText = "\(Int(a)) of \(Int(b)) steps"
        }
    }

    // MARK: play

    func play() {
        guard !gameRunning, !setupRunning else { return }
        if !UserDefaults.standard.bool(forKey: Self.introKey) {
            showPlayIntro = true // play() again from its "OK, Let's Play" button
            return
        }
        note = ""
        justFinished = false
        let stamp = { () -> String in
            let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmmss"; return f.string(from: Date())
        }()
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/zsh")
        p.arguments = [Kit.playScript, stamp]
        p.currentDirectoryURL = Kit.dir
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        p.standardInput = FileHandle.nullDevice
        p.terminationHandler = { proc in
            let out = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            let status = proc.terminationStatus
            Task { @MainActor in Model.shared.playEnded(status, out) }
        }
        do { try p.run() } catch {
            note = "Could not start the game: \(error.localizedDescription)"
            return
        }
        playProc = p
        playStarted = Date()
        stopRequested = false
        gameRunning = true
    }

    func playAfterIntro() {
        UserDefaults.standard.set(true, forKey: Self.introKey)
        showPlayIntro = false
        play()
    }

    /// Stop Game: asks the game to quit (SIGTERM), and forces it after 5 s if it doesn't.
    func stopGame() {
        let a = NSAlert()
        a.messageText = "Stop NHL 24?"
        a.informativeText = "⌘Q in the game is the gentlest way to quit. Stop it here if the game doesn't respond. Anything the game hasn't saved yet is lost. Your saves and game folder are not touched."
        a.addButton(withTitle: "Stop Game")
        a.addButton(withTitle: "Cancel")
        guard a.runModal() == .alertFirstButtonReturn else { return }
        stopRequested = true
        Self.signalGame("-TERM")
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
            if gameIsRunning() { Model.signalGame("-KILL") }
        }
    }

    private static func signalGame(_ sig: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
        p.arguments = [sig, "-f", "MacOS/eboot$"]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try? p.run()
        p.waitUntilExit()
    }

    /// How the session ended, from play.sh's output and the end of the game's log.
    private func recordSession(_ out: String, froze: Bool) {
        let mins = max(0, Int(Date().timeIntervalSince(playStarted) / 60))
        var how = "closed normally"
        if froze {
            how = "the picture froze, so 24mac closed the game"
        } else if stopRequested {
            how = "stopped from 24mac"
        } else if let r = out.range(of: #"log (\S+\.log)"#, options: .regularExpression) {
            let rel = String(out[r].dropFirst(4))
            if let fh = FileHandle(forReadingAtPath: Kit.path(rel)) {
                defer { try? fh.close() }
                let end = (try? fh.seekToEnd()) ?? 0
                try? fh.seek(toOffset: end > 65536 ? end - 65536 : 0)
                let tail = String(decoding: (try? fh.readToEnd()) ?? Data(), as: UTF8.self)
                if tail.contains("libc++abi: terminating") || tail.contains("[threads] dump") {
                    how = "the game crashed (Make Report Zip helps us fix it)"
                }
            }
        }
        let f = DateFormatter()
        f.dateStyle = .short
        f.timeStyle = .short
        lastSession = "Last session (\(f.string(from: Date()))): \(mins < 1 ? "under a minute" : "\(mins) min"), \(how)."
        UserDefaults.standard.set(lastSession, forKey: Self.lastSessionKey)
    }

    private func playEnded(_ status: Int32, _ out: String) {
        playProc = nil
        gameRunning = gameIsRunning()
        let froze = out.contains("frozen for") || out.contains("killing the game")
        if status == 0 || froze { recordSession(out, froze: froze) }
        if froze {
            note = "The game froze, so 24mac closed it to keep your Mac safe. If it keeps happening, send the newest file in the logs folder."
        } else if status != 0 {
            // play.sh's refusals, in plain words (its own text is written for Terminal users)
            if out.contains("game data found") {
                note = "The game didn't start: your game folder can't be found. Plug in its drive, or click Set Up Again and choose it."
            } else if out.contains("this build needs") {
                note = "The game didn't start: your game folder is not version 1.60 any more. Click Set Up Again and choose the 1.60 folder."
            } else if out.contains("a build is running") {
                note = "The game didn't start: a setup or build is running. Wait until it finishes."
            } else if out.contains("already running") {
                note = "NHL 24 is already running."
            } else if out.contains("eboot.app is missing") {
                note = "The game isn't set up yet. Click Set Up Again."
            } else {
                let msg = out.split(separator: "\n").last.map(String.init) ?? "code \(status)"
                note = "The game didn't start: \(msg)"
            }
        } else {
            note = ""
        }
        refresh()
    }

    // MARK: updates

    func checkForUpdates(manual: Bool) {
        guard let url = Updates.manifestURL else {
            if manual { alert("Updates aren't set up in this copy of 24mac.", "") }
            return
        }
        Task {
            var req = URLRequest(url: url)
            req.cachePolicy = .reloadIgnoringLocalCacheData
            req.timeoutInterval = 15
            do {
                let (data, resp) = try await URLSession.shared.data(for: req)
                let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
                guard code == 200 else {
                    if manual { alert("24mac is up to date.", "No update has been published yet.") }
                    return
                }
                let info = try JSONDecoder().decode(UpdateInfo.self, from: data)
                guard info.isSigned else {
                    // not made by the 24mac maintainer: never offered
                    if manual { alert("24mac is up to date.", "An update was found but it isn't signed by 24mac, so it was ignored.") }
                    return
                }
                if Updates.isNewer(info.version, than: Kit.version) {
                    update = info
                } else if manual {
                    alert("24mac is up to date.", "You have the newest version, \(Updates.shown(Kit.version)).")
                }
            } catch {
                if manual { alert("Couldn't check for updates.", error.localizedDescription) }
            }
        }
    }

    func installUpdate() {
        guard let info = update, !setupRunning else { return }
        if gameRunning || gameIsRunning() {
            alert("Quit NHL 24 first.", "24mac can't update while the game is running.")
            return
        }
        guard info.isSigned else {
            failUpdate("This update isn't signed by 24mac, so it was not installed.")
            return
        }
        guard let url = URL(string: info.url), Updates.allowed(url) else {
            failUpdate("This update doesn't come from 24mac's own download page, so it was not installed.")
            return
        }
        failedUpdate = false
        updateStatus = "Downloading 24mac \(Updates.shown(info.version))…"
        updateProgress = 0
        screen = .updating
        let dest = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("24mac-update-\(info.version).zip")
        Task {
            do {
                let dl = Downloader(dest: dest) { p in Task { @MainActor in Model.shared.updateProgress = p } }
                let file = try await dl.download(url)
                updateStatus = "Checking the download…"
                updateProgress = nil
                let hash = await Task.detached { Updates.sha256(of: file) }.value
                guard hash?.lowercased() == info.sha256.lowercased() else {
                    try? FileManager.default.removeItem(at: file)
                    failUpdate("The download is damaged (its checksum doesn't match), so it was not installed. Try again later.")
                    return
                }
                updateStatus = "Installing 24mac \(Updates.shown(info.version))…"
                try await Task.detached { try Updates.install(zip: file, version: info.version) }.value
                try? FileManager.default.removeItem(at: file)
                updateStatus = "Restarting 24mac…"
                relaunch()
            } catch {
                failUpdate("The update failed: \(error.localizedDescription)")
            }
        }
    }

    private func failUpdate(_ msg: String) {
        failure = msg
        failedUpdate = true
        screen = .failed
    }

    /// Start the new 24mac.app and quit this (old) one.
    private func relaunch() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "sleep 1; /usr/bin/open -n \"$0\"", Kit.path("24mac.app")]
        try? p.run()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { exit(0) }
    }

    private func alert(_ title: String, _ text: String) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        a.runModal()
    }

    // MARK: misc

    func openLogs() {
        try? FileManager.default.createDirectory(atPath: Kit.logsDir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(URL(fileURLWithPath: Kit.logsDir))
    }

    /// Packs the newest game log, its memory log and the F12 screenshots of that run into
    /// reports/24mac-report-<run>.zip and shows it in Finder. Nothing is sent anywhere: the player sends
    /// the zip themselves (e.g. on Discord). The Mac user name is replaced by USER in the text files.
    func makeReportZip() {
        let fm = FileManager.default
        let dir = URL(fileURLWithPath: Kit.logsDir)
        let logs = ((try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("run-") && $0.pathExtension == "log" }
        let newest = logs.max { a, b in
            let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return da < db
        }
        guard let log = newest else {
            alert("There is no game log yet.", "Play first. When something goes wrong, press F12 in the game, then make the report zip.")
            return
        }
        let run = String(log.deletingPathExtension().lastPathComponent.dropFirst(4))
        let reports = Kit.dir.appendingPathComponent("reports")
        let stage = fm.temporaryDirectory.appendingPathComponent("24mac-report-\(UUID().uuidString)")
        let folder = stage.appendingPathComponent("24mac-report-\(run)")
        let zip = reports.appendingPathComponent("24mac-report-\(run).zip")
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            try fm.createDirectory(at: reports, withIntermediateDirectories: true)
            // text files: the user name out of paths
            let home = NSHomeDirectory(), user = NSUserName()
            func scrub(_ t: String) -> String {
                var t = t.replacingOccurrences(of: home, with: "/Users/USER")
                if !user.isEmpty { t = t.replacingOccurrences(of: "/Users/\(user)/", with: "/Users/USER/") }
                return t
            }
            var texts = [log]
            for extra in ["mem-\(run).log", "sample-\(run).txt"] {
                let u = dir.appendingPathComponent(extra)
                if fm.fileExists(atPath: u.path) { texts.append(u) }
            }
            var marks = 0
            for u in texts {
                let data = (try? Data(contentsOf: u)) ?? Data()
                let t = String(decoding: data, as: UTF8.self)
                if u == log { marks = t.components(separatedBy: "[report] #").count - 1 }
                try scrub(t).write(to: folder.appendingPathComponent(u.lastPathComponent), atomically: false, encoding: .utf8)
            }
            var shots = 0
            let shotDir = reports.appendingPathComponent("shots-\(run)")
            for u in ((try? fm.contentsOfDirectory(at: shotDir, includingPropertiesForKeys: nil)) ?? [])
                where u.pathExtension == "png" {
                try fm.copyItem(at: u, to: folder.appendingPathComponent(u.lastPathComponent))
                shots += 1
            }
            func sysctl(_ name: String) -> String {
                var size = 0
                guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return "" }
                var buf = [CChar](repeating: 0, count: size)
                guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return "" }
                return String(cString: buf)
            }
            var mem: UInt64 = 0
            var memSize = MemoryLayout<UInt64>.size
            sysctlbyname("hw.memsize", &mem, &memSize, nil, 0)
            let mode = ((try? String(contentsOfFile: Kit.path(".engine-mode"), encoding: .utf8)) ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let info = """
                24mac report
                24mac version: \(Kit.version)
                Run: \(run)
                Mac: \(sysctl("hw.model")), \(sysctl("machdep.cpu.brand_string")), \(mem >> 30) GB
                macOS: \(ProcessInfo.processInfo.operatingSystemVersionString)
                Engine: \(mode.isEmpty ? "unknown" : mode)
                F12 presses in the log: \(marks), screenshots: \(shots)

                What happened (write it here or in your Discord message):

                """
            try info.write(to: folder.appendingPathComponent("README-report.txt"), atomically: true, encoding: .utf8)
            try? fm.removeItem(at: zip)
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            p.arguments = ["-c", "-k", "--keepParent", folder.path, zip.path]
            try p.run()
            p.waitUntilExit()
            try? fm.removeItem(at: stage)
            guard p.terminationStatus == 0 else { throw NSError(domain: "24mac", code: Int(p.terminationStatus)) }
        } catch {
            try? fm.removeItem(at: stage)
            alert("The report zip could not be made.", error.localizedDescription)
            return
        }
        NSWorkspace.shared.activateFileViewerSelecting([zip])
    }

    func showSetupLog() {
        if FileManager.default.fileExists(atPath: Kit.setupLog) {
            NSWorkspace.shared.open(URL(fileURLWithPath: Kit.setupLog))
        }
    }
}

// MARK: - Views

struct Header: View {
    var body: some View {
        HStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable().frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: 2) {
                Text("24mac").font(.system(size: 26, weight: .bold))
                Text("NHL 24 on your Mac" + (Kit.version.isEmpty ? "" : "  ·  v\(Updates.shown(Kit.version))"))
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var m: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Header()
            Divider()
            // scrolls instead of cutting text off when it wraps to more lines (small screens, larger text)
            ScrollView {
                Group {
                    switch m.screen {
                    case .brokenKit: BrokenKitView()
                    case .welcome: WelcomeView()
                    case .settingUp: SetupProgressView()
                    case .failed: FailedView()
                    case .ready: ReadyView()
                    case .gameMissing(let path): GameMissingView(path: path)
                    case .updating: UpdatingView()
                    }
                }
                .padding(.horizontal, 6)
                .padding(.bottom, 12)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(32)
        .frame(width: 680, height: showsBanner ? 660 : 580)
    }

    var showsBanner: Bool { m.update != nil && (m.screen == .ready || m.screen == .welcome) }
}

/// "Update available" box, on the welcome and ready screens.
struct UpdateBanner: View {
    @EnvironmentObject var m: Model

    var body: some View {
        if let u = m.update {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "arrow.down.circle.fill").font(.title2).foregroundStyle(.blue)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Update available: 24mac \(Updates.shown(u.version))").font(.headline)
                    if let n = u.notes, !n.isEmpty {
                        Text(n).font(.callout).foregroundStyle(.secondary).lineLimit(6)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(!Kit.isBuilt ? "Your game folder and saves are kept."
                         : u.appOnly ? "App update only: no rebuild needed. Your game folder and saves are kept."
                         : "Includes engine/graphics changes: the game is rebuilt afterwards (usually about a minute). Your game folder and saves are kept.")
                        .font(.caption).foregroundStyle(.tertiary)
                }
                Spacer()
                Button("Update Now") { m.installUpdate() }
                    .disabled(m.gameRunning || m.setupRunning)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.blue.opacity(0.12)))
        }
    }
}

struct UpdatingView: View {
    @EnvironmentObject var m: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(m.updateStatus).font(.title3.bold())
            if let p = m.updateProgress {
                ProgressView(value: p)
            } else {
                ProgressView().progressViewStyle(.linear)
            }
            Text("Your game folder and saves are not touched. 24mac restarts by itself when the update is installed.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
    }
}

struct BrokenKitView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("24mac can't find its files", systemImage: "exclamationmark.triangle.fill")
                .font(.title3.bold()).foregroundStyle(.orange)
            if Kit.isTranslocated {
                Text("macOS opened 24mac from a hidden temporary copy (it does this to downloaded apps), so 24mac can't see the files next to it. To fix it: in Finder, drag 24mac.app out of its folder onto the Desktop, drag it back into the 24mac folder, and open it again.")
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("24mac must stay inside its folder, next to setup.sh, play.sh and the engine folder. If you moved it out, put it back. If files are missing, unzip 24mac again.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(Kit.dir.path).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
        }
    }
}

struct WelcomeView: View {
    @EnvironmentObject var m: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            UpdateBanner()
            Text("Let's set up NHL 24. This turns your own copy of the game into a Mac game. It takes about 10 minutes, once.")
                .fixedSize(horizontal: false, vertical: true)

            GroupBox {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("1.  Your game folder").font(.headline)
                        Spacer()
                        Button(m.gameFolder == nil ? "Choose Folder…" : "Change…") { m.chooseFolder() }
                    }
                    if let g = m.gameFolder {
                        Text(g).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        Label(m.folderCheck.message, systemImage: m.folderCheck.ok ? "checkmark.circle.fill" : "xmark.octagon.fill")
                            .foregroundStyle(m.folderCheck.ok ? .green : .red)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("The extracted NHL 24 folder (CUSA37933, version 1.60), with eboot.bin and sce_sys inside.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }.padding(6)
            }

            if Kit.hasHomebrew {
                GroupBox {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("2.  How to build").font(.headline)
                        Picker("", selection: $m.useHomebrew) {
                            Text("Homebrew (builds PS4Recomp with your Homebrew tools)").tag(true)
                            Text("Supplied engine (ready-built, in this folder)").tag(false)
                        }
                        .pickerStyle(.radioGroup).labelsHidden()
                    }.padding(6)
                }
            }

            Spacer()
            Text("24mac is an unofficial fan project, not affiliated with EA, the NHL, Sony or Apple. You need your own copy of the game; 24mac contains no game files.")
                .font(.caption).foregroundStyle(.tertiary).fixedSize(horizontal: false, vertical: true)
            HStack {
                if Kit.isBuilt {
                    Button("Back") { m.refresh() }
                }
                Spacer()
                Button("Start Setup") { m.startSetup() }
                    .keyboardShortcut(.defaultAction)
                    .controlSize(.large)
                    .disabled(!m.folderCheck.ok)
            }
        }
    }
}

struct SetupProgressView: View {
    @EnvironmentObject var m: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(m.phase).font(.title3.bold())
            if let p = m.progress {
                ProgressView(value: p)
            } else {
                ProgressView().progressViewStyle(.linear)
            }
            HStack {
                Text(m.progressText.isEmpty ? m.detail : m.progressText)
                    .foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                Spacer()
                Text(timeString(m.elapsed)).monospacedDigit().foregroundStyle(.secondary)
            }
            if !m.buildSteps.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(m.buildSteps.enumerated()), id: \.offset) { i, s in
                        Text(s)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(i == m.buildSteps.count - 1 ? .primary : .secondary)
                            .lineLimit(1).truncationMode(.middle)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
                .background(Color(nsColor: .textBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 6))
                HStack(spacing: 6) {
                    Text("Building in " + (Kit.path("build") as NSString).abbreviatingWithTildeInPath)
                        .font(.caption).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle)
                        .textSelection(.enabled)
                        .help(Kit.path("build"))
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: Kit.path("build"))])
                    }
                    .buttonStyle(.link).font(.caption)
                }
            }
            Text("You can use your Mac meanwhile. Keep 24mac open until setup finishes.")
                .font(.callout).foregroundStyle(.secondary)
            Spacer()
            HStack {
                Button("Show Details") { m.showSetupLog() }
                Spacer()
                Button("Cancel Setup", role: .cancel) { m.cancelSetup() }
            }
        }
    }

    func timeString(_ t: TimeInterval) -> String {
        let s = Int(t)
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

struct FailedView: View {
    @EnvironmentObject var m: Model

    var cltMissing: Bool { m.failure.contains("Command Line Tools are needed") }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(cltMissing ? "One more thing to install" : m.failedUpdate ? "Update stopped" : "Setup stopped",
                  systemImage: cltMissing ? "arrow.down.circle.fill" : "exclamationmark.triangle.fill")
                .font(.title3.bold())
                .foregroundStyle(cltMissing ? .blue : .orange)
            if cltMissing {
                Text("24mac needs Apple's free Command Line Tools (the compiler). An install window from Apple should have opened: click Install and wait for it to finish (a few minutes). Then click Try Again.")
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ScrollView {
                    Text(m.failure).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 200)
            }
            Spacer()
            HStack {
                Button("Show Details") { m.showSetupLog() }
                Spacer()
                Button("Back") {
                    if m.failedUpdate { m.failedUpdate = false; m.refresh() } else { m.screen = .welcome }
                }
                Button("Try Again") { m.failedUpdate ? m.installUpdate() : m.startSetup() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!m.failedUpdate && !m.folderCheck.ok)
            }
        }
    }
}

struct ReadyView: View {
    @EnvironmentObject var m: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            UpdateBanner()
            if m.justFinished {
                VStack(spacing: 4) {
                    Label(m.updatedTo.map { "Updated to 24mac \(Updates.shown($0))!" } ?? "Setup is done! NHL 24 is ready.",
                          systemImage: "checkmark.circle.fill")
                        .font(.title3.bold()).foregroundStyle(.green)
                    Text(m.updatedTo != nil ? "Click Play below to start." :
                            "Click Play below to start. From now on, just open 24mac and click Play.")
                        .foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
            }
            Spacer()
            HStack {
                Spacer()
                Button(action: { m.play() }) {
                    Label(m.gameRunning ? "NHL 24 is running" : "Play", systemImage: m.gameRunning ? "hockey.puck.fill" : "play.fill")
                        .font(.title2.bold())
                        .frame(width: 280, height: 44)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .disabled(m.gameRunning)
                Spacer()
            }
            if m.gameRunning {
                HStack {
                    Spacer()
                    Button(role: .destructive) { m.stopGame() } label: {
                        Label("Stop Game…", systemImage: "stop.circle")
                    }
                    .help("Closes NHL 24 if it doesn't respond. ⌘Q in the game is the normal way to quit.")
                    Spacer()
                }
            } else if !m.lastSession.isEmpty {
                Text(m.lastSession)
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
            }
            if let g = m.gameFolder ?? Kit.savedGameFolder {
                Text("Game: " + (g as NSString).abbreviatingWithTildeInPath)
                    .font(.caption2).foregroundStyle(.tertiary)
                    .lineLimit(1).truncationMode(.middle)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity)
                    .help(g)
            }
            if !m.note.isEmpty {
                Text(m.note).foregroundStyle(.secondary).frame(maxWidth: .infinity).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(m.gameRunning ? "Quit the game with ⌘Q. Controllers work over Bluetooth or USB." :
                        "Controllers work over Bluetooth or USB. Quit the game with ⌘Q.")
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity).multilineTextAlignment(.center)
            }
            GroupBox {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Found a bug?", systemImage: "ladybug").font(.headline)
                    Text("Press F12 (or ⌘P) in the game right when it happens: you hear a beep, and 24mac saves a screenshot and marks the moment in the log. After playing, click Make Report Zip below and send that zip on Discord with a few words about what happened. Nothing is sent automatically.")
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if Updates.enabled && m.update == nil {
                HStack {
                    Spacer()
                    Button {
                        m.checkForUpdates(manual: true)
                    } label: {
                        Label("Check for Updates", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .controlSize(.regular)
                    .disabled(m.gameRunning)
                    Spacer()
                }
            }
            Spacer()
            Divider()
            HStack {
                Button("Changelog") { m.showChangelog = true }
                    .help("What changed in each 24mac version")
                Button("Open Logs Folder") { m.openLogs() }
                Button("Make Report Zip") { m.makeReportZip() }
                    .help("Packs your newest game log and F12 screenshots into a zip and shows it in Finder. Nothing is sent: you send the zip yourself, e.g. on Discord.")
                Spacer()
                Button("Set Up Again…") { m.goToSetup() }.disabled(m.gameRunning)
            }
        }
    }
}

struct PlayIntroView: View {
    @EnvironmentObject var m: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Before you play", systemImage: "hand.wave").font(.title3.bold())
            VStack(alignment: .leading, spacing: 8) {
                Label("NHL 24 opens in its own window. Quit any time with ⌘Q.", systemImage: "command")
                Label("If the game ever stops responding, click Stop Game in 24mac.", systemImage: "stop.circle")
                Label("If the picture freezes for 10 seconds, 24mac closes the game by itself, so your Mac can't lock up.",
                      systemImage: "shield.lefthalf.filled")
                Label("The game sends nothing online. Your game folder is only read, never changed.", systemImage: "lock")
                Label("Saves and settings are kept in the data folder next to 24mac.", systemImage: "externaldrive")
                Label("The first games stutter a little while graphics are prepared; it gets smoother as you play.",
                      systemImage: "speedometer")
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 16)
            HStack {
                Button("Cancel") { m.showPlayIntro = false }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("OK, Let's Play") { m.playAfterIntro() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(28)
        .frame(width: 600)
        .frame(minHeight: 420)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct ChangelogView: View {
    @EnvironmentObject var m: Model
    static var text: String {
        guard let url = Bundle.main.url(forResource: "CHANGELOG", withExtension: "txt"),
              let t = try? String(contentsOf: url, encoding: .utf8) else {
            return "The changelog is missing from this copy of 24mac."
        }
        return t
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Changelog", systemImage: "list.bullet.rectangle").font(.title3.bold())
                Spacer()
                let v = Kit.version
                if !v.isEmpty { Text("You have 24mac \(Updates.shown(v))").foregroundStyle(.secondary) }
            }
            ScrollView {
                Text(Self.text)
                    .font(.system(.callout, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
            }
            .background(Color(nsColor: .textBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 6))
            HStack {
                Spacer()
                Button("Close") { m.showChangelog = false }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 640, height: 520)
    }
}

struct GameMissingView: View {
    @EnvironmentObject var m: Model
    let path: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Can't find your game folder", systemImage: "externaldrive.badge.questionmark")
                .font(.title3.bold()).foregroundStyle(.orange)
            Text("NHL 24 was set up from this folder, which isn't there right now:")
            Text(path).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
            Text("If it's on an external drive, plug it in and click Check Again. If you moved it, set up again with its new location.")
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            HStack {
                Spacer()
                Button("Set Up Again…") { m.gameFolder = nil; m.folderCheck = FolderCheck(); m.screen = .welcome }
                Button("Check Again") { m.refresh() }.keyboardShortcut(.defaultAction)
            }
        }
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let running = MainActor.assumeIsolated { Model.shared.setupRunning }
        guard running else { return .terminateNow }
        let a = NSAlert()
        a.messageText = "Setup is still running"
        a.informativeText = "Quitting stops setup. You can start it again later."
        a.addButton(withTitle: "Keep Running")
        a.addButton(withTitle: "Stop and Quit")
        if a.runModal() == .alertSecondButtonReturn {
            MainActor.assumeIsolated { Model.shared.cancelSetup() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { NSApp.reply(toApplicationShouldTerminate: true) }
            return .terminateLater
        }
        return .terminateCancel
    }
}

@main
struct TwentyFourMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate

    init() {
        // before any window: if macOS runs us from a hidden copy, reopen from the real folder
        if Translocation.relaunchFromRealFolderIfNeeded() { exit(0) }
    }
    @StateObject private var model = Model.shared

    var body: some Scene {
        Window("24mac", id: "main") {
            ContentView().environmentObject(model)
                .sheet(isPresented: $model.showChangelog) { ChangelogView().environmentObject(model) }
                .sheet(isPresented: $model.showPlayIntro) { PlayIntroView().environmentObject(model) }
        }
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") { Model.shared.checkForUpdates(manual: true) }
                Button("Changelog") { Model.shared.showChangelog = true }
            }
        }
    }
}
