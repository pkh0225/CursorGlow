import AppKit

final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let store: SettingsStore
    private let updateChecker: UpdateChecker

    // 포인터
    private let currentOutline = SwatchView()
    private let currentFill = SwatchView()
    private let recommendedOutline = SwatchView()
    private let recommendedFill = SwatchView()
    private let recommendedRow = NSStackView()
    private let scaleSlider = NSSlider()
    private let scaleLabel = NSTextField(labelWithString: "")
    private let resetScaleButton = NSButton()

    // 빛
    private let glowWell = PanelColorWell()
    private let diameterSlider = NSSlider()
    private let diameterLabel = NSTextField(labelWithString: "")
    private let resetDiameterButton = NSButton()
    private let strengthSlider = NSSlider()
    private let strengthLabel = NSTextField(labelWithString: "")
    private let resetStrengthButton = NSButton()
    private let pulseCheckbox = NSButton()
    private let pausePulseCheckbox = NSButton()
    private let rippleCheckbox = NSButton()

    // 일반
    private let loginCheckbox = NSButton()
    private let updateCheckbox = NSButton()
    private let loginNote = NSTextField(wrappingLabelWithString: "")
    private let loginSettingsButton = NSButton()

    /// 필요할 때만 보여 주는 줄
    private var recommendedGridRow: NSGridRow?
    private var loginNoteGridRow: NSGridRow?
    private var loginSettingsGridRow: NSGridRow?

    init(store: SettingsStore, updateChecker: UpdateChecker) {
        self.store = store
        self.updateChecker = updateChecker
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 580, height: 600),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "CursorGlow 설정"
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
        setUpControls()
        setUpLayout()
        refresh()
        window.center()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func show() {
        refresh()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    // MARK: 화면 구성

    private func setUpControls() {
        configure(scaleSlider, range: SystemPointer.scaleRange, action: #selector(scaleChanged), label: "포인터 크기")
        configure(diameterSlider, range: GlowSettings.diameterRange, action: #selector(diameterChanged), label: "빛 크기")
        configure(strengthSlider, range: GlowSettings.strengthRange, action: #selector(strengthChanged), label: "빛 세기")

        // 숫자의 자릿수가 달라져도 옆에 있는 버튼이 움직이지 않게 한다.
        for label in [scaleLabel, diameterLabel, strengthLabel] {
            label.widthAnchor.constraint(greaterThanOrEqualToConstant: 42).isActive = true
        }

        configure(resetScaleButton, title: "원래 크기", action: #selector(resetScale))
        configure(resetDiameterButton, title: "기본 크기", action: #selector(resetDiameter))
        configure(resetStrengthButton, title: "기본 세기", action: #selector(resetStrength))
        configure(loginSettingsButton, title: "로그인 항목 열기…", action: #selector(openLoginSettings))
        configureCheckbox(pulseCheckbox, title: "커졌다 작아지는 효과", action: #selector(pulseChanged))
        configureCheckbox(pausePulseCheckbox, title: "포인터가 멈추면 이 효과도 멈추기", action: #selector(pausePulseChanged))
        configureCheckbox(rippleCheckbox, title: "클릭할 때 퍼지는 효과", action: #selector(rippleChanged))
        configureCheckbox(loginCheckbox, title: "로그인할 때 자동으로 실행", action: #selector(loginChanged))

        configureCheckbox(updateCheckbox, title: "새 버전 자동으로 확인 (실행할 때, 하루에 한 번)", action: #selector(updateCheckChanged))

        glowWell.target = self
        glowWell.action = #selector(glowColorChanged)
        glowWell.setAccessibilityLabel("빛 색")
        // macOS 14부터는 색 칸의 설정이 색상 창의 불투명도 표시를 정한다.
        if #available(macOS 14.0, *) {
            glowWell.supportsAlpha = false
        }
        else {
            NSColorPanel.shared.showsAlpha = false
        }

        configureNote(loginNote)
    }

    private func configureNote(_ label: NSTextField) {
        label.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        label.textColor = .secondaryLabelColor
        label.preferredMaxLayoutWidth = 380
    }

    private func configure(_ slider: NSSlider, range: ClosedRange<Double>, action: Selector, label: String) {
        slider.minValue = range.lowerBound
        slider.maxValue = range.upperBound
        slider.isContinuous = true
        slider.target = self
        slider.action = action
        slider.setAccessibilityLabel(label)
        slider.widthAnchor.constraint(equalToConstant: 230).isActive = true
    }

    private func configure(_ button: NSButton, title: String, action: Selector) {
        button.title = title
        button.bezelStyle = .rounded
        button.target = self
        button.action = action
    }

    private func configureCheckbox(_ button: NSButton, title: String, action: Selector) {
        button.setButtonType(.switch)
        button.title = title
        button.target = self
        button.action = action
    }

    private func setUpLayout() {
        let openPointerSettings = NSButton()
        configure(openPointerSettings, title: "시스템 설정에서 색 바꾸기…", action: #selector(openPointerSettingsClicked))
        let resetAll = NSButton()
        configure(resetAll, title: "모두 처음으로 되돌리기…", action: #selector(resetAllClicked))

        [swatchLabel("외부"), recommendedOutline, swatchLabel("내부"), recommendedFill].forEach(recommendedRow.addArrangedSubview)

        let pauseNote = NSTextField(wrappingLabelWithString: "\(Int(GlowStyle.idleDelay))초 동안 움직이지 않으면 빛은 그대로 두고 반복 효과만 멈춥니다. 켜 두면 CPU 사용을 줄일 수 있습니다.")
        configureNote(pauseNote)

        let pointerColorNote = NSTextField(wrappingLabelWithString: "macOS가 다른 앱의 변경을 막아 포인터 색은 여기서 바꿀 수 없습니다. 아래 버튼으로 시스템 설정을 열어 '포인터 외곽 색상'과 '포인터 채우기 색상'을 직접 바꿔 주세요.")
        configureNote(pointerColorNote)

        let pointerGrid = grid([
            ("현재 색", row([swatchLabel("외부"), currentOutline, swatchLabel("내부"), currentFill])),
            ("추천 색", recommendedRow),
            ("", pointerColorNote),
            ("", openPointerSettings),
            ("크기", row([scaleSlider, scaleLabel, resetScaleButton]))
        ])
        let glowGrid = grid([
            ("색", glowWell),
            ("크기", row([diameterSlider, diameterLabel, resetDiameterButton])),
            ("세기", row([strengthSlider, strengthLabel, resetStrengthButton])),
            ("효과", pulseCheckbox),
            ("", pausePulseCheckbox),
            ("", pauseNote),
            ("", rippleCheckbox)
        ])
        let generalGrid = grid([
            ("자동 실행", loginCheckbox),
            ("", loginNote),
            ("", loginSettingsButton),
            ("업데이트", updateCheckbox),
            ("초기화", resetAll)
        ])

        recommendedGridRow = pointerGrid.cell(for: recommendedRow)?.row
        loginNoteGridRow = generalGrid.cell(for: loginNote)?.row
        loginSettingsGridRow = generalGrid.cell(for: loginSettingsButton)?.row

        let stack = NSStackView(views: [
            header("추천 조합"), presetRow(),
            header("포인터"), pointerGrid,
            header("빛"), glowGrid,
            header("일반"), generalGrid
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 24, bottom: 20, right: 24)
        for view in stack.arrangedSubviews.dropLast() where !(view is NSTextField) {
            stack.setCustomSpacing(20, after: view)
        }

        guard let contentView = window?.contentView else { return }
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: contentView.topAnchor),
            stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor)
        ])
    }

    private func presetRow() -> NSView {
        let buttons = GlowPreset.all.enumerated().map { index, preset in
            let button = NSButton(
                title: preset.name,
                image: PresetArtwork.image(for: preset),
                target: self,
                action: #selector(presetClicked)
            )
            button.tag = index
            button.isBordered = false
            button.imagePosition = .imageAbove
            button.toolTip = "\(preset.name) 조합 적용"
            return button
        }
        return row(buttons, spacing: 12)
    }

    private func header(_ title: String) -> NSTextField {
        let label = NSTextField(labelWithString: title)
        label.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        return label
    }

    private func swatchLabel(_ title: String) -> NSTextField {
        let label = NSTextField(labelWithString: title)
        label.textColor = .secondaryLabelColor
        return label
    }

    private func row(_ views: [NSView], spacing: CGFloat = 8) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.spacing = spacing
        return stack
    }

    private func grid(_ rows: [(String, NSView)]) -> NSGridView {
        let grid = NSGridView(views: rows.map { [NSTextField(labelWithString: $0.0), $0.1] })
        grid.rowSpacing = 8
        grid.columnSpacing = 12
        grid.rowAlignment = .none
        grid.yPlacement = .center
        grid.column(at: 0).width = 70
        grid.column(at: 0).xPlacement = .trailing
        return grid
    }

    // MARK: 현재 값 표시

    private func refresh() {
        let settings = store.settings

        currentOutline.color = SystemPointer.outlineColor
        currentFill.color = SystemPointer.fillColor
        let preset = GlowPreset.find(settings.presetID)
        recommendedOutline.color = preset?.pointerOutline
        recommendedFill.color = preset?.pointerFill
        recommendedGridRow?.isHidden = preset == nil

        let scale = settings.pointerScale?.value ?? SystemPointer.systemScale
        scaleSlider.doubleValue = scale
        scaleSlider.isEnabled = SystemPointer.canChangeScale
        scaleLabel.stringValue = SystemPointer.canChangeScale
            ? String(format: "%.1f배", scale)
            : "이 macOS에서는 바꿀 수 없음"
        resetScaleButton.isEnabled = settings.pointerScale != nil

        // 사용자가 색을 고르는 중에는 같은 값을 다시 넣지 않는다.
        if RGBColor(glowWell.color) != settings.glowColor {
            glowWell.color = settings.glowColor.nsColor
        }
        diameterSlider.doubleValue = settings.glowDiameter
        diameterLabel.stringValue = "\(Int(settings.glowDiameter.rounded()))pt"
        resetDiameterButton.isEnabled = settings.glowDiameter != settings.defaultGlowDiameter
        strengthSlider.doubleValue = settings.glowStrength
        strengthLabel.stringValue = "\(Int((settings.glowStrength * 100).rounded()))%"
        resetStrengthButton.isEnabled = settings.glowStrength != GlowSettings.defaultGlowStrength
        pulseCheckbox.state = settings.isPulseEnabled ? .on : .off
        pausePulseCheckbox.state = settings.pausesPulseWhenIdle ? .on : .off
        pausePulseCheckbox.isEnabled = settings.isPulseEnabled
        rippleCheckbox.state = settings.isRippleEnabled ? .on : .off

        updateCheckbox.state = updateChecker.isAutomatic ? .on : .off
        refreshLoginItem()
    }

    func refreshLoginItem() {
        loginCheckbox.state = LoginItem.isEnabled ? .on : .off
        loginSettingsGridRow?.isHidden = !LoginItem.needsApproval
        if LoginItem.needsApproval {
            loginNote.stringValue = "시스템 설정의 로그인 항목에서 CursorGlow를 허용해야 자동 실행됩니다."
        }
        else if !LoginItem.isInApplicationsFolder {
            loginNote.stringValue = "앱을 응용 프로그램 폴더로 옮긴 뒤 켜는 것이 좋습니다. 지금 위치의 앱이 지워지면 자동 실행되지 않습니다."
        }
        else {
            loginNote.stringValue = ""
        }
        loginNoteGridRow?.isHidden = loginNote.stringValue.isEmpty
    }

    /// 시스템 설정에 다녀온 뒤 바뀐 값을 보여 준다.
    func windowDidBecomeKey(_ notification: Notification) {
        store.discardOutdatedPointerScale()
        refresh()
    }

    func windowWillClose(_ notification: Notification) {
        glowWell.deactivate()
    }

    // MARK: 동작

    @objc private func presetClicked(_ sender: NSButton) {
        guard GlowPreset.all.indices.contains(sender.tag), let window else { return }
        let preset = GlowPreset.all[sender.tag]

        let alert = NSAlert.allowingTermination()
        alert.messageText = "'\(preset.name)' 조합을 적용할까요?"
        alert.informativeText = """
        빛 색 \(preset.glowColor.hex), 빛 크기 \(Int(preset.glowDiameter))pt, 포인터 크기 \(preset.pointerScale)배로 바로 바뀝니다.

        포인터 색은 시스템 설정에서 직접 바꿔야 합니다.
        외부(윤곽선) \(preset.pointerOutline.hex), 내부(채우기) \(preset.pointerFill.hex)
        """
        alert.icon = PresetArtwork.image(for: preset)
        alert.addButton(withTitle: "적용")
        alert.addButton(withTitle: "취소")
        alert.addButton(withTitle: "적용하고 시스템 설정 열기")
        alert.beginSheetModal(for: window) { [weak self] response in
            // 앱이 종료되면서 확인 창이 닫힐 때도 호출되므로 적용 버튼을 누른 경우만 처리한다.
            guard response == .alertFirstButtonReturn || response == .alertThirdButtonReturn else { return }
            guard let self else { return }

            self.store.apply(preset)
            self.refresh()
            if response == .alertThirdButtonReturn {
                SystemPointer.openSystemSettings()
            }
        }
    }

    @objc private func resetAllClicked() {
        guard let window else { return }
        let alert = NSAlert.allowingTermination()
        alert.messageText = "모두 처음으로 되돌릴까요?"
        alert.informativeText = "빛 설정은 기본값으로, 포인터 크기는 시스템 설정의 크기로 돌아갑니다. 포인터 색, 자동 실행, 업데이트 확인은 바뀌지 않습니다."
        alert.addButton(withTitle: "되돌리기")
        alert.addButton(withTitle: "취소")
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn else { return }

            self.store.settings = GlowSettings()
            self.refresh()
        }
    }

    @objc private func openPointerSettingsClicked() {
        SystemPointer.openSystemSettings()
    }

    @objc private func scaleChanged() {
        store.setPointerScale(scaleSlider.doubleValue)
        refresh()
    }

    @objc private func resetScale() {
        store.settings.pointerScale = nil
        refresh()
    }

    @objc private func glowColorChanged() {
        guard let color = RGBColor(glowWell.color) else { return }
        store.settings.glowColor = color
    }

    @objc private func diameterChanged() {
        store.settings.glowDiameter = diameterSlider.doubleValue.rounded()
        refresh()
    }

    @objc private func resetDiameter() {
        store.settings.glowDiameter = store.settings.defaultGlowDiameter
        refresh()
    }

    @objc private func strengthChanged() {
        store.settings.glowStrength = strengthSlider.doubleValue
        refresh()
    }

    @objc private func resetStrength() {
        store.settings.glowStrength = GlowSettings.defaultGlowStrength
        refresh()
    }

    @objc private func pulseChanged() {
        store.settings.isPulseEnabled = pulseCheckbox.state == .on
        refresh()
    }

    @objc private func pausePulseChanged() {
        store.settings.pausesPulseWhenIdle = pausePulseCheckbox.state == .on
    }

    @objc private func rippleChanged() {
        store.settings.isRippleEnabled = rippleCheckbox.state == .on
    }

    @objc private func loginChanged() {
        do {
            try LoginItem.setEnabled(loginCheckbox.state == .on)
        }
        catch {
            // 승인 대기 상태는 아래에서 안내하므로 오류 창을 띄우지 않는다.
            if !LoginItem.needsApproval, let window {
                NSAlert(error: error).beginSheetModal(for: window)
            }
        }
        refreshLoginItem()
    }

    @objc private func updateCheckChanged() {
        updateChecker.isAutomatic = updateCheckbox.state == .on
    }

    @objc private func openLoginSettings() {
        LoginItem.openSystemSettings()
    }
}

// MARK: - 색 선택 칸

/// 선택이 해제되면 색상 창도 닫는다. 그러지 않으면 색을 골라도 반영되지 않는 창이 남는다.
final class PanelColorWell: NSColorWell {
    override func deactivate() {
        super.deactivate()
        NSColorPanel.shared.orderOut(nil)
    }
}

// MARK: - 색 견본

/// 색 원과 HEX 값을 함께 보여 준다. HEX는 선택해서 복사할 수 있다.
final class SwatchView: NSStackView {
    private let imageView = NSImageView()
    private let label = NSTextField(labelWithString: "")

    var color: RGBColor? {
        didSet { update() }
    }

    init() {
        super.init(frame: .zero)
        spacing = 4
        label.isSelectable = true
        label.font = .monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        addArrangedSubview(imageView)
        addArrangedSubview(label)
        update()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    private func update() {
        label.stringValue = color?.hex ?? "없음"
        imageView.isHidden = color == nil
        guard let color else { return }
        imageView.image = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { rect in
            let circle = NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1))
            color.nsColor.setFill()
            circle.fill()
            NSColor.separatorColor.setStroke()
            circle.stroke()
            return true
        }
    }
}

// MARK: - 추천 조합 그림

enum PresetArtwork {
    static func image(for preset: GlowPreset) -> NSImage {
        let size = NSSize(width: 92, height: 72)
        let image = NSImage(size: size, flipped: false) { rect in
            let card = NSBezierPath(roundedRect: rect, xRadius: 10, yRadius: 10)
            // 라이트 모드에서는 흰색, 다크 모드에서는 어두운 색이 된다. 앱이 켜진 채 테마가 바뀌어도 따라간다.
            NSColor.textBackgroundColor.setFill()
            card.fill()
            NSGraphicsContext.saveGraphicsState()
            card.addClip()

            let center = NSPoint(x: rect.midX, y: rect.midY)
            let color = preset.glowColor.nsColor
            let gradient = NSGradient(colors: [
                color.withAlphaComponent(0.85), color.withAlphaComponent(0.35), color.withAlphaComponent(0)
            ])
            let radius = preset.glowDiameter * 0.38
            gradient?.draw(fromCenter: center, radius: 0, toCenter: center, radius: radius, options: [])

            let arrow = arrowPath(center: center, height: 28)
            arrow.lineJoinStyle = .round
            arrow.lineWidth = 5
            preset.pointerOutline.nsColor.setStroke()
            arrow.stroke()
            preset.pointerFill.nsColor.setFill()
            arrow.fill()
            NSGraphicsContext.restoreGraphicsState()

            // 바탕이 설정창 색과 비슷해서 테두리로 구분한다.
            let border = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 9.5, yRadius: 9.5)
            NSColor.tertiaryLabelColor.setStroke()
            border.stroke()
            return true
        }
        image.accessibilityDescription = preset.name
        return image
    }

    /// 포인터 모양. 좌표는 끝점이 (0, 0)이고 높이가 18인 화살표 기준이다.
    private static func arrowPath(center: NSPoint, height: CGFloat) -> NSBezierPath {
        let points: [(CGFloat, CGFloat)] = [
            (0, 0), (0, 15.5), (3.6, 12.2), (6.0, 18), (8.6, 16.9), (6.2, 11.3), (11, 11)
        ]
        let scale = height / 18
        let path = NSBezierPath()
        for (index, point) in points.enumerated() {
            let position = NSPoint(
                x: center.x + (point.0 - 5) * scale,
                y: center.y - (point.1 - 9) * scale
            )
            if index == 0 {
                path.move(to: position)
            }
            else {
                path.line(to: position)
            }
        }
        path.close()
        return path
    }
}
