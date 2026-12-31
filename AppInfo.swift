import AppKit

/// Info.plist에서 읽은 앱 정보와 GitHub 주소
enum AppInfo {
    static let repositoryURL = URL(string: "https://github.com/pkh0225/CursorGlow")
    static let latestReleaseURL = URL(string: "https://github.com/pkh0225/CursorGlow/releases/latest")

    static var version: String { value(forKey: "CFBundleShortVersionString") }
    static var build: String { value(forKey: "CFBundleVersion") }
    static var copyright: String { value(forKey: "NSHumanReadableCopyright") }

    private static func value(forKey key: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "-"
    }
}

extension NSAlert {
    /// 떠 있는 동안에도 앱 종료와 로그아웃을 막지 않는 알림을 만든다.
    static func allowingTermination() -> NSAlert {
        let alert = NSAlert()
        alert.window.preventsApplicationTerminationWhenModal = false
        return alert
    }
}
