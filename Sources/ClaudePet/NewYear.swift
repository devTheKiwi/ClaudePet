import Cocoa
import SpriteKit

// 연말 선물 (2026 → 2027)
//
// 업데이트하고 나면 펫 머리 위에 선물 상자가 뜬다. 누를 때까지 따라다니고, 한 번 누르면 다시는 안 뜬다.
// 누르면 펫들이 땅속으로 쏙 들어갔다가, 상자를 이고 있던 펫이 커다랗게 튀어나와 불꽃놀이 속에서 뛰고 윙크한다.
// 열어 본 다음에는 메뉴의 "선물 다시 보기"로 또 볼 수 있다. 2027년 1월 1일이 되면 상자도 메뉴도 사라진다.
//
// - 큰 펫은 새로 그리지 않는다. 바탕화면의 PetView 가 그리는 그림을 그대로 크게 찍는다.
// - 장면은 시각 t 로만 정해진다(난수도 씨앗이 고정). 그래서 아무 순간이나 그려서 확인할 수 있고,
//   Windows 의 renderer/newyear.ts 가 같은 식·같은 숫자로 같은 장면을 그린다.

// MARK: - 언제 띄우고 언제 여는지

final class NewYearParty {
    private static let openedKey = "claudepet_newyear_2027_opened"
    /// "올 한 해 수고 많았어"는 올해 안에만 맞는 인사라, 새해가 되는 순간 상자도 다시 보기도 치운다
    static let newYear = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2027, month: 1, day: 1))!
    private static let friendCount = 4

    private var unopened = !UserDefaults.standard.bool(forKey: openedKey)
    private let launchedAt = Date()
    private var gift: GiftWindow?
    private weak var holder: PetWindow?   // 상자를 이고 있는 펫
    private var show: NewYearShow?

    /// 상자를 열어 본 다음부터 새해 전까지 메뉴에 "다시 보기"를 둔다
    var canReplay: Bool { !unopened && Date() < Self.newYear }

    /// 말풍선 위치·투명해지기와 같은 15fps 타이머에서 부른다
    func tick(pets sessions: @autoclosure () -> [PetSession], caretZone: NSRect?) {
        guard show == nil else { return }   // 상자는 장면이 이어받는다
        guard unopened, Date() < Self.newYear else {
            gift?.orderOut(nil)
            gift = nil
            return
        }
        guard Date().timeIntervalSince(launchedAt) > 5 else { return }   // 첫인사가 끝난 다음에

        // 이고 있던 펫이 떠나면 가장 오래된 펫이 이어받는다
        let pets = sessions()
        let visible = pets.filter { $0.petWindow.isVisible }.sorted { $0.sessionStart < $1.sessionStart }
        guard let pet = visible.first(where: { $0.petWindow === holder }) ?? visible.first else {
            gift?.orderOut(nil)
            return
        }
        holder = pet.petWindow

        let gift = self.gift ?? GiftWindow()
        self.gift = gift
        gift.onOpen = { [weak self] in self?.open(pets: pets) }
        let bubble = pet.speechBubble
        gift.follow(pet.petWindow.frame, above: bubble.isVisible && bubble.alphaValue > 0.05 ? bubble.frame : nil)
        // 마우스가 다가가도 상자는 또렷하다(눌러야 하니까). 글 쓰는 줄을 가릴 때만 펫과 같이 비켜 준다
        let overCaret = caretZone.map { gift.frame.insetBy(dx: 0, dy: -4).intersects($0) } ?? false
        gift.faded = overCaret && !NSEvent.modifierFlags.contains(.option)
        if !gift.isVisible { gift.orderFront(nil) }
    }

    private func open(pets: [PetSession]) {
        guard unopened, show == nil, let gift, let screen = gift.screen ?? PetPlacement.screen else { return }
        unopened = false
        UserDefaults.standard.set(true, forKey: Self.openedKey)
        start(pets, giftAt: gift.boxPoint, on: screen)
    }

    /// 메뉴의 "선물 다시 보기". 우클릭한 펫이 주인공이고, 메뉴바에서 누르면 가장 오래된 펫이 주인공이다
    func replay(hero: PetWindow?, pets: [PetSession]) {
        guard canReplay, show == nil, let area = PetPlacement.screen ?? NSScreen.main else { return }
        let oldest = pets.filter { $0.petWindow.isVisible }.min { $0.sessionStart < $1.sessionStart }
        holder = hero ?? oldest?.petWindow
        // 펫이 다 숨어 있으면 화면 아래 가운데에서 연다
        start(pets, giftAt: holder.map { GiftWindow.boxPoint(over: $0.frame) } ?? NSPoint(x: area.visibleFrame.midX, y: area.visibleFrame.minY + 60),
              on: holder?.screen ?? area)
    }

    private func start(_ pets: [PetSession], giftAt point: NSPoint, on screen: NSScreen) {
        let show = NewYearShow(frame: screen.frame, cast: cast(from: pets), giftAt: point)
        self.show = show
        show.onShown = { [weak self] in   // 장면 속 상자가 보인 다음에 치워야 깜빡이지 않는다
            self?.gift?.orderOut(nil)
            self?.gift = nil
        }
        let hidden = pets.map(\.petWindow).filter(\.isVisible)
        hidden.forEach { $0.petView.playExit() }
        show.onEnd = { [weak self] in
            hidden.filter(\.isVisible).forEach { $0.petView.playEnter() }
            self?.show = nil
        }
        show.start()
    }

    /// 주인공(상자를 이고 있던 펫) 다음에 지금 떠 있는 펫들, 모자라면 다른 색 친구들로 채운다
    private func cast(from pets: [PetSession]) -> [NewYearGuest] {
        let others = pets.filter { $0.petWindow !== holder }.sorted { $0.sessionStart < $1.sessionStart }
        let hero = pets.filter { $0.petWindow === holder }
        var cast = (hero + others.prefix(Self.friendCount)).map {
            NewYearGuest(color: $0.colorIndex, mode: $0.petWindow.petView.petMode, hat: $0.petWindow.petView.winterHat)
        }
        if cast.isEmpty { cast = [NewYearGuest(color: 0, mode: .code, hat: .santa)] }
        for color in [1, 2, 3, 4, 5, 0] where cast.count < Self.friendCount + 1 && !cast.contains(where: { $0.color == color }) {
            cast.append(NewYearGuest(color: color, mode: .code, hat: cast.last?.hat.other ?? .santa))
        }
        return cast
    }
}

/// 장면에 나오는 펫 하나. 스킨은 PetView 가 저장된 설정을 읽는다
struct NewYearGuest {
    let color: Int
    let mode: PetMode
    let hat: WinterHat
}

// MARK: - 선물 상자

/// 상자 그림. 펫과 같은 칸 단위로 그린다 — (0, 0) 이 몸통 바닥 가운데, 위로 갈수록 +.
enum GiftArt {
    static let lidY: CGFloat = 17

    private static func fill(_ hex: Int, _ rect: NSRect, radius: CGFloat = 0) {
        color(hex).setFill()
        NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
    }

    static func color(_ hex: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }

    static func drawBox() {
        fill(0xD0283A, NSRect(x: -12.5, y: 0, width: 25, height: 17), radius: 3)
        fill(0xAE1A2C, NSRect(x: 4.5, y: 0, width: 8, height: 17), radius: 3)
        fill(0xFFD25A, NSRect(x: -3, y: 0, width: 6, height: 17))
        fill(0xF0B532, NSRect(x: 1, y: 0, width: 2, height: 17))
    }

