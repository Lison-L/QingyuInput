import AppKit
import Foundation

enum QingyuLog {
    #if QINGYU_DEBUG
    private static let enabled = FileManager.default.fileExists(atPath: "/tmp/qingyu-debug.enable")
    private static let url = URL(fileURLWithPath: "/tmp/qingyu-debug.log")
    private static let lock = NSLock()

    static func debug(_ message: @autoclosure () -> String) {
        guard enabled else { return }
        let line = "[\(Date().timeIntervalSince1970)] \(message())\n"
        lock.lock()
        defer { lock.unlock() }
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            if let data = line.data(using: .utf8) { handle.write(data) }
            try? handle.close()
        } else {
            try? line.data(using: .utf8)?.write(to: url)
        }
    }
    #else
    @inline(__always)
    static func debug(_ message: @autoclosure () -> String) {}
    #endif
}

struct RimeCandidate {
    let text: String
    let comment: String
    let originalIndex: Int
}

struct RimeSnapshot {
    let rawInput: String
    let preedit: String
    let preview: String
    let candidates: [RimeCandidate]
}

final class RimeCoordinator {
    static let shared = RimeCoordinator()

    let available: Bool
    let userDirectory: URL
    let sharedDirectory: URL

    private init() {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let resolvedUser = home.appendingPathComponent("Library/Rime", isDirectory: true)
        let resolvedShared: URL
        if let bundled = Bundle.main.resourceURL?.appendingPathComponent("rime", isDirectory: true),
           fm.fileExists(atPath: bundled.path) {
            resolvedShared = bundled
        } else {
            resolvedShared = resolvedUser
        }
        let logDirectory = resolvedUser.appendingPathComponent("log", isDirectory: true)
        try? fm.createDirectory(at: resolvedUser, withIntermediateDirectories: true)
        try? fm.createDirectory(at: logDirectory, withIntermediateDirectories: true)
        userDirectory = resolvedUser
        sharedDirectory = resolvedShared

        #if arch(arm64)
        let libraryDirectory = "/opt/homebrew/opt/librime/lib"
        #else
        let libraryDirectory = "/usr/local/opt/librime/lib"
        #endif
        setenv("DYLD_FALLBACK_LIBRARY_PATH", libraryDirectory, 1)
        setenv("RIME_LOG_DIR", logDirectory.path, 1)

        available = resolvedShared.path.withCString { shared in
            resolvedUser.path.withCString { user in
                logDirectory.path.withCString { log in
                    qy_rime_initialize(shared, user, log) != 0
                }
            }
        }
        QingyuLog.debug("rime initialize available=\(available) version=\(version) shared=\(sharedDirectory.path)")
        if available {
            if qy_rime_start_maintenance(0) != 0 {
                QingyuLog.debug("maintenance pending; joining")
                qy_rime_join_maintenance()
            }
            QingyuLog.debug("rime ready version=\(version)")
        }
    }

    var version: String {
        guard let pointer = qy_rime_version() else { return "unknown" }
        return String(cString: pointer)
    }

    func createSession() -> UInt64 {
        guard available else { return 0 }
        let session = qy_rime_create_session()
        QingyuLog.debug("create session \(session)")
        return session
    }

    func destroySession(_ session: UInt64) {
        guard session != 0 else { return }
        qy_rime_destroy_session(session)
    }

    func processKey(_ session: UInt64, keysym: Int, mask: Int = 0) -> Bool {
        guard session != 0 else { return false }
        let handled = qy_rime_process_key(session, Int32(keysym), Int32(mask)) != 0
        QingyuLog.debug("processKey keysym=\(keysym) mask=\(mask) handled=\(handled)")
        return handled
    }

    func clear(_ session: UInt64) {
        guard session != 0 else { return }
        qy_rime_clear_composition(session)
    }

    func select(_ session: UInt64, originalIndex: Int) -> (accepted: Bool, commit: String?) {
        guard session != 0 else { return (false, nil) }
        let selected = qy_rime_select_candidate(session, originalIndex) != 0
        QingyuLog.debug("select originalIndex=\(originalIndex) selected=\(selected)")
        guard selected else { return (false, nil) }
        return (true, takeCommit(session))
    }

    func takeCommit(_ session: UInt64) -> String? {
        guard session != 0 else { return nil }
        var pointer: UnsafeMutablePointer<CChar>?
        guard qy_rime_take_commit(session, &pointer) != 0, let pointer else { return nil }
        defer { qy_rime_free_string(pointer) }
        let text = String(cString: pointer)
        QingyuLog.debug("commit from rime: \(text)")
        return text
    }

    func snapshot(_ session: UInt64) -> RimeSnapshot? {
        guard session != 0 else { return nil }
        var context = QYRimeContext()
        guard qy_rime_get_context(session, &context) != 0 else { return nil }
        defer { qy_rime_free_context(&context) }

        let raw = context.raw_input.map { String(cString: $0) } ?? ""
        guard !raw.isEmpty else { return nil }
        let preedit = context.preedit.map { String(cString: $0) } ?? raw
        let preview = context.commit_preview.map { String(cString: $0) } ?? ""
        let count = max(0, Int(context.candidate_count))
        var candidates: [RimeCandidate] = []
        candidates.reserveCapacity(count)
        if count > 0, let texts = context.candidates, let comments = context.comments {
            for index in 0..<count {
                let text = texts[index].map { String(cString: $0) } ?? ""
                let comment = comments[index].map { String(cString: $0) } ?? ""
                if !text.isEmpty {
                    candidates.append(RimeCandidate(text: text, comment: comment, originalIndex: index))
                }
            }
        }
        QingyuLog.debug("snapshot raw=\(raw) preedit=\(preedit) preview=\(preview) candidates=\(candidates.prefix(12).map { $0.text }.joined(separator:" | ")) total=\(candidates.count)")
        return RimeSnapshot(rawInput: raw, preedit: preedit, preview: preview, candidates: candidates)
    }
}

enum InputModeStore {
    private static let key = "QingyuEnglishMode"

    static var isEnglish: Bool {
        get { UserDefaults.standard.bool(forKey: key) }
        set {
            UserDefaults.standard.set(newValue, forKey: key)
            NotificationCenter.default.post(name: .qingyuModeChanged, object: nil)
        }
    }
}

extension Notification.Name {
    static let qingyuModeChanged = Notification.Name("QingyuModeChanged")
}

