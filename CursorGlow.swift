import AppKit
import QuartzCore

// MARK: - 조절용 값

enum GlowStyle {
    /// 빛의 중심부터 바깥까지의 불투명도 비율
    static let falloff: [CGFloat] = [1.0, 0.53, 0.17, 0.0]
    /// 빛 지름에 대한 클릭 효과의 최대 지름 비율
    static let rippleRatio: CGFloat = 1.33
    /// 포인터 모양을 읽지 못할 때 쓰는 화살표의 빛 중심(기준점에서의 거리, 포인터 크기 1배 기준)
    static let arrowCenterOffset = CGPoint(x: 3.0, y: -6.9)
    /// 커졌다 작아지는 한쪽 방향의 시간(초)
    static let pulseDuration: CFTimeInterval = 1.1
    /// 포인터가 이 시간(초) 동안 멈춰 있으면 반복 효과를 멈춘다.
    static let idleDelay: CFTimeInterval = 3
    /// 포인터가 숨겨졌는지, 멈춰 있는지 확인하는 간격(초)
    static let stateCheckInterval: TimeInterval = 0.1
    /// 포인터가 숨겨질 때 빛이 사라지는 시간(초)
    static let fadeOutDuration: TimeInterval = 0.12
}

// MARK: - 빛을 그리는 뷰

final class GlowView: NSView {
    /// 빛과 클릭 효과를 담는 크기 없는 레이어. 이 레이어의 위치가 효과의 중심이다.
    private let centerLayer = CALayer()
    private let glowLayer = CAGradientLayer()
    private var color = NSColor.clear
    private var diameter: CGFloat = 0
    /// 뷰의 가운데에서 효과의 중심까지의 거리. 창 위치로 나타낼 수 없는 소수점만큼만 쓴다.
    var centerOffset = CGPoint.zero {
        didSet {
            guard centerOffset != oldValue else { return }
            updateCenter()
        }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        setUpGlowLayer()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    private func setUpGlowLayer() {
        glowLayer.type = .radial
        glowLayer.locations = [0.0, 0.3, 0.65, 1.0]
        glowLayer.startPoint = CGPoint(x: 0.5, y: 0.5)
        glowLayer.endPoint = CGPoint(x: 1.0, y: 1.0)
        centerLayer.addSublayer(glowLayer)
        layer?.addSublayer(centerLayer)
    }

    private func updateCenter() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        centerLayer.position = CGPoint(x: bounds.midX + centerOffset.x, y: bounds.midY + centerOffset.y)
        CATransaction.commit()
    }

    func apply(_ settings: GlowSettings) {
        color = settings.glowColor.nsColor
        diameter = settings.glowDiameter

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glowLayer.colors = GlowStyle.falloff.map {
            color.withAlphaComponent($0 * settings.glowStrength).cgColor
        }
        glowLayer.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
        CATransaction.commit()
        updateCenter()
    }

    func setPulsing(_ isPulsing: Bool) {
        guard isPulsing != (glowLayer.animation(forKey: "pulse") != nil) else { return }
        guard isPulsing else {
            stopPulse()
            return
        }

        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = 0.82
        scale.toValue = 1.0

        let opacity = CABasicAnimation(keyPath: "opacity")
        opacity.fromValue = 0.7
        opacity.toValue = 1.0

        let pulse = CAAnimationGroup()
        pulse.animations = [scale, opacity]
        pulse.duration = GlowStyle.pulseDuration
        pulse.autoreverses = true
        pulse.repeatCount = .infinity
        pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        glowLayer.add(pulse, forKey: "pulse")
    }

    /// 멈추는 순간 크기가 튀지 않도록 지금 모습에서 원래 크기로 부드럽게 돌아간다.
    private func stopPulse() {
        let current = glowLayer.presentation()
        glowLayer.removeAnimation(forKey: "pulse")
        guard let current else { return }

        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = current.value(forKeyPath: "transform.scale")
        let opacity = CABasicAnimation(keyPath: "opacity")
        opacity.fromValue = current.opacity

        let settle = CAAnimationGroup()
        settle.animations = [scale, opacity]
        settle.duration = 0.4
        settle.timingFunction = CAMediaTimingFunction(name: .easeOut)
        glowLayer.add(settle, forKey: "settle")
    }