    /// 뚜껑과 리본. (0, 0) 이 뚜껑이 얹히는 자리(몸통 위 가운데)
    static func drawLid() {
        fill(0xE63A4B, NSRect(x: -14.5, y: -2, width: 29, height: 8), radius: 2.6)
        fill(0xFFD25A, NSRect(x: -3.2, y: -2, width: 6.4, height: 8))
        for side in [-1, 1] as [CGFloat] {
            let loop = NSBezierPath()
            loop.move(to: NSPoint(x: 0, y: 6))
            loop.curve(to: NSPoint(x: side * 10.5, y: 8.6), controlPoint1: NSPoint(x: side * 3, y: 15), controlPoint2: NSPoint(x: side * 13, y: 15))
            loop.curve(to: NSPoint(x: 0, y: 6), controlPoint1: NSPoint(x: side * 9, y: 5.4), controlPoint2: NSPoint(x: side * 4, y: 5.6))
            color(side < 0 ? 0xFFD25A : 0xF6BF3E).setFill()
            loop.fill()
        }
        color(0xE8A91F).setFill()
        NSBezierPath(ovalIn: NSRect(x: -2.6, y: 4.4, width: 5.2, height: 5.2)).fill()
    }

    /// 윙크할 때 뿅 나오는 하트. (0, 0) 이 가운데
    static func drawHeart() {
        let heart = NSBezierPath()
        heart.move(to: NSPoint(x: 0, y: -5.6))
        heart.curve(to: NSPoint(x: 6.6, y: 1.9), controlPoint1: NSPoint(x: 2.6, y: -3.2), controlPoint2: NSPoint(x: 6.6, y: -1.2))
        heart.curve(to: NSPoint(x: 0, y: 2.9), controlPoint1: NSPoint(x: 6.6, y: 6.2), controlPoint2: NSPoint(x: 1.5, y: 6.8))
        heart.curve(to: NSPoint(x: -6.6, y: 1.9), controlPoint1: NSPoint(x: -1.5, y: 6.8), controlPoint2: NSPoint(x: -6.6, y: 6.2))
        heart.curve(to: NSPoint(x: 0, y: -5.6), controlPoint1: NSPoint(x: -6.6, y: -1.2), controlPoint2: NSPoint(x: -2.6, y: -3.2))
        color(0xFF5C78).setFill()
        heart.fill()
        let shine = NSBezierPath(ovalIn: NSRect(x: -1.1, y: -1.7, width: 2.2, height: 3.4))
        var place = AffineTransform(translationByX: -3.6, byY: 2.5)
        place.rotate(byRadians: -0.7)
        shine.transform(using: place)
        NSColor(white: 1, alpha: 0.7).setFill()
        shine.fill()
    }
}

/// 펫 머리 위에 떠 있는 상자 + "눌러 봐!" 말풍선. 눌러도 지금 쓰던 앱의 포커스를 뺏지 않는다.
final class GiftWindow: NSPanel {
    static let boxScale: CGFloat = 1.15
    private static let boxRoom: CGFloat = 42     // 상자가 차지하는 높이 (리본·까딱임 포함)
    private static let bubbleHeight: CGFloat = 38

    var onOpen: (() -> Void)? {
        get { giftView.onOpen }
        set { giftView.onOpen = newValue }
    }
    /// 글 쓰는 줄을 가릴 때 — 펫처럼 반투명해지고 클릭이 통과한다
    var faded = false {
        didSet {
            guard faded != oldValue else { return }
            ignoresMouseEvents = faded
            alphaValue = faded ? PetWindow.fadedAlpha : 1
        }
    }
    /// 상자 바닥 가운데 (화면 좌표)
    var boxPoint: NSPoint { NSPoint(x: frame.midX, y: frame.minY + GiftView.boxFloor) }
    private static let sink: CGFloat = 6   // 상자가 펫 창 위쪽 빈자리로 내려앉는 만큼
    static func boxPoint(over pet: NSRect) -> NSPoint { NSPoint(x: pet.midX, y: pet.maxY - sink + GiftView.boxFloor) }

    private let giftView: GiftView
    private var lift: CGFloat?   // 펫 창 바닥에서 상자까지 높이

    init() {
        let label = NSAttributedString(string: L10n.giftLabel, attributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor(red: 0.2, green: 0.2, blue: 0.2, alpha: 1.0),
        ])
        let size = NSSize(width: max(64, ceil(label.size().width) + 28), height: Self.boxRoom + Self.bubbleHeight)
        giftView = GiftView(frame: NSRect(origin: .zero, size: size), label: label, bubbleHeight: Self.bubbleHeight)
        super.init(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .stationary]
        hidesOnDeactivate = false      // NSPanel 기본값은 true — 다른 앱을 쓰는 동안에도 떠 있어야 한다
        isReleasedWhenClosed = false
        contentView = giftView
    }

    /// 펫 머리 위로. 말풍선이 떠 있으면 그 위로 비켜 올라간다
    func follow(_ pet: NSRect, above bubble: NSRect?) {
        let target = max(pet.maxY - Self.sink, bubble?.maxY ?? 0) - pet.minY
        let current = lift.map { $0 + (target - $0) * 0.35 } ?? target
        lift = current
        var x = pet.midX - frame.width / 2
        if let area = PetPlacement.screen?.visibleFrame {
            x = min(max(x, area.minX), area.maxX - frame.width)
        }
        setFrameOrigin(NSPoint(x: x, y: pet.minY + current))
        giftView.tick(hovered: frame.contains(NSEvent.mouseLocation))
    }
}

final class GiftView: NSView {
    static let boxFloor: CGFloat = 5
    var onOpen: (() -> Void)?

    private let bubble: SpeechBubbleView
    private let label: NSAttributedString
    private var time: CGFloat = 0
    private var zoom: CGFloat = 0   // 처음엔 0 에서 뿅 하고 커진다

    init(frame: NSRect, label: NSAttributedString, bubbleHeight: CGFloat) {
        self.label = label
        bubble = SpeechBubbleView(frame: NSRect(x: 0, y: frame.height - bubbleHeight, width: frame.width, height: bubbleHeight))
        super.init(frame: frame)
        addSubview(bubble)
        let text = NSTextField(labelWithAttributedString: label)
        text.sizeToFit()
        text.setFrameOrigin(NSPoint(x: (bubble.frame.width - text.frame.width) / 2, y: 10 + (bubble.frame.height - 12 - text.frame.height) / 2))
        bubble.addSubview(text)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    /// 15fps 로 불린다. 2초에 한 번쯤 달그락거리고, 마우스를 올리면 살짝 커진다
    func tick(hovered: Bool) {
        time += 1.0 / 15
        zoom += ((hovered ? 1.14 : 1) - zoom) * 0.35
        let skin = UserDefaults.standard.string(forKey: "claudepet_skin").flatMap(PetSkinType.init(rawValue:)) ?? .basic
        if bubble.skin != skin { bubble.skin = skin; bubble.needsDisplay = true }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let beat = time.truncatingRemainder(dividingBy: 1.9)
        let wiggle = beat < 0.6 ? sin(beat * 21) * 0.14 * (1 - beat / 0.6) : 0
        context.translateBy(x: bounds.midX, y: Self.boxFloor + sin(time * 3) * 1.6)
        context.rotate(by: wiggle)
        context.scaleBy(x: GiftWindow.boxScale * zoom, y: GiftWindow.boxScale * zoom)
        GiftArt.drawBox()
        context.translateBy(x: 0, y: GiftArt.lidY)
        GiftArt.drawLid()
    }

    // 말풍선·상자 어디를 눌러도 열린다. 다른 앱을 쓰는 중이어도 한 번에 눌리게 한다
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onOpen?() }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { label.string }
    override func accessibilityPerformPress() -> Bool { onOpen?(); return true }
}

// MARK: - 화면 전체 창

