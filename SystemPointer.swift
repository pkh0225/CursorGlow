import AppKit
import ServiceManagement

// MARK: - macOS 포인터

/// 시스템 포인터의 상태를 읽고 크기를 바꾼다.
/// 공개 API가 없는 기능은 실행 중에 함수를 찾아 쓰고, 없으면 해당 기능만 끈다.
enum SystemPointer {
    static let scaleRange: ClosedRange<Double> = 1...4

    private typealias VisibilityFunction = @convention(c) () -> Int32
    private typealias ShapeSeedFunction = @convention(c) () -> Int32
    private typealias ConnectionFunction = @convention(c) () -> Int32
    private typealias SetScaleFunction = @convention(c) (Int32, Float) -> Int32

    private static let preferencesDomain = "com.apple.universalaccess" as CFString

    /// CGCursorIsVisible은 SDK에서 지원 중단되어 Swift로 직접 호출할 수 없다.
    private static let visibilityFunction = symbol("CGCursorIsVisible", as: VisibilityFunction.self)
    private static let shapeSeedFunction = symbol("SLSCurrentCursorSeed", as: ShapeSeedFunction.self)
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

    // MARK: 모양

    /// 포인터 모양이 바뀔 때마다 달라지는 번호. 모양을 읽는 것보다 훨씬 가볍다. 확인할 수 없으면 nil이다.
    static var shapeSeed: Int32? { shapeSeedFunction?() }

    /// 기준점(클릭 위치)에서 눈에 보이는 모양의 가운데까지의 거리. 포인터 크기 1배 기준이고 위쪽이 +y다.
    /// 모양을 읽을 수 없으면 nil을 반환한다.
    static func visibleCenterOffset() -> CGPoint? {
        guard let cursor = NSCursor.currentSystem else { return nil }
        let size = cursor.image.size
        guard size.width > 0, size.height > 0 else { return nil }
        guard let visible = visibleRect(of: cursor.image) else { return nil }

        // hotSpot은 왼쪽 위가 원점이고 visible은 왼쪽 아래가 원점이다.
        return CGPoint(
            x: visible.midX - cursor.hotSpot.x,
            y: visible.midY - (size.height - cursor.hotSpot.y)
        )
    }

    /// 그림자처럼 옅은 부분을 뺀 영역
    private static func visibleRect(of image: NSImage) -> CGRect? {
        let ratio = min(2, 256 / max(image.size.width, image.size.height))
        let width = Int((image.size.width * ratio).rounded(.up))
        let height = Int((image.size.height * ratio).rounded(.up))
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return nil }
        guard let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        image.draw(in: NSRect(x: 0, y: 0, width: width, height: height))
        NSGraphicsContext.restoreGraphicsState()

        guard let data = bitmap.bitmapData else { return nil }
        var minX = width, maxX = -1, minY = height, maxY = -1
        for y in 0..<height {
            for x in 0..<width where data[y * bitmap.bytesPerRow + x * 4 + 3] > 128 {
                minX = min(minX, x)
                maxX = max(maxX, x)
                minY = min(minY, y)
                maxY = max(maxY, y)
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        return CGRect(
            x: CGFloat(minX) / ratio,
            y: CGFloat(height - 1 - maxY) / ratio,
            width: CGFloat(maxX - minX + 1) / ratio,
            height: CGFloat(maxY - minY + 1) / ratio
        )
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
