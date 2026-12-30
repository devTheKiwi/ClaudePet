import Cocoa
import ClaudePetCore

// MARK: - Pet Mode

enum PetMode {
    case code
    case desktop
}

// MARK: - Pet Kind

/// 펫 그림 종류: 감자(기본) · 고구마(그리기는 PetGoguma.swift). "펫 모양" 메뉴에서 고른다.
enum PetKind {
    case potato
    case goguma

    init(_ shape: PetShape) {
        switch shape {
        case .potato: self = .potato
        case .goguma: self = .goguma
        }
    }

    var shape: PetShape {
        switch self {
        case .potato: return .potato
        case .goguma: return .goguma
        }
    }
}

// MARK: - Winter Hat (겨울 에디션 세션 펫 모자)

/// 겨울 에디션 세션 펫이 쓰는 모자. 데스크톱 펫은 루돌프라 안 쓴다.
enum WinterHat {
    case santa
    case earmuffs

    var other: WinterHat { self == .santa ? .earmuffs : .santa }

    /// 새 세션 펫 모자 — 지금 떠 있는 세션 펫이 덜 쓴 모자, 같으면 바로 전에 준 모자의 반대.
    /// 여럿이 같이 있으면 둘이 섞이고, 세션을 하나씩만 띄워도 세션마다 번갈아 나온다.
    static func next(worn: [WinterHat], last: WinterHat) -> WinterHat {
        let santa = worn.filter { $0 == .santa }.count
        let earmuffs = worn.count - santa
        if santa != earmuffs { return santa < earmuffs ? .santa : .earmuffs }
        return last.other
    }
}

// MARK: - Pet Skin

enum PetSkinType: String, CaseIterable {
    case basic = "기본"
    case spring = "봄 에디션 🌸"
    case summer = "여름 에디션 🍉"
    case autumn = "가을 에디션 🍁"
    case winter = "겨울 에디션 ❄️"
}

// MARK: - Petal Particle (봄 에디션용)

struct Petal {
    var x: CGFloat
    var y: CGFloat
    var size: CGFloat
    var speed: CGFloat
    var swayPhase: CGFloat
    var rotation: CGFloat
    var alpha: CGFloat
}

// MARK: - Pet State

/// 크게 찍을 때의 얼굴
struct PetFace: Equatable {
    var left: CGFloat = 0    // 왼쪽 눈이 감긴 정도 (0 = 뜸, 1 = 감음)
    var right: CGFloat = 0
    var asleep = false       // 감은 눈: 자는 눈(◡), 아니면 웃는 눈(◠)
    var bow: CGFloat = 0     // 고개 숙인 정도 (0 ~ 1). 얼굴이 아래로 내려간다
}

enum PetState {
    case idle
    case walkingLeft
    case walkingRight
    case jumping
    case happy
    case excited
}

// MARK: - Session Color

struct PetColor {
    let body: NSColor
    let bodyDark: NSColor
    let foot: NSColor

    static let palette: [PetColor] = [
        // Claude 오렌지 (기본)
        PetColor(
            body: NSColor(red: 0.85, green: 0.47, blue: 0.34, alpha: 1.0),
            bodyDark: NSColor(red: 0.72, green: 0.38, blue: 0.26, alpha: 1.0),
            foot: NSColor(red: 0.65, green: 0.33, blue: 0.22, alpha: 1.0)
        ),
        // 블루
        PetColor(
            body: NSColor(red: 0.38, green: 0.58, blue: 0.85, alpha: 1.0),
            bodyDark: NSColor(red: 0.28, green: 0.45, blue: 0.72, alpha: 1.0),
            foot: NSColor(red: 0.22, green: 0.38, blue: 0.62, alpha: 1.0)
        ),
        // 그린
        PetColor(
            body: NSColor(red: 0.40, green: 0.75, blue: 0.45, alpha: 1.0),
            bodyDark: NSColor(red: 0.30, green: 0.60, blue: 0.35, alpha: 1.0),
            foot: NSColor(red: 0.24, green: 0.50, blue: 0.28, alpha: 1.0)
        ),
        // 퍼플
        PetColor(
            body: NSColor(red: 0.65, green: 0.45, blue: 0.82, alpha: 1.0),
            bodyDark: NSColor(red: 0.52, green: 0.34, blue: 0.68, alpha: 1.0),
            foot: NSColor(red: 0.42, green: 0.28, blue: 0.58, alpha: 1.0)
        ),
        // 핑크
        PetColor(
            body: NSColor(red: 0.85, green: 0.42, blue: 0.58, alpha: 1.0),
            bodyDark: NSColor(red: 0.72, green: 0.32, blue: 0.46, alpha: 1.0),
            foot: NSColor(red: 0.60, green: 0.26, blue: 0.38, alpha: 1.0)
        ),
        // 틸
        PetColor(
            body: NSColor(red: 0.32, green: 0.72, blue: 0.70, alpha: 1.0),
            bodyDark: NSColor(red: 0.24, green: 0.58, blue: 0.56, alpha: 1.0),
            foot: NSColor(red: 0.18, green: 0.48, blue: 0.46, alpha: 1.0)
        ),
    ]
}

// MARK: - Pet Window

class PetWindow: NSWindow {
    let petView: PetView
    let sessionId: String

    /// 모여 있기: 이 펫이 서 있을 자리(x). nil 이면 자유롭게 산책
    var homeX: CGFloat?

    static let fadedAlpha: CGFloat = 0.2
    /// 커서가 다가오면 반투명 + 클릭 통과 (AppDelegate.updateHoverFade)
    var hoverFaded = false {
        didSet {
            guard hoverFaded != oldValue else { return }
            ignoresMouseEvents = hoverFaded
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.15
                self.animator().alphaValue = hoverFaded ? PetWindow.fadedAlpha : 1.0
            }
        }
    }

    init(sessionId: String, color: PetColor, kind: PetKind = .potato, startX: CGFloat? = nil) {
        self.sessionId = sessionId

        let screen = PetPlacement.screen ?? NSScreen.main!
        let visibleFrame = screen.visibleFrame
        let petSize = NSSize(width: 96, height: kind.shape.windowHeight)

        let x = startX ?? CGFloat.random(in: visibleFrame.origin.x...(visibleFrame.maxX - petSize.width))
        let y = visibleFrame.origin.y

        let frame = NSRect(origin: NSPoint(x: x, y: y), size: petSize)

        petView = PetView(frame: NSRect(origin: .zero, size: petSize), color: color, kind: kind)

        super.init(
            contentRect: frame,
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )

        self.isOpaque = false
        self.backgroundColor = .clear
        self.level = .floating
        self.hasShadow = false
        self.ignoresMouseEvents = false
        self.collectionBehavior = [.canJoinAllSpaces, .stationary]
        self.isMovableByWindowBackground = true
        self.contentView = petView

        petView.onPositionUpdate = { [weak self] dx in
            self?.movePet(dx: dx)
        }
        petView.homeDistance = { [weak self] in
            guard let self = self, let home = self.homeX else { return nil }
            return home - self.frame.origin.x
        }

        petView.startAnimating()
    }

    /// 배치 설정이 바뀌면 다음 걸음을 기다리지 않고 바로 자리 잡기
    func snapToFloor() {
        movePet(dx: 0)
    }

    private func movePet(dx: CGFloat) {
        guard let screen = PetPlacement.screen else { return }
        var newFrame = self.frame
        newFrame.origin.x += dx

        let visibleFrame = screen.visibleFrame
        let minX = visibleFrame.origin.x
        let maxX = visibleFrame.origin.x + visibleFrame.width - newFrame.width

        // 다른 화면에 있다가 옮겨 온 경우(설정 변경·모니터 연결 변화): 가장자리에 한꺼번에 몰리지 않게 화면 안 아무 데로
        if newFrame.midX < visibleFrame.minX || newFrame.midX > visibleFrame.maxX {
            newFrame.origin.x = CGFloat.random(in: minX...maxX)
        }

        if newFrame.origin.x <= minX {
            newFrame.origin.x = minX
            petView.setState(.walkingRight)
        } else if newFrame.origin.x >= maxX {
            newFrame.origin.x = maxX
            petView.setState(.walkingLeft)
        }

        newFrame.origin.y = visibleFrame.origin.y
        self.setFrame(newFrame, display: true)
    }
}

// MARK: - Pet View

class PetView: NSView {
    let kind: PetKind
    var state: PetState = .idle
    var animationFrame: Double = 0   // 1/15초에 1씩. 크게 그릴 때(pose)는 그 사이 값도 쓴다

    // MARK: 등장·퇴장 장면
    // 감자라 땅에서 나고 땅으로 돌아간다.
    // 등장: 땅에서 싹이 돋아 자라고 → 감자가 쏙 솟아올라 살짝 튕긴다(싹은 감자에 묻혀 사라짐).
    // 퇴장: 살짝 뛰었다가 땅속으로 들어가고 → 그 자리에 싹이 잠깐 돋았다가 시들어 사라진다.
    // 뷰 아래쪽 바깥으로 내려간 부분은 잘려 보여 땅속으로 들어가는 것처럼 보인다.
    private var stageOffset: CGFloat = 0   // 위로 +, 아래(땅속)로 -
    private var stageAlpha: CGFloat = 1
    private var sproutScale: CGFloat = 0   // 0 = 싹 없음, 1 = 다 자람
    private var stageTimer: Timer?
    // 장면 동안(과 등장 뒤 잠깐)은 제자리에 있는다. 없으면 싹이 돋자마자 자리로 뛰어가 싹째 끌려갔다(2026-11-19 사용자 확인).
    private var holdPositionUntil = Date.distantPast