/// 화면을 덮는 투명한 창 하나. 클릭은 아래로 통과하고 포커스도 안 뺏는다. 장면이 끝나면 스스로 닫힌다.
final class NewYearShow {
    var onShown: (() -> Void)?
    var onEnd: (() -> Void)?

    private let window: NSPanel
    private let scene: NewYearScene
    private var watchdog: Timer?

    init(frame: NSRect, cast: [NewYearGuest], giftAt gift: NSPoint) {
        window = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.setFrame(frame, display: false)

        scene = NewYearScene(size: frame.size, pixels: window.backingScaleFactor, cast: cast,
                             giftAt: CGPoint(x: gift.x - frame.minX, y: gift.y - frame.minY),
                             still: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    func start() {
        let view = SKView(frame: NSRect(origin: .zero, size: window.frame.size))
        view.allowsTransparency = true
        view.ignoresSiblingOrder = true
        view.preferredFramesPerSecond = 60
        window.contentView = view
        scene.onShown = { [weak self] in self?.onShown?() }
        scene.onEnd = { [weak self] in DispatchQueue.main.async { self?.finish() } }   // 그리는 도중에 그 뷰를 치우지 않게
        window.orderFrontRegardless()
        view.presentScene(scene)
        // 화면이 잠들거나 해서 장면이 멈춰도 창이 화면을 덮은 채 남지 않게
        watchdog = Timer.scheduledTimer(withTimeInterval: Double(scene.duration) + 2, repeats: false) { [weak self] _ in self?.finish() }
    }

    private func finish() {
        guard let end = onEnd else { return }
        onEnd = nil
        watchdog?.invalidate()
        onShown?()
        window.orderOut(nil)
        (window.contentView as? SKView)?.presentScene(nil)
        window.contentView = nil
        end()
    }
}

// MARK: - 장면에 놓을 것들 (newyear.ts 의 plan 과 같은 순서로 뽑아야 같은 자리에 놓인다)

private func clamp(_ x: CGFloat, _ low: CGFloat = 0, _ high: CGFloat = 1) -> CGFloat { min(high, max(low, x)) }
private func lerp(_ a: CGFloat, _ b: CGFloat, _ k: CGFloat) -> CGFloat { a + (b - a) * k }
/// 0 → 1 로 가면서 살짝 넘쳤다 제자리
private func pop(_ k: CGFloat) -> CGFloat { 1 + 2.7 * pow(k - 1, 3) + 1.7 * pow(k - 1, 2) }
private let turn = CGFloat.pi * 2
/// 주인공의 발이 n 번째로 땅에 닿는 때. 짝수 번째가 크게 뛰었다 내려오는 순간이다
private func landing(_ n: CGFloat) -> CGFloat { n * .pi / 0.4 / 15 }
/// 쿵 내려오면 2026 이 2027 로, 올해 인사가 내년 인사로 바뀐다
private let changeAt = landing(8)

private struct Dice {
    var seed: UInt32
    mutating func roll() -> CGFloat {
        seed = seed &* 1664525 &+ 1013904223
        return CGFloat(seed) / 4294967296
    }
    mutating func roll(_ low: CGFloat, _ high: CGFloat) -> CGFloat { low + (high - low) * roll() }
}

/// 좌표는 모두 왼쪽 위가 (0, 0), 아래로 갈수록 + (Windows 와 같은 식을 쓰려고). 화면에 놓을 때만 뒤집는다.
private struct NewYearPlan {
    static let fire = [0xFFCD60, 0xFF7A84, 0x6EE2D6, 0xBE98FF, 0x8CD66E, 0x78B0FF]
    static let paper = [0xFFCD60, 0xFF7A84, 0x6EE2D6, 0xBE98FF, 0x8CD66E, 0x78B0FF, 0xFFFFFF, 0xFF9D5C]

    struct Dot { let x, y, delay, phase, fallAt, drift: CGFloat; let next: CGPoint? }
    struct Digit { let at: CGFloat; let x, y, from: CGFloat; let color: Int; let changes: Bool; let dots: [Dot] }

    enum BurstKind { case peony, ring, willow }
    struct Spark { let angle, speed, life: CGFloat }
    struct Burst { let x, y, at, radius: CGFloat; let kind: BurstKind; let color, inner: Int; let sparks: [Spark] }

    enum ScrapKind { case paper, dot, potato }
    struct Scrap {
        let thrown: Bool
        let x, y, vx, vy, at, fall, sway, swaySpeed, phase, flip, spin: CGFloat
        let kind: ScrapKind
        let color: Int
        let size: CGFloat
        let front: Bool
    }

    var digits: [Digit] = []
    var bursts: [Burst] = []
    var scraps: [Scrap] = []
    let digitHeight: CGFloat
    let greetingY: CGFloat
    /// 1440×900 화면을 1로 본 크기. 큰 모니터에서는 불꽃과 색종이도 같이 커진다
    let unit: CGFloat

    init(width w: CGFloat, height h: CGFloat) {
        var dice = Dice(seed: 20270101)
        unit = max(0.7, min(w / 1440, h / 900))
        let tall = min(h * 0.23, w * 0.215), wide = tall * 0.62, gap = tall * 0.21
        let left = w / 2 - (wide * 4 + gap * 3) / 2, top = h * 0.1
        digitHeight = tall
        greetingY = top + tall + min(h * 0.092, w * 0.1)

        let seven = Self.outline(7)
        for (i, number) in [2, 0, 2, 6].enumerated() {
            let x = left + CGFloat(i) * (wide + gap), line = Self.outline(number)
            func place(_ point: CGPoint) -> CGPoint { CGPoint(x: x + point.x * tall, y: top + point.y * tall) }
            /// 6 의 점이 옮겨 갈 7 의 자리. 6 이 점이 더 많아서, 남는 점은 갈 곳이 없다
            func seat(_ n: Int) -> Int { n < 0 ? -1 : n * seven.count / line.count }
            let dots = line.enumerated().map { n, point in
                Dot(x: place(point).x, y: place(point).y, delay: dice.roll() * 0.1, phase: dice.roll() * turn,
                    fallAt: 6.55 + dice.roll() * 0.55, drift: dice.roll(-26, 26),
                    next: number == 6 && seat(n) != seat(n - 1) ? place(seven[seat(n)]) : nil)
            }
            digits.append(Digit(at: 1.3 + CGFloat(i) * 0.2, x: x + wide / 2, y: top + tall / 2,
                                from: w / 2 + (CGFloat(i) - 1.5) * w * 0.035, color: i, changes: number == 6, dots: dots))
        }

        // 터지는 자리: 가로, 세로, 시각, 크기
        let spots: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (0.14, 0.3, 1.05, 1), (0.87, 0.26, 1.6, 1), (0.3, 0.6, 1.95, 0.6), (0.72, 0.56, 2.2, 0.6), (0.22, 0.5, 2.5, 1), (0.8, 0.48, 2.8, 1),
            (0.06, 0.62, 3.05, 0.65), (0.09, 0.2, 3.3, 1), (0.94, 0.62, 3.45, 0.65), (0.92, 0.4, 3.7, 1), (0.15, 0.26, 4.25, 1.15), (0.86, 0.24, 4.3, 1.15),
            (0.31, 0.6, 4.5, 0.6), (0.69, 0.6, 4.6, 0.6), (0.07, 0.5, 4.9, 1), (0.93, 0.52, 5.1, 1), (0.2, 0.2, 5.4, 1), (0.8, 0.44, 5.65, 1),
            (0.34, 0.64, 5.85, 0.6), (0.9, 0.2, 6.05, 1), (0.1, 0.36, 6.3, 1), (0.7, 0.62, 6.45, 0.6), (0.25, 0.42, 6.65, 0.8), (0.78, 0.3, 6.75, 0.8),
        ]
        for (i, spot) in spots.enumerated() {
            let kind: BurstKind = [.peony, .ring, .willow][i % 3]
            let count = kind == .peony ? 76 : kind == .ring ? 46 : 64
            let radius = min(w * 0.17, h * 0.25) * spot.3 * dice.roll(0.85, 1.1)
            let sparks = (0..<count).map { k -> Spark in
                let angle = CGFloat(k) / CGFloat(count) * turn * (kind == .peony ? 3 : 1) + dice.roll(-0.05, 0.05)
                let speed = kind == .ring ? dice.roll(0.96, 1.02) : kind == .peony && k % 3 == 0 ? dice.roll(0.42, 0.56) : dice.roll(0.82, 1.04)
                return Spark(angle: angle, speed: speed, life: kind == .willow ? dice.roll(1.5, 2) : dice.roll(1, 1.45))
            }
            bursts.append(Burst(x: spot.0 * w + dice.roll(-12, 12), y: spot.1 * h, at: spot.2, radius: radius, kind: kind,
                                color: (i * 5 + 1) % 6, inner: (i * 5 + 3) % 6, sparks: sparks))
        }

        // 양옆에서 쏘아 올린 색종이 110장, 2027 이 될 때 또 70장 + 위에서 내리는 90장. 다섯에 하나쯤은 꼬마 감자다
        for i in 0..<270 {
            let thrown = i < 180, fromLeft = i % 2 == 1
            let size = dice.roll(0.8, 1.25) * unit
            let x = thrown ? (fromLeft ? -10 : w + 10) : dice.roll() * w
            let y = thrown ? h * dice.roll(0.78, 0.92) : -24
            let vx = (fromLeft ? 1 : -1) * dice.roll(0.25, 1.5) * w * 0.9, vy = dice.roll(0.9, 2.35) * h
            let at = thrown ? (i < 110 ? 0.75 : changeAt) + dice.roll() * 0.35 : 1.1 + dice.roll() * 4.8
            let fall = dice.roll(95, 190) * h / 900, sway = dice.roll(8, 30), swaySpeed = dice.roll(1.6, 3.4)
            let phase = dice.roll() * turn, flip = dice.roll(4, 9), spin = dice.roll(-3, 3)
            let pick = dice.roll()
            let kind: ScrapKind = pick < 0.17 ? .potato : pick < 0.33 ? .dot : .paper
            scraps.append(Scrap(thrown: thrown, x: x, y: y, vx: vx, vy: vy, at: at, fall: fall, sway: sway, swaySpeed: swaySpeed, phase: phase,
                                flip: flip, spin: spin, kind: kind, color: kind == .potato ? i % 6 : i % Self.paper.count, size: size,
                                front: dice.roll() < 0.42))
        }
    }

    /// 2·0·6·7 을 따라 찍은 점들 (가로 0.62 × 세로 1 칸, 두 줄)
    private static func outline(_ number: Int) -> [CGPoint] {
        var line: [CGPoint] = []
        func add(_ steps: Int, _ point: (CGFloat) -> CGPoint) {
            for i in 0...steps { line.append(point(CGFloat(i) / CGFloat(steps))) }
        }
        func bend(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint) -> (CGFloat) -> CGPoint {
            { k in CGPoint(x: (1 - k) * (1 - k) * a.x + 2 * k * (1 - k) * b.x + k * k * c.x,
                           y: (1 - k) * (1 - k) * a.y + 2 * k * (1 - k) * b.y + k * k * c.y) }
        }
        switch number {
        case 0:
            add(60) { CGPoint(x: 0.31 + 0.28 * cos($0 * turn), y: 0.5 + 0.48 * sin($0 * turn)) }
        case 2:
            add(26) { let a = CGFloat.pi * (1.08 + $0 * 1.08); return CGPoint(x: 0.31 + 0.27 * cos(a), y: 0.29 + 0.27 * sin(a)) }
            add(26, bend(CGPoint(x: 0.55, y: 0.42), CGPoint(x: 0.42, y: 0.66), CGPoint(x: 0.05, y: 0.96)))
            add(18) { CGPoint(x: 0.05 + 0.56 * $0, y: 0.96) }
        case 6:
            add(34, bend(CGPoint(x: 0.5, y: 0.03), CGPoint(x: 0.1, y: 0.24), CGPoint(x: 0.04, y: 0.68)))
            add(50) { CGPoint(x: 0.31 - 0.27 * cos($0 * turn), y: 0.68 + 0.29 * sin($0 * turn)) }
        default:
            add(19) { CGPoint(x: 0.02 + 0.6 * $0, y: 0.04) }
            add(34, bend(CGPoint(x: 0.62, y: 0.04), CGPoint(x: 0.36, y: 0.42), CGPoint(x: 0.24, y: 0.98)))
        }
        // 선을 따라 0.034 칸마다, 양쪽으로 0.021 씩 벌려 한 쌍
        var dots: [CGPoint] = [], left: CGFloat = 0
        for (a, b) in zip(line, line.dropFirst()) {
            let length = hypot(b.x - a.x, b.y - a.y)
            var at = left
            while at < length {
                let k = at / length, nx = -(b.y - a.y) / length, ny = (b.x - a.x) / length
                for side in [-0.021, 0.021] as [CGFloat] {
                    dots.append(CGPoint(x: lerp(a.x, b.x, k) + nx * side, y: lerp(a.y, b.y, k) + ny * side))
                }
                at += 0.034
            }
            left = at - length
        }
        return dots
    }
}

// MARK: - 장면

final class NewYearScene: SKScene {
    static let length: CGFloat = 8.8
    private static let stills: [CGFloat] = [3.5, 5.85], stillEach: CGFloat = 2.8   // "동작 줄이기"를 켠 사람에겐 올해 한 장면, 내년 한 장면만
    private static let winkAt = landing(10), winkFor: CGFloat = 1.1   // 멈춰 서서 윙크하고, 끝나면 이어서 뛴다

