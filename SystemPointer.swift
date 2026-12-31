import AppKit
import ServiceManagement

// MARK: - macOS 포인터

/// 시스템 포인터의 상태를 읽고 크기를 바꾼다.
/// 공개 API가 없는 기능은 실행 중에 함수를 찾아 쓰고, 없으면 해당 기능만 끈다.
enum SystemPointer {
    static let scaleRange: ClosedRange<Double> = 1...4

    private typealias VisibilityFunction = @convention(c) () -> Int32
    private typealias ConnectionFunction = @convention(c) () -> Int32
    private typealias SetScaleFunction = @convention(c) (Int32, Float) -> Int32

    private static let preferencesDomain = "com.apple.universalaccess" as CFString

    /// CGCursorIsVisible은 SDK에서 지원 중단되어 Swift로 직접 호출할 수 없다.
    private static let visibilityFunction = symbol("CGCursorIsVisible", as: VisibilityFunction.self)
    private static let connectionFunction = symbol("SLSMainConnectionID", as: ConnectionFunction.self)
    private static let setScaleFunction = symbol("SLSSetCursorScale", as: SetScaleFunction.self)

    private static func symbol<T>(_ name: String, as type: T.Type) -> T? {
        guard let handle = dlopen(nil, RTLD_LAZY) else { return nil }
        guard let address = dlsym(handle, name) else { return nil }
        return unsafeBitCast(address, to: type)
    }

    /// 다른 앱이 숨긴 경우도 반영된다. 확인할 수 없으면 보이는 것으로 본다.
    static var isVisible: Bool {
        guard let visibilityFunction else { return true }
        return visibilityFunction() != 0
    }

    // MARK: 크기

    static var canChangeScale: Bool {
        connectionFunction != nil && setScaleFunction != nil
    }

    /// 시스템 설정에 저장된 크기. 앱이 바꾼 크기는 여기에 반영되지 않는다.
    static var systemScale: Double {
        CFPreferencesAppSynchronize(preferencesDomain)
        let value = CFPreferencesCopyAppValue("mouseDriverCursorSize" as CFString, preferencesDomain)
        guard let scale = (value as? NSNumber)?.doubleValue else { return 1 }
        return min(max(scale, scaleRange.lowerBound), scaleRange.upperBound)
    }

    /// 화면에 보이는 크기만 바꾼다. 시스템 설정에는 저장되지 않는다.
    static func setScale(_ scale: Double) {
        guard let connectionFunction, let setScaleFunction else { return }
        let value = min(max(scale, scaleRange.lowerBound), scaleRange.upperBound)
        let error = setScaleFunction(connectionFunction(), Float(value))
        if error != 0 {
            NSLog("포인터 크기를 바꾸지 못했습니다: \(error)")
        }
    }

    // MARK: 색

    // 색은 macOS가 다른 앱의 저장을 거부하므로 읽기만 한다.
    static var outlineColor: RGBColor? { color(forKey: "cursorOutline") }
    static var fillColor: RGBColor? { color(forKey: "cursorFill") }

    private static func color(forKey key: String) -> RGBColor? {
        CFPreferencesAppSynchronize(preferencesDomain)
        let value = CFPreferencesCopyAppValue(key as CFString, preferencesDomain)
        guard let parts = value as? [String: Double] else { return nil }
        guard let red = parts["red"], let green = parts["green"], let blue = parts["blue"] else { return nil }
        return RGBColor(red, green, blue)
    }

    static func openSystemSettings() {
        let address = "x-apple.systempreferences:com.apple.Accessibility-Settings.extension?Seeing_Display"
        guard let url = URL(string: address) else { return }
        NSWorkspace.shared.open(url)
    }
}

// MARK: - 로그인 시 자동 실행

enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }
    static var needsApproval: Bool { SMAppService.mainApp.status == .requiresApproval }

    /// 빌드할 때마다 지워지는 폴더에 있으면 자동 실행이 끊길 수 있다.
    static var isInApplicationsFolder: Bool {
        let folders = FileManager.default.urls(for: .applicationDirectory, in: [.localDomainMask, .userDomainMask])
        return folders.contains { Bundle.main.bundlePath.hasPrefix($0.path + "/") }
    }

    static func setEnabled(_ isEnabled: Bool) throws {
        if isEnabled {
            try SMAppService.mainApp.register()
        }
        else {
            try SMAppService.mainApp.unregister()
        }
    }

    static func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
