import Cocoa
import SpriteKit

// 새해 첫 해돋이 (2027)
//
// 복주머니에서 나온 빛이 바다 밑으로 들어갔다가 해가 되어 떠오른다.
// 졸던 펫들이 햇빛에 번쩍 깨어나 꾸벅 인사하고, 하늘에서 복이 쏟아진다.
// 언제 띄울지는 NewYear.swift 가 정한다. Windows 의 renderer/sunrise.ts 가 같은 식·같은 숫자로 같은 장면을 그린다.

private let sinkAt: CGFloat = 1.15   // 복주머니에서 나온 빛이 수평선에 닿는다
private let riseAt: CGFloat = 1.5    // 해가 떠오르기 시작한다
private let wakeAt: CGFloat = 2.95   // 햇빛에 눈을 번쩍 뜬다
private let greetAt: CGFloat = 3.4   // 새해 인사와 함께 복이 쏟아진다
private let bowAt = landing(9)       // 발이 땅에 닿는 순간 꾸벅
private let bowFor: CGFloat = 1.05
private let leaveAt: CGFloat = 7.55

/// 0 → 1 로 부드럽게
private func ease(_ k: CGFloat) -> CGFloat { k * k * (3 - 2 * k) }

// MARK: - 시각에 따라 바뀌는 빛깔

private struct Hues {
    let at: CGFloat
    let sky, sea, hill: [Int]   // 위에서 아래로
    let cloud: Int

    static let skyStops: [CGFloat] = [0, 0.45, 0.8, 1]
    private static let day = [
        Hues(at: 0, sky: [0x0B1030, 0x1A1D4D, 0x2C2963, 0x46356F], sea: [0x2B2A5C, 0x0B0F2C], hill: [0x171A3C, 0x0B0D24], cloud: 0x2B2B60),
        Hues(at: 1.7, sky: [0x1B2158, 0x4B3B82, 0xA4527F, 0xF08A6B], sea: [0x9A5A80, 0x1A2150], hill: [0x23234A, 0x101230], cloud: 0x74498A),
        Hues(at: 2.8, sky: [0x3F56A8, 0xA86FA6, 0xFF9A72, 0xFFD08A], sea: [0xF7A97C, 0x2C4F93], hill: [0x4A5A56, 0x233043], cloud: 0xFFB59A),
        Hues(at: 4.2, sky: [0x5AA2E4, 0xA6CDEE, 0xFFDCAE, 0xFFF0C4], sea: [0xBFE2E8, 0x3A86BD], hill: [0x86C068, 0x4F9150], cloud: 0xFFF5E6),
    ]

    /// 날이 다 밝는 때
    static let settled = day[day.count - 1].at

    static func now(_ t: CGFloat) -> Hues {
        guard let next = day.firstIndex(where: { $0.at > t }), next > 0 else { return day[day.count - 1] }
        let a = day[next - 1], b = day[next], k = ease(clamp((t - a.at) / (b.at - a.at)))
        func mix(_ x: Int, _ y: Int) -> Int {
            [16, 8, 0].reduce(0) { $0 | Int(lerp(CGFloat(x >> $1 & 255), CGFloat(y >> $1 & 255), k).rounded()) << $1 }
        }
        return Hues(at: t, sky: zip(a.sky, b.sky).map(mix), sea: zip(a.sea, b.sea).map(mix), hill: zip(a.hill, b.hill).map(mix), cloud: mix(a.cloud, b.cloud))
    }
}

// MARK: - 장면에 놓을 것들 (sunrise.ts 의 plan 과 같은 순서로 뽑아야 같은 자리에 놓인다)

/// 좌표는 모두 왼쪽 위가 (0, 0), 아래로 갈수록 + (Windows 와 같은 식을 쓰려고). 화면에 놓을 때만 뒤집는다.
private struct SunrisePlan {
    static let paper = [0xFF5D6C, 0xFFCE4F, 0xFFFFFF, 0x5B9DF5, 0x59C98A, 0xFF9EC0].map(GiftArt.color)
    static let paperBack = [0xD3414F, 0xDBA932, 0xD9DBE6, 0x4279C9, 0x41A16B, 0xDB7B9E].map(GiftArt.color)
    /// 구름: 가로, 세로(하늘 높이의 몇 배), 크기, 흐르는 빠르기
    static let clouds: [(x: CGFloat, y: CGFloat, size: CGFloat, drift: CGFloat)] = [(0.1, 0.62, 1.15, 9), (0.27, 0.8, 0.7, 6), (0.76, 0.77, 0.8, -6), (0.92, 0.56, 1.25, -9)]

    struct Star { let x, y, size, phase: CGFloat }
    struct Glint { let x, y, wide, phase: CGFloat }
    enum LuckKind { case paper, potato, coin, pouch, clover }
    struct Luck {
        let thrown: Bool
        let x, y, vx, vy, at, fall, sway, swaySpeed, phase, flip, spin: CGFloat
        let kind: LuckKind
        let color: Int
        let size: CGFloat
        let front: Bool
    }

    /// 1440×900 화면을 1로 본 크기
    let unit: CGFloat
    let horizon: CGFloat
    let sun: (x: CGFloat, y: CGFloat, r: CGFloat)
    var stars: [Star] = []
    var lucks: [Luck] = []
    var glints: [Glint] = []

