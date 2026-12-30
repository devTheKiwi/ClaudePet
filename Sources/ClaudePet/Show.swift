import Cocoa
import SpriteKit

// 화면 전체 장면들(연말 선물 NewYear.swift, 새해 해돋이 Sunrise.swift)이 같이 쓰는 것
//
// - 큰 펫은 새로 그리지 않는다. 바탕화면의 PetView 가 그리는 그림을 그대로 크게 찍는다.
// - 장면은 시각 t 로만 정해진다(난수도 씨앗이 고정). 그래서 아무 순간이나 그려서 확인할 수 있고,
//   Windows 의 renderer/show.ts · newyear.ts · sunrise.ts 가 같은 식·같은 숫자로 같은 장면을 그린다.

// MARK: - 셈

func clamp(_ x: CGFloat, _ low: CGFloat = 0, _ high: CGFloat = 1) -> CGFloat { min(high, max(low, x)) }
func lerp(_ a: CGFloat, _ b: CGFloat, _ k: CGFloat) -> CGFloat { a + (b - a) * k }
/// 0 → 1 로 가면서 살짝 넘쳤다 제자리
func pop(_ k: CGFloat) -> CGFloat { 1 + 2.7 * pow(k - 1, 3) + 1.7 * pow(k - 1, 2) }
let turn = CGFloat.pi * 2
/// 뛰던 주인공의 발이 n 번째로 땅에 닿는 때. 짝수 번째가 크게 뛰었다 내려오는 순간이다
func landing(_ n: CGFloat) -> CGFloat { n * .pi / 0.4 / 15 }

/// 씨앗이 고정된 난수. Windows 와 같은 순서로 뽑아야 같은 자리에 놓인다
struct Dice {
    var seed: UInt32
    mutating func roll() -> CGFloat {
        seed = seed &* 1664525 &+ 1013904223
        return CGFloat(seed) / 4294967296
    }
    mutating func roll(_ low: CGFloat, _ high: CGFloat) -> CGFloat { low + (high - low) * roll() }
}

// MARK: - 화면 전체 창

/// 화면을 덮는 투명한 창 하나. 클릭은 아래로 통과하고 포커스도 안 뺏는다. 장면이 끝나면 스스로 닫힌다.
final class NewYearShow {
    var onShown: (() -> Void)?
    var onEnd: (() -> Void)?

    private let window: NSPanel
    private let scene: ShowScene
    private var watchdog: Timer?