    let duration: CGFloat
    var onShown: (() -> Void)?
    var onEnd: (() -> Void)?

    private let still: Bool
    private let pixels: CGFloat
    private let plan: NewYearPlan
    private let gift: CGPoint
    private var startedAt: TimeInterval?

    private let dim: SKSpriteNode
    private let glows: [SKTexture]
    private var glowPool: SpritePool!
    private var linePool: SpritePool!
    private var scraps: [SKSpriteNode] = []
    private var pets: [PetSprite] = []
    private let sprout: PetSprite
    private let greeting: Line
    private let wish: Line
    private let box: SKSpriteNode
    private let lid: SKSpriteNode
    private let hearts: [SKSpriteNode]

    init(size: CGSize, pixels: CGFloat, cast: [NewYearGuest], giftAt gift: CGPoint, still: Bool) {
        self.still = still
        self.pixels = pixels
        self.gift = CGPoint(x: gift.x, y: size.height - gift.y)
        duration = still ? Self.stillEach * 2 : Self.length
        plan = NewYearPlan(width: size.width, height: size.height)

        dim = SKSpriteNode(texture: Self.dimTexture(size), size: size)
        glows = NewYearPlan.fire.map(Self.glowTexture)

        // 주인공은 화면 높이의 43%, 친구들은 그 절반쯤
        let unit = min(size.height * 0.43 / 60, size.width * 0.37 / 44)
        for (i, guest) in cast.enumerated() {
            pets.append(PetSprite(guest, unit: unit * (i == 0 ? 1 : i < 3 ? 0.56 : 0.48), pixels: pixels))
        }
        sprout = PetSprite(cast[0], unit: unit * 1.8, pixels: pixels)
        sprout.shoot(frame: 0, sprout: 1)

        let art = GiftWindow.boxScale
        box = Self.sprite(CGSize(width: 32, height: 20), anchorY: 0, scale: art, pixels: pixels) { GiftArt.drawBox() }
        lid = Self.sprite(CGSize(width: 32, height: 40), anchorY: 0.5, scale: art, pixels: pixels) { GiftArt.drawLid() }
        hearts = [1.25, 0.66, 0.52].map { Self.sprite(CGSize(width: 15, height: 15), anchorY: 0.5, scale: unit * $0, pixels: pixels) { GiftArt.drawHeart() } }

        greeting = Self.line(L10n.newYearGreeting, fill: .white, step: 0.055, in: size, pixels: pixels)
        wish = Self.line(L10n.newYearWish, fill: GiftArt.color(0xFFE08A), step: 0.0385, in: size, pixels: pixels)
        super.init(size: size)

        backgroundColor = .clear
        scaleMode = .fill
        dim.position = CGPoint(x: size.width / 2, y: size.height / 2)
        add(dim, z: 0)

        glowPool = SpritePool(in: self, z: 1) { SKSpriteNode(texture: nil, size: CGSize(width: 1, height: 1)) }
        let line = Self.lineTexture()
        linePool = SpritePool(in: self, z: 1) { SKSpriteNode(texture: line, size: CGSize(width: 1, height: 1)) }

        let scrapTextures = Self.scrapTextures(unit: max(1, plan.unit), pixels: pixels)
        for scrap in plan.scraps {
            let texture: SKTexture
            switch scrap.kind {
            case .paper: texture = scrapTextures.paper
            case .dot: texture = scrapTextures.dot
            case .potato: texture = scrapTextures.potatoes[scrap.color]
            }
            let base: CGSize = scrap.kind == .paper ? CGSize(width: 7.6, height: 12) : scrap.kind == .dot ? CGSize(width: 8.8, height: 8.8) : CGSize(width: 16, height: 13.6)
            let zoom = scrap.size * (scrap.front ? 1.25 : 1)
            let node = SKSpriteNode(texture: texture, size: CGSize(width: base.width * zoom, height: base.height * zoom))
            scraps.append(node)
            add(node, z: scrap.front ? 9 : 2)
        }

        // 뒤쪽 친구부터 앞으로, 주인공이 맨 앞
        for (i, pet) in pets.enumerated().reversed() { add(pet.node, z: i == 0 ? 6 : 5 - CGFloat(i) * 0.1) }
        add(sprout.node, z: 5.5)
        add(box, z: 7)
        add(lid, z: 7.1)
        for heart in hearts { add(heart, z: 9.5) }

        for letter in greeting.letters + wish.letters {   // 테두리를 먼저 다 깔아야 옆 글자를 파먹지 않는다
            add(letter.edge, z: 8)
            add(letter.face, z: 8.1)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    private func add(_ node: SKSpriteNode, z: CGFloat) {
        node.zPosition = z
        node.isHidden = true
        addChild(node)
    }

    override func update(_ currentTime: TimeInterval) {
        let start = startedAt ?? currentTime
        startedAt = start
        let t = CGFloat(currentTime - start)
        if t > 0.05 {   // 세 장면쯤 지나면 확실히 화면에 나와 있다
            onShown?()
            onShown = nil
        }
        guard t < duration else {
            onEnd?()
            return
        }
        draw(at: still ? Self.stills[t < Self.stillEach ? 0 : 1] : t)
        if still { alpha = clamp(t / 0.4) * (1 - clamp((t - duration + 0.6) / 0.6)) }
    }

    // MARK: 시각 t 의 그림

    func draw(at t: CGFloat) {
        let w = size.width
        let ending = 1 - clamp((t - 7.9) / 0.8), fade = clamp(t / 0.45) * ending
        show(dim, alpha: fade)

        glowPool.begin()
        linePool.begin()
        plan.bursts.forEach { draw($0, t, fade) }
        plan.digits.forEach { draw($0, t, fade) }
        drawGift(t)
        glowPool.end()
        linePool.end()

        for (scrap, node) in zip(plan.scraps, scraps) { place(scrap, node, t, alpha: scrap.front ? ending : fade) }

        let frame = t * 15   // 앱과 같은 박자 (1초에 15칸)
        let unit = pets[0].unit
        for (i, pet) in pets.enumerated() {
            if i == 0 {
                let wink = t - Self.winkAt, closed = clamp(wink / 0.1) * (1 - clamp((wink - 0.92) / 0.12))
                pet.jump(at: t, from: 0.6, frame: (t - clamp(wink, 0, Self.winkFor)) * 15, hop: 8, depth: 66, x: w / 2, wink: closed)
                pet.node.zRotation = 0.075 * clamp(wink / 0.16) * (1 - clamp((wink - 0.92) / 0.2))   // 윙크하는 쪽으로 갸우뚱
                drawHearts(wink, unit: unit)
            } else {
                let side: CGFloat = i % 2 == 0 ? 1 : -1, away = 44 * unit * 0.86 * (i < 3 ? 1.02 : 1.66)
                pet.jump(at: t, from: 0.95 + CGFloat(i - 1) * 0.12, frame: frame + CGFloat(i - 1) * 5.3, hop: 13, depth: 62, x: w / 2 + side * away)
                if away > w / 2 + 30 * pet.unit { pet.node.isHidden = true }   // 좁은 화면에서는 가운데 셋만
            }
        }

        let grown = clamp((t - 0.12) / 0.3) * (1 - clamp((t - 0.58) / 0.14))
        sprout.node.isHidden = grown <= 0
        sprout.node.position = CGPoint(x: w / 2, y: 0)
        sprout.node.setScale(max(0.01, grown))
        sprout.node.zRotation = sin(t * 38) * 0.05

        drawWords(t)
    }

    private func show(_ node: SKSpriteNode, alpha: CGFloat) {
        node.isHidden = alpha <= 0.01
        node.alpha = alpha
    }

    /// 빛 한 점
    private func glow(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ color: Int, _ alpha: CGFloat) {
        guard alpha > 0.01, radius > 0.05 else { return }
        let node = glowPool.next()
        node.texture = glows[color]
        node.position = CGPoint(x: x, y: size.height - y)
        node.size = CGSize(width: radius * 8, height: radius * 8)
        node.alpha = min(1, alpha)
    }

    /// 쏘아 올린 불꽃과 꼬리 (k 는 0 → 1)
    private func rocket(from a: CGPoint, to b: CGPoint, _ k: CGFloat, _ color: Int) {
        guard k > 0, k < 1 else { return }
        for i in 0..<14 {
            let q = k - CGFloat(i) * 0.022
            guard q > 0 else { break }
            let e = 1 - pow(1 - q, 3), left = CGFloat(i)
            glow(lerp(a.x, b.x, e) + sin(q * 26) * 1.6, lerp(a.y, b.y, e), 2.6 * (1 - left / 15) * plan.unit, color, 0.95 * (1 - left / 14))
        }
    }

    private func draw(_ burst: NewYearPlan.Burst, _ t: CGFloat, _ fade: CGFloat) {
        let center = CGPoint(x: burst.x, y: burst.y), u = t - burst.at
        rocket(from: CGPoint(x: burst.x + (size.width / 2 - burst.x) * 0.25, y: size.height), to: center, (u + 0.6) / 0.6, burst.color)
        guard u >= 0, u <= 2.1 else { return }
        if u < 0.22 { glow(burst.x, burst.y, lerp(7, 24, u / 0.22) * plan.unit, burst.color, (1 - u / 0.22) * 0.9) }

        let willow = burst.kind == .willow
        func point(_ spark: NewYearPlan.Spark, _ at: CGFloat) -> CGPoint {
            let far = burst.radius * spark.speed * (1 - exp(-3.4 * at)) / (1 - exp(-3.4))
            return CGPoint(x: burst.x + cos(spark.angle) * far,
                           y: burst.y + sin(spark.angle) * far + burst.radius * (willow ? 0.34 : 0.16) * at * at)
        }
        for spark in burst.sparks where u <= spark.life {
            let life = 1 - u / spark.life
            let k = life * min(1, 0.12 + u * 5)   // 막 터졌을 때 한곳에 겹쳐 하얀 덩어리로 보이지 않게
            let color = willow ? 0 : spark.speed < 0.6 ? burst.inner : burst.color
            let head = point(spark, u), tail = point(spark, max(0, u - (willow ? 0.2 : 0.075)))
            let alpha = pow(k, 1.1) * fade
            if alpha > 0.01 {
                let node = linePool.next(), dx = head.x - tail.x, dy = tail.y - head.y
                node.color = GiftArt.color(NewYearPlan.fire[color])
                node.colorBlendFactor = 1
                node.position = CGPoint(x: (head.x + tail.x) / 2, y: size.height - (head.y + tail.y) / 2)
                node.size = CGSize(width: hypot(dx, dy) + 1, height: (1.1 + life * 1.7) * plan.unit)
                node.zRotation = atan2(dy, dx)
                node.alpha = alpha
            }
            glow(head.x, head.y, (1.1 + k * 1.5) * plan.unit, color, k * (0.7 + 0.3 * sin(t * 30 + spark.angle * 9)) * fade)
        }
    }

    private func draw(_ digit: NewYearPlan.Digit, _ t: CGFloat, _ fade: CGFloat) {
        let u = t - digit.at, zoom = max(0.5, plan.digitHeight / 200), center = CGPoint(x: digit.x, y: digit.y)
        rocket(from: CGPoint(x: digit.from, y: size.height), to: center, (u + 0.7) / 0.7, digit.color)
        guard u >= 0 else { return }
        if u < 0.3 { glow(digit.x, digit.y, lerp(10, 40, u / 0.3) * zoom, digit.color, 1 - u / 0.3) }

        // 2026 → 2027: 숫자들이 왼쪽부터 깡충 뛰고, 불꽃을 맞은 6 이 흩어져 한 바퀴 휙 돌며 7 로 모인다
        let v = t - changeAt
        let lift = sin(clamp((v + 0.34 - CGFloat(digit.color) * 0.09) / 0.3) * .pi) * plan.digitHeight * 0.09
        let flash = sin(clamp(v / 0.7) * .pi)
        let k7 = clamp(v / 0.52), turned = k7 * k7 * (3 - 2 * k7)
        if digit.changes {
            rocket(from: CGPoint(x: size.width / 2, y: size.height), to: center, (v + 0.55) / 0.55, 0)
            if v > 0, v < 0.4 { glow(digit.x, digit.y, lerp(16, 74, v / 0.4) * zoom, digit.color, 1 - v / 0.4) }
        }
        for dot in digit.dots {
            let raw = clamp((u - dot.delay) / 0.75), k = raw >= 1 ? 1 : 1 - pow(2, -10 * raw)
            var x = lerp(digit.x, dot.x, k), y = lerp(digit.y, dot.y, k) - lift
            var alpha = (0.82 + 0.18 * sin(t * 8 + dot.phase)) * min(1, 0.1 + k * k)
            if digit.changes, v > 0 {
                let next = dot.next ?? CGPoint(x: dot.x, y: dot.y), leftover = dot.next == nil
                let spread = leftover ? 1 + 2.6 * (1 - exp(-4 * v)) : 1 + sin(k7 * .pi) * 0.75
                let dx = (lerp(dot.x, next.x, turned) - digit.x) * spread, dy = (lerp(dot.y, next.y, turned) - digit.y) * spread
                let angle = leftover ? v * 2.4 : turned * turn
                x = digit.x + dx * cos(angle) - dy * sin(angle)
                y = digit.y + dx * sin(angle) + dy * cos(angle) - lift
                if leftover {   // 남는 점은 불똥이 되어 날아간다
                    y += 150 * v * v * zoom
                    alpha *= 1 - clamp(v / 0.75)
                }
            }
            let falling = t - dot.fallAt   // 끝날 때는 반짝이가 되어 흘러내린다
            if falling > 0 {
                x += dot.drift * falling
                y += 85 * falling * falling * zoom
                alpha *= 1 - clamp(falling / 0.95)
            }
            glow(x, y, lerp(3.6, 2.55, k) * zoom * (1 + flash * 0.35), digit.color, alpha * fade)
        }
    }

    /// 누른 자리에서 뚜껑이 날아가며 반짝인다
    private func drawGift(_ t: CGFloat) {
        let shrink = 1 - clamp((t - 0.22) / 0.2), open = 1 - pow(1 - clamp((t - 0.05) / 0.4), 3), scale = GiftWindow.boxScale
        for node in [box, lid] {
            node.isHidden = shrink <= 0
            node.setScale(max(0.01, shrink))
        }
        box.position = CGPoint(x: gift.x, y: size.height - gift.y)
        lid.position = CGPoint(x: gift.x + open * 9 * scale, y: size.height - gift.y + (GiftArt.lidY + open * 30) * scale * shrink)
        lid.zRotation = -open * 0.9
        guard t < 0.7 else { return }
        for i in 0..<22 {
            let angle = CGFloat(i) / 22 * turn, k = 1 - pow(1 - clamp(t / 0.6), 3), far = k * (50 + CGFloat(i % 3) * 26)
            glow(gift.x + cos(angle) * far, gift.y - 15 + sin(angle) * far + k * k * 16, 2.8 * (1 - k) + 0.4, i % 6, 1 - k)
        }
    }

    /// 감은 눈에서 하트가 뿅 튀어나와 둥실 떠오른다
    private func drawHearts(_ u: CGFloat, unit: CGFloat) {
        let spots: [(at: CGFloat, x: CGFloat, y: CGFloat, tilt: CGFloat)] = [(0.12, -31, 50, 0.24), (0.32, -42, 45, 0.5), (0.46, -39, 61, -0.12)]
        for (heart, spot) in zip(hearts, spots) {
            let v = u - spot.at, k = clamp(v / 0.3), out = 1 - pow(1 - k, 3)
            show(heart, alpha: v < 0 ? 0 : 1 - clamp((u - 1.15) / 0.4))
            heart.position = CGPoint(x: size.width / 2 + lerp(-9, spot.x, out) * unit, y: 2 + (lerp(38, spot.y, out) + max(0, v) * 6) * unit)
            heart.setScale(max(0.01, pop(k) * (1 + 0.05 * sin(v * 11))))
            heart.zRotation = spot.tilt + sin(v * 5) * 0.08
        }
    }

    // MARK: 글자

    private struct Line {
        let letters: [(edge: SKSpriteNode, face: SKSpriteNode, x: CGFloat)]
        let size: CGFloat
        let step: CGFloat   // 한 글자씩 튀어나오는 간격
    }

    /// 한 줄을 한 글자씩 튀어나올 수 있게 따로 찍어 둔다
    private static func line(_ text: String, fill: NSColor, step: CGFloat, in room: CGSize, pixels: CGFloat) -> Line {
        var size = min(room.height * 0.082, room.width * 0.082)
        size *= min(1, room.width * 0.88 / NewYearText(text, size: size, weight: .black).width)   // 세로 화면에서 긴 영어가 안 잘리게
        let line = NewYearText(text, size: size, weight: .black), left = room.width / 2 - line.width / 2
        let ink = NSColor(srgbRed: 16 / 255, green: 14 / 255, blue: 52 / 255, alpha: 0.85)
        let letters = line.letters.map { letter in
            let (edge, face) = letter.sprites(fill: fill, outline: ink, outlineWidth: size * 0.17, pixels: pixels)
            return (edge: edge, face: face, x: left + letter.midX)
        }
        return Line(letters: letters, size: size, step: step * min(1, 8.2 / CGFloat(letters.count)))   // 글자가 많은 영어도 비슷한 시간에 다 나오게
    }

    /// 올해 인사가 위로 날아가고, 그 자리에 내년 인사가 튀어나온다
    private func drawWords(_ t: CGFloat) {
        draw(greeting, t, from: 2.15, goneFrom: changeAt)
        draw(wish, t, from: changeAt + 0.14)
    }

    /// from 부터 한 글자씩 튀어나오고, goneFrom 부터 한 글자씩 위로 날아간다
    private func draw(_ line: Line, _ t: CGFloat, from start: CGFloat, goneFrom: CGFloat = .infinity) {
        let leaving = 1 - clamp((t - 7.35) / 0.45), y = plan.greetingY - greeting.size * 0.35   // 글자 가운데 높이
        for (i, letter) in line.letters.enumerated() {
            let n = CGFloat(i), k = clamp((t - start - n * line.step) / 0.34), gone = clamp((t - goneFrom - n * line.step * 0.3) / 0.22)
            let wave = sin(t * 5 + n * 0.7) * plan.digitHeight * 0.01 * clamp(t - start - 0.85)
            for node in [letter.edge, letter.face] {
                show(node, alpha: clamp(k * 3) * (1 - gone) * leaving)
                node.position = CGPoint(x: letter.x, y: size.height - (y + wave - gone * gone * line.size * 0.9))
                node.setScale(max(0.01, pop(k)) * (1 - gone * 0.3))
            }
        }
    }

    // MARK: 색종이와 꼬마 감자

    private func place(_ scrap: NewYearPlan.Scrap, _ node: SKSpriteNode, _ t: CGFloat, alpha: CGFloat) {
        let u = t - scrap.at
        let e = (1 - exp(-2.1 * u)) / 2.1   // 쏘아 올린 힘은 금방 빠진다
        let x = scrap.x + (scrap.thrown ? scrap.vx * e : 0) + sin(u * scrap.swaySpeed + scrap.phase) * scrap.sway * min(1, u)
        let y = scrap.y - (scrap.thrown ? scrap.vy * e : 0) + scrap.fall * u * (scrap.thrown ? min(1, u * 0.8) : 1)
        guard u >= 0, y > -40, y < size.height + 30 else {
            node.isHidden = true
            return
        }
        show(node, alpha: alpha)
        node.position = CGPoint(x: x, y: size.height - y)
        node.zRotation = -(scrap.phase + u * scrap.spin)
        guard scrap.kind != .potato else { return }
        let facing = cos(u * scrap.flip + scrap.phase)   // 팔랑팔랑 뒤집히고, 뒷면은 조금 어둡다
        node.yScale = max(0.12, abs(facing))
        let paper = GiftArt.color(NewYearPlan.paper[scrap.color])
        node.color = facing < 0 ? paper.blended(withFraction: 0.2, of: GiftArt.color(0x14143C)) ?? paper : paper
        node.colorBlendFactor = 1
    }

    // MARK: 그림 조각

    /// draw 가 (0, 0) 을 가로 가운데·anchorY 높이로 보고 그린 것을 스프라이트로 만든다
    fileprivate static func sprite(_ room: CGSize, anchorY: CGFloat, scale: CGFloat, pixels: CGFloat, _ draw: () -> Void) -> SKSpriteNode {
        let texture = picture(room, scale: scale * pixels) { context in
            context.translateBy(x: room.width / 2, y: room.height * anchorY)
            draw()
        }
        let node = SKSpriteNode(texture: texture, size: CGSize(width: room.width * scale, height: room.height * scale))
        node.anchorPoint = CGPoint(x: 0.5, y: anchorY)
        return node
    }

    fileprivate static func picture(_ room: CGSize, scale: CGFloat, _ draw: (CGContext) -> Void) -> SKTexture {
        let context = canvas(room, scale: scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        draw(context)
        NSGraphicsContext.restoreGraphicsState()
        return texture(of: context)
    }

    fileprivate static func canvas(_ room: CGSize, scale: CGFloat) -> CGContext {
        let width = max(1, Int(ceil(room.width * scale))), height = max(1, Int(ceil(room.height * scale)))
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.scaleBy(x: scale, y: scale)
        return context
    }

    /// CGImage 를 거치면 SpriteKit 이 한 번 더 그려서 펫 하나에 5ms 가까이 걸린다. 픽셀을 그대로 넘기면 1ms 안쪽이다
    fileprivate static func texture(of canvas: CGContext) -> SKTexture {
        SKTexture(data: Data(bytes: canvas.data!, count: canvas.bytesPerRow * canvas.height),
                  size: CGSize(width: canvas.width, height: canvas.height), flipped: true)
    }

    /// 가운데가 하얗게 타는 불빛
    private static func glowTexture(_ hex: Int) -> SKTexture {
        let color = GiftArt.color(hex), white = NSColor.white
        return light(64) { context in
            let stops = [white, white.withAlphaComponent(0.95), color.withAlphaComponent(0.85), color.withAlphaComponent(0.22), color.withAlphaComponent(0)]
            let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map(\.cgColor) as CFArray, locations: [0, 0.14, 0.26, 0.55, 1])!
            context.drawRadialGradient(gradient, startCenter: CGPoint(x: 32, y: 32), startRadius: 0, endCenter: CGPoint(x: 32, y: 32), endRadius: 32, options: [])
        }
    }

    private static func lineTexture() -> SKTexture {
        light(8) { context in
            context.setFillColor(.white)
            context.fill(CGRect(x: 0, y: 1, width: 8, height: 6))
        }
    }

    /// 빛은 색만 더하고 불투명도는 그대로 둔다. 불투명도까지 더하면 투명한 창 뒤의 화면이 가려져 불꽃 둘레가 까맣게 번진다
    private static func light(_ side: Int, _ draw: (CGContext) -> Void) -> SKTexture {
        let context = canvas(CGSize(width: side, height: side), scale: 1)
        draw(context)
        let bytes = context.data!.assumingMemoryBound(to: UInt8.self)
        for pixel in 0..<side * side { bytes[pixel * 4 + 3] = 0 }
        return texture(of: context)
    }

    /// 불꽃이 잘 보이게 화면을 밤처럼 (가운데 아래가 조금 밝다). 뒤의 화면이 비쳐 보인다
    private static func dimTexture(_ size: CGSize) -> SKTexture {
        let small = CGSize(width: 256, height: 256 * size.height / size.width), center = CGPoint(x: 128, y: small.height * 0.38)
        return picture(small, scale: 1) { context in
            let inner = NSColor(srgbRed: 38 / 255, green: 32 / 255, blue: 92 / 255, alpha: 0.70), outer = NSColor(srgbRed: 9 / 255, green: 10 / 255, blue: 34 / 255, alpha: 0.86)
            let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [inner.cgColor, outer.cgColor] as CFArray, locations: [0, 1])!
            context.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center,
                                       endRadius: hypot(small.width, small.height) * 0.62, options: [.drawsAfterEndLocation])
        }
    }

