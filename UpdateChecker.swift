import AppKit

// MARK: - 버전 비교

/// `1.2.3` 또는 `v1.2.3` 형태의 버전을 비교한다.
struct AppVersion: Comparable {
    let components: [Int]

    init?(_ string: String) {
        var value = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.first == "v" || value.first == "V" {
            value.removeFirst()
        }

        var parsed: [Int] = []
        for part in value.split(separator: ".", omittingEmptySubsequences: false) {
            guard let number = Int(part) else { return nil }
            parsed.append(number)
        }
        // 1.4와 1.4.0을 같은 버전으로 보기 위해 끝의 0을 뺀다.
        while parsed.count > 1, parsed.last == 0 {
            parsed.removeLast()
        }
        components = parsed
    }

    static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        lhs.components.lexicographicallyPrecedes(rhs.components)
    }
}

// MARK: - 업데이트 확인

/// GitHub의 최신 릴리스와 앱 버전을 비교해 새 버전을 안내한다. 설치는 사용자가 직접 한다.
final class UpdateChecker {
    enum CheckResult: Equatable {
        case updateAvailable(remote: String, pageURL: URL)
        case upToDate
        case unavailable
    }

    private enum Key {
        static let isAutomatic = "checksForUpdatesAutomatically"
        static let lastCheck = "lastUpdateCheck"
        static let snoozeUntil = "updateSnoozeUntil"
    }

    private static let day: TimeInterval = 86_400

    private let defaults = UserDefaults.standard
    private var timer: Timer?
    private var checkTask: Task<Void, Never>?
    /// 자동 확인 중에 메뉴를 눌러도 결과를 알려 주기 위해 따로 둔다.
    private var isManual = false
    private var isShowingAlert = false

    var isAutomatic: Bool {
        get { defaults.object(forKey: Key.isAutomatic) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.isAutomatic) }
    }

    /// 실행할 때 한 번 확인하고, 켜 두는 동안에는 하루에 한 번 확인한다.
    func start() {
        guard timer == nil else { return }
        if isAutomatic, !isSnoozed {
            check()
        }

        // 잠자기에서 깨어난 뒤에도 하루가 지났는지 알 수 있게 한 시간마다 시각을 비교한다.
        let timer = Timer(
            timeInterval: 3600,
            target: self,
            selector: #selector(checkIfNeeded),
            userInfo: nil,
            repeats: true
        )
        timer.tolerance = 600
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        checkTask?.cancel()
    }

    /// 메뉴에서 직접 확인한다. 최신 버전이거나 실패해도 결과를 알려 준다.
    func checkManually() {
        isManual = true
        check()
    }

    @objc private func checkIfNeeded() {
        guard isAutomatic, !isSnoozed else { return }
        if let lastCheck = defaults.object(forKey: Key.lastCheck) as? Date {
            guard abs(lastCheck.timeIntervalSinceNow) >= Self.day else { return }
        }
        check()
    }

    private var isSnoozed: Bool {
        guard let until = defaults.object(forKey: Key.snoozeUntil) as? Date else { return false }
        return until > Date()
    }

    private func check() {
        guard checkTask == nil, !isShowingAlert else { return }
        checkTask = Task { [weak self] in
            let result = await Self.fetchLatestRelease()
            self?.finish(result)
        }
    }

    private func finish(_ result: CheckResult) {
        checkTask = nil
        if result != .unavailable {
            defaults.set(Date(), forKey: Key.lastCheck)
        }

        let isManual = self.isManual
        self.isManual = false
        isShowingAlert = true
        // Task 안에서 runModal을 부르면 창이 닫힐 때까지 메인 큐가 멈춰 종료 신호도 처리하지 못한다.
        RunLoop.main.perform(inModes: [.default]) { [weak self] in
            MainActor.assumeIsolated {
                self?.present(result, isManual: isManual)
                self?.isShowingAlert = false
            }
        }
    }

    // MARK: 버전 조회

    /// API 호출 횟수 제한을 피하려고 최신 릴리스 페이지가 이동하는 주소에서 태그를 읽는다.
    private static func fetchLatestRelease() async -> CheckResult {
        guard let url = AppInfo.latestReleaseURL else { return .unavailable }

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.httpMethod = "HEAD"
        request.setValue("CursorGlow", forHTTPHeaderField: "User-Agent")
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return .unavailable }
            guard let pageURL = http.url else { return .unavailable }
            return compare(local: AppInfo.version, releaseURL: pageURL)
        }
        catch {
            // 실패 안내는 직접 확인할 때만 필요하므로 결과로 넘긴다.
            return .unavailable
        }
    }

    static func compare(local: String, releaseURL: URL) -> CheckResult {
        guard let remote = tagName(from: releaseURL) else { return .unavailable }
        guard let localVersion = AppVersion(local), let remoteVersion = AppVersion(remote) else { return .unavailable }
        return localVersion < remoteVersion ? .updateAvailable(remote: remote, pageURL: releaseURL) : .upToDate
    }

    /// `.../releases/tag/1.2.3` 주소에서 태그를 꺼낸다.
    static func tagName(from url: URL) -> String? {
        let parts = url.pathComponents
        guard let index = parts.firstIndex(of: "tag"), index + 1 < parts.count else { return nil }
        return parts[index + 1]
    }

    // MARK: 안내

    private func present(_ result: CheckResult, isManual: Bool) {
        let alert = NSAlert.allowingTermination()
        switch result {
        case let .updateAvailable(remote, pageURL):
            alert.messageText = "CursorGlow 새 버전이 있습니다"
            alert.informativeText = "새 버전 \(remote), 현재 버전 \(AppInfo.version)\n\nGitHub에서 내려받아 응용 프로그램 폴더의 앱을 교체해 주세요."
            alert.addButton(withTitle: "GitHub에서 받기")
            alert.addButton(withTitle: "나중에").keyEquivalent = "\u{1b}"
            alert.showsSuppressionButton = !isManual
            alert.suppressionButton?.title = "일주일 동안 보지 않기"
            let response = run(alert)
            if !isManual, alert.suppressionButton?.state == .on {
                defaults.set(Date().addingTimeInterval(7 * Self.day), forKey: Key.snoozeUntil)
            }
            if response == .alertFirstButtonReturn {
                NSWorkspace.shared.open(pageURL)
            }
        case .upToDate:
            guard isManual else { return }
            alert.messageText = "최신 버전입니다"
            alert.informativeText = "현재 버전 \(AppInfo.version)"
            run(alert)
        case .unavailable:
            guard isManual else { return }
            alert.messageText = "업데이트를 확인하지 못했습니다"
            alert.informativeText = "네트워크 상태를 확인한 뒤 다시 시도해 주세요."
            run(alert)
        }
    }

    @discardableResult
    private func run(_ alert: NSAlert) -> NSApplication.ModalResponse {
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal()
    }
}
