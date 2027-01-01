import AppKit

// MARK: - 저장할 수 있는 색

struct RGBColor: Codable, Equatable {
    var red: Double
    var green: Double
    var blue: Double

    init(_ red: Double, _ green: Double, _ blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// 0xF02D2D처럼 HEX 값으로 만든다.
    init(hex: UInt32) {
        self.init(
            Double((hex >> 16) & 0xFF) / 255,
            Double((hex >> 8) & 0xFF) / 255,
            Double(hex & 0xFF) / 255
        )
    }

    /// 패턴 색처럼 sRGB로 바꿀 수 없는 색이면 nil을 반환한다.
    init?(_ color: NSColor) {
        guard let color = color.usingColorSpace(.sRGB) else { return nil }
        self.init(color.redComponent, color.greenComponent, color.blueComponent)
    }

    var nsColor: NSColor {
        NSColor(srgbRed: red, green: green, blue: blue, alpha: 1)
    }

    var hex: String {
        let values = [red, green, blue].map { Int((min(max($0, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", values[0], values[1], values[2])
    }
}

// MARK: - 설정 값

struct GlowSettings: Codable, Equatable {
    /// 앱에서 바꾼 포인터 크기
    struct PointerScale: Codable, Equatable {
        var value: Double
        /// 바꿀 당시 시스템 설정의 크기. 나중에 사용자가 시스템 설정에서 바꿨는지 판단하는 데 쓴다.
        var systemValue: Double
    }

    static let diameterRange: ClosedRange<Double> = 40...240
    /// 빛 중심의 불투명도
    static let strengthRange: ClosedRange<Double> = 0.2...1.0

    var glowColor = RGBColor(1.0, 0.16, 0.12)
    var glowDiameter = 90.0
    var glowStrength = 0.6
    var isPulseEnabled = true
    /// 포인터가 멈춰 있으면 커졌다 작아지는 효과도 멈춰 CPU 사용을 줄인다.
    var pausesPulseWhenIdle = false
    var isRippleEnabled = true
    /// nil이면 시스템 설정의 크기를 그대로 쓴다.
    var pointerScale: PointerScale?
    /// 마지막으로 적용한 추천 조합. 포인터 색을 안내하고 빛의 기본 크기를 정하는 데 쓴다.
    var presetID: String?

    static let defaultGlowStrength = GlowSettings().glowStrength

    /// 추천 조합을 적용했으면 그 조합의 크기가 기본이다.
    var defaultGlowDiameter: Double {
        GlowPreset.find(presetID)?.glowDiameter ?? GlowSettings().glowDiameter
    }
}

extension GlowSettings {
    /// 이전 버전에서 저장한 설정에 없는 항목은 기본값을 쓴다.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        glowColor = try values.decodeIfPresent(RGBColor.self, forKey: .glowColor) ?? glowColor
        glowDiameter = try values.decodeIfPresent(Double.self, forKey: .glowDiameter) ?? glowDiameter
        glowStrength = try values.decodeIfPresent(Double.self, forKey: .glowStrength) ?? glowStrength
        isPulseEnabled = try values.decodeIfPresent(Bool.self, forKey: .isPulseEnabled) ?? isPulseEnabled
        pausesPulseWhenIdle = try values.decodeIfPresent(Bool.self, forKey: .pausesPulseWhenIdle) ?? pausesPulseWhenIdle
        isRippleEnabled = try values.decodeIfPresent(Bool.self, forKey: .isRippleEnabled) ?? isRippleEnabled
        pointerScale = try values.decodeIfPresent(PointerScale.self, forKey: .pointerScale)
        presetID = try values.decodeIfPresent(String.self, forKey: .presetID)
    }
}

// MARK: - 추천 조합

struct GlowPreset {
    let id: String
    let name: String
    let pointerOutline: RGBColor
    let pointerFill: RGBColor
    let glowColor: RGBColor
    let glowDiameter: Double
    let pointerScale: Double

    /// 윤곽선이나 채우기 가운데 하나는 흰 배경에서도, 어두운 배경에서도 보이는 색으로 정한다.
    static let all = [
        GlowPreset(
            id: "red", name: "레드 글로우",
            pointerOutline: RGBColor(hex: 0xF02D2D), pointerFill: RGBColor(1, 1, 1),
            glowColor: RGBColor(1.0, 0.16, 0.12), glowDiameter: 90, pointerScale: 1.5
        ),
        GlowPreset(
            id: "ocean", name: "오션 블루",
            pointerOutline: RGBColor(hex: 0x0078F0), pointerFill: RGBColor(hex: 0xD6F3FF),
            glowColor: RGBColor(0.20, 0.72, 1.0), glowDiameter: 100, pointerScale: 1.5
        ),
        GlowPreset(
            id: "neon", name: "네온 그린",
            pointerOutline: RGBColor(0, 0, 0), pointerFill: RGBColor(hex: 0xCCFF99),
            glowColor: RGBColor(0.12, 0.90, 0.30), glowDiameter: 110, pointerScale: 1.5
        ),
        GlowPreset(
            id: "purple", name: "퍼플 나이트",
            pointerOutline: RGBColor(hex: 0x8A35F0), pointerFill: RGBColor(hex: 0xD9BDFF),
            glowColor: RGBColor(0.64, 0.28, 1.0), glowDiameter: 100, pointerScale: 1.5
        ),
        GlowPreset(
            id: "gold", name: "골드",
            pointerOutline: RGBColor(0.45, 0.26, 0.05), pointerFill: RGBColor(hex: 0xFFEB8A),
            glowColor: RGBColor(1.0, 0.58, 0.05), glowDiameter: 90, pointerScale: 1.5
        )
    ]

    static func find(_ id: String?) -> GlowPreset? {
        all.first { $0.id == id }
    }
}

// MARK: - 설정 저장소

final class SettingsStore {
    private static let key = "settings"
    private let defaults: UserDefaults

    /// 값이 실제로 바뀐 뒤 호출된다.
    var onChange: ((GlowSettings) -> Void)?

    var settings: GlowSettings {
        didSet {
            guard settings != oldValue else { return }
            save()
            onChange?(settings)
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        settings = Self.load(from: defaults)
    }

    func apply(_ preset: GlowPreset) {
        var new = settings
        new.glowColor = preset.glowColor
        new.glowDiameter = preset.glowDiameter
        new.presetID = preset.id
        if SystemPointer.canChangeScale {
            new.pointerScale = .init(value: preset.pointerScale, systemValue: SystemPointer.systemScale)
        }
        settings = new
    }

    func setPointerScale(_ value: Double) {
        settings.pointerScale = .init(value: value, systemValue: SystemPointer.systemScale)
    }

    /// 사용자가 시스템 설정에서 크기를 새로 정했다면 그 값을 우선한다.
    func discardOutdatedPointerScale() {
        guard let scale = settings.pointerScale else { return }
        guard abs(scale.systemValue - SystemPointer.systemScale) > 0.001 else { return }
        settings.pointerScale = nil
    }

    private static func load(from defaults: UserDefaults) -> GlowSettings {
        guard let data = defaults.data(forKey: key) else { return GlowSettings() }
        do {
            return try JSONDecoder().decode(GlowSettings.self, from: data)
        }
        catch {
            NSLog("설정을 읽지 못해 기본값을 사용합니다: \(error)")
            return GlowSettings()
        }
    }

    private func save() {
        do {
            defaults.set(try JSONEncoder().encode(settings), forKey: Self.key)
        }
        catch {
            NSLog("설정을 저장하지 못했습니다: \(error)")
        }
    }
}