    private static func scrapTextures(unit: CGFloat, pixels: CGFloat) -> (paper: SKTexture, dot: SKTexture, potatoes: [SKTexture]) {
        let scale = unit * 1.6 * pixels
        let paper = picture(CGSize(width: 7.6, height: 12), scale: scale) { context in
            context.setFillColor(.white)
            context.fill(CGRect(x: 0, y: 0, width: 7.6, height: 12))
        }
        let dot = picture(CGSize(width: 8.8, height: 8.8), scale: scale) { context in
            context.setFillColor(.white)
            context.fillEllipse(in: CGRect(x: 0, y: 0, width: 8.8, height: 8.8))
        }
        let potatoes = PetColor.palette.map { color in
            picture(CGSize(width: 16, height: 13.6), scale: scale) { context in
                context.setFillColor(color.body.cgColor)
                context.fillEllipse(in: CGRect(x: 0, y: 0, width: 16, height: 13.6))
                for x in [5.6, 10.4] as [CGFloat] {
                    context.setFillColor(.white)
                    context.fillEllipse(in: CGRect(x: x - 1.9, y: 5.9, width: 3.8, height: 3.8))
                    context.setFillColor(CGColor(gray: 0.15, alpha: 1))
                    context.fillEllipse(in: CGRect(x: x - 0.75, y: 6.75, width: 1.9, height: 1.9))
                }
            }
        }
        return (paper, dot, potatoes)
    }
}

/// 장면마다 필요한 만큼만 꺼내 쓰는 빛 조각. 남는 조각은 숨긴다
private final class SpritePool {
    private let parent: SKNode, z: CGFloat, make: () -> SKSpriteNode
    private var nodes: [SKSpriteNode] = []
    private var used = 0, before = 0

