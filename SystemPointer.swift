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
    /// 입력하느라 숨겨진 포인터가 마우스를 움직여 다시 나타난 뒤에도 한동안 false일 수 있다.
    static var isVisible: Bool {
        guard let visibilityFunction else { return true }
        return visibilityFunction() != 0
    }

    /// 마지막으로 키를 누른 뒤 지난 시간(초). 어떤 키인지는 알 수 없고 지난 시간만 읽는다.
    static var secondsSinceLastKeyDown: TimeInterval {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
    }

    /// 마지막 키 입력이 이 맥의 키보드가 아니라 원격 접속 같은 프로그램에서 왔는지.
    /// 두 값은 0.5초 간격으로 갱신되므로 1초 넘게 차이 날 때만 그렇게 본다.
    static var isLastKeyDownRemote: Bool {
        let physical = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown)
        return physical - secondsSinceLastKeyDown > 1
    }

    // MARK: 모양

    /// 포인터 모양이 바뀔 때마다 달라지는 번호. 모양을 읽는 것보다 훨씬 가볍다. 확인할 수 없으면 nil이다.
    static var shapeSeed: Int32? { shapeSeedFunction?() }

    /// 기준점(클릭 위치)에서 빛의 중심을 둘 곳까지의 거리. 포인터 크기 1배 기준이고 위쪽이 +y다.
    /// 눈에 보이는 모양을 감싸는 가장 작은 원의 중심에 둔다. 사각형의 가운데를 쓰면 화살표에서 오른쪽으로 치우쳐 보인다.
    /// 화살표는 여기서 끝 쪽으로 조금 더 옮긴다.
    /// 모양을 읽을 수 없으면 nil을 반환한다.
    static func visibleCenterOffset() -> CGPoint? {
        guard let cursor = NSCursor.currentSystem else { return nil }
        let size = cursor.image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let points = visibleEdgePoints(of: cursor.image)
        guard let center = enclosingCircleCenter(of: points) else { return nil }

        // hotSpot은 왼쪽 위가 원점이고 center는 왼쪽 아래가 원점이다.
        let hotSpot = CGPoint(x: cursor.hotSpot.x, y: size.height - cursor.hotSpot.y)
        let ratio = isArrow(points, hotSpot: hotSpot) ? arrowCenterRatio : 1
        return CGPoint(x: (center.x - hotSpot.x) * ratio, y: (center.y - hotSpot.y) * ratio)
    }

    /// 화살표는 시선이 뾰족한 끝으로 가서 가운데에 두어도 오른쪽 아래로 치우쳐 보인다.
    /// 그래서 기준점에서 중심까지 거리의 이 비율만큼만 떨어뜨린다. 눈으로 비교해 정한 값이다.
    private static let arrowCenterRatio: CGFloat = 0.85

    /// 기준점이 모양의 왼쪽 위 모서리에 있으면 화살표로 본다. I자나 손 모양은 기준점이 모서리에서 떨어져 있다.
    private static func isArrow(_ points: [CGPoint], hotSpot: CGPoint) -> Bool {
        guard let minX = points.map(\.x).min(), let maxY = points.map(\.y).max() else { return false }
        let tolerance: CGFloat = 1.5
        return abs(minX - hotSpot.x) <= tolerance && abs(maxY - hotSpot.y) <= tolerance
    }

    /// 그림자처럼 옅은 부분을 뺀 모양의 줄마다 왼쪽 끝과 오른쪽 끝. 감싸는 원을 구하는 데는 이 점들이면 충분하다.
    private static func visibleEdgePoints(of image: NSImage) -> [CGPoint] {
        // 낮은 해상도로 읽으면 감싸는 원의 중심이 눈에 띄게 틀어지므로 확대해서 읽는다.
        let ratio = min(8, 256 / max(image.size.width, image.size.height))
        let width = Int((image.size.width * ratio).rounded(.up))
        let height = Int((image.size.height * ratio).rounded(.up))
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return [] }
        guard let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return [] }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        image.draw(in: NSRect(x: 0, y: 0, width: width, height: height))
        NSGraphicsContext.restoreGraphicsState()

        guard let data = bitmap.bitmapData else { return [] }
        var points: [CGPoint] = []
        for y in 0..<height {
            let row = data + y * bitmap.bytesPerRow
            guard let minX = (0..<width).first(where: { row[$0 * 4 + 3] > 128 }) else { continue }
            guard let maxX = (0..<width).last(where: { row[$0 * 4 + 3] > 128 }) else { continue }
            // 비트맵은 위쪽 줄부터 저장되므로 위아래를 뒤집는다.
            let pointY = (CGFloat(height - y) - 0.5) / ratio
            points.append(CGPoint(x: (CGFloat(minX) + 0.5) / ratio, y: pointY))
            points.append(CGPoint(x: (CGFloat(maxX) + 0.5) / ratio, y: pointY))
        }
        return points
    }

    /// 모든 점을 감싸는 가장 작은 원의 중심.
    /// 가장 먼 점 쪽으로 조금씩 덜 움직이는 과정을 반복해 구하며, 오차는 화면에서 구분할 수 없을 만큼 작다.
    private static func enclosingCircleCenter(of points: [CGPoint]) -> CGPoint? {
        guard var center = points.first else { return nil }
        for step in 1...1000 {
            var farthest = center
            var farthestDistance: CGFloat = 0
            for point in points {
                let dx = point.x - center.x
                let dy = point.y - center.y
                let distance = dx * dx + dy * dy
                if distance > farthestDistance {
                    farthest = point
                    farthestDistance = distance
                }
            }
            center.x += (farthest.x - center.x) / CGFloat(step + 1)
            center.y += (farthest.y - center.y) / CGFloat(step + 1)
        }
        return center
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