    func showRipple() {
        let diameter = self.diameter * GlowStyle.rippleRatio
        let ripple = CAShapeLayer()
        ripple.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
        ripple.path = CGPath(ellipseIn: ripple.bounds.insetBy(dx: 2, dy: 2), transform: nil)
        ripple.fillColor = color.withAlphaComponent(0.15).cgColor
        ripple.strokeColor = color.cgColor
        ripple.lineWidth = 3
        ripple.opacity = 0
        centerLayer.addSublayer(ripple)

        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = 0.15
        scale.toValue = 1.0

        let opacity = CABasicAnimation(keyPath: "opacity")
        opacity.fromValue = 0.9
        opacity.toValue = 0.0

        let group = CAAnimationGroup()
        group.animations = [scale, opacity]
        group.duration = 0.45
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak ripple] in
            ripple?.removeFromSuperlayer()
        }
        ripple.add(group, forKey: "ripple")
        CATransaction.commit()
    }
}

// MARK: - 클릭이 통과하는 투명 창

final class GlowPanel: NSPanel {
    let glowView: GlowView
    /// 기준점에서 빛의 중심까지의 거리(포인터 크기 1배 기준)
    var pointerCenterOffset = GlowStyle.arrowCenterOffset
    private var pointerScale = 1.0

    init() {
        // 실제 크기는 apply(_:pointerScale:)에서 정한다.
        let frame = NSRect(x: 0, y: 0, width: 100, height: 100)
        glowView = GlowView(frame: frame)
        super.init(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        contentView = glowView
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// 화면 가장자리에서도 시스템이 창 위치를 안쪽으로 밀지 않게 한다.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    func apply(_ settings: GlowSettings, pointerScale: Double) {
        self.pointerScale = pointerScale
        let side = (settings.glowDiameter * GlowStyle.rippleRatio + 8).rounded()
        setContentSize(NSSize(width: side, height: side))
        glowView.apply(settings)
    }

    /// 숨길 때는 짧게 페이드아웃하고, 다시 보일 때는 바로 표시한다.
    func setGlowVisible(_ isVisible: Bool, animated: Bool) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = animated && !isVisible ? GlowStyle.fadeOutDuration : 0
            animator().alphaValue = isVisible ? 1 : 0
        }
    }

    func follow(_ mouse: CGPoint) {
        let target = CGPoint(
            x: mouse.x + pointerCenterOffset.x * pointerScale - frame.width / 2,
            y: mouse.y + pointerCenterOffset.y * pointerScale - frame.height / 2
        )
        // 창은 1pt 단위로만 놓이므로 나머지는 창 안에서 옮긴다.
        let origin = CGPoint(x: target.x.rounded(), y: target.y.rounded())
        setFrameOrigin(origin)
        glowView.centerOffset = CGPoint(x: target.x - origin.x, y: target.y - origin.y)
    }
}