    init(in parent: SKNode, z: CGFloat, make: @escaping () -> SKSpriteNode) {
        self.parent = parent
        self.z = z
        self.make = make
    }

    func begin() { before = used; used = 0 }

    func next() -> SKSpriteNode {
        if used == nodes.count {
            let node = make()
            node.blendMode = .add
            node.zPosition = z
            parent.addChild(node)
            nodes.append(node)
        }
        let node = nodes[used]
        node.isHidden = false
        used += 1
        return node
    }

    func end() {
        guard used < before else { return }
        for node in nodes[used..<before] { node.isHidden = true }
    }
}

// MARK: - 크게 찍은 펫

/// 바탕화면 펫과 같은 PetView 그림을 크게 찍어 붙인다. 그림은 1초에 30번 새로 찍고, 뛰는 높이는 매 장면 맞춘다
private final class PetSprite {
    let node: SKSpriteNode
    let unit: CGFloat   // 펫 그림 한 칸이 화면에서 몇 pt 인지

    private let view: PetView
    private let canvas: CGContext
    private var shot = (frame: -1.0, wink: CGFloat(0))
    /// 찍을 자리 (PetView 좌표, 가로 가운데 48). 모든 스킨이 x 20~77, y 4~67 안에 들어온다 —
    /// 크게 뛰면 모자가 펫 창(높이 64) 위로 조금 나가서 창보다 높게 잡는다
    private static let room = CGRect(x: 18, y: 2, width: 60, height: 67)
    private static let ground: CGFloat = 4   // PetView 의 발이 닿는 높이