    init(width w: CGFloat, height h: CGFloat) {
        var dice = Dice(seed: 20270101)
        unit = max(0.7, min(w / 1440, h / 900))
        horizon = h * 0.72
        sun = (x: w / 2, y: h * 0.5, r: min(h * 0.2, w * 0.24))

        for _ in 0..<70 {
            let x = dice.roll() * w, y = pow(dice.roll(), 1.4) * horizon * 0.8
            stars.append(Star(x: x, y: y, size: dice.roll(0.8, 2.1) * unit, phase: dice.roll() * turn))
        }

        // 해에서 터져 나오는 복 130개 + 하늘에서 내리는 복 150개
        for i in 0..<280 {
            let thrown = i < 130
            let angle = dice.roll(0.03, 0.97) * .pi, speed = dice.roll(0.5, 1.5)
            let x = thrown ? sun.x : dice.roll() * w, y = thrown ? sun.y : -30
            let at = thrown ? greetAt + dice.roll() * 0.18 : greetAt + 0.35 + dice.roll() * 3.9
            let fall = dice.roll(105, 200) * h / 900, sway = dice.roll(8, 30) * unit, swaySpeed = dice.roll(1.6, 3.4)
            let phase = dice.roll() * turn, flip = dice.roll(3.5, 8), spin = dice.roll(-2.2, 2.2)
            let pick = dice.roll()
            let kind: LuckKind = pick < 0.13 ? .potato : pick < 0.3 ? .coin : pick < 0.44 ? .pouch : pick < 0.56 ? .clover : .paper
            let size = dice.roll(0.85, 1.3) * unit * (kind == .paper ? 1.25 : 1.75)
            let vx = cos(angle) * speed * w * 1.05
            let aside = abs(thrown ? vx / 2.1 : x - w / 2) > min(w * 0.17, h * 0.26)   // 주인공 얼굴 앞으로는 안 지나간다
            lucks.append(Luck(thrown: thrown, x: x, y: y, vx: vx, vy: sin(angle) * speed * h * 1.3, at: at, fall: fall, sway: sway, swaySpeed: swaySpeed,
                              phase: phase, flip: flip, spin: spin, kind: kind, color: i % 6, size: size, front: dice.roll() < 0.35 && aside))
        }

        // 물결에 반짝이는 빛
        for _ in 0..<46 {
            let down = dice.roll(), x = dice.roll() * w
            glints.append(Glint(x: x, y: horizon + h * (0.012 + 0.15 * down), wide: (7 + down * 20) * dice.roll(0.7, 1.3) * unit, phase: dice.roll() * turn))
        }
    }
}

// MARK: - 장면

final class SunriseScene: ShowScene {
    /// 펫이 설 자리. late 는 옆 친구보다 늦는 만큼, beat 는 발걸음이 어긋난 만큼
    private struct Spot {
        let pet: PetSprite, shadow: SKSpriteNode, snores: [SKSpriteNode]
        let start, late, beat, hop, x, floor: CGFloat
    }

    private let plan: SunrisePlan
    private let gift: CGPoint
    private let heaven = SKNode()   // 하늘·해·바다·언덕. 처음에 한꺼번에 스며든다
    private var sky: SKSpriteNode!
    private var sea: SKSpriteNode!
    private var painted: CGFloat = -1        // 하늘과 바다를 칠한 시각
    private var hill: [SKSpriteNode] = []    // 위 빛깔 언덕과, 그 위에 덮는 아래로 갈수록 진해지는 아래 빛깔
    private var ridge: SKSpriteNode!
    private var stars: [SKSpriteNode] = []
    private var rays: SKSpriteNode!
    private var glow: SKSpriteNode!
    private var suns: [SKSpriteNode] = []
    private var year: SKSpriteNode!
    private var clouds: [SKSpriteNode] = []
    private var flash: SKSpriteNode!
    private var path: [SKSpriteNode] = []      // 해 아래로 난 빛길
    private var glints: [SKSpriteNode] = []
    private var lucks: [SKSpriteNode] = []
    private var sparks: [SKSpriteNode] = []    // 복주머니에서 나온 빛과 꼬리
    private var core: SKSpriteNode!
    private var spots: [Spot] = []
    private let pouch: SKSpriteNode
    private let greeting: Line
    private let wish: Line