    init(_ surprise: Surprise, frame: NSRect, cast: [NewYearGuest], giftAt gift: NSPoint) {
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

        let spot = CGPoint(x: gift.x - frame.minX, y: gift.y - frame.minY), still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        switch surprise {
        case .gift: scene = NewYearScene(size: frame.size, pixels: window.backingScaleFactor, cast: cast, giftAt: spot, still: still)
        case .sunrise: scene = SunriseScene(size: frame.size, pixels: window.backingScaleFactor, cast: cast, giftAt: spot, still: still)
        }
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

// MARK: - 장면의 뼈대

class ShowScene: SKScene {
    let duration: CGFloat
    let pixels: CGFloat
    var onShown: (() -> Void)?
    var onEnd: (() -> Void)?

    private let stills: [CGFloat], stillEach: CGFloat
    private var startedAt: TimeInterval?

    /// stills 는 "동작 줄이기"를 켠 사람에게(still) 움직이는 장면 대신 stillEach 초씩 보여 줄 순간들
    init(size: CGSize, pixels: CGFloat, length: CGFloat, stills: [CGFloat], stillEach: CGFloat, still: Bool) {
        self.pixels = pixels
        self.stills = still ? stills : []
        self.stillEach = stillEach
        duration = still ? stillEach * CGFloat(stills.count) : length
        super.init(size: size)
        backgroundColor = .clear
        scaleMode = .fill
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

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
        draw(at: stills.isEmpty ? t : stills[min(stills.count - 1, Int(t / stillEach))])
        // 통째로 흐리게 할 때는 창째로. 조각마다 흐리게 하면 겹친 자리가 서로 비친다
        let alpha = stills.isEmpty ? opacity(at: t) : clamp(t / 0.4) * (1 - clamp((t - duration + 0.6) / 0.6))
        if let window = view?.window, window.alphaValue != alpha { window.alphaValue = alpha }
    }

    /// 시각 t 의 그림. 장면마다 채운다
    func draw(at t: CGFloat) {}
    /// 시각 t 에 장면이 통째로 보이는 정도
    func opacity(at t: CGFloat) -> CGFloat { 1 }

    func add(_ node: SKSpriteNode, z: CGFloat, to parent: SKNode? = nil) {
        node.zPosition = z
        node.isHidden = true
        (parent ?? self).addChild(node)
    }

    func show(_ node: SKSpriteNode, alpha: CGFloat) {
        node.isHidden = alpha <= 0.01
        node.alpha = alpha
    }

    // MARK: 글자

    struct Line {
        let letters: [(edge: SKSpriteNode, face: SKSpriteNode, x: CGFloat)]
        let size: CGFloat
        let step: CGFloat   // 한 글자씩 튀어나오는 간격
    }

    /// 한 줄을 한 글자씩 튀어나올 수 있게 따로 찍어 둔다
    static func line(_ text: String, size base: CGFloat, fill: NSColor, edge ink: NSColor, step: CGFloat, in room: CGSize, pixels: CGFloat) -> Line {
        let size = base * min(1, room.width * 0.88 / NewYearText(text, size: base, weight: .black).width)   // 세로 화면에서 긴 영어가 안 잘리게
        let line = NewYearText(text, size: size, weight: .black), left = room.width / 2 - line.width / 2
        let letters = line.letters.map { letter in
            let (edge, face) = letter.sprites(fill: fill, outline: ink, outlineWidth: size * 0.17, pixels: pixels)
            return (edge: edge, face: face, x: left + letter.midX)
        }
        return Line(letters: letters, size: size, step: step * min(1, 8.2 / CGFloat(letters.count)))   // 글자가 많은 영어도 비슷한 시간에 다 나오게
    }

    /// 테두리를 먼저 다 깔아야 옆 글자를 파먹지 않는다
    func add(_ line: Line, z: CGFloat) {
        for letter in line.letters {
            add(letter.edge, z: z)
            add(letter.face, z: z + 0.1)
        }
    }

    /// 글자 가운데가 위에서 y 에 오게. from 부터 한 글자씩 튀어나와 wave 만큼 물결치고, goneFrom 부터 한 글자씩 위로 날아간다
    func draw(_ line: Line, y: CGFloat, wave: CGFloat, _ t: CGFloat, from start: CGFloat, goneFrom: CGFloat = .infinity) {
        let leaving = 1 - clamp((t - 7.35) / 0.45)
        for (i, letter) in line.letters.enumerated() {
            let n = CGFloat(i), k = clamp((t - start - n * line.step) / 0.34), gone = clamp((t - goneFrom - n * line.step * 0.3) / 0.22)
            let swing = sin(t * 5 + n * 0.7) * wave * clamp(t - start - 0.85)
            for node in [letter.edge, letter.face] {
                show(node, alpha: clamp(k * 3) * (1 - gone) * leaving)
                node.position = CGPoint(x: letter.x, y: size.height - (y + swing - gone * gone * line.size * 0.9))
                node.setScale(max(0.01, pop(k)) * (1 - gone * 0.3))
            }
        }
    }

    // MARK: 그림 조각

    /// draw 가 (0, 0) 을 가로 가운데·anchorY 높이로 보고 그린 것을 스프라이트로 만든다
    static func sprite(_ room: CGSize, anchorY: CGFloat, scale: CGFloat, pixels: CGFloat, _ draw: () -> Void) -> SKSpriteNode {
        let texture = picture(room, scale: scale * pixels) { context in
            context.translateBy(x: room.width / 2, y: room.height * anchorY)
            draw()
        }
        let node = SKSpriteNode(texture: texture, size: CGSize(width: room.width * scale, height: room.height * scale))
        node.anchorPoint = CGPoint(x: 0.5, y: anchorY)
        return node
    }

    static func picture(_ room: CGSize, scale: CGFloat, _ draw: (CGContext) -> Void) -> SKTexture {
        let context = canvas(room, scale: scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        draw(context)
        NSGraphicsContext.restoreGraphicsState()
        return texture(of: context)
    }

    static func canvas(_ room: CGSize, scale: CGFloat) -> CGContext {
        let width = max(1, Int(ceil(room.width * scale))), height = max(1, Int(ceil(room.height * scale)))
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.scaleBy(x: scale, y: scale)
        return context
    }

    /// CGImage 를 거치면 SpriteKit 이 한 번 더 그려서 펫 하나에 5ms 가까이 걸린다. 픽셀을 그대로 넘기면 1ms 안쪽이다
    static func texture(of canvas: CGContext) -> SKTexture {
        SKTexture(data: Data(bytes: canvas.data!, count: canvas.bytesPerRow * canvas.height),
                  size: CGSize(width: canvas.width, height: canvas.height), flipped: true)
    }
}

// MARK: - 크게 찍은 펫

/// 장면에 나오는 펫 하나. 스킨은 PetView 가 저장된 설정을 읽는다
struct NewYearGuest {
    let kind: PetKind
    let color: Int
    let mode: PetMode
    let hat: WinterHat
}

/// 바탕화면 펫과 같은 PetView 그림을 크게 찍어 붙인다. 그림은 1초에 30번 새로 찍고, 뛰는 높이는 매 장면 맞춘다
final class PetSprite {
    let node: SKSpriteNode
    let unit: CGFloat   // 펫 그림 한 칸이 화면에서 몇 pt 인지

    private struct Shot: Equatable { let mood: PetState, frame: CGFloat, face: PetFace, sprout: CGFloat }
    private let view: PetView
    private let canvas: CGContext
    private var last: Shot?
    /// 찍을 자리 (PetView 좌표, 가로 가운데 48). 모든 스킨과 고구마가 x 20~77, y 4~67 안에 들어온다 —
    /// 크게 뛰면 모자가 펫 창(높이 64) 위로 조금 나가서 창보다 높게 잡는다
    private static let room = CGRect(x: 18, y: 2, width: 60, height: 67)
    private static let ground: CGFloat = 4   // PetView 의 발이 닿는 높이

    init(_ guest: NewYearGuest, unit: CGFloat, pixels: CGFloat) {
        self.unit = unit
        let palette = PetColor.palette(for: guest.kind)
        view = PetView(frame: NSRect(x: 0, y: 0, width: 96, height: guest.kind.shape.windowHeight), color: palette[guest.color % palette.count], kind: guest.kind)
        view.petMode = guest.mode
        view.winterHat = guest.hat
        view.showTimer = false
        view.showsParticles = false
        canvas = ShowScene.canvas(Self.room.size, scale: unit * pixels)
        canvas.translateBy(x: -Self.room.minX, y: -Self.room.minY)
        node = SKSpriteNode(texture: nil, size: CGSize(width: Self.room.width * unit, height: Self.room.height * unit))
        node.anchorPoint = CGPoint(x: 0.5, y: (Self.ground - Self.room.minY) / Self.room.height)
    }

    /// 걸음 수 frame 은 반 칸마다 새로 찍는다. 찍은 순간과 지금의 높이 차이(칸)를 돌려주니 그만큼 옮겨 놓으면 된다.
    /// shade 만큼 남색을 덧입힌다 (아직 해가 안 비친 펫)
    @discardableResult
    func shoot(_ mood: PetState = .happy, frame: CGFloat, face: PetFace = PetFace(), sprout: CGFloat = 0, shade: CGFloat = 0) -> CGFloat {
        let still = (frame * 2).rounded(.down) / 2, shot = Shot(mood: mood, frame: still, face: face, sprout: sprout)
        func bounce(_ frame: CGFloat) -> CGFloat { mood == .idle ? sin(frame * 0.2) * 2 : 5 * abs(sin(frame * 0.4)) }   // PetView 의 몸 높이
        guard shot != last else { return bounce(frame) - bounce(still) }
        last = shot
        view.face = face
        canvas.clear(Self.room)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: canvas, flipped: false)
        canvas.saveGState()
        view.pose(mood, frame: Double(still), sprout: sprout)
        view.draw(view.bounds)
        canvas.restoreGState()
        if shade > 0 {
            canvas.saveGState()
            canvas.setBlendMode(.sourceAtop)
            canvas.setFillColor(GiftArt.color(0x0D0E33).withAlphaComponent(shade).cgColor)
            canvas.fill(Self.room)
            canvas.restoreGState()
        }
        NSGraphicsContext.restoreGraphicsState()
        node.texture = ShowScene.texture(of: canvas)
        return bounce(frame) - bounce(still)
    }
}

// MARK: - 글자

/// 한 글자씩 튀어나올 수 있게 글자 윤곽을 따로 뽑는다
struct NewYearText {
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
                let texture = ShowScene.picture(room, scale: pixels) { context in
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

    init(_ text: String, size: CGFloat, weight: NSFont.Weight) {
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