    init(_ guest: NewYearGuest, unit: CGFloat, pixels: CGFloat) {
        self.unit = unit
        view = PetView(frame: NSRect(x: 0, y: 0, width: 96, height: 64), color: PetColor.palette[guest.color % PetColor.palette.count])
        view.petMode = guest.mode
        view.winterHat = guest.hat
        view.showTimer = false
        view.showsParticles = false
        canvas = NewYearScene.canvas(Self.room.size, scale: unit * pixels)
        canvas.translateBy(x: -Self.room.minX, y: -Self.room.minY)
        node = SKSpriteNode(texture: nil, size: CGSize(width: Self.room.width * unit, height: Self.room.height * unit))
        node.anchorPoint = CGPoint(x: 0.5, y: (Self.ground - Self.room.minY) / Self.room.height)
    }

    func shoot(frame: Double, wink: CGFloat = 0, sprout: CGFloat = 0) {
        guard shot != (frame, wink) else { return }
        shot = (frame, wink)
        view.wink = wink
        canvas.clear(Self.room)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: canvas, flipped: false)
        canvas.saveGState()
        view.pose(.happy, frame: frame, sprout: sprout)
        view.draw(view.bounds)
        canvas.restoreGState()
        NSGraphicsContext.restoreGraphicsState()
        node.texture = NewYearScene.texture(of: canvas)
    }