    func playEnter() {
        holdPositionUntil = Date().addingTimeInterval(1.4 + 0.8)  // 솟아난 뒤 0.8초 숨 고르기
        runStage(duration: 1.4) { [weak self] t in
            guard let self else { return }
            let h = self.bounds.height
            if t < 0.45 {        // 싹이 돋아 자람(살짝 넘쳤다 자리잡기)
                let k = t / 0.45
                self.sproutScale = min(1.08, k * 1.2) - max(0, k - 0.85) * 0.5
                self.stageOffset = -h
                self.stageAlpha = 0
            } else if t < 0.8 {  // 감자가 솟아오름(감속), 싹은 감자 뒤로 사라짐
                let k = (t - 0.45) / 0.35
                self.sproutScale = max(0, 1 - k * 1.5)
                self.stageOffset = -h * pow(1 - k, 2) + 6 * k
                self.stageAlpha = min(1, k * 3)
            } else {             // 6pt 위에서 제자리로 튕겨 내려앉기
                let k = (t - 0.8) / 0.2
                self.sproutScale = 0
                self.stageOffset = 6 * cos(k * .pi / 2)
                self.stageAlpha = 1
            }
        }
    }

    func playExit(completion: (() -> Void)? = nil) {
        holdPositionUntil = .distantFuture  // 땅속으로 들어가는 자리에서 움직이지 않음
        runStage(duration: 1.4, completion: completion) { [weak self] t in
            guard let self else { return }
            let h = self.bounds.height
            if t < 0.2 {         // 살짝 뛰기
                self.stageOffset = 8 * sin(t / 0.2 * .pi)
            } else if t < 0.55 { // 땅속으로(가속)
                let k = (t - 0.2) / 0.35
                self.stageOffset = -h * k * k
            } else {
                self.stageOffset = -h
            }
            self.stageAlpha = t < 0.35 ? 1 : max(0, 1 - (t - 0.35) / 0.2)
            if t >= 0.5 {        // 그 자리에 싹이 돋았다가 시듦
                let k = (t - 0.5) / 0.5
                self.sproutScale = k < 0.4 ? k / 0.4 : max(0, 1 - (k - 0.4) / 0.6)
            } else {
                self.sproutScale = 0
            }
        }
    }

    /// 등장·퇴장 장면이 진행 중인가. 펫 모양을 바꿀 때 창 바꿔 끼우기를 장면이 끝난 뒤로 미룬다.
    var isStaging: Bool { stageTimer != nil }

    /// 이 뷰가 쓰던 타이머를 모두 멈춘다(창을 새로 바꿔 끼운 뒤 옛 창이 남지 않게).
    func shutdown() {
        animationTimer?.invalidate()
        behaviorTimer?.invalidate()
        stateTimer?.invalidate()
        stageTimer?.invalidate()
        animationTimer = nil; behaviorTimer = nil; stateTimer = nil; stageTimer = nil
    }

    /// 타이머 없이 원하는 순간의 모습으로 놓는다 — 화면 전체 장면(Show.swift)이 같은 그림을 크게 찍을 때 쓴다.
    /// sprout 가 0보다 크면 펫 대신 그만큼 자란 싹만 보인다.
    func pose(_ state: PetState, frame: Double, sprout: CGFloat = 0) {
        self.state = state
        animationFrame = frame
        sproutScale = sprout
        stageAlpha = sprout > 0 ? 0 : 1
    }
    /// 꽃잎·비눗방울·낙엽·눈을 같이 그릴지 (크게 찍을 때는 색종이가 대신해서 뺀다)
    var showsParticles = true
    /// 크게 찍을 때의 얼굴 (바탕화면 펫은 늘 그대로 둔다)
    var face = PetFace()

    /// 땅(baseY)에서 돋은 싹: 줄기 하나와 잎 두 장. scale 0~1.
    private func drawSprout(_ context: CGContext, centerX: CGFloat, groundY: CGFloat, scale: CGFloat) {
        guard scale > 0.01 else { return }
        context.saveGState()
        context.translateBy(x: centerX, y: groundY)
        context.scaleBy(x: scale, y: scale)
        let green = NSColor(calibratedRed: 0.36, green: 0.72, blue: 0.33, alpha: 1).cgColor
        let dark = NSColor(calibratedRed: 0.24, green: 0.55, blue: 0.24, alpha: 1).cgColor
        // 흙 둔덕
        context.setFillColor(NSColor(calibratedRed: 0.45, green: 0.32, blue: 0.2, alpha: 1).cgColor)
        context.fillEllipse(in: CGRect(x: -10, y: -3, width: 20, height: 6))
        // 줄기
        context.setStrokeColor(dark)
        context.setLineWidth(2)
        context.setLineCap(.round)
        context.move(to: CGPoint(x: 0, y: 1))
        context.addQuadCurve(to: CGPoint(x: 0, y: 14), control: CGPoint(x: 2, y: 7))
        context.strokePath()
        // 잎 두 장
        context.setFillColor(green)
        for dir in [-1.0, 1.0] as [CGFloat] {
            let leaf = CGMutablePath()
            leaf.move(to: CGPoint(x: 0, y: 13))
            leaf.addQuadCurve(to: CGPoint(x: dir * 10, y: 18), control: CGPoint(x: dir * 3, y: 21))
            leaf.addQuadCurve(to: CGPoint(x: 0, y: 13), control: CGPoint(x: dir * 7, y: 11))
            context.addPath(leaf)
            context.fillPath()
        }
        context.restoreGState()
    }