    init(size: CGSize, pixels: CGFloat, cast: [NewYearGuest], giftAt gift: CGPoint, still: Bool) {
        let w = size.width, h = size.height
        self.gift = CGPoint(x: gift.x, y: h - gift.y)
        plan = SunrisePlan(width: w, height: h)
        pouch = Self.sprite(CGSize(width: 32, height: 30), anchorY: 1 / 30, scale: GiftWindow.boxScale, pixels: pixels) { GiftArt.drawPouch(NSGraphicsContext.current!.cgContext) }
        let edge = NSColor(srgbRed: 122 / 255, green: 30 / 255, blue: 38 / 255, alpha: 0.92)
        greeting = Self.line(L10n.newYearGreeting, size: min(h * 0.112, w * 0.1), fill: .white, edge: edge, step: 0.055, in: size, pixels: pixels)
        wish = Self.line(L10n.newYearWish, size: min(h * 0.066, w * 0.066), fill: GiftArt.color(0xFFE9A0), edge: edge, step: 0.045, in: size, pixels: pixels)
        super.init(size: size, pixels: pixels, length: 8.8, stills: [6.35], stillEach: 4, still: still)

        addChild(heaven)
        let disc = Self.picture(CGSize(width: 1, height: 1), scale: 256) { context in
            context.setFillColor(.white)
            context.fillEllipse(in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        let light = Self.round(256, [(0, 0xFFECB2, 1), (0.3, 0xFFCD7A, 0.62), (0.62, 0xFF9E60, 0.2), (1, 0xFF8C5A, 0)])
        buildSky(disc: disc, light: light)
        buildLucks()

        for i in 0..<14 {
            let half = (i == 0 ? 46 : 26 * (1 - CGFloat(i) / 14)) * plan.unit
            sparks.append(SKSpriteNode(texture: light, size: CGSize(width: half * 2, height: half * 2)))
            add(sparks[i], z: 3.2 - CGFloat(i) * 0.01)
        }
        core = Self.tinted(disc, 0xFFFBE8, CGSize(width: 18 * plan.unit, height: 18 * plan.unit))
        add(core, z: 3.3)
        add(pouch, z: 6)
        add(greeting, z: 8)
        add(wish, z: 8)

        // 주인공은 화면 높이의 43%, 친구들은 그 절반쯤. 뒤쪽 친구부터 앞으로, 주인공이 맨 앞
        let unit = min(h * 0.43 / 60, w * 0.37 / 44)
        let snore = NewYearText("z", size: 11 * unit, weight: .heavy)
        for (i, guest) in cast.enumerated().reversed() {
            let near = i < 3, away = i == 0 ? 0 : 44 * unit * 0.86 * (near ? 1.02 : 1.66)
            let pet = PetSprite(guest, unit: unit * (i == 0 ? 1 : near ? 0.56 : 0.48), pixels: pixels)
            guard away <= w / 2 + 30 * pet.unit else { continue }   // 좁은 화면에서는 가운데 셋만
            let snores = (0..<2).map { _ in
                Self.sprite(CGSize(width: snore.width + 4, height: snore.width * 1.2), anchorY: 0.1, scale: pet.unit / unit, pixels: pixels) {
                    Self.fill(snore, GiftArt.color(0xDFE4FF))
                }
            }
            let n = CGFloat(i)
            let spot = Spot(pet: pet, shadow: Self.tinted(disc, 0x0C1026, CGSize(width: 40 * pet.unit, height: 6.8 * pet.unit)), snores: snores,
                            start: i == 0 ? 1.18 : 1.28 + (n - 1) * 0.09, late: 0.05 * n, beat: i == 0 ? 0 : (n - 1) * 5.3, hop: i == 0 ? 8 : 13,
                            x: w / 2 + (i % 2 == 0 ? away : -away), floor: h * (i == 0 ? 0.978 : near ? 0.958 : 0.945))
            add(spot.shadow, z: 4 + CGFloat(spots.count) * 0.1)
            add(pet.node, z: 4.05 + CGFloat(spots.count) * 0.1)
            for node in snores { add(node, z: 5) }
            spots.append(spot)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    // MARK: 시각 t 의 그림

    override func draw(at t: CGFloat) {
        let h = size.height
        heaven.alpha = clamp(t / 0.55)
        drawSky(t)
        for (luck, node) in zip(plan.lucks, lucks) { place(luck, node, t) }
        drawSeed(t)
        for spot in spots { place(spot, t) }
        drawPouch(t)
        draw(greeting, y: h * 0.142, wave: h * 0.0028, t, from: greetAt)
        draw(wish, y: h * 0.252, wave: h * 0.002, t, from: bowAt + 0.12)
    }

    override func opacity(at t: CGFloat) -> CGFloat { 1 - clamp((t - 7.9) / 0.8) }

    /// 위에서부터 잰 자리에 놓는다
    private func put(_ node: SKNode, _ x: CGFloat, _ y: CGFloat) { node.position = CGPoint(x: x, y: size.height - y) }

    // MARK: 하늘, 해, 바다, 언덕

    private func buildSky(disc: SKTexture, light: SKTexture) {
        let w = size.width, h = size.height, unit = plan.unit, r = plan.sun.r
        // 하늘과 바다는 맞닿기만 하고 겹치지 않는다(틈이 안 생기게 1pt 만). 스며드는 동안 겹친 자리가 비치지 않게
        sky = SKSpriteNode(texture: nil, size: CGSize(width: w, height: plan.horizon + 1))
        sea = SKSpriteNode(texture: nil, size: CGSize(width: w, height: h - plan.horizon))
        for (node, y, z) in [(sky!, 0, 0), (sea!, plan.horizon, 0.4)] {
            node.anchorPoint = CGPoint(x: 0.5, y: 1)
            put(node, w / 2, y)
            add(node, z: z, to: heaven)
            node.isHidden = false
        }

        // 펫들이 선 언덕과, 언덕 마루에 걸린 햇빛
        let top = h * 0.86, room = CGSize(width: w, height: h - top)
        let crest = CGMutablePath()
        crest.move(to: CGPoint(x: 0, y: h * 0.085))
        crest.addQuadCurve(to: CGPoint(x: w, y: h * 0.085), control: CGPoint(x: w / 2, y: h * 0.165))
        let ground = crest.mutableCopy()!
        ground.addLine(to: CGPoint(x: w, y: 0))
        ground.addLine(to: .zero)
        ground.closeSubpath()
        let face = Self.picture(room, scale: pixels) { context in
            context.setFillColor(.white)
            context.addPath(ground)
            context.fillPath()
        }
        let shade = Self.picture(room, scale: pixels) { context in
            context.addPath(ground)
            context.clip()
            Self.fadeDown(context, from: room.height, to: 0)
        }
        hill = [face, shade].map { Self.tinted($0, 0, room) }
        for (i, node) in hill.enumerated() {
            put(node, w / 2, top + room.height / 2)
            add(node, z: 0.5 + CGFloat(i) * 0.01, to: heaven)
            node.isHidden = false
        }
        ridge = SKSpriteNode(texture: Self.picture(room, scale: pixels) { context in
            context.setStrokeColor(GiftArt.color(0xFFF0B8).cgColor)
            context.setLineWidth(2.4 * unit)
            context.addPath(crest)
            context.strokePath()
        }, size: room)
        put(ridge, w / 2, top + room.height / 2)
        add(ridge, z: 0.52, to: heaven)

        let spark = Self.picture(CGSize(width: 1, height: 1), scale: max(4, 4 * unit * pixels)) { context in
            context.setFillColor(.white)
            context.fillEllipse(in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        for star in plan.stars {
            let node = SKSpriteNode(texture: spark, size: CGSize(width: star.size * 2, height: star.size * 2))
            put(node, star.x, star.y)
            stars.append(node)
            add(node, z: 0.1, to: heaven)
        }

        // 햇살 열여섯 갈래. 바깥으로 갈수록 옅어진다
        let far = hypot(w, h) * 0.62 * 2
        rays = SKSpriteNode(texture: Self.picture(CGSize(width: 1024, height: 1024), scale: 1) { context in
            context.translateBy(x: 512, y: 512)
            context.setFillColor(.white)
            for i in 0..<16 {
                let angle = CGFloat(i) / 16 * turn, wide: CGFloat = i % 2 == 1 ? 0.075 : 0.115
                context.move(to: .zero)
                context.addArc(center: .zero, radius: 512, startAngle: angle - wide, endAngle: angle + wide, clockwise: false)
                context.fillPath()
            }
            context.setBlendMode(.destinationIn)
            Self.radial(context, 512, [(0, 0, 0), (0.14, 0, 0), (0.2, 0, 0.9), (0.55, 0, 0.34), (1, 0, 0)])
        }, size: CGSize(width: far, height: far))
        glow = SKSpriteNode(texture: light, size: CGSize(width: r * 6.8, height: r * 6.8))
        for (node, z) in [(rays!, 0.2), (glow!, 0.21)] {
            node.blendMode = .screen
            add(node, z: z, to: heaven)
        }

        // 떠오르는 동안 붉은 해가 금빛이 된다
        for stops in [[(0, 0xFF9A5C, 1), (0.7, 0xFF6F4A, 1), (1, 0xF4513F, 1)], [(0, 0xFFF6CF, 1), (0.55, 0xFFD766, 1), (1, 0xFFAB3D, 1)]] as [[(CGFloat, Int, CGFloat)]] {
            let node = SKSpriteNode(texture: Self.picture(CGSize(width: r * 2, height: r * 2), scale: pixels) { context in
                context.addEllipse(in: CGRect(x: 0, y: 0, width: r * 2, height: r * 2).insetBy(dx: 1 / pixels, dy: 1 / pixels))
                context.clip()
                context.translateBy(x: r, y: r)
                Self.radial(context, r, stops)
            }, size: CGSize(width: r * 2, height: r * 2))
            add(node, z: 0.22 + CGFloat(suns.count) * 0.01, to: heaven)
            suns.append(node)
        }
        let number = NewYearText("2027", size: r * 0.6, weight: .black)
        year = Self.sprite(CGSize(width: number.width + 4, height: r * 0.6), anchorY: 0.1, scale: 1, pixels: pixels) { Self.fill(number, GiftArt.color(0xE0701C)) }
        add(year, z: 0.24, to: heaven)

        // 구름: (0, 0) 에서 원 네 개와 둥근 바닥. 가로 1.4 · 아래 0.42 · 위 1.08 칸 안에 들어온다
        let puff = Self.picture(CGSize(width: 2.8, height: 1.5), scale: 62 * 1.25 * unit * pixels) { context in
            context.translateBy(x: 1.4, y: 0.42)
            context.setFillColor(.white)
            for (x, y, r) in [(-0.95, 0, 0.36), (-0.42, 0.26, 0.5), (0.28, 0.42, 0.62), (0.95, 0.06, 0.42)] as [(CGFloat, CGFloat, CGFloat)] {
                context.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
            }
            context.addPath(CGPath(roundedRect: CGRect(x: -1.31, y: -0.36, width: 2.68, height: 0.46), cornerWidth: 0.23, cornerHeight: 0.23, transform: nil))
            context.fillPath()
        }
        for cloud in SunrisePlan.clouds {
            let node = Self.tinted(puff, 0, CGSize(width: 2.8 * 62 * cloud.size * unit, height: 1.5 * 62 * cloud.size * unit))
            node.anchorPoint = CGPoint(x: 0.5, y: 0.28)
            clouds.append(node)
            add(node, z: 0.3, to: heaven)
        }

        // 물에 비친 빛
        flash = Self.tinted(disc, 0xFFE9B8, CGSize(width: w, height: 4.4 * unit))
        put(flash, plan.sun.x, plan.horizon)
        add(flash, z: 0.42, to: heaven)
        func bar(_ wide: CGFloat, _ thick: CGFloat) -> SKSpriteNode {
            let room = CGSize(width: wide * 2, height: thick)
            let node = SKSpriteNode(texture: Self.picture(room, scale: pixels) { context in
                context.setFillColor(GiftArt.color(0xFFF3C8).cgColor)
                context.addPath(CGPath(roundedRect: CGRect(origin: .zero, size: room), cornerWidth: min(wide, thick / 2), cornerHeight: thick / 2, transform: nil))
                context.fillPath()
            }, size: room)
            node.anchorPoint = CGPoint(x: 0.5, y: 1)
            return node
        }
        for i in 0..<12 {
            let down = (CGFloat(i) + 0.5) / 12
            path.append(bar(r * (0.62 + down * 1.1), (2.2 + down * 5) * unit))
            add(path[i], z: 0.43, to: heaven)
        }
        for glint in plan.glints {
            let node = bar(glint.wide, 2.4 * unit)
            put(node, glint.x, glint.y)
            glints.append(node)
            add(node, z: 0.43, to: heaven)
        }
    }

    /// 하늘과 바다. 위아래로만 달라지니 세로 줄 하나를 옆으로 늘여 쓴다. 날이 다 밝으면 그대로 둔다
    private func paintBackdrop(_ hues: Hues) {
        let now = min(hues.at, Hues.settled)
        guard now != painted else { return }
        painted = now
        for (node, length, stops) in [(sky!, plan.horizon, Array(zip(Hues.skyStops, hues.sky))), (sea!, size.height - plan.horizon, [(0, hues.sea[0]), (1, hues.sea[1])])] {
            let top = node.size.height, gradient = Self.gradient(stops.map { ($0, $1, 1) })
            node.texture = Self.picture(CGSize(width: 1, height: top), scale: pixels) { context in
                context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: top), end: CGPoint(x: 0, y: top - length), options: [.drawsAfterEndLocation])
            }
        }
    }

    /// 해가 떠오른 정도. 살짝 넘쳤다 제자리로
    private func risen(_ t: CGFloat) -> CGFloat {
        let k = clamp((t - riseAt) / 1.75)
        return k < 0.5 ? 2 * k * k * 0.94 : lerp(0.47, 1, pop(k * 2 - 1))
    }

    private func drawSky(_ t: CGFloat) {
        let hues = Hues.now(t), unit = plan.unit, horizon = plan.horizon, h = size.height, (x, sunY, r) = plan.sun
        paintBackdrop(hues)
        for (node, color) in zip(hill, hues.hill) { node.color = GiftArt.color(color) }

        let dark = 1 - clamp((t - 1.3) / 1.2)
        for (star, node) in zip(plan.stars, stars) { show(node, alpha: dark * (0.55 + 0.45 * sin(t * 4 + star.phase))) }

        let y = lerp(horizon + r * 1.3, sunY, risen(t))
        let burst = max(0, 1 - abs(t - greetAt - 0.12) / 0.45)   // 인사할 때 한 번 번쩍
        for node in [rays!, glow!] + suns { put(node, x, y) }
        put(year, x, y - r * 0.1)
        show(rays, alpha: clamp((t - 2) / 1.2) * 0.3 + burst * 0.25)
        rays.zRotation = -t * 0.07
        show(glow, alpha: clamp((t - 1.25) / 1.6) * 0.95)
        glow.setScale(1 + burst * 0.15)
        show(suns[0], alpha: t < riseAt ? 0 : 1)   // 바다 밑에 있는 동안은 숨긴다. 바다가 스며드는 사이에 비치지 않게
        show(suns[1], alpha: clamp((t - 2) / 1.3))
        show(year, alpha: clamp((t - 2.1) / 0.9) * 0.9)

        for (cloud, node) in zip(SunrisePlan.clouds, clouds) {
            put(node, cloud.x * size.width + (t - 4) * cloud.drift * unit, cloud.y * horizon)
            node.color = GiftArt.color(hues.cloud)
            show(node, alpha: 0.5 + 0.42 * clamp(t / 3))
        }

        let ripple = clamp((t - sinkAt) / 0.3) * (1 - clamp((t - sinkAt - 0.35) / 0.8))   // 빛이 잠기며 수평선이 번쩍
        show(flash, alpha: ripple)
        flash.xScale = max(0.01, clamp((t - sinkAt) / 0.7))
        let gleam = clamp((t - 1.7) / 1.3)
        for (i, node) in path.enumerated() {
            let n = CGFloat(i), down = (n + 0.5) / 12
            put(node, x + sin(t * 1.7 + n * 1.3) * 9 * unit, horizon + h * 0.17 * pow(down, 1.2))
            node.xScale = 0.66 + 0.34 * sin(t * 2.6 + n * 2.1)
            show(node, alpha: gleam * (0.85 - down * 0.35))
        }
        for (glint, node) in zip(plan.glints, glints) { show(node, alpha: gleam * 0.8 * pow(max(0, sin(t * 2.4 + glint.phase)), 2)) }
        show(ridge, alpha: gleam * 0.55)
    }

    // MARK: 복주머니에서 나온 빛

    private func drawPouch(_ t: CGFloat) {
        let shrink = 1 - clamp((t - 0.42) / 0.22), swell = sin(clamp(t / 0.3) * .pi)   // 볼록해졌다가 빛을 퐁 뱉는다
        pouch.isHidden = shrink <= 0
        put(pouch, gift.x, gift.y)
        pouch.zRotation = -sin(t * 42) * 0.07 * shrink
        pouch.xScale = max(0.01, shrink * (1 + swell * 0.22))
        pouch.yScale = max(0.01, shrink * (1 - swell * 0.14 + clamp((t - 0.25) / 0.12) * 0.12))
    }

    private func drawSeed(_ t: CGFloat) {
        let from: CGFloat = 0.24, start = CGPoint(x: gift.x, y: gift.y - 22 * GiftWindow.boxScale), end = CGPoint(x: size.width / 2, y: plan.horizon + 14 * plan.unit)
        let top = CGPoint(x: (start.x + end.x) / 2, y: min(start.y, end.y) - size.height * 0.62)
        for (i, node) in sparks.enumerated() {   // 0 이 앞장서고 나머지는 꼬리
            let n = CGFloat(i), k = clamp((t - from - n * 0.017) / (sinkAt - from))
            show(node, alpha: k <= 0 || k >= 1 ? 0 : i == 0 ? 1 : 0.55 * (1 - n / 14))
            guard !node.isHidden else { continue }
            let e = k < 0.5 ? k * (1.25 - k * 0.5) : 1 - (1 - k) * (0.75 + k * 0.5)
            put(node, (1 - e) * (1 - e) * start.x + 2 * e * (1 - e) * top.x + e * e * end.x, (1 - e) * (1 - e) * start.y + 2 * e * (1 - e) * top.y + e * e * end.y)
        }
        core.isHidden = sparks[0].isHidden
        core.position = sparks[0].position
    }

    // MARK: 쏟아지는 복

    private func buildLucks() {
        let scale = 2.3 * plan.unit * pixels
        func charm(_ paint: @escaping (CGContext) -> Void) -> SKTexture {   // 가운데에서 16칸까지
            Self.picture(CGSize(width: 32, height: 32), scale: scale) { context in
                context.translateBy(x: 16, y: 16)
                paint(context)
            }
        }
        let coin = charm(GiftArt.drawCoin), clover = charm(GiftArt.drawClover)
        let pouch = charm { context in
            context.scaleBy(x: 0.9, y: 0.9)
            context.translateBy(x: 0, y: -13)
            GiftArt.drawPouch(context)
        }
        let potatoes = PetColor.palette.map { color in charm { GiftArt.drawPotato($0, color.body) } }
        for luck in plan.lucks {
            let zoom = luck.size * (luck.front ? 1.3 : 1), node: SKSpriteNode
            switch luck.kind {
            case .paper: node = SKSpriteNode(color: .white, size: CGSize(width: 7.6 * zoom, height: 12 * zoom))
            case .potato: node = SKSpriteNode(texture: potatoes[luck.color])
            case .coin: node = SKSpriteNode(texture: coin)
            case .pouch: node = SKSpriteNode(texture: pouch)
            case .clover: node = SKSpriteNode(texture: clover)
            }
            if luck.kind != .paper { node.size = CGSize(width: 32 * zoom, height: 32 * zoom) }
            lucks.append(node)
            add(node, z: !luck.front ? 2 : luck.kind == .paper ? 9 : 7)   // 인사말을 가리지 않게, 글자 앞으로는 종이만
        }
    }

    private func place(_ luck: SunrisePlan.Luck, _ node: SKSpriteNode, _ t: CGFloat) {
        let u = t - luck.at
        let e = (1 - exp(-2.1 * u)) / 2.1   // 터져 나온 힘은 금방 빠진다
        let x = luck.x + (luck.thrown ? luck.vx * e : 0) + sin(u * luck.swaySpeed + luck.phase) * luck.sway * min(1, u)
        let y = luck.y - (luck.thrown ? luck.vy * e : 0) + luck.fall * u * (luck.thrown ? min(1, u * 0.8) : 1)
        node.isHidden = u < 0 || y < -60 || y > size.height + 40
        guard !node.isHidden else { return }
        put(node, x, y)
        // 복주머니는 거꾸로 뒤집히지 않고 흔들린다. 나머지는 팔랑팔랑 뒤집힌다
        node.zRotation = luck.kind == .pouch ? -sin(u * luck.swaySpeed + luck.phase) * 0.35 : -(luck.phase + u * luck.spin)
        let grown = luck.thrown ? clamp(u / 0.18, 0.15) : 1, facing = cos(u * luck.flip + luck.phase)
        node.xScale = grown * (luck.kind == .clover ? 0.75 + 0.25 * abs(facing) : 1)
        node.yScale = grown * (luck.kind == .paper || luck.kind == .coin ? max(0.16, abs(facing)) : 1)
        if luck.kind == .paper { node.color = (facing < 0 ? SunrisePlan.paperBack : SunrisePlan.paper)[luck.color] }
    }

    // MARK: 펫

    /// 졸다가 → 번쩍 깨서 깡충 → 기뻐하며 뛰다가 → 꾸벅 → 다시 뛰다가 도로 들어간다
    private func place(_ spot: Spot, _ t: CGFloat) {
        let node = spot.pet.node, unit = spot.pet.unit, h = size.height
        let u = t - spot.start, leaving = clamp((t - leaveAt) / 0.5), awake = t - wakeAt - spot.late
        for (i, z) in spot.snores.enumerated() {   // 쿨쿨
            let k = (t * 0.8 + CGFloat(i) * 0.5 + spot.beat * 0.13).truncatingRemainder(dividingBy: 1)
            show(z, alpha: u < 0.45 || awake >= 0 ? 0 : sin(k * .pi) * 0.9)
            z.setScale((6 + k * 5) / 11)
            put(z, spot.x + (19 + k * 9 + sin(k * 7) * 1.5) * unit, spot.floor - (43 + k * 17) * unit)
        }
        node.isHidden = u < 0 || leaving >= 1
        spot.shadow.isHidden = node.isHidden || leaving > 0
        guard !node.isHidden else { return }

        let depth = 66 + (h - spot.floor) / unit
        let out = 1 - exp(-5.4 * u) * cos(11.5 * u) - leaving * leaving * 1.3
        let v = t - bowAt - spot.late
        let bow = ease(clamp(v / 0.2)) * (1 - ease(clamp((v - 0.72) / 0.28)))
        let frame = (t - clamp(t - bowAt, 0, bowFor)) * 15 + spot.beat   // 인사하는 동안은 발을 멈춘다
        let joy = clamp((t - greetAt + 0.1) / 0.25)
        let big: CGFloat = Int(frame * 0.4 / .pi) % 2 == 1 ? 1 : 0.25
        let lift = abs(sin(frame * 0.4)) * spot.hop * big * joy * (1 - clamp(v / 0.1) * (1 - clamp((v - bowFor) / 0.15)))
            + sin(clamp(awake / 0.34) * .pi) * 9   // 번쩍 깰 때 한 번 깡충

        let shade = (1 - ease(clamp((t - 2.3) / 1.05))) * 0.72   // 해가 아직 안 비친 만큼 어둡다
        let between: CGFloat
        if awake < 0.08 {
            let shut = 1 - clamp(awake / 0.08)
            between = spot.pet.shoot(.idle, frame: awake < 0 ? u * 11 + spot.beat : frame, face: PetFace(left: shut, right: shut, asleep: true), shade: shade)
        } else {
            let shut = clamp(bow * 2.4 - 0.4)
            between = spot.pet.shoot(joy > 0 ? .happy : .idle, frame: frame, face: PetFace(left: shut, right: shut, bow: bow), shade: shade)
        }
        put(node, spot.x, spot.floor + ((1 - out) * depth - lift - between) * unit)
        node.xScale = 1 + bow * 0.1
        node.yScale = 1 - bow * 0.2
        put(spot.shadow, spot.x, spot.floor + unit * 0.6)
        spot.shadow.alpha = 0.2 * clamp(out) * (1 - lift / 26)
    }

    // MARK: 그림 조각

    /// 하얀 그림에 빛깔을 입힌 스프라이트
    private static func tinted(_ texture: SKTexture, _ color: Int, _ size: CGSize) -> SKSpriteNode {
        let node = SKSpriteNode(texture: texture, size: size)
        node.color = GiftArt.color(color)
        node.colorBlendFactor = 1
        return node
    }

    /// 글씨 한 줄. (0, 0) 이 기준선 가운데
    private static func fill(_ text: NewYearText, _ color: NSColor) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.translateBy(x: -text.width / 2, y: 0)
        context.setFillColor(color.cgColor)
        text.letters.forEach { context.addPath($0.path) }
        context.fillPath()
    }

    private static func gradient(_ stops: [(CGFloat, Int, CGFloat)]) -> CGGradient {
        CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map { GiftArt.color($0.1).withAlphaComponent($0.2).cgColor } as CFArray, locations: stops.map(\.0))!
    }

    /// (0, 0) 에서 half 까지 둥글게 번지는 빛. stops 는 자리·빛깔·진하기
    private static func radial(_ context: CGContext, _ half: CGFloat, _ stops: [(CGFloat, Int, CGFloat)]) {
        context.drawRadialGradient(gradient(stops), startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: half, options: [.drawsAfterEndLocation])
    }

    private static func round(_ side: CGFloat, _ stops: [(CGFloat, Int, CGFloat)]) -> SKTexture {
        picture(CGSize(width: side, height: side), scale: 1) { context in
            context.translateBy(x: side / 2, y: side / 2)
            radial(context, side / 2, stops)
        }
    }

    /// 위(from)는 투명하고 아래(to)로 갈수록 진한 하양
    private static func fadeDown(_ context: CGContext, from: CGFloat, to: CGFloat) {
        context.drawLinearGradient(gradient([(0, 0xFFFFFF, 0), (1, 0xFFFFFF, 1)]), start: CGPoint(x: 0, y: from), end: CGPoint(x: 0, y: to), options: [])
    }
}

// MARK: - 복주머니와 쏟아지는 복

extension GiftArt {
    static func drawPouch(_ context: CGContext) {
        // 주둥이 주름
        context.setFillColor(color(0xB3202F).cgColor)
        context.move(to: CGPoint(x: -5, y: 16))
        for (a, b, end) in [((-6, 20), (-9.5, 21.5), (-9.6, 24)), ((-7.6, 26.6), (-4.4, 26.4), (-3.2, 24.4)), ((-2, 26.8), (2, 26.8), (3.2, 24.4)),
                            ((4.4, 26.4), (7.6, 26.6), (9.6, 24)), ((9.5, 21.5), (6, 20), (5, 16))] as [((CGFloat, CGFloat), (CGFloat, CGFloat), (CGFloat, CGFloat))] {
            context.addCurve(to: CGPoint(x: end.0, y: end.1), control1: CGPoint(x: a.0, y: a.1), control2: CGPoint(x: b.0, y: b.1))
        }
        context.fillPath()
        context.setFillColor(color(0xE4485A).cgColor)
        for (x, lean) in [(-6.2, -2.2), (0, 0), (6.2, 2.2)] as [(CGFloat, CGFloat)] {
            context.move(to: CGPoint(x: x * 0.55, y: 17))
            context.addCurve(to: CGPoint(x: x + lean * 0.5 - 1.9, y: 24.3), control1: CGPoint(x: x * 0.7 - 1.6, y: 20), control2: CGPoint(x: x + lean * 0.4 - 2.5, y: 22))
            context.addQuadCurve(to: CGPoint(x: x + lean * 0.5 + 1.9, y: 24.3), control: CGPoint(x: x + lean * 0.5, y: 26))
            context.addCurve(to: CGPoint(x: x * 0.55, y: 17), control1: CGPoint(x: x + lean * 0.4 + 2.5, y: 22), control2: CGPoint(x: x * 0.7 + 1.6, y: 20))
            context.fillPath()
        }
        // 몸통
        let body = CGMutablePath()
        body.move(to: CGPoint(x: -5.2, y: 17.5))
        body.addCurve(to: CGPoint(x: -14, y: 6.6), control1: CGPoint(x: -9, y: 14.8), control2: CGPoint(x: -14.4, y: 12))
        body.addCurve(to: .zero, control1: CGPoint(x: -13.6, y: 1.4), control2: CGPoint(x: -8.5, y: 0))
        body.addCurve(to: CGPoint(x: 14, y: 6.6), control1: CGPoint(x: 8.5, y: 0), control2: CGPoint(x: 13.6, y: 1.4))
        body.addCurve(to: CGPoint(x: 5.2, y: 17.5), control1: CGPoint(x: 14.4, y: 12), control2: CGPoint(x: 9, y: 14.8))
        body.closeSubpath()
        context.setFillColor(color(0xC42537).cgColor)
        context.addPath(body)
        context.fillPath()
        context.saveGState()
        context.addPath(body)
        context.clip()
        context.setFillColor(color(0xDD3B4C).cgColor)
        context.fillEllipse(in: CGRect(x: -16, y: -1.5, width: 26, height: 22))
        context.restoreGState()
        // 금빛 무늬: 작은 해
        context.setFillColor(color(0xFFD25A).cgColor)
        context.fillEllipse(in: CGRect(x: -2.7, y: 4.9, width: 5.4, height: 5.4))
        for i in 0..<8 {
            context.saveGState()
            context.translateBy(x: 0, y: 7.6)
            context.rotate(by: CGFloat(i) * .pi / 4)
            fill(0xFFD25A, NSRect(x: -0.65, y: 3.6, width: 1.3, height: 2), radius: 0.6)
            context.restoreGState()
        }
        // 끈과 술
        for side in [-1, 1] as [CGFloat] {
            context.setStrokeColor(color(0xF0B532).cgColor)
            context.setLineWidth(1.3)
            context.setLineCap(.round)
            context.move(to: CGPoint(x: side * 1.5, y: 17.4))
            context.addCurve(to: CGPoint(x: side * 9.6, y: 12.6), control1: CGPoint(x: side * 8, y: 20.5), control2: CGPoint(x: side * 11.5, y: 17))
            context.strokePath()
            fill(0xFFD25A, NSRect(x: side * 9.6 - 1.5, y: 8.4, width: 3, height: 4.6), radius: 1.1)
        }
        fill(0xFFD25A, NSRect(x: -6.4, y: 15.6, width: 12.8, height: 3.3), radius: 1.6)
        fill(0xE8A91F, NSRect(x: -1.9, y: 15.1, width: 3.8, height: 4.3), radius: 1.7)
    }

    /// 엽전. (0, 0) 이 가운데
    static func drawCoin(_ context: CGContext) {
        let hole = CGRect(x: -2.3, y: -2.3, width: 4.6, height: 4.6)
        context.setFillColor(color(0xF2B632).cgColor)
        context.addEllipse(in: CGRect(x: -7, y: -7, width: 14, height: 14))
        context.addRect(hole)
        context.fillPath(using: .evenOdd)
        context.setStrokeColor(color(0xC98A16).cgColor)
        context.setLineWidth(1.1)
        context.strokeEllipse(in: CGRect(x: -5.7, y: -5.7, width: 11.4, height: 11.4))
        context.stroke(hole)
    }

    /// 네잎클로버. (0, 0) 이 가운데
    static func drawClover(_ context: CGContext) {
        context.setStrokeColor(color(0x3F9A55).cgColor)
        context.setLineWidth(1.5)
        context.setLineCap(.round)
        context.move(to: CGPoint(x: 0, y: -1))
        context.addQuadCurve(to: CGPoint(x: 4, y: -9), control: CGPoint(x: 1.2, y: -6))
        context.strokePath()
        for i in 0..<4 {
            context.saveGState()
            context.rotate(by: -(CGFloat(i) * .pi / 2 + .pi / 4))
            context.setFillColor(color(i % 2 == 1 ? 0x58BD6C : 0x6BCF7D).cgColor)
            context.move(to: .zero)
            context.addCurve(to: CGPoint(x: -1.9, y: 8.3), control1: CGPoint(x: -5.6, y: 2.6), control2: CGPoint(x: -4.8, y: 8.6))
            context.addQuadCurve(to: CGPoint(x: 0, y: 6.8), control: CGPoint(x: -0.5, y: 8.1))
            context.addQuadCurve(to: CGPoint(x: 1.9, y: 8.3), control: CGPoint(x: 0.5, y: 8.1))
            context.addCurve(to: .zero, control1: CGPoint(x: 4.8, y: 8.6), control2: CGPoint(x: 5.6, y: 2.6))
            context.fillPath()
            context.restoreGState()
        }
    }
}