    /// 용수철처럼 튀어나와서, 앱의 '기뻐하기' 박자 그대로 작게·크게 번갈아 뛰다가 도로 들어간다
    func jump(at t: CGFloat, from start: CGFloat, frame: CGFloat, hop: CGFloat, depth: CGFloat, x: CGFloat, wink: CGFloat = 0) {
        let u = t - start, leaving = clamp((t - 7.55) / 0.5)
        node.isHidden = u < 0 || leaving >= 1
        guard !node.isHidden else { return }
        let still = (frame * 2).rounded(.down) / 2
        shoot(frame: Double(still), wink: wink)

        let out = 1 - exp(-5.4 * u) * cos(11.5 * u) - leaving * leaving * 1.3
        let big: CGFloat = Int(frame * 0.4 / .pi) % 2 == 1 ? 1 : 0.25
        let lift = abs(sin(frame * 0.4)) * hop * big * clamp((u - 0.7) / 0.3)
        let between = 5 * (abs(sin(frame * 0.4)) - abs(sin(still * 0.4)))   // 그림을 찍은 순간과 지금의 높이 차이
        node.position = CGPoint(x: x, y: 2 - (1 - out) * depth * unit + (lift + between) * unit)
    }
}

// MARK: - 글자

/// 한 글자씩 튀어나올 수 있게 글자 윤곽을 따로 뽑는다
private struct NewYearText {
    struct Letter {
        let path: CGPath
        let midX: CGFloat
        let size: CGFloat

        func sprites(fill: NSColor, outline: NSColor, outlineWidth: CGFloat, pixels: CGFloat) -> (edge: SKSpriteNode, face: SKSpriteNode) {
            let box = path.boundingBoxOfPath.insetBy(dx: -outlineWidth, dy: -outlineWidth)
            // 가로는 글자 가운데, 세로는 글씨 높이의 가운데(기준선 위 0.35)를 중심으로 커지게 한다
            let half = max(midX - box.minX, box.maxX - midX), middle = size * 0.35
            let room = CGSize(width: half * 2, height: box.height)
            func sprite(_ paint: (CGContext) -> Void) -> SKSpriteNode {
                let texture = NewYearScene.picture(room, scale: pixels) { context in
                    context.translateBy(x: half - midX, y: -box.minY)
                    context.addPath(path)
                    paint(context)
                }
                let node = SKSpriteNode(texture: texture, size: room)
                node.anchorPoint = CGPoint(x: 0.5, y: (middle - box.minY) / box.height)
                return node
            }
            let edge = sprite { context in
                context.setLineJoin(.round)
                context.setLineWidth(outlineWidth)
                context.setStrokeColor(outline.cgColor)
                context.strokePath()
            }
            let face = sprite { context in
                context.setFillColor(fill.cgColor)
                context.fillPath()
            }
            return (edge, face)
        }
    }

    let letters: [Letter]
    let width: CGFloat
    private let size: CGFloat

    init(_ text: String, size: CGFloat, weight: NSFont.Weight) {
        self.size = size
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: size, weight: weight)]))
        var letters: [Letter] = []
        for run in CTLineGetGlyphRuns(line) as! [CTRun] {
            let font = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName] as! CTFont
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count), places = [CGPoint](repeating: .zero, count: count), steps = [CGSize](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(), &glyphs)
            CTRunGetPositions(run, CFRange(), &places)
            CTRunGetAdvances(run, CFRange(), &steps)
            for i in 0..<count {
                var move = CGAffineTransform(translationX: places[i].x, y: places[i].y)
                guard let path = CTFontCreatePathForGlyph(font, glyphs[i], &move), !path.isEmpty else { continue }   // 빈칸은 건너뛴다
                letters.append(Letter(path: path, midX: places[i].x + steps[i].width / 2, size: size))
            }
        }
        self.letters = letters
        width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
    }
}