    private func runStage(duration: TimeInterval, completion: (() -> Void)? = nil, step: @escaping (CGFloat) -> Void) {
        stageTimer?.invalidate()
        let start = Date()
        step(0)
        needsDisplay = true
        stageTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            let t = min(1, CGFloat(Date().timeIntervalSince(start) / duration))
            step(t)
            self.needsDisplay = true
            if t >= 1 {
                timer.invalidate()
                self.stageTimer = nil
                completion?()
            }
        }
    }
    private var animationTimer: Timer?
    private var behaviorTimer: Timer?
    private var stateTimer: Timer?
    private let speed: CGFloat = 1.5

    var claudeStatus: ClaudeStatus = .notRunning
    var onPositionUpdate: ((CGFloat) -> Void)?
    /// 모여 있기일 때 자기 자리까지 남은 거리(+ 면 오른쪽). nil 이면 자유 산책
    var homeDistance: (() -> CGFloat?)?
    var onClicked: (() -> Void)?
    var onDoubleClicked: (() -> Void)?   // 세션 펫: 이 세션이 열린 창으로 가기
    var onRightClicked: ((NSEvent) -> Void)?
    var petMode: PetMode = .code
    var skin: PetSkinType = .basic {
        didSet { needsDisplay = true }
    }
    /// 겨울 에디션에서 쓸 모자 (세션 펫만). AppDelegate 가 펫을 만들 때 번갈아 정한다.
    var winterHat: WinterHat = .santa {
        didSet { needsDisplay = true }
    }
    var workingSeconds: Int = 0
    var showTimer: Bool = true

    // 세션별 색상
    let bodyColor: NSColor
    let bodyDarkColor: NSColor
    let footColor: NSColor
    let eyeWhite = NSColor.white
    let pupilColor = NSColor(red: 0.15, green: 0.15, blue: 0.15, alpha: 1.0)

    // 봄 에디션 파티클
    private var petals: [Petal] = []
    private let maxPetals = 8

    // 여름 에디션 파티클 (떠오르는 비눗방울)
    private var bubbles: [Petal] = []
    private let maxBubbles = 8

    // 가을 에디션 파티클 (떨어지는 낙엽)
    private var leaves: [Petal] = []
    private let maxLeaves = 8

    // 겨울 에디션 파티클 (내리는 눈)
    private var snowflakes: [Petal] = []
    private let maxSnowflakes = 8

    init(frame: NSRect, color: PetColor, kind: PetKind = .potato) {
        self.kind = kind
        self.bodyColor = color.body
        self.bodyDarkColor = color.bodyDark
        self.footColor = color.foot
        super.init(frame: frame)
        // 저장된 스킨 불러오기
        if let saved = UserDefaults.standard.string(forKey: "claudepet_skin"),
           let skinType = PetSkinType(rawValue: saved) {
            self.skin = skinType
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) not supported")
    }

    // MARK: - Mouse Events

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            onDoubleClicked?()
        } else {
            onClicked?()
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        onRightClicked?(event)
    }

    func startAnimating() {
        animationTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 15.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        scheduleBehavior()
    }

    func setState(_ newState: PetState) {
        state = newState
        stateTimer?.invalidate()

        switch newState {
        case .jumping, .happy, .excited:
            stateTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: false) { [weak self] _ in
                self?.scheduleBehavior()
            }
        default:
            break
        }
    }

    private func scheduleBehavior() {
        behaviorTimer?.invalidate()
        let delay = TimeInterval.random(in: 2.0...5.0)
        behaviorTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            self?.pickRandomBehavior()
        }
    }

    private func pickRandomBehavior() {
        // 대기 40% · 오른쪽 30% · 왼쪽 30% (예전엔 0...10 이라 왼쪽이 4/11 로 더 자주 나와 펫이 왼쪽에 몰렸다)
        let roll = Int.random(in: 0..<10)
        if roll < 4 {
            state = .idle
        } else if roll < 7 {
            state = .walkingRight
        } else {
            state = .walkingLeft
        }

        let duration = TimeInterval.random(in: 3.0...8.0)
        behaviorTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { [weak self] _ in
            self?.pickRandomBehavior()
        }
    }

    private func tick() {
        animationFrame += 1

        // 1·2pt 번갈아 걷기 (평균 1.5 = speed). macOS 가 창 위치를 정수로 내림해서 1.5씩 움직이면
        // 오른쪽은 1pt, 왼쪽은 2pt 씩 가 펫이 왼쪽으로 쏠렸다 — 정수로만 움직이면 내림 영향이 없다.
        if stageTimer != nil || Date() < holdPositionUntil {  // 등장·퇴장 중에는 걷지 않는다
            if state == .walkingLeft || state == .walkingRight { state = .idle }
            needsDisplay = true
            return
        }
        var step: CGFloat = Int(animationFrame) % 2 == 0 ? 1 : 2
        // 모여 있기: 자기 자리로 걸어가서(멀면 뛰어서) 멈춘다. 도착한 뒤의 점프·기뻐하기 같은 반응은 그대로 둔다.
        if let distance = homeDistance?() {
            if abs(distance) > speed {
                state = distance > 0 ? .walkingRight : .walkingLeft
                if abs(distance) > 120 { step = speed * 4 }
            } else if state == .walkingLeft || state == .walkingRight {
                state = .idle
            }
        }

        switch state {
        case .walkingLeft:
            onPositionUpdate?(-step)
        case .walkingRight:
            onPositionUpdate?(step)
        default:
            break
        }

        needsDisplay = true
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(bounds)
        // 등장·퇴장 장면(평소에는 싹 없음·위치 0·불투명이라 영향 없음)
        drawSprout(context, centerX: bounds.midX, groundY: 4, scale: sproutScale)
        if stageAlpha <= 0.01 { return }
        context.translateBy(x: 0, y: stageOffset)
        context.setAlpha(stageAlpha)

        let centerX = bounds.midX
        let baseY: CGFloat = 4

        let bounceY: CGFloat
        let footOffset: CGFloat

        switch state {
        case .idle:
            bounceY = sin(animationFrame * 0.2) * 2
            footOffset = 0
        case .walkingLeft, .walkingRight:
            bounceY = abs(sin(animationFrame * 0.3)) * 3
            footOffset = sin(animationFrame * 0.6) * 3
        case .jumping:
            let jumpPhase = animationFrame.truncatingRemainder(dividingBy: 30) / 30.0
            bounceY = sin(jumpPhase * .pi) * 15
            footOffset = 0
        case .happy:
            bounceY = abs(sin(animationFrame * 0.4)) * 5
            footOffset = sin(animationFrame * 0.8) * 2
        case .excited:
            bounceY = sin(animationFrame * 0.5) * 3
            footOffset = cos(animationFrame * 0.5) * 2
        }

        if kind == .goguma {
            drawGoguma(context: context, centerX: centerX, bounceY: bounceY, footOffset: footOffset)
            return
        }

        let bodyY = baseY + 10 + bounceY

        // === 발 ===
        footColor.setFill()
        let leftFootX = centerX - 14 + footOffset
        let rightFootX = centerX + 6 - footOffset
        let footY = baseY + bounceY

        NSBezierPath(roundedRect: NSRect(x: leftFootX, y: footY, width: 8, height: 10), xRadius: 3, yRadius: 3).fill()
        NSBezierPath(roundedRect: NSRect(x: rightFootX, y: footY, width: 8, height: 10), xRadius: 3, yRadius: 3).fill()

        // === 여름: 튜브 뒤쪽 (몸 뒤로 감김) ===
        if skin == .summer {
            drawSummerTubeBack(centerX: centerX, bodyY: bodyY)
        }

        // === 가을·겨울: 목도리 뒤쪽 (목 뒤로 감김). 겨울 데스크톱 펫(루돌프)은 방울 목걸이 뒤쪽 ===
        if skin == .autumn {
            drawScarfBack(centerX: centerX, bodyY: bodyY, stripes: autumnScarfStripes)
        }
        let isRudolph = skin == .winter && petMode == .desktop
        if skin == .winter {
            if isRudolph {
                drawRudolphCollar(centerX: centerX, bodyY: bodyY, back: true)
            } else {
                drawScarfBack(centerX: centerX, bodyY: bodyY, stripes: winterScarfStripes)
            }
        }

        // === 몸통 ===
        bodyColor.setFill()
        let bodyWidth: CGFloat = 40
        let bodyHeight: CGFloat = 30
        let bodyX = centerX - bodyWidth / 2

        NSBezierPath(roundedRect: NSRect(x: bodyX, y: bodyY, width: bodyWidth, height: bodyHeight), xRadius: 14, yRadius: 12).fill()

        // === 머리 ===
        let headWidth: CGFloat = 32
        let headHeight: CGFloat = 18
        let headX = centerX - headWidth / 2
        let headY = bodyY + bodyHeight - 14

        NSBezierPath(roundedRect: NSRect(x: headX, y: headY, width: headWidth, height: headHeight), xRadius: 12, yRadius: 10).fill()

        let faceY = bodyY - face.bow * 5

        // === 겨울 루돌프: 코 빛 (눈보다 먼저 깔아야 눈 흰자가 빛에 안 덮인다) ===
        if isRudolph {
            drawRudolphNoseGlow(centerX: centerX, bodyY: faceY)
        }

        // === 눈 ===
        let eyeY = faceY + bodyHeight - 6
        let leftEyeX = centerX - 9
        let rightEyeX = centerX + 3

        eyeWhite.setFill()
        if face.left == 0 { NSBezierPath(ovalIn: NSRect(x: leftEyeX, y: eyeY, width: 7, height: 8)).fill() }
        if face.right == 0 { NSBezierPath(ovalIn: NSRect(x: rightEyeX, y: eyeY, width: 7, height: 8)).fill() }

        // 동공
        pupilColor.setFill()
        var pupilDx: CGFloat = 0
        switch state {
        case .walkingLeft: pupilDx = -1.5
        case .walkingRight: pupilDx = 1.5
        default: pupilDx = sin(animationFrame * 0.1) * 1
        }

        if face.left == 0 { NSBezierPath(ovalIn: NSRect(x: leftEyeX + 2 + pupilDx, y: eyeY + 2.5, width: 3.5, height: 3.5)).fill() }
        if face.right == 0 { NSBezierPath(ovalIn: NSRect(x: rightEyeX + 2 + pupilDx, y: eyeY + 2.5, width: 3.5, height: 3.5)).fill() }

        // === 겨울: 루돌프 빨간 코 / 세션 펫 볼터치 ===
        if isRudolph {
            drawRudolphNose(centerX: centerX, bodyY: faceY)
        } else if skin == .winter {
            drawWinterCheeks(centerX: centerX, bodyY: faceY)
        }

        // === Desktop 모드: 동그란 뿔테 (겨울엔 루돌프라 안경을 벗는다) ===
        if petMode == .desktop && !isRudolph {
            drawGlasses(centerX: centerX, leftEyeX: leftEyeX, rightEyeX: rightEyeX, eyeY: eyeY)
        }
        if face.left > 0 { drawShutEye(eyeX: leftEyeX, eyeY: eyeY, pupilDx: pupilDx, shut: face.left) }   // 안경알에 흐려지지 않게 안경 다음에
        if face.right > 0 { drawShutEye(eyeX: rightEyeX, eyeY: eyeY, pupilDx: pupilDx, shut: face.right) }

        // === 작업 중 이펙트 ===
        if claudeStatus == .working {
            drawWorkingEffect(centerX: centerX, topY: bodyY + bodyHeight + headHeight - 10)
        }

        // === 시간 뱃지 (왼쪽 대각선) ===
        if showTimer && workingSeconds > 0 {
            drawTimeBadge(bodyX: bodyX, headTopY: headY + headHeight, bounceY: bounceY)
        }

        // === 스킨 악세서리 ===
        if skin == .spring {
            drawSpringAccessory(centerX: centerX, headTopY: headY + headHeight, bounceY: bounceY)
            if showsParticles { updateAndDrawPetals() }
        }
        if skin == .summer {
            drawSummerAccessory(centerX: centerX, bodyY: bodyY, headTopY: headY + headHeight)
            if showsParticles { updateAndDrawBubbles() }
        }
        if skin == .autumn {
            drawAutumnAccessory(centerX: centerX, bodyY: bodyY, headTopY: headY + headHeight)
            if showsParticles { updateAndDrawLeaves() }
        }
        if skin == .winter {
            drawWinterAccessory(centerX: centerX, bodyY: bodyY, headTopY: headY + headHeight)
            if showsParticles { updateAndDrawSnow() }
        }

        // === Desktop 모드: 커피잔 (맨 앞 — 스킨 장식 다음에 그려야 목도리·튜브에 안 가려진다) ===
        if petMode == .desktop {
            drawCoffee(centerX: centerX, bodyY: bodyY, bounceY: bounceY)
        }
    }

    // MARK: - 감은 눈

    /// 감기는 눈: 흰자와 동공이 납작해지다가, 다 감기면 동공 색 둥근 선(웃는 눈 ◠, 자는 눈 ◡) 하나가 된다
    private func drawShutEye(eyeX: CGFloat, eyeY: CGFloat, pupilDx: CGFloat, shut: CGFloat) {
        guard shut < 0.75 else {
            let ends: CGFloat = face.asleep ? 4.6 : 2.4, middle: CGFloat = face.asleep ? 0.4 : 6.6
            let lid = NSBezierPath()
            lid.lineWidth = 1.9
            lid.lineCapStyle = .round
            lid.move(to: NSPoint(x: eyeX + 0.1, y: eyeY + ends))
            lid.curve(to: NSPoint(x: eyeX + 6.9, y: eyeY + ends), controlPoint1: NSPoint(x: eyeX + 1.5, y: eyeY + middle), controlPoint2: NSPoint(x: eyeX + 5.5, y: eyeY + middle))
            pupilColor.setStroke()
            lid.stroke()
            return
        }
        let open = 1 - shut, middle = eyeY + 3.6
        func flat(_ rect: NSRect) -> NSRect { NSRect(x: rect.minX, y: middle + (rect.minY - middle) * open, width: rect.width, height: rect.height * open) }
        eyeWhite.setFill()
        NSBezierPath(ovalIn: flat(NSRect(x: eyeX, y: eyeY, width: 7, height: 8))).fill()
        pupilColor.setFill()
        NSBezierPath(ovalIn: flat(NSRect(x: eyeX + 2 + pupilDx, y: eyeY + 2.5, width: 3.5, height: 3.5))).fill()
    }

    // MARK: - Autumn Skin

    private let mapleColor     = NSColor(red: 0.753, green: 0.263, blue: 0.165, alpha: 1)
    private let mapleDarkColor = NSColor(red: 0.549, green: 0.173, blue: 0.110, alpha: 1)
    private let leafStemColor  = NSColor(red: 0.471, green: 0.306, blue: 0.173, alpha: 1)
    private let autumnScarfStripes: [NSColor] = [
        NSColor(red: 0.698, green: 0.243, blue: 0.173, alpha: 1),   // 러스트
        NSColor(red: 0.871, green: 0.776, blue: 0.620, alpha: 1),   // 크림
    ]
    private let autumnLeafColors: [NSColor] = [
        NSColor(red: 0.753, green: 0.263, blue: 0.165, alpha: 1),   // 단풍 빨강
        NSColor(red: 0.839, green: 0.471, blue: 0.173, alpha: 1),   // 주황
        NSColor(red: 0.878, green: 0.706, blue: 0.243, alpha: 1),   // 은행 노랑
        NSColor(red: 0.588, green: 0.376, blue: 0.196, alpha: 1),   // 갈참
    ]

    /// 단풍잎 한 장. 골 반경을 얕게(0.55~) 두고 같은 색 stroke 를 덧대야
    /// 96x64 크기에서 뾰족한 별이 아니라 잎으로 읽힌다.
    private func drawMapleLeaf(cx: CGFloat, cy: CGFloat, s: CGFloat, tilt: CGFloat) {
        let pts: [(CGFloat, CGFloat)] = [
            (8, 0.66), (26, 0.56), (44, 0.90), (67, 0.55), (90, 1.00),
            (113, 0.55), (136, 0.90), (154, 0.56), (172, 0.66),
        ]
        NSGraphicsContext.saveGraphicsState()
        let xf = NSAffineTransform()
        xf.translateX(by: cx, yBy: cy)
        xf.rotate(byRadians: tilt)
        xf.concat()

        // 잎자루 — 길면 눈(headTopY-10 ~ -2)까지 내려와 '꽂힌' 모양이 된다
        leafStemColor.setStroke()
        let stem = NSBezierPath()
        stem.move(to: NSPoint(x: 0, y: 0))
        stem.line(to: NSPoint(x: -0.8, y: -s * 0.30))
        stem.lineWidth = 1.3
        stem.lineCapStyle = .round
        stem.stroke()

        let leaf = NSBezierPath()
        leaf.move(to: NSPoint(x: 0, y: s * 0.06))
        for (deg, r) in pts {
            let a = deg * .pi / 180
            leaf.line(to: NSPoint(x: cos(a) * r * s, y: sin(a) * r * s))
        }
        leaf.close()
        leaf.lineJoinStyle = .round
        leaf.lineCapStyle = .round
        mapleColor.setFill()
        leaf.fill()
        mapleColor.setStroke()
        leaf.lineWidth = 2.6
        leaf.stroke()
        mapleDarkColor.setStroke()
        leaf.lineWidth = 0.8
        leaf.stroke()

        // 잎맥
        NSColor(red: 1.0, green: 0.91, blue: 0.84, alpha: 0.55).setStroke()
        for deg in [CGFloat(44), CGFloat(90), CGFloat(136)] {
            let a = deg * .pi / 180
            let vein = NSBezierPath()
            vein.move(to: NSPoint(x: 0, y: s * 0.12))
            vein.line(to: NSPoint(x: cos(a) * s * 0.58, y: sin(a) * s * 0.58))
            vein.lineWidth = 0.8
            vein.stroke()
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawAutumnAccessory(centerX: CGFloat, bodyY: CGFloat, headTopY: CGFloat) {
        drawScarfFront(centerX: centerX, bodyY: bodyY, stripes: autumnScarfStripes)

        // === 단풍잎 (머리 위로 띄움) ===
        let tilt = sin(CGFloat(animationFrame) * 0.09) * 0.10 - 0.30
        drawMapleLeaf(cx: centerX + 8.5, cy: headTopY + 2.5, s: 9.5, tilt: tilt)
    }

    private func updateAndDrawLeaves() {
        // 새 낙엽 추가
        if leaves.count < maxLeaves && Int(animationFrame) % 11 == 0 {
            leaves.append(Petal(
                x: CGFloat.random(in: -10...bounds.width + 10),
                y: bounds.height + 6,
                size: CGFloat.random(in: 3.0...5.4),
                speed: CGFloat.random(in: 0.30...0.75),
                swayPhase: CGFloat.random(in: 0...(2 * .pi)),
                rotation: CGFloat.random(in: 0...(2 * .pi)),
                alpha: CGFloat.random(in: 0.55...0.95)
            ))
        }

        var active: [Petal] = []
        for var leaf in leaves {
            leaf.y -= leaf.speed
            leaf.x += sin(leaf.swayPhase + leaf.y * 0.06) * 0.85
            leaf.rotation += 0.04 + leaf.speed * 0.06

            if leaf.y > -10 {
                // 색은 Petal 구조체를 건드리지 않으려고 swayPhase 에서 뽑는다
                let idx = Int(leaf.swayPhase * 100) % autumnLeafColors.count
                // cos(rotation) 으로 가로 폭을 줄여 뒤집히며 떨어지는 느낌
                let flip = abs(cos(leaf.rotation))
                let w = leaf.size * (0.35 + flip * 0.65)
                let h = leaf.size * 0.78

                NSGraphicsContext.saveGraphicsState()
                let leafXF = NSAffineTransform()
                leafXF.translateX(by: leaf.x, yBy: leaf.y)
                leafXF.rotate(byRadians: sin(leaf.swayPhase + leaf.y * 0.05) * 0.5)
                leafXF.concat()
                autumnLeafColors[idx].withAlphaComponent(leaf.alpha).setFill()
                NSBezierPath(ovalIn: NSRect(x: -w / 2, y: -h / 2, width: w, height: h)).fill()
                NSColor(red: 0.27, green: 0.16, blue: 0.08, alpha: 0.35).setStroke()
                let vein = NSBezierPath()
                vein.move(to: NSPoint(x: -w / 2, y: 0))
                vein.line(to: NSPoint(x: w / 2, y: 0))
                vein.lineWidth = 0.5
                vein.stroke()
                NSGraphicsContext.restoreGraphicsState()

                active.append(leaf)
            }
        }
        leaves = active
    }

    // MARK: - Scarf (가을·겨울 공용)
    // 목도리는 가을·겨울이 같이 두르는 몸통 레이어다. 모양은 같고 줄무늬 색만 스킨마다 다르다.

    // 목도리 중심 y — 목이 없는 체형이라 얼굴이 아니라 머리 아래 어깨선에 걸쳐야 '두른' 것으로 읽힌다
    private func scarfY(bodyY: CGFloat) -> CGFloat { bodyY + 13 }

    /// 줄무늬 목도리 한 장 (호출 측 클립으로 앞/뒤 절반만 보이게). 줄무늬는 stripes 를 차례로 돈다.
    private func drawScarfBand(centerX: CGFloat, bodyY: CGFloat, stripes: [NSColor]) {
        let sy = scarfY(bodyY: bodyY)
        let outerW: CGFloat = 40, outerH: CGFloat = 11
        let panels = 9
        let pw = outerW / CGFloat(panels)
        let oval = NSRect(x: centerX - outerW / 2, y: sy - outerH / 2, width: outerW, height: outerH)

        // 세로 패널로 니트 줄무늬 (파라솔 캐노피와 같은 트릭)
        for i in 0..<panels {
            NSGraphicsContext.saveGraphicsState()
            let sx = centerX - outerW / 2 + CGFloat(i) * pw
            NSBezierPath(rect: NSRect(x: sx, y: sy - outerH, width: pw + 0.5, height: outerH * 2)).addClip()
            stripes[i % stripes.count].setFill()
            NSBezierPath(ovalIn: oval).fill()
            NSGraphicsContext.restoreGraphicsState()
        }
        NSColor(white: 0.0, alpha: 0.14).setStroke()
        let edge = NSBezierPath(ovalIn: oval)
        edge.lineWidth = 0.8
        edge.stroke()
    }

    /// 목도리 뒤쪽(위 절반) — 몸통 그리기 전에 호출
    private func drawScarfBack(centerX: CGFloat, bodyY: CGFloat, stripes: [NSColor]) {
        let sy = scarfY(bodyY: bodyY)
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: NSRect(x: 0, y: sy, width: bounds.width, height: bounds.height - sy)).addClip()
        drawScarfBand(centerX: centerX, bodyY: bodyY, stripes: stripes)
        NSGraphicsContext.restoreGraphicsState()
    }

    /// 목도리 앞쪽(아래 절반) + 늘어진 꼬리 — 머리 그린 뒤에 호출해야 '두른' 느낌. 술은 두 번째 색.
    private func drawScarfFront(centerX: CGFloat, bodyY: CGFloat, stripes: [NSColor]) {
        let sy = scarfY(bodyY: bodyY)
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: NSRect(x: 0, y: 0, width: bounds.width, height: sy)).addClip()
        drawScarfBand(centerX: centerX, bodyY: bodyY, stripes: stripes)
        NSGraphicsContext.restoreGraphicsState()

        // === 늘어진 꼬리 (걸음에 맞춰 흔들림) ===
        let sway = sin(CGFloat(animationFrame) * 0.16) * 1.6
        let tw: CGFloat = 6.5, tlen: CGFloat = 10
        NSGraphicsContext.saveGraphicsState()
        let tailXF = NSAffineTransform()
        tailXF.translateX(by: centerX + 10 + sway * 0.4, yBy: sy - 1)
        tailXF.rotate(byRadians: sway * 0.045)
        tailXF.concat()
        for i in 0..<4 {
            stripes[i % stripes.count].setFill()
            NSBezierPath(roundedRect: NSRect(x: -tw / 2, y: -CGFloat(i + 1) * (tlen / 4),
                                             width: tw, height: tlen / 4 + 0.4),
                         xRadius: 1.2, yRadius: 1.2).fill()
        }
        stripes[1].setStroke()
        for f in [CGFloat(-1), CGFloat(0), CGFloat(1)] {
            let fringe = NSBezierPath()
            fringe.move(to: NSPoint(x: f * 2.2, y: -tlen))
            fringe.line(to: NSPoint(x: f * 2.2 + sway * 0.25, y: -tlen - 3))
            fringe.lineWidth = 1
            fringe.lineCapStyle = .round
            fringe.stroke()
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    // MARK: - Winter Skin
    // 세션 펫은 세모 산타 모자와 귀도리를 번갈아 쓰고(winterHat) 레드·크림·그린 목도리를 두른다.
    // 데스크톱 펫은 루돌프 — 뿔·빛나는 빨간 코·방울 목걸이, 안경은 벗고 커피만 든다. 파티클은 눈.
    // 모양과 값은 겨울 에디션 최종 시안 보드에서 사용자가 고른 그대로다.

    // 레드·그린만 두르면 실제 크기에서 몸통색(주황·분홍·초록)에 묻혀 어두운 띠로 보여, 사이사이 크림을 넣는다
    private let winterScarfStripes: [NSColor] = [
        NSColor(red: 0.776, green: 0.204, blue: 0.188, alpha: 1),   // 레드
        NSColor(red: 0.941, green: 0.925, blue: 0.894, alpha: 1),   // 크림
        NSColor(red: 0.227, green: 0.510, blue: 0.322, alpha: 1),   // 그린
        NSColor(red: 0.941, green: 0.925, blue: 0.894, alpha: 1),   // 크림
    ]

    private func drawWinterAccessory(centerX: CGFloat, bodyY: CGFloat, headTopY: CGFloat) {
        let walking = state == .walkingLeft || state == .walkingRight
        let f = CGFloat(animationFrame)
        if petMode == .desktop {
            drawAntlers(centerX: centerX, headTopY: headTopY)
            drawRudolphCollar(centerX: centerX, bodyY: bodyY, back: false)
            drawBell(centerX: centerX, bodyY: bodyY, swing: walking ? sin(f * 0.6) * 0.32 : sin(f * 0.16) * 0.1)
        } else {
            switch winterHat {
            case .santa:
                drawSantaHat(centerX: centerX, headTopY: headTopY,
                             sway: walking ? sin(f * 0.6) * 1.4 : sin(f * 0.16) * 1.6 * 0.6)
            case .earmuffs:
                drawEarmuffs(centerX: centerX, headTopY: headTopY)
            }
            drawScarfFront(centerX: centerX, bodyY: bodyY, stripes: winterScarfStripes)
        }
    }

    private func fillDot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
        NSBezierPath(ovalIn: NSRect(x: x - r, y: y - r, width: r * 2, height: r * 2)).fill()
    }

    /// 세션 펫 볼터치 (눈 바깥 아래)
    private func drawWinterCheeks(centerX: CGFloat, bodyY: CGFloat) {
        NSColor(red: 1.0, green: 112 / 255, blue: 132 / 255, alpha: 0.42).setFill()
        for cx in [centerX - 10.4, centerX + 11.4] {
            NSBezierPath(ovalIn: NSRect(x: cx - 2.7, y: bodyY + 21.4 - 1.6, width: 5.4, height: 3.2)).fill()
        }
    }

    // --- 털 (산타 모자 챙·방울, 귀도리) ---
    private let furColor = NSColor(red: 251 / 255, green: 251 / 255, blue: 249 / 255, alpha: 1)
    // 흰 창 위에서도 털 뭉치 윤곽이 보이게, 한 겹 크게 깔아 테두리로 쓴다
    private let furEdgeColor = NSColor(red: 128 / 255, green: 142 / 255, blue: 168 / 255, alpha: 0.45)

    /// 털 띠: 둥근 띠 + 위아래로 살짝 엇갈린 털 뭉치 6개. grow 만큼 키워 그리면 테두리가 된다.
    private func furBandShape(x0: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, grow: CGFloat) {
        let n = 6
        let step = (w - h) / CGFloat(n - 1)
        NSBezierPath(roundedRect: NSRect(x: x0 - w / 2 - grow, y: y - h / 2 - grow, width: w + grow * 2, height: h + grow * 2),
                     xRadius: h / 2 + grow, yRadius: h / 2 + grow).fill()
        for i in 0..<n {
            fillDot(x0 - w / 2 + h / 2 + CGFloat(i) * step, y + (i % 2 == 1 ? 0.45 : -0.35), h * 0.56 + grow)
        }
    }

    private func drawFurBand(x0: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat) {
        furEdgeColor.setFill()
        furBandShape(x0: x0, y: y, w: w, h: h, grow: 0.6)
        furColor.setFill()
        furBandShape(x0: x0, y: y, w: w, h: h, grow: 0)
    }

    private func drawPompom(x: CGFloat, y: CGFloat, r: CGFloat) {
        furEdgeColor.setFill()
        fillDot(x, y, r + 0.6)
        furColor.setFill()
        fillDot(x, y, r)
        NSColor(red: 176 / 255, green: 192 / 255, blue: 216 / 255, alpha: 0.35).setFill()
        fillDot(x + r * 0.28, y - r * 0.3, r * 0.55)
        NSColor(red: 1, green: 1, blue: 1, alpha: 0.95).setFill()
        fillDot(x - r * 0.32, y + r * 0.34, r * 0.3)
    }

    /// 복슬복슬한 털 뭉치 (가운데 원 + 가장자리 작은 원 9개)
    private func drawFluffBall(x: CGFloat, y: CGFloat, r: CGFloat) {
        let n = 9
        func ring(_ grow: CGFloat) {
            for i in 0..<n {
                let a = CGFloat(i) / CGFloat(n) * 2 * .pi
                fillDot(x + cos(a) * r * 0.92, y + sin(a) * r * 0.92, r * 0.36 + grow)
            }
        }
        furEdgeColor.setFill()
        fillDot(x, y, r + 0.6)
        ring(0.6)
        furColor.setFill()
        fillDot(x, y, r)
        ring(0)
        NSColor(red: 176 / 255, green: 192 / 255, blue: 216 / 255, alpha: 0.30).setFill()
        fillDot(x + r * 0.22, y - r * 0.28, r * 0.62)
        NSColor(red: 1, green: 1, blue: 1, alpha: 0.95).setFill()
        fillDot(x - r * 0.3, y + r * 0.32, r * 0.26)
    }

    // --- 세션 펫: 산타 모자 ---
    private let santaHatColor     = NSColor(red: 208 / 255, green: 40 / 255, blue: 50 / 255, alpha: 1)
    private let santaHatDarkColor = NSColor(red: 146 / 255, green: 22 / 255, blue: 34 / 255, alpha: 1)

    /// 끝이 옆으로 접힌 세모 산타 모자. sway 는 걸음·숨쉬기 흔들림 — 끝의 털 방울이 달랑인다.
    private func drawSantaHat(centerX: CGFloat, headTopY ht: CGFloat, sway s: CGFloat) {
        let x0 = centerX + 0.5
        let tipX = x0 + 15.2 + s * 0.6, tipY = ht + 3.4 + s * 0.2

        // 원뿔: 왼쪽 옆선 → 접힌 꼭대기 → 오른쪽으로 접혀 내려온 끝 → 접힌 안쪽 → 오른쪽 옆선
        let hat = NSBezierPath()
        hat.move(to: NSPoint(x: x0 - 13.2, y: ht + 0.4))
        hat.quadCurve(to: NSPoint(x: x0 + 2.2, y: ht + 11.6), control: NSPoint(x: x0 - 9.6, y: ht + 9.4))
        hat.quadCurve(to: NSPoint(x: tipX + 0.6, y: tipY + 1.2), control: NSPoint(x: x0 + 11.4, y: ht + 13.1))
        hat.quadCurve(to: NSPoint(x: x0 + 7.2, y: ht + 7.2), control: NSPoint(x: x0 + 11.2, y: ht + 8.2))
        hat.quadCurve(to: NSPoint(x: x0 + 13, y: ht + 0.4), control: NSPoint(x: x0 + 10.2, y: ht + 4.4))
        hat.close()
        santaHatColor.setFill()
        hat.fill()

        // 접힌 자리 그늘 + 왼쪽 옆선 빛
        let fold = NSBezierPath()
        fold.move(to: NSPoint(x: tipX - 0.4, y: tipY + 0.6))
        fold.quadCurve(to: NSPoint(x: x0 + 7.2, y: ht + 7.2), control: NSPoint(x: x0 + 11.2, y: ht + 8.2))
        fold.lineWidth = 1
        fold.lineCapStyle = .round
        santaHatDarkColor.setStroke()
        fold.stroke()
        let shine = NSBezierPath()
        shine.move(to: NSPoint(x: x0 - 11, y: ht + 3.2))
        shine.quadCurve(to: NSPoint(x: x0 + 0.4, y: ht + 10.6), control: NSPoint(x: x0 - 8.2, y: ht + 8.6))
        shine.lineWidth = 0.9
        shine.lineCapStyle = .round
        NSColor(red: 1, green: 1, blue: 1, alpha: 0.22).setStroke()
        shine.stroke()

        drawFurBand(x0: x0, y: ht - 0.5, w: 30, h: 5)
        drawPompom(x: tipX, y: tipY, r: 3.3)
    }

    // --- 세션 펫: 귀도리 ---
    private let earmuffBandColor = NSColor(red: 204 / 255, green: 50 / 255, blue: 58 / 255, alpha: 1)

    /// 빨간 머리띠 + 양옆 하얀 털 귀마개
    private func drawEarmuffs(centerX: CGFloat, headTopY ht: CGFloat) {
        let x0 = centerX + 0.5
        let band = NSBezierPath()
        band.move(to: NSPoint(x: x0 - 15.6, y: ht - 4.5))
        band.quadCurve(to: NSPoint(x: x0 + 15.6, y: ht - 4.5), control: NSPoint(x: x0, y: ht + 10.2))
        band.lineCapStyle = .round
        NSColor(red: 96 / 255, green: 28 / 255, blue: 36 / 255, alpha: 0.35).setStroke()
        band.lineWidth = 3
        band.stroke()
        earmuffBandColor.setStroke()
        band.lineWidth = 2.2
        band.stroke()
        drawFluffBall(x: x0 - 17.2, y: ht - 5.6, r: 4.4)
        drawFluffBall(x: x0 + 17.2, y: ht - 5.6, r: 4.4)
    }

    // --- 데스크톱 펫: 루돌프 ---
    private let antlerColor     = NSColor(red: 190 / 255, green: 140 / 255, blue: 92 / 255, alpha: 1)
    private let antlerEdgeColor = NSColor(red: 98 / 255, green: 64 / 255, blue: 38 / 255, alpha: 1)
    /// 오른쪽 뿔 기준 (시작, 조절점, 끝) — x 는 얼굴 가운데(centerX+0.5), y 는 머리 꼭대기 기준. 왼쪽은 x 를 뒤집는다.
    /// - 데스크톱 펫은 작업시간 뱃지가 늘 떠 있어서, 왼쪽 뿔이 뱃지 숫자(오른쪽 끝 centerX-14)를 안 가리게 세워 폭을 줄였다(가장 바깥 centerX-12.8).
    /// - 뿌리(+0.5)는 눈(위 끝 -2.03)에 안 걸리는 높이다. 끝(11.0)은 걸을 때 창 위(64pt)에 안 닿는 높이다.
    private let antlerStrokes: [(start: NSPoint, control: NSPoint, end: NSPoint)] = [
        (NSPoint(x: 5.6, y: 0.5), NSPoint(x: 6.2, y: 6.7), NSPoint(x: 9.2, y: 11.0)),      // 줄기
        (NSPoint(x: 6.4, y: 4.29), NSPoint(x: 9.4, y: 4.63), NSPoint(x: 11.4, y: 7.56)),   // 바깥 가지
        (NSPoint(x: 8.0, y: 8.07), NSPoint(x: 7.2, y: 9.8), NSPoint(x: 5.6, y: 10.83)),    // 안쪽 가지
    ]

    private func drawAntlers(centerX: CGFloat, headTopY ht: CGFloat) {
        let x0 = centerX + 0.5
        for d in [CGFloat(-1), CGFloat(1)] {
            let path = NSBezierPath()
            for s in antlerStrokes {
                path.move(to: NSPoint(x: x0 + d * s.start.x, y: ht + s.start.y))
                path.quadCurve(to: NSPoint(x: x0 + d * s.end.x, y: ht + s.end.y),
                               control: NSPoint(x: x0 + d * s.control.x, y: ht + s.control.y))
            }
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            antlerEdgeColor.setStroke()
            path.lineWidth = 3.8
            path.stroke()
            antlerColor.setStroke()
            path.lineWidth = 2.3
            path.stroke()
        }
    }

    /// 빨간 코 둘레의 은은한 빛 (천천히 밝아졌다 어두워짐)
    private func drawRudolphNoseGlow(centerX: CGFloat, bodyY: CGFloat) {
        let c = NSPoint(x: centerX + 0.5, y: bodyY + 21.2)
        let k = 0.55 + 0.45 * sin(CGFloat(animationFrame) * 0.18)
        let glow = NSColor(red: 1.0, green: 92 / 255, blue: 80 / 255, alpha: 0.6 * k)
        guard let gradient = NSGradient(starting: glow, ending: glow.withAlphaComponent(0)) else { return }
        gradient.draw(fromCenter: c, radius: 1.4, toCenter: c, radius: 7.5, options: .drawsBeforeStartingLocation)
    }

    private func drawRudolphNose(centerX: CGFloat, bodyY: CGFloat) {
        let nx = centerX + 0.5, ny = bodyY + 21.2
        NSColor(red: 222 / 255, green: 42 / 255, blue: 44 / 255, alpha: 1).setFill()
        fillDot(nx, ny, 2.7)
        NSColor(red: 1, green: 1, blue: 1, alpha: 0.85).setFill()
        fillDot(nx - 0.9, ny + 0.9, 0.8)
    }

    /// 방울 목걸이 끈 — 뒤쪽(위 절반)은 몸통 전에, 앞쪽(아래 절반)은 머리 장식 뒤에 그린다 (목도리와 같은 방식)
    private func drawRudolphCollar(centerX: CGFloat, bodyY: CGFloat, back: Bool) {
        let sy = scarfY(bodyY: bodyY)
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: back ? NSRect(x: 0, y: sy, width: bounds.width, height: bounds.height - sy)
                                : NSRect(x: 0, y: 0, width: bounds.width, height: sy)).addClip()
        let ribbon = NSBezierPath(ovalIn: NSRect(x: centerX - 20.3, y: sy - 2.7, width: 40.6, height: 5.4))
        NSColor(red: 198 / 255, green: 40 / 255, blue: 52 / 255, alpha: 1).setFill()
        ribbon.fill()
        NSColor(white: 0, alpha: 0.18).setStroke()
        ribbon.lineWidth = 0.7
        ribbon.stroke()
        NSGraphicsContext.restoreGraphicsState()
    }

    /// 목걸이에 매달린 금색 방울 — 걸으면 크게, 서 있으면 살짝 흔들린다
    private func drawBell(centerX: CGFloat, bodyY: CGFloat, swing: CGFloat) {
        let bellColor = NSColor(red: 238 / 255, green: 188 / 255, blue: 66 / 255, alpha: 1)
        let bellDark = NSColor(red: 172 / 255, green: 120 / 255, blue: 30 / 255, alpha: 1)
        let brown = NSColor(red: 96 / 255, green: 62 / 255, blue: 18 / 255, alpha: 0.9)
        NSGraphicsContext.saveGraphicsState()
        let xf = NSAffineTransform()
        xf.translateX(by: centerX + 0.5, yBy: bodyY + 10.6)
        xf.rotate(byRadians: swing)
        xf.concat()
        bellDark.setFill()
        fillDot(0, -0.5, 1.1)
        let body = NSBezierPath(ovalIn: NSRect(x: -3.6, y: -4.3 - 3.6, width: 7.2, height: 7.2))
        bellColor.setFill()
        body.fill()
        bellDark.setStroke()
        body.lineWidth = 0.7
        body.stroke()
        let slot = NSBezierPath()
        slot.move(to: NSPoint(x: -2, y: -5.5))
        slot.line(to: NSPoint(x: 2, y: -5.5))
        slot.lineWidth = 0.8
        slot.lineCapStyle = .round
        brown.setStroke()
        slot.stroke()
        brown.setFill()
        fillDot(0, -6.6, 0.8)
        // 반짝임 (기울인 작은 타원)
        let shineXF = NSAffineTransform()
        shineXF.translateX(by: -1.3, yBy: -3)
        shineXF.rotate(byRadians: -0.6)
        shineXF.concat()
        NSColor(red: 1, green: 1, blue: 1, alpha: 0.8).setFill()
        NSBezierPath(ovalIn: NSRect(x: -1, y: -0.65, width: 2, height: 1.3)).fill()
        NSGraphicsContext.restoreGraphicsState()
    }

    /// 결정 모양 눈송이 (루돌프용) — 가지 6개에 잔가지 2개씩
    private func drawSnowCrystal(x: CGFloat, y: CGFloat, size: CGFloat, rotation: CGFloat, alpha: CGFloat) {
        NSGraphicsContext.saveGraphicsState()
        let xf = NSAffineTransform()
        xf.translateX(by: x, yBy: y)
        xf.rotate(byRadians: rotation)
        xf.concat()
        let arm = size / 2
        let path = NSBezierPath()
        for i in 0..<6 {
            let a = CGFloat(i) * .pi / 3
            let mid = NSPoint(x: cos(a) * arm * 0.55, y: sin(a) * arm * 0.55)
            let twig = arm * 0.38
            path.move(to: .zero)
            path.line(to: NSPoint(x: cos(a) * arm, y: sin(a) * arm))
            path.move(to: mid)
            path.line(to: NSPoint(x: mid.x + cos(a + 0.8) * twig, y: mid.y + sin(a + 0.8) * twig))
            path.move(to: mid)
            path.line(to: NSPoint(x: mid.x + cos(a - 0.8) * twig, y: mid.y + sin(a - 0.8) * twig))
        }
        path.lineWidth = 0.75
        path.lineCapStyle = .round
        NSColor(red: 178 / 255, green: 202 / 255, blue: 238 / 255, alpha: alpha).setStroke()
        path.stroke()
        NSGraphicsContext.restoreGraphicsState()
    }

    private func updateAndDrawSnow() {
        let crystal = petMode == .desktop   // 루돌프에게는 결정 모양 눈이 내린다

        // 새 눈송이 추가
        if snowflakes.count < maxSnowflakes && Int(animationFrame) % 9 == 0 {
            snowflakes.append(Petal(
                x: CGFloat.random(in: -6...bounds.width + 6),
                y: bounds.height + (crystal ? 6 : 5),
                size: crystal ? CGFloat.random(in: 3.4...5.2) : CGFloat.random(in: 1.8...3.6),
                speed: crystal ? CGFloat.random(in: 0.18...0.40) : CGFloat.random(in: 0.22...0.54),
                swayPhase: CGFloat.random(in: 0...(2 * .pi)),
                rotation: crystal ? CGFloat.random(in: 0...(2 * .pi)) : 0,
                alpha: CGFloat.random(in: 0.6...1.0)
            ))
        }

        var active: [Petal] = []
        for var flake in snowflakes {
            flake.y -= flake.speed
            flake.x += sin(flake.swayPhase + flake.y * 0.05) * 0.45
            if flake.y > -6 {
                if crystal {
                    flake.rotation += 0.02
                    drawSnowCrystal(x: flake.x, y: flake.y, size: flake.size, rotation: flake.rotation, alpha: flake.alpha)
                } else {
                    // 순백이면 흰 창 위에서 안 보이고, 테두리를 두르면 비눗방울처럼 보여서 옅은 하늘색으로 칠한다
                    NSColor(red: 0.84, green: 0.90, blue: 0.98, alpha: flake.alpha).setFill()
                    NSBezierPath(ovalIn: NSRect(x: flake.x, y: flake.y, width: flake.size, height: flake.size)).fill()
                }
                active.append(flake)
            }
        }
        snowflakes = active
    }

    // MARK: - Time Badge

    /// 시간 뱃지 문자열 — 메인 펫(Desktop)은 오늘 총 작업을 "1h 15m", 세션 펫은 작업 시간을 "MM:SS"
    /// 세션 펫의 "01:15"(1분 15초)와 헷갈리지 않게 단위를 붙인다. 10시간부터는 칸이 좁아 띄어쓰기를 뺀다
    static func timeBadgeText(workingSeconds: Int, isDesktop: Bool) -> String {
        let totalMins = workingSeconds / 60
        if isDesktop {
            let hours = totalMins / 60, mins = totalMins % 60
            if hours == 0 { return "\(mins)m" }
            if mins == 0 { return "\(hours)h" }
            return hours < 10 ? "\(hours)h \(mins)m" : "\(hours)h\(mins)m"
        }
        return String(format: "%02d:%02d", totalMins, workingSeconds % 60)
    }

    func drawTimeBadge(bodyX: CGFloat, headTopY: CGFloat, bounceY: CGFloat) {
        let timeText = PetView.timeBadgeText(workingSeconds: workingSeconds, isDesktop: petMode == .desktop)

        let font = NSFont.systemFont(ofSize: 8, weight: .semibold)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor(white: 0.35, alpha: 1.0),
        ]
        let textSize = (timeText as NSString).size(withAttributes: attrs)

        // 뱃지는 왼쪽으로 늘어난다 — 글자가 길면 좌우 여백을 줄여 펫 창 왼쪽에서 잘리지 않게 한다
        let badgeWidth = min(textSize.width + 8, bodyX + 9.5)
        let badgeHeight = textSize.height + 4
        let badgeX = bodyX - badgeWidth + 10
        let badgeY = headTopY + bounceY - 2

        // 뱃지 배경
        let bgColor = skin == .spring
            ? NSColor(red: 1.0, green: 0.93, blue: 0.95, alpha: 0.9)
            : NSColor(white: 0.95, alpha: 0.9)
        bgColor.setFill()
        let badge = NSBezierPath(roundedRect: NSRect(x: badgeX, y: badgeY, width: badgeWidth, height: badgeHeight), xRadius: 5, yRadius: 5)
        badge.fill()

        // 뱃지 테두리
        let borderColor = skin == .spring
            ? NSColor(red: 0.9, green: 0.75, blue: 0.8, alpha: 0.7)
            : NSColor(white: 0.8, alpha: 0.7)
        borderColor.setStroke()
        badge.lineWidth = 0.5
        badge.stroke()

        // 텍스트
        (timeText as NSString).draw(at: NSPoint(x: badgeX + (badgeWidth - textSize.width) / 2, y: badgeY + 2), withAttributes: attrs)
    }

    // MARK: - Glasses (Desktop Mode)

    /// 동그란 검정 뿔테 — 렌즈가 눈 흰자(7×8)를 1.9pt 여유로 감싼다 (지름 약 11.8pt, 가운데서 두 테가 살짝 맞닿음)
    /// goguma: 고구마는 몸이 좁아 다리를 렌즈 바깥으로 짧게 두고, 브릿지를 두 눈 사이에 맞춘다.
    func drawGlasses(centerX: CGFloat, leftEyeX: CGFloat, rightEyeX: CGFloat, eyeY: CGFloat, goguma: Bool = false) {
        let pad: CGFloat = 1.9
        let lensW = 7 + pad * 2
        let lensH = 8 + pad * 2
        let lensY = eyeY - pad
        let lensXs = [leftEyeX - pad, rightEyeX - pad]
        func lensRect(_ x: CGFloat) -> NSRect { NSRect(x: x - 0.4, y: lensY, width: lensW + 0.8, height: lensH) }

        // 렌즈: 아주 옅은 유리색
        NSColor(red: 0.80, green: 0.90, blue: 1.0, alpha: 0.25).setFill()
        for x in lensXs { NSBezierPath(ovalIn: lensRect(x)).fill() }

        glassesFrameColor.setStroke()

        // 다리: 머리 양옆까지
        let temples = NSBezierPath()
        temples.lineWidth = 1.3
        temples.lineCapStyle = .round
        temples.move(to: NSPoint(x: lensXs[0] - 0.4, y: eyeY + 6.2))
        temples.line(to: NSPoint(x: goguma ? lensXs[0] - 0.4 - 3.1 : centerX - 15.5, y: eyeY + 7))
        temples.move(to: NSPoint(x: lensXs[1] + lensW + 0.4, y: eyeY + 6.2))
        temples.line(to: NSPoint(x: goguma ? lensXs[1] + lensW + 0.4 + 3.1 : centerX + 15.5, y: eyeY + 7))
        temples.stroke()

        // 브릿지 (위로 살짝 휜 곡선)
        let start = NSPoint(x: lensXs[0] + lensW, y: eyeY + 5.6)
        let end = NSPoint(x: lensXs[1], y: eyeY + 5.6)
        let peak = NSPoint(x: goguma ? (leftEyeX + rightEyeX) / 2 + 3.5 : centerX + 0.5, y: eyeY + 7)
        let bridge = NSBezierPath()
        bridge.lineWidth = 1.5
        bridge.lineCapStyle = .round
        bridge.move(to: start)
        bridge.curve(to: end,
                     controlPoint1: NSPoint(x: start.x + (peak.x - start.x) * 2 / 3, y: start.y + (peak.y - start.y) * 2 / 3),
                     controlPoint2: NSPoint(x: end.x + (peak.x - end.x) * 2 / 3, y: end.y + (peak.y - end.y) * 2 / 3))
        bridge.stroke()

        // 테: 뿔테라 두껍게
        for x in lensXs {
            let rim = NSBezierPath(ovalIn: lensRect(x))
            rim.lineWidth = 1.9
            rim.stroke()
        }

        // 반짝임
        NSColor(white: 1, alpha: 0.85).setFill()
        for x in lensXs {
            let glint = NSBezierPath(ovalIn: NSRect(x: -0.8, y: -1.2, width: 1.6, height: 2.4))
            var transform = AffineTransform(translationByX: x + lensW - 2.6, byY: lensY + lensH - 2.8)
            transform.rotate(byRadians: -0.5)
            glint.transform(using: transform)
            glint.fill()
        }
    }

    private let glassesFrameColor = NSColor(red: 0.165, green: 0.141, blue: 0.125, alpha: 1)   // #2a2420

    // MARK: - Coffee (Desktop Mode)

    private func drawCoffee(centerX: CGFloat, bodyY: CGFloat, bounceY: CGFloat) {
        let cupX = centerX + 16
        let cupY = bodyY + 6

        // 컵 몸통 (갈색)
        NSColor(red: 0.55, green: 0.35, blue: 0.20, alpha: 1.0).setFill()
        let cup = NSBezierPath(roundedRect: NSRect(x: cupX, y: cupY, width: 9, height: 10), xRadius: 2, yRadius: 2)
        cup.fill()

        // 컵 안쪽 커피 (진한 갈색)
        NSColor(red: 0.35, green: 0.20, blue: 0.10, alpha: 1.0).setFill()
        NSBezierPath(roundedRect: NSRect(x: cupX + 1.5, y: cupY + 6, width: 6, height: 3), xRadius: 1, yRadius: 1).fill()

        // 컵 손잡이
        NSColor(red: 0.55, green: 0.35, blue: 0.20, alpha: 1.0).setStroke()
        let handle = NSBezierPath()
        handle.move(to: NSPoint(x: cupX + 9, y: cupY + 7))
        handle.curve(to: NSPoint(x: cupX + 9, y: cupY + 3),
                     controlPoint1: NSPoint(x: cupX + 13, y: cupY + 7),
                     controlPoint2: NSPoint(x: cupX + 13, y: cupY + 3))
        handle.lineWidth = 1.5
        handle.stroke()

        // 김 (흰색 웨이브, 애니메이션)
        let steamAlpha: CGFloat = 0.6
        NSColor(white: 1.0, alpha: steamAlpha).setStroke()
        for i in 0..<2 {
            let steam = NSBezierPath()
            let sx = cupX + 3 + CGFloat(i) * 4
            let sy = cupY + 11
            let phase = animationFrame * 0.12 + Double(i) * 1.5
            steam.move(to: NSPoint(x: sx, y: sy))
            steam.curve(to: NSPoint(x: sx + sin(phase) * 2, y: sy + 7),
                       controlPoint1: NSPoint(x: sx + sin(phase) * 3, y: sy + 2),
                       controlPoint2: NSPoint(x: sx - sin(phase) * 3, y: sy + 5))
            steam.lineWidth = 1.0
            steam.stroke()
        }
    }

    // MARK: - Spring Skin

    private func drawSpringAccessory(centerX: CGFloat, headTopY: CGFloat, bounceY: CGFloat) {
        let flowerX = centerX + 8
        let flowerY = headTopY + 6

        // 꽃잎 5장 (분홍)
        let petalColor = NSColor(red: 1.0, green: 0.7, blue: 0.78, alpha: 0.95)
        petalColor.setFill()
        let petalSize: CGFloat = 4.5
        for i in 0..<5 {
            let angle = (Double(i) * 72.0 + animationFrame * 0.5) * .pi / 180.0
            let px = flowerX + cos(angle) * 3.5 - petalSize / 2
            let py = flowerY + sin(angle) * 3.5 - petalSize / 2
            NSBezierPath(ovalIn: NSRect(x: px, y: py, width: petalSize, height: petalSize)).fill()
        }

        // 꽃 중심 (노랑)
        NSColor(red: 1.0, green: 0.9, blue: 0.4, alpha: 1.0).setFill()
        NSBezierPath(ovalIn: NSRect(x: flowerX - 2.5, y: flowerY - 2.5, width: 5, height: 5)).fill()

        // 줄기 (초록)
        NSColor(red: 0.4, green: 0.7, blue: 0.35, alpha: 1.0).setStroke()
        let stem = NSBezierPath()
        stem.move(to: NSPoint(x: flowerX, y: flowerY - 3))
        stem.line(to: NSPoint(x: flowerX + 1, y: flowerY - 8))
        stem.lineWidth = 1.5
        stem.stroke()
    }

    private func updateAndDrawPetals() {
        // 새 꽃잎 추가
        if petals.count < maxPetals && Int(animationFrame) % 12 == 0 {
            petals.append(Petal(
                x: CGFloat.random(in: -10...bounds.width + 10),
                y: bounds.height + 5,
                size: CGFloat.random(in: 2.5...4.5),
                speed: CGFloat.random(in: 0.3...0.8),
                swayPhase: CGFloat.random(in: 0...(2 * .pi)),
                rotation: CGFloat.random(in: 0...(2 * .pi)),
                alpha: CGFloat.random(in: 0.5...0.9)
            ))
        }

        // 꽃잎 업데이트 및 그리기
        var activePetals: [Petal] = []
        for var petal in petals {
            petal.y -= petal.speed
            petal.x += sin(petal.swayPhase + petal.y * 0.05) * 0.5
            petal.rotation += 0.03

            if petal.y > -10 {
                // 그리기
                let pink = NSColor(red: 1.0, green: 0.75, blue: 0.82, alpha: petal.alpha)
                pink.setFill()
                let px = petal.x + sin(Double(petal.rotation)) * 1.5
                NSBezierPath(ovalIn: NSRect(x: px, y: petal.y, width: petal.size, height: petal.size * 0.7)).fill()
                activePetals.append(petal)
            }
        }
        petals = activePetals
    }

    // MARK: - Summer Skin

    // 튜브 중심 y (배 위치)
    private func summerRingY(bodyY: CGFloat) -> CGFloat { bodyY + 8 }

    /// 알록달록 도넛 튜브 한 장 (호출 측 클립으로 앞/뒤 절반만 보이게)
    private func drawSummerTube(centerX: CGFloat, bodyY: CGFloat) {
        let ringY = summerRingY(bodyY: bodyY)
        let outerW: CGFloat = 56, outerH: CGFloat = 26
        let innerW: CGFloat = 30, innerH: CGFloat = 12
        let donut = NSBezierPath()
        donut.appendOval(in: NSRect(x: centerX - outerW / 2, y: ringY - outerH / 2, width: outerW, height: outerH))
        donut.appendOval(in: NSRect(x: centerX - innerW / 2, y: ringY - innerH / 2, width: innerW, height: innerH))
        donut.windingRule = .evenOdd

        // 알록달록 8조각 — radial 웨지로 클립해 도넛을 색칠
        let colors: [NSColor] = [
            NSColor(red: 0.96, green: 0.30, blue: 0.33, alpha: 1),   // 빨강
            NSColor(red: 1.00, green: 0.82, blue: 0.25, alpha: 1),   // 노랑
            NSColor(red: 0.30, green: 0.72, blue: 0.95, alpha: 1),   // 파랑
            NSColor(white: 1.0, alpha: 1),                           // 흰
        ]
        for i in 0..<8 {
            NSGraphicsContext.saveGraphicsState()
            let wedge = NSBezierPath()
            wedge.move(to: NSPoint(x: centerX, y: ringY))
            wedge.appendArc(withCenter: NSPoint(x: centerX, y: ringY), radius: outerW,
                            startAngle: CGFloat(i) * 45, endAngle: CGFloat(i + 1) * 45)
            wedge.close()
            wedge.addClip()
            colors[i % colors.count].setFill()
            donut.fill()
            NSGraphicsContext.restoreGraphicsState()
        }
        // 안쪽 구멍 음영(입체감)
        NSColor(white: 0.0, alpha: 0.12).setStroke()
        let hole = NSBezierPath(ovalIn: NSRect(x: centerX - innerW / 2, y: ringY - innerH / 2, width: innerW, height: innerH))
        hole.lineWidth = 1
        hole.stroke()
    }

    /// 튜브 뒤쪽(위 절반) — 몸통 그리기 전에 호출해 몸 뒤로 감기게 함
    private func drawSummerTubeBack(centerX: CGFloat, bodyY: CGFloat) {
        let ringY = summerRingY(bodyY: bodyY)
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: NSRect(x: 0, y: ringY, width: bounds.width, height: bounds.height - ringY)).addClip()
        drawSummerTube(centerX: centerX, bodyY: bodyY)
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawSummerAccessory(centerX: CGFloat, bodyY: CGFloat, headTopY: CGFloat) {
        // === 튜브 앞쪽(아래 절반) — 몸통 앞으로 (배에 두른 느낌) ===
        let ringY = summerRingY(bodyY: bodyY)
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: NSRect(x: 0, y: 0, width: bounds.width, height: ringY)).addClip()
        drawSummerTube(centerX: centerX, bodyY: bodyY)
        NSGraphicsContext.restoreGraphicsState()

        // === 비치 파라솔 (머리 위 — 알록달록 캐노피 + 막대) ===
        let pX = centerX + 5
        let rimY = headTopY + 6          // 캐노피 밑단
        let domeH: CGFloat = 6           // 캐노피 높이
        let halfW: CGFloat = 10          // 캐노피 반폭

        // 막대 (머리 → 캐노피)
        NSColor(red: 0.50, green: 0.40, blue: 0.36, alpha: 1.0).setStroke()
        let pole = NSBezierPath()
        pole.move(to: NSPoint(x: pX, y: headTopY))
        pole.line(to: NSPoint(x: pX, y: rimY))
        pole.lineWidth = 1.5
        pole.stroke()

        // 캐노피 = 위 절반 타원을 세로 패널로 색칠 (튜브와 같은 알록달록)
        let dome = NSRect(x: pX - halfW, y: rimY - domeH, width: halfW * 2, height: domeH * 2)
        let canopyColors: [NSColor] = [
            NSColor(red: 0.96, green: 0.30, blue: 0.33, alpha: 1),
            NSColor(red: 1.00, green: 0.82, blue: 0.25, alpha: 1),
            NSColor(red: 0.30, green: 0.72, blue: 0.95, alpha: 1),
            NSColor(white: 1.0, alpha: 1),
        ]
        let panels = 4
        let panelW = halfW * 2 / CGFloat(panels)
        for i in 0..<panels {
            NSGraphicsContext.saveGraphicsState()
            let sx = pX - halfW + CGFloat(i) * panelW
            NSBezierPath(rect: NSRect(x: sx, y: rimY, width: panelW + 0.5, height: domeH + 1)).addClip()
            canopyColors[i % canopyColors.count].setFill()
            NSBezierPath(ovalIn: dome).fill()
            NSGraphicsContext.restoreGraphicsState()
        }
        // 밑단 라인 + 꼭지
        NSColor(white: 0.0, alpha: 0.15).setStroke()
        let rimLine = NSBezierPath()
        rimLine.move(to: NSPoint(x: pX - halfW, y: rimY))
        rimLine.line(to: NSPoint(x: pX + halfW, y: rimY))
        rimLine.lineWidth = 0.8
        rimLine.stroke()
        NSColor(red: 0.96, green: 0.30, blue: 0.33, alpha: 1).setFill()
        NSBezierPath(ovalIn: NSRect(x: pX - 1.3, y: rimY + domeH - 1, width: 2.6, height: 2.6)).fill()
    }

    private func updateAndDrawBubbles() {
        // 아래에서 위로 떠오르는 비눗방울
        if bubbles.count < maxBubbles && Int(animationFrame) % 14 == 0 {
            bubbles.append(Petal(
                x: CGFloat.random(in: 8...max(9, bounds.width - 8)),
                y: -4,
                size: CGFloat.random(in: 2.5...5.0),
                speed: CGFloat.random(in: 0.4...0.9),
                swayPhase: CGFloat.random(in: 0...(2 * .pi)),
                rotation: 0,
                alpha: CGFloat.random(in: 0.35...0.7)
            ))
        }

        var active: [Petal] = []
        for var b in bubbles {
            b.y += b.speed
            b.x += sin(b.swayPhase + b.y * 0.05) * 0.4
            if b.y < bounds.height + 6 {
                let s = b.size
                NSColor(red: 0.60, green: 0.85, blue: 1.0, alpha: b.alpha * 0.35).setFill()   // 속(연한 물색)
                NSBezierPath(ovalIn: NSRect(x: b.x, y: b.y, width: s, height: s)).fill()
                NSColor(red: 0.72, green: 0.90, blue: 1.0, alpha: b.alpha).setStroke()         // 테두리
                let ring = NSBezierPath(ovalIn: NSRect(x: b.x, y: b.y, width: s, height: s))
                ring.lineWidth = 0.8
                ring.stroke()
                NSColor(white: 1.0, alpha: b.alpha).setFill()                                  // 반짝
                NSBezierPath(ovalIn: NSRect(x: b.x + s * 0.2, y: b.y + s * 0.55, width: s * 0.25, height: s * 0.25)).fill()
                active.append(b)
            }
        }
        bubbles = active
    }

    // MARK: - Effects

    private func drawWorkingEffect(centerX: CGFloat, topY: CGFloat) {
        let sparkleColor = NSColor(red: 1.0, green: 0.85, blue: 0.3, alpha: 0.8)
        sparkleColor.setFill()

        let phase = animationFrame * 0.15
        for i in 0..<3 {
            let angle = phase + Double(i) * (2.0 * .pi / 3.0)
            let radius: CGFloat = 6
            let x = centerX + cos(angle) * radius - 1.5
            let y = topY + 8 + sin(angle) * radius - 1.5
            NSBezierPath(ovalIn: NSRect(x: x, y: y, width: 3, height: 3)).fill()
        }
    }
}

// MARK: - NSBezierPath 2차 곡선

private extension NSBezierPath {
    /// 2차 베지어 곡선 — macOS 13 에는 NSBezierPath 2차 곡선이 없어서 같은 모양의 3차 곡선으로 바꿔 그린다
    func quadCurve(to end: NSPoint, control c: NSPoint) {
        let p0 = currentPoint
        curve(to: end,
              controlPoint1: NSPoint(x: p0.x + (c.x - p0.x) * 2 / 3, y: p0.y + (c.y - p0.y) * 2 / 3),
              controlPoint2: NSPoint(x: end.x + (c.x - end.x) * 2 / 3, y: end.y + (c.y - end.y) * 2 / 3))
    }
}
