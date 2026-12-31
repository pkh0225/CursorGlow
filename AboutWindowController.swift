import AppKit

final class AboutWindowController: NSWindowController {
    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 300),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "CursorGlow 정보"
        window.isReleasedWhenClosed = false
        super.init(window: window)
        setUpLayout()
        window.center()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    private func setUpLayout() {
        let icon = NSImageView(image: NSApp.applicationIconImage)
        icon.setAccessibilityElement(false)
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 96),
            icon.heightAnchor.constraint(equalToConstant: 96)
        ])

        let name = NSTextField(labelWithString: "CursorGlow")
        name.font = .boldSystemFont(ofSize: 20)

        let version = NSTextField(labelWithString: "버전 \(AppInfo.version) (\(AppInfo.build))")
        version.isSelectable = true
        version.textColor = .secondaryLabelColor

        let summary = NSTextField(wrappingLabelWithString: "포인터 주위에 빛이 번지는 효과를 표시하는 macOS 메뉴 막대 앱입니다.")
        summary.alignment = .center
        summary.preferredMaxLayoutWidth = 290

        let link = NSButton(title: "GitHub에서 보기", target: self, action: #selector(openRepository))
        link.bezelStyle = .rounded
        link.toolTip = AppInfo.repositoryURL?.absoluteString

        let copyright = NSTextField(labelWithString: "\(AppInfo.copyright)\nMIT 라이선스")
        copyright.alignment = .center
        copyright.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        copyright.textColor = .secondaryLabelColor

        let stack = NSStackView(views: [icon, name, version, summary, link, copyright])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 12
        stack.setCustomSpacing(4, after: name)
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 32, bottom: 24, right: 32)

        guard let contentView = window?.contentView else { return }
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: contentView.topAnchor),
            stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            stack.widthAnchor.constraint(equalToConstant: 360)
        ])
    }

    @objc private func openRepository() {
        guard let url = AppInfo.repositoryURL else { return }
        NSWorkspace.shared.open(url)
    }
}