// MARK: - 앱

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let panel = GlowPanel()
    private let store = SettingsStore()
    private let updateChecker = UpdateChecker()
    private var settingsWindowController: SettingsWindowController?
    private var aboutWindowController: AboutWindowController?
    private var statusItem: NSStatusItem?
    private var toggleItem: NSMenuItem?
    private var loginMenuItem: NSMenuItem?
    private var terminateSignal: DispatchSourceSignal?
    private var monitors: [Any] = []
    private var stateTimer: Timer?
    /// 빛을 표시하고 있는지. macOS의 답과 다를 수 있다.
    private var isCursorVisible = true
    /// macOS가 마지막으로 답한 포인터 표시 여부
    private var isCursorReportedVisible = true
    private var shapeSeed: Int32?
    private var lastActivityTime = CACurrentMediaTime()
    private var isPointerIdle = false
    /// 앱이 마지막으로 적용한 포인터 크기. nil이면 시스템 크기 그대로다.
    private var appliedPointerScale: Double?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setUpMainMenu()
        setUpMenu()
        observeSystemChanges()
        store.discardOutdatedPointerScale()
        store.onChange = { [weak self] settings in
            self?.apply(settings)
        }
        apply(store.settings)
        start()
        updateChecker.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        stop()
        updateChecker.stop()
        // 바꾼 적이 있을 때만 시스템 설정의 크기로 되돌린다.
        if store.settings.pointerScale != nil {
            SystemPointer.setScale(SystemPointer.systemScale)
        }
    }

    /// 앱을 다시 열면 설정창을 보여 준다.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings()
        return false
    }

    private func observeSystemChanges() {
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        workspaceCenter.addObserver(
            self,
            selector: #selector(accessibilityOptionsChanged),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil
        )
        workspaceCenter.addObserver(
            self,
            selector: #selector(reapplyPointerScale),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(reapplyPointerScale),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        // pkill로 종료해도 포인터 크기를 되돌리도록 정상 종료 과정을 거친다.
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler {
            MainActor.assumeIsolated {
                NSApp.terminate(nil)
            }
        }
        source.resume()
        terminateSignal = source
    }

    private func apply(_ settings: GlowSettings) {
        let scale = settings.pointerScale?.value ?? SystemPointer.systemScale
        if appliedPointerScale != settings.pointerScale?.value {
            appliedPointerScale = settings.pointerScale?.value
            SystemPointer.setScale(scale)
        }
        panel.apply(settings, pointerScale: scale)
        panel.follow(NSEvent.mouseLocation)
        updatePulse()
    }

    /// 잠자기나 모니터 변경 뒤에도 앱에서 정한 크기를 유지한다.
    @objc private func reapplyPointerScale() {
        store.discardOutdatedPointerScale()
        guard let scale = store.settings.pointerScale?.value else { return }
        SystemPointer.setScale(scale)
    }

    /// 메뉴 막대에는 보이지 않지만 설정창과 색상 창에서 ⌘W, ⌘C 등을 쓰려면 필요하다.
    private func setUpMainMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "닫기", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        menu.addItem(withTitle: "오려두기", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        menu.addItem(withTitle: "복사하기", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        menu.addItem(withTitle: "붙여넣기", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        menu.addItem(withTitle: "전체 선택", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")

        let item = NSMenuItem()
        item.submenu = menu
        let mainMenu = NSMenu()
        mainMenu.addItem(item)
        NSApp.mainMenu = mainMenu
    }

    private func setUpMenu() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(
            systemSymbolName: "cursorarrow.rays",
            accessibilityDescription: "포인터 빛 효과"
        )

        let menu = NSMenu()
        let about = NSMenuItem(title: "CursorGlow 정보", action: #selector(openAbout), keyEquivalent: "")
        about.target = self
        menu.addItem(about)

        let update = NSMenuItem(title: "업데이트 확인…", action: #selector(checkForUpdates), keyEquivalent: "")
        update.target = self
        menu.addItem(update)
        menu.addItem(.separator())

        let toggle = NSMenuItem(title: "빛 효과 켜기", action: #selector(toggleGlow), keyEquivalent: "")
        toggle.target = self
        menu.addItem(toggle)

        let login = NSMenuItem(title: "로그인할 때 자동 실행", action: #selector(toggleLoginItem), keyEquivalent: "")
        login.target = self
        menu.addItem(login)

        let settings = NSMenuItem(title: "설정…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(
            title: "종료",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        ))
        menu.delegate = self
        item.menu = menu

        statusItem = item
        toggleItem = toggle
        loginMenuItem = login
    }

    /// 자동 실행은 시스템 설정에서도 바뀔 수 있어 메뉴를 열 때마다 확인한다.
    func menuNeedsUpdate(_ menu: NSMenu) {
        if LoginItem.needsApproval {
            loginMenuItem?.title = "로그인할 때 자동 실행 (허용 필요)"
            loginMenuItem?.state = .mixed
        }
        else {
            loginMenuItem?.title = "로그인할 때 자동 실행"
            loginMenuItem?.state = LoginItem.isEnabled ? .on : .off
        }
    }

    @objc private func toggleLoginItem() {
        guard !LoginItem.needsApproval else {
            LoginItem.openSystemSettings()
            return
        }

        do {
            try LoginItem.setEnabled(!LoginItem.isEnabled)
        }
        catch {
            NSApp.activate(ignoringOtherApps: true)
            NSAlert(error: error).runModal()
        }
        settingsWindowController?.refreshLoginItem()
    }

    @objc private func openAbout() {
        let controller = aboutWindowController ?? AboutWindowController()
        aboutWindowController = controller
        controller.show()
    }

    @objc private func checkForUpdates() {
        updateChecker.checkManually()
    }

    @objc private func openSettings() {
        let controller = settingsWindowController ?? SettingsWindowController(store: store, updateChecker: updateChecker)
        settingsWindowController = controller
        controller.show()
    }

    private func start() {
        guard monitors.isEmpty else { return }

        let mask: NSEvent.EventTypeMask = [
            .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged,
            .leftMouseDown, .rightMouseDown
        ]
        // global: 다른 앱으로 가는 이벤트, local: 이 앱의 메뉴로 오는 이벤트
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.handle(event)
        }) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.handle(event)
            return event
        }) {
            monitors.append(local)
        }

        updatePointerShape()
        panel.follow(NSEvent.mouseLocation)
        isCursorReportedVisible = SystemPointer.isVisible
        isCursorVisible = isCursorReportedVisible
        panel.setGlowVisible(isCursorVisible, animated: false)
        panel.orderFrontRegardless()
        markPointerActive()
        startStateTimer()
        updatePulse()
        toggleItem?.state = .on
    }

    private func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
        stateTimer?.invalidate()
        stateTimer = nil
        panel.orderOut(nil)
        toggleItem?.state = .off
    }

    /// 포인터가 숨겨지는 순간을 알려 주는 공개 알림이 없어 주기적으로 확인한다.
    private func startStateTimer() {
        let timer = Timer(
            timeInterval: GlowStyle.stateCheckInterval,
            target: self,
            selector: #selector(checkPointerState),
            userInfo: nil,
            repeats: true
        )
        timer.tolerance = GlowStyle.stateCheckInterval / 4
        // 메뉴가 열려 있는 동안에도 확인하도록 common 모드에 넣는다.
        RunLoop.main.add(timer, forMode: .common)
        stateTimer = timer
    }

    @objc private func checkPointerState() {
        updateCursorVisibility()
        // 마우스를 움직이지 않아도 앱이 모양을 바꿀 수 있다.
        if updatePointerShape() {
            panel.follow(NSEvent.mouseLocation)
        }

        guard !isPointerIdle else { return }
        guard CACurrentMediaTime() - lastActivityTime >= GlowStyle.idleDelay else { return }
        isPointerIdle = true
        updatePulse()
    }

    /// 포인터 모양이 바뀌었으면 빛의 중심을 새 모양의 가운데로 맞추고 true를 반환한다.
    @discardableResult
    private func updatePointerShape() -> Bool {
        let seed = SystemPointer.shapeSeed
        guard seed == nil || seed != shapeSeed else { return false }
        shapeSeed = seed

        // 숨겨진 상태처럼 모양을 읽을 수 없을 때는 마지막 위치를 유지한다.
        guard let offset = SystemPointer.visibleCenterOffset() else { return false }
        guard offset != panel.pointerCenterOffset else { return false }
        panel.pointerCenterOffset = offset
        return true
    }

    private func markPointerActive() {
        lastActivityTime = CACurrentMediaTime()
        guard isPointerIdle else { return }
        isPointerIdle = false
        updatePulse()
    }

    /// 포인터가 숨겨졌으면 빛도 숨긴다.
    /// 원격으로 입력할 때는 이 맥의 포인터가 숨겨져도 접속한 쪽 화면에는 포인터가 남아 있어 빛을 켜 둔다.
    /// 마우스를 움직인 뒤에도 macOS가 숨겨졌다고 답할 때가 있어, 새로 숨겨졌거나 움직인 뒤에 키를 눌렀을 때만 따른다.
    private func updateCursorVisibility() {
        let wasReportedVisible = isCursorReportedVisible
        isCursorReportedVisible = SystemPointer.isVisible
        guard !isCursorReportedVisible, !SystemPointer.isLastKeyDownRemote else {
            setCursorVisible(true)
            return
        }

        let hasTypedSinceActivity = SystemPointer.secondsSinceLastKeyDown < CACurrentMediaTime() - lastActivityTime
        guard wasReportedVisible || hasTypedSinceActivity else { return }
        setCursorVisible(false)
    }

    private func setCursorVisible(_ isVisible: Bool) {
        guard isVisible != isCursorVisible else { return }

        isCursorVisible = isVisible
        panel.setGlowVisible(isVisible, animated: true)
    }

    private func handle(_ event: NSEvent) {
        // 번호로 확인할 수 없으면 비용이 크므로 타이머에서만 모양을 읽는다.
        if SystemPointer.shapeSeed != nil {
            updatePointerShape()
        }
        panel.follow(NSEvent.mouseLocation)
        // 마우스를 쓰면 macOS의 답과 관계없이 빛을 켠다.
        isCursorReportedVisible = SystemPointer.isVisible
        setCursorVisible(true)
        markPointerActive()
        let isClick = event.type == .leftMouseDown || event.type == .rightMouseDown
        if isClick, store.settings.isRippleEnabled {
            panel.glowView.showRipple()
        }
    }

    @objc private func toggleGlow() {
        if monitors.isEmpty {
            start()
        }
        else {
            stop()
        }
    }

    @objc private func accessibilityOptionsChanged() {
        updatePulse()
    }

    /// 설정에서 껐거나, '동작 줄이기'가 켜져 있거나, 멈춘 포인터에서 쉬도록 했으면 고정된 빛만 표시한다.
    private func updatePulse() {
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let isPaused = store.settings.pausesPulseWhenIdle && isPointerIdle
        panel.glowView.setPulsing(store.settings.isPulseEnabled && !reduceMotion && !isPaused)
    }
}

@main
enum CursorGlowApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        // NSApplication.delegate는 weak이므로 실행 중 해제되지 않게 붙잡아 둔다.
        withExtendedLifetime(delegate) {
            app.run()
        }
    }
}
