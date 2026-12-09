import Cocoa

// MARK: - 알감자 펫 (Antigravity 세션)
//
// 동글동글한 작은 감자(몸 약 28×25). 씨눈 세 개, 짧은 발, 머리 위 꼬부랑 뿌리 한 가닥.
// 메인 펫(Antigravity 앱이 떠 있을 때)은 빨강 색테 큰 타원 안경을 쓰고 우유팩(작은 삼각 지붕, 줄무늬 빨대)을 든다.
// 몸·발은 세션 색(알감자 팔레트)을 따르고 스킨 장식은 그리지 않는다. 움직임은 감자보다 느리고 작다.
// 좌표는 뷰 좌표(y 위로, 바닥 y=4, 가로 가운데 cx)를 그대로 쓴다.

/// 알감자 겉모습·움직임 값을 한곳에 모은다.
enum AlgamjaTuning {
    /// 숨 쉬는 출렁임(진폭·속도). 감자보다 느리다.
    static let bounceAmount: CGFloat = 1.2
    static let bounceSpeed: CGFloat = 0.12
    /// 걷기: 출렁임 진폭·속도, 발 흔들림 진폭·속도
    static let walkBob: CGFloat = 1.5
    static let walkBobSpeed: CGFloat = 0.25
    static let walkFoot: CGFloat = 1.5
    static let walkFootSpeed: CGFloat = 0.5
    /// 뛰기: 주기(프레임)와 높이
    static let jumpPeriod = 40
    static let jumpHeight: CGFloat = 5
    /// 기뻐하기: 쉬기와 다르게 낮고 느린 통통 + 발 움직임. 감자보다 작게(몸이 커지지 않는다).
    static let happyBounce: CGFloat = 2.5
    static let happySpeed: CGFloat = 0.16
    static let happyFoot: CGFloat = 1.0
    static let happyFootSpeed: CGFloat = 0.4
    /// 신남(excited): 호버링 진폭·속도
    static let excitedBounce: CGFloat = 1.5
    static let excitedSpeed: CGFloat = 0.2
    /// 눈동자 흔들림(쉴 때): 진폭·속도
    static let pupilSway: CGFloat = 0.4
    static let pupilSwaySpeed: CGFloat = 0.1
    /// 걸을 때 가는 방향 보기: 눈(흰자째)이 렌즈 안에서 옮겨 가는 거리와, 흰자 안에서 눈동자가 옮겨 가는 거리.
    /// 흰자가 작아(5폭) 눈동자만 옮기면 감자·고구마(±1.5)보다 덜 읽혀서 눈 전체를 함께 돌린다. 눈동자는 흰자 끝에 닿는다(감자와 같다).
    /// 우유팩·빨대·뿌리는 감자 머그컵·고구마 잎처럼 뒤집지 않는다.
    static let eyeWalkShift: CGFloat = 1.0
    static let pupilWalkShift: CGFloat = 0.75

    /// 몸 구조: 몸 타원(왼쪽 아래 모서리·너비·높이), 발(가로 위치·너비·높이), 주근깨(위치)
    static let bodyBottomY: CGFloat = 10.5
    static let bodyWidth: CGFloat = 28
    static let bodyHeight: CGFloat = 25
    static let footY: CGFloat = 4
    static let footWidth: CGFloat = 6.5
    static let footHeight: CGFloat = 7
    static let footRadius: CGFloat = 2.5
    static let footOffsetX: CGFloat = 9.5
    /// 오른발 중심 x(몸 가운데 기준, 왼발과 대칭이 아니다: 시안 값)
    static let footRightX: CGFloat = 3
    static let freckles: [(x: CGFloat, y: CGFloat)] = [(2.5, 31.5), (-8.5, 16.5), (-2, 14.5)]
    /// 주근깨(씨눈) 크기·섞는 비율(몸색을 어둡게 섞는다)과 작은 흰 반짝임
    static let bigFreckleRadius: CGFloat = 1.6
    static let bigFreckleMix: CGFloat = 0.45
    static let freckleGlintAlpha: CGFloat = 0.5
    static let freckleGlintOffset: CGFloat = 0.2
    static let freckleGlintScale: CGFloat = 0.7
    /// 살짝 울퉁불퉁한 윤곽: 3번·5번 파동 진폭과 윤곽 분할 수
    static let bumpAmp3: CGFloat = 0.035
    static let bumpAmp5: CGFloat = 0.025
    static let bumpSteps = 120
    /// 머리 위 뿌리 한 가닥: 가닥 색·매듭 색, 흔들림 진폭과 속도(프레임당 위상)
    static let rootColor = NSColor(calibratedRed: 0.46, green: 0.32, blue: 0.18, alpha: 1)
    static let rootKnotColor = NSColor(calibratedRed: 0.38, green: 0.26, blue: 0.14, alpha: 1)
    static let rootSway: CGFloat = 0.9
    static let rootSwaySpeed: CGFloat = 0.12
    static let lensInside = NSColor(calibratedRed: 0.88, green: 0.79, blue: 0.60, alpha: 1)
    static let pupilFill = NSColor(calibratedRed: 0.27, green: 0.31, blue: 0.36, alpha: 1)
    /// 밝은 배경용 회청색 윤곽(우유팩)
    static let milkOutline = NSColor(calibratedRed: 0.50, green: 0.60, blue: 0.68, alpha: 1)

    /// 눈: 기준 높이, 좌우 거리, 흰자 크기, 눈동자 크기·이동, 반짝임
    static let eyeBaseY: CGFloat = 24.5
    static let eyeOffsetX: CGFloat = 5.6
    static let eyeWhiteW: CGFloat = 5
    static let eyeWhiteH: CGFloat = 6
    static let pupilSize: CGFloat = 3.5   // 감자·고구마와 같은 눈동자
    static let pupilOffsetX: CGFloat = 1.75
    static let pupilOffsetY: CGFloat = 1.65
    static let glintX: CGFloat = 0.4
    static let glintY: CGFloat = 0.8
    static let glintW: CGFloat = 0.8
    static let glintH: CGFloat = 1.0

    /// 안경 테 색·두께(뷰 단위). 코랄 #d94a4a
    static let rimColor = NSColor(calibratedRed: 0.851, green: 0.290, blue: 0.290, alpha: 1)
    static let rimWidth: CGFloat = 2.0
    /// 렌즈 크기(뷰 단위, 가로 타원). 선의 중심 기준이다.
    static let lensWidth: CGFloat = 15
    static let lensHeight: CGFloat = 13
    /// 렌즈 중심이 가운데에서 떨어진 거리(뷰 단위, 좌우 대칭)
    static let lensSpread: CGFloat = 7.9
    /// 다리(관자놀이): 렌즈 바깥 가장자리에서 떨어진 거리와 높이
    static let templeInner: CGFloat = 7.4
    static let templeOuter: CGFloat = 9.9
    static let templeY0: CGFloat = 4.2
    static let templeY1: CGFloat = 5.6

    /// 우유팩(작은 삼각 지붕). 그림 좌표는 경로 단위이고 `milkScale` 로 줄여 그린다.
    static let milkScale: CGFloat = 0.68
    static let boxHalfW: CGFloat = 6
    static let boxBottomY: CGFloat = -7
    static let boxTopY: CGFloat = 7
    static let boxCorner: CGFloat = 0.8
    static let bandHeight: CGFloat = 4
    static let roofApexY: CGFloat = 11
    static let boxFill = NSColor(calibratedRed: 0.98, green: 0.98, blue: 0.97, alpha: 1)
    static let bandFill = NSColor(calibratedRed: 0.62, green: 0.83, blue: 0.94, alpha: 1)
    static let roofFill = NSColor(calibratedRed: 0.97, green: 0.97, blue: 0.96, alpha: 1)
    /// 빨대 세 점(팩 윗면에서 솟아 안쪽으로 꺾인다): 뿌리, 꺾이는 점, 끝
    static let strawRoot = NSPoint(x: 1.5, y: 10.5)
    static let strawBend = NSPoint(x: 1.2, y: 14.0)
    static let strawTip = NSPoint(x: -3.2, y: 13.2)

    /// 빨대: 바탕색(strawBase)에 빗살색(strawStripe)을 빨대 축에 대해 기울여 감는다(이발소 기둥 무늬).
    /// 빗살은 굵기 띠(strawWidth 반폭 + strawBandMargin) 안에 클립하고, 꺾인 점은 이등분선으로 나눠 그려 이웃 팔과 겹치지 않는다.
    /// 빗살 폭(strawStripeWhite)은 간격(strawStripePeriod)보다 좁게 둬서 바탕색이 주가 된다.
    /// 빗살은 점 대 픽셀 배율이 stripeMinPixelsPerPoint 이상일 때만(레티나 2배 이상), 그 밖(1배 화면)은 바탕색 단색이다.
    /// 바탕색 strawBase·빗살색 strawStripe 는 보색 관계에서 골랐다(화면 색 기준: 안경테 #D94A4A ↔ #4AD9D9, 몸 #E3BD78 ↔ #789EE3).
    static let strawBase = NSColor(calibratedRed: 74 / 255, green: 217 / 255, blue: 217 / 255, alpha: 1)
    static let strawStripe = NSColor(calibratedRed: 1, green: 1, blue: 1, alpha: 1)
    /// 윤곽: 바탕색(strawBase)보다 어두운 색으로 흰 팩 위에서도 가장자리가 보이게, 옅은 알파
    static let strawOutline = NSColor(calibratedRed: 0.20, green: 0.62, blue: 0.64, alpha: 0.4)
    static let strawWidth: CGFloat = 2.2
    static let strawBandMargin: CGFloat = 0.5
    static let strawStripeAngle: CGFloat = 55
    static let strawStripePeriod: CGFloat = 3.4
    static let strawStripeWhite: CGFloat = 1.4
    static let stripeMinPixelsPerPoint: CGFloat = 2
    /// 그리기 두께(취향 값이 아니라 선의 굵기 기준)
    static let strawHaloExtra: CGFloat = 0.6
    static let outlineWidth: CGFloat = 0.9
    static let sparkleFill = NSColor(red: 1.0, green: 0.85, blue: 0.3, alpha: 0.8)

    /// 우유팩 자리: 한 손으로 몸 옆에 든다. 뷰 좌표(중심, 기울기 라디안).
    static let sideX: CGFloat = 12
    /// 한 손으로 들 때 높이: 안경 아래 테(뷰 y 약 18)보다 낮게 두어 빨대가 테와 겹치지 않게 한다.
    static let sideY: CGFloat = 8.8
    static let sideAngle: CGFloat = 0
    /// 손 점(우유팩 왼쪽 아래)과 그 크기
    static let handSideDX: CGFloat = -5.2
    static let handSideDY: CGFloat = -2.5
    static let handSize: CGFloat = 2.4

    /// 반짝이(작업 중): 반지름(가로·세로), 높이, 크기, 속도(프레임당 위상)
    static let sparkleRadiusX: CGFloat = 15
    static let sparkleRadiusY: CGFloat = 4
    static let sparkleY: CGFloat = 41
    static let sparkleSize: CGFloat = 2.2
    static let sparkleSpeed: CGFloat = 0.08
    /// 시간 배지 자리: 몸 왼쪽 가장자리와 머리 위(감자·고구마와 같은 자리)
    static let badgeBodyX: CGFloat = -14
    static let badgeTopY: CGFloat = 35.5
}

/// 알감자 색. 0번(금빛)은 메인 펫이 쓰고, 세션 펫은 1번부터 고른다(감자 팔레트와 같은 규칙).
let algamjaPalette: [PetColor] = [
    algamjaHex(0xE3BD78),   // 금빛 (메인 펫)
    algamjaHex(0xC7AEEE),   // 연보라
    algamjaHex(0x94DEC4),   // 민트
    algamjaHex(0xF4A9C4),   // 연분홍
    algamjaHex(0xEED86E),   // 레몬
    algamjaHex(0x9DB4F0),   // 하늘
    algamjaHex(0xFFB27F),   // 살구
]

private func algamjaHex(_ v: Int) -> PetColor {
    let r = CGFloat((v >> 16) & 0xFF) / 255, g = CGFloat((v >> 8) & 0xFF) / 255, b = CGFloat(v & 0xFF) / 255
    return PetColor(
        body: NSColor(calibratedRed: r, green: g, blue: b, alpha: 1),
        bodyDark: NSColor(calibratedRed: r * 0.85, green: g * 0.85, blue: b * 0.85, alpha: 1),
        foot: NSColor(calibratedRed: r * 0.74, green: g * 0.74, blue: b * 0.74, alpha: 1)
    )
}

extension PetView {
    /// draw(_:) 에서 알감자 차례일 때 부른다. centerX 는 펫 창의 가운데.
    func drawAlgamja(context: CGContext, centerX cx: CGFloat) {
        let T = AlgamjaTuning.self
        let f = animationFrame
        let t = CGFloat(f)
        let mainLook = petMode == .desktop
        // 빨대 빗살 여부: 점 한 개당 픽셀 배율(레티나 2배 등). 변형 전에 읽는다.
        let stripes = StrawStripes.enabled(in: context)

        // === 출렁임·발 ===
        var bob: CGFloat
        var footSwing: CGFloat = 0
        switch state {
        case .jumping:
            let k = CGFloat(f % T.jumpPeriod) / CGFloat(T.jumpPeriod)
            bob = sin(k * .pi) * T.jumpHeight
        case .walkingLeft, .walkingRight:
            bob = abs(sin(t * T.walkBobSpeed)) * T.walkBob
            footSwing = sin(t * T.walkFootSpeed) * T.walkFoot
        case .happy:
            bob = abs(sin(t * T.happySpeed)) * T.happyBounce
            footSwing = sin(t * T.happyFootSpeed) * T.happyFoot
        case .excited:
            bob = (sin(t * T.excitedSpeed) + 1) * T.excitedBounce
            footSwing = cos(t * T.excitedSpeed) * T.happyFoot
        case .idle:
            bob = sin(t * T.bounceSpeed) * T.bounceAmount + T.bounceAmount
        }

        context.saveGState()
        drawRootTail(cx: cx, bob: bob, sway: sin(t * T.rootSwaySpeed) * T.rootSway)
        // === 발 ===
        footColor.setFill()
        NSBezierPath(roundedRect: NSRect(x: cx - T.footOffsetX + footSwing, y: T.footY + bob, width: T.footWidth, height: T.footHeight),
                     xRadius: T.footRadius, yRadius: T.footRadius).fill()
        NSBezierPath(roundedRect: NSRect(x: cx + T.footRightX - footSwing, y: T.footY + bob, width: T.footWidth, height: T.footHeight),
                     xRadius: T.footRadius, yRadius: T.footRadius).fill()

        // === 몸: 동글동글한 공(세션 색), 씨눈 세 개와 작은 반짝임 ===
        bodyColor.setFill()
        algamjaBodyPath(cx: cx, bob: bob).fill()
        let fr = T.bigFreckleRadius
        (bodyColor.blended(withFraction: T.bigFreckleMix, of: .black) ?? bodyColor).setFill()
        for p in T.freckles {
            NSBezierPath(ovalIn: NSRect(x: cx + p.x - fr, y: p.y + bob - fr, width: fr * 2, height: fr * 2)).fill()
        }
        NSColor.white.withAlphaComponent(T.freckleGlintAlpha).setFill()
        let g = fr * T.freckleGlintScale
        for p in T.freckles {
            let c = NSPoint(x: cx + p.x + fr * T.freckleGlintOffset, y: p.y + bob + fr * T.freckleGlintOffset)
            NSBezierPath(ovalIn: NSRect(x: c.x - g / 2, y: c.y - g / 2, width: g, height: g)).fill()
        }

        let eyeY = T.eyeBaseY + bob
        let lensX: [CGFloat] = [cx - T.lensSpread, cx + T.lensSpread]
        let gaze = PetView.algamjaGaze(state)
        let eyeX: [CGFloat] = [cx - T.eyeOffsetX + gaze.eye, cx + T.eyeOffsetX + gaze.eye]

        if mainLook {
            T.lensInside.setFill()
            for x in lensX { NSBezierPath(ovalIn: lensRect(x, eyeY)).fill() }
        }

        // === 눈 ===
        let dx: CGFloat = gaze.pupil ?? sin(t * T.pupilSwaySpeed) * T.pupilSway
        for x in eyeX {
            NSColor.white.setFill()
            NSBezierPath(ovalIn: NSRect(x: x - T.eyeWhiteW / 2, y: eyeY - T.eyeWhiteH / 2, width: T.eyeWhiteW, height: T.eyeWhiteH)).fill()
            T.pupilFill.setFill()
            NSBezierPath(ovalIn: NSRect(x: x - T.pupilOffsetX + dx, y: eyeY - T.pupilOffsetY, width: T.pupilSize, height: T.pupilSize)).fill()
            NSColor.white.setFill()
            NSBezierPath(ovalIn: NSRect(x: x + T.glintX + dx, y: eyeY + T.glintY, width: T.glintW, height: T.glintH)).fill()
        }

        if mainLook {
            // === 빨강 색테 큰 타원 안경 ===
            T.rimColor.setStroke()
            for x in lensX {
                let rim = NSBezierPath(ovalIn: lensRect(x, eyeY))
                rim.lineWidth = T.rimWidth
                rim.stroke()
            }
            let temples = NSBezierPath()
            temples.lineWidth = T.rimWidth
            temples.lineCapStyle = .round
            temples.move(to: NSPoint(x: lensX[0] - T.templeInner, y: eyeY + T.templeY0))
            temples.line(to: NSPoint(x: lensX[0] - T.templeOuter, y: eyeY + T.templeY1))
            temples.move(to: NSPoint(x: lensX[1] + T.templeInner, y: eyeY + T.templeY0))
            temples.line(to: NSPoint(x: lensX[1] + T.templeOuter, y: eyeY + T.templeY1))
            temples.stroke()

            // === 우유팩: 몸 옆에 한 손으로 든다 ===
            let milk = NSPoint(x: cx + T.sideX, y: T.sideY + bob)
            footColor.setFill()
            NSBezierPath(ovalIn: NSRect(x: milk.x + T.handSideDX, y: milk.y + T.handSideDY, width: T.handSize, height: T.handSize)).fill()
            drawMilkVessel(center: milk, angle: T.sideAngle, stripes: stripes)
        }

        context.restoreGState()

        // 작업 중: 머리 위 작은 반짝이 세 개
        if claudeStatus == .working {
            T.sparkleFill.setFill()
            let phase = t * T.sparkleSpeed
            for i in 0..<3 {
                let a = phase + CGFloat(i) * (2 * .pi / 3)
                NSBezierPath(ovalIn: NSRect(x: cx + cos(a) * T.sparkleRadiusX - T.sparkleSize / 2,
                                            y: T.sparkleY + sin(a) * T.sparkleRadiusY - T.sparkleSize / 2,
                                            width: T.sparkleSize, height: T.sparkleSize)).fill()
            }
        }

        // 시간 배지: 감자·고구마와 같은 자리(몸 왼쪽, 머리 위)
        if showTimer && workingSeconds > 0 {
            drawTimeBadge(bodyX: cx + T.badgeBodyX, headTopY: T.badgeTopY + bob, bounceY: 0)
        }
    }

    // MARK: 안경·눈 보조

    /// 걸을 때 시선: 눈 전체 이동(eye)과 흰자 안 눈동자 이동(pupil). 걷지 않으면 eye 0, pupil nil(쉴 때 흔들림을 쓴다).
    static func algamjaGaze(_ state: PetState) -> (eye: CGFloat, pupil: CGFloat?) {
        switch state {
        case .walkingLeft: return (-AlgamjaTuning.eyeWalkShift, -AlgamjaTuning.pupilWalkShift)
        case .walkingRight: return (AlgamjaTuning.eyeWalkShift, AlgamjaTuning.pupilWalkShift)
        default: return (0, nil)
        }
    }

    private func lensRect(_ x: CGFloat, _ y: CGFloat) -> NSRect {
        NSRect(x: x - AlgamjaTuning.lensWidth / 2, y: y - AlgamjaTuning.lensHeight / 2,
               width: AlgamjaTuning.lensWidth, height: AlgamjaTuning.lensHeight)
    }

    // MARK: 우유팩과 빨대

    /// 우유팩 한 개를 뷰 좌표 center 에, angle(라디안, 음수 = 시계 방향 기울임)으로 그린다. 그림은 milkScale 배로 줄여 그린다.
    private func drawMilkVessel(center c: NSPoint, angle: CGFloat, stripes: Bool) {
        let T = AlgamjaTuning.self
        NSGraphicsContext.saveGraphicsState()
        let xf = NSAffineTransform()
        xf.translateX(by: c.x, yBy: c.y)
        xf.rotate(byRadians: angle)
        xf.scale(by: T.milkScale)
        xf.concat()
        // 흰 팩: 흰 바탕 + 옅은 하늘색 띠, 삼각 지붕. 글자·로고 없음
        let box = NSBezierPath(roundedRect: NSRect(x: -T.boxHalfW, y: T.boxBottomY, width: T.boxHalfW * 2, height: T.boxTopY - T.boxBottomY),
                               xRadius: T.boxCorner, yRadius: T.boxCorner)
        T.boxFill.setFill()
        box.fill()
        T.bandFill.setFill()
        NSBezierPath(rect: NSRect(x: -T.boxHalfW, y: T.boxBottomY, width: T.boxHalfW * 2, height: T.bandHeight)).fill()
        let roof = NSBezierPath()
        roof.move(to: NSPoint(x: -T.boxHalfW, y: T.boxTopY)); roof.line(to: NSPoint(x: 0, y: T.roofApexY)); roof.line(to: NSPoint(x: T.boxHalfW, y: T.boxTopY)); roof.close()
        T.roofFill.setFill()
        roof.fill()
        T.milkOutline.setStroke()
        for p in [box, roof] { p.lineWidth = T.outlineWidth; p.stroke() }
        drawStraw([T.strawRoot, T.strawBend, T.strawTip], stripes: stripes)
        NSGraphicsContext.restoreGraphicsState()
    }

    /// 빨대 한 줄. 빗살이면: 굵기 띠(둥근 끝) 클립 → 바탕색 → 이음점마다 나눈 세그먼트 영역 안에 빗살 띠를 채운다.
    /// 빗살 위치는 경로 길이(누적)로 잰다. 연속 중복 점은 먼저 걸러낸다(빨대 점은 세 개, 180° 되꺾임은 전제 밖).
    /// 빗살이 아니면 바탕색 한 번만 긋는다.
    func drawStraw(_ points0: [NSPoint], stripes: Bool) {
        let T = AlgamjaTuning.self
        let points = StrawStripes.dedupe(points0)
        guard points.count >= 2 else { return }
        let pts = points.map { CGPoint(x: $0.x, y: $0.y) }
        func strokeLine(_ color: NSColor, _ width: CGFloat) {
            let path = NSBezierPath()
            path.move(to: points[0])
            for p in points.dropFirst() { path.line(to: p) }
            path.lineWidth = width
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            color.setStroke()
            path.stroke()
        }
        guard stripes, let ctx = NSGraphicsContext.current?.cgContext else {
            strokeLine(T.strawBase, T.strawWidth)
            return
        }
        strokeLine(T.strawOutline, T.strawWidth + T.strawHaloExtra)
        ctx.saveGState()
        // 굵기 띠(둥근 끝 포함)를 클립 영역으로 만든다
        let linePath = CGMutablePath()
        linePath.move(to: pts[0])
        for p in pts.dropFirst() { linePath.addLine(to: p) }
        ctx.addPath(linePath)
        ctx.setLineWidth(T.strawWidth)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.replacePathWithStrokedPath()
        ctx.clip()
        ctx.setFillColor(T.strawBase.cgColor)
        let xs = pts.map { $0.x }, ys = pts.map { $0.y }
        let pad = T.strawWidth * 2
        ctx.fill(CGRect(x: xs.min()! - pad, y: ys.min()! - pad, width: xs.max()! - xs.min()! + pad * 2, height: ys.max()! - ys.min()! + pad * 2))
        ctx.setFillColor(T.strawStripe.cgColor)
        let cum = StrawStripes.cumulative(pts)
        let total = cum[cum.count - 1]
        let c = StrawStripes.cot
        let H = T.strawWidth / 2 + T.strawBandMargin
        let period = T.strawStripePeriod
        let whiteW = T.strawStripeWhite
        // 빗살 띠 번호: q = s + c·t ∈ [i·period, i·period + whiteW]
        let lo = Int(floor((-c * H) / period)) - 1
        let hi = Int(ceil((total + c * H) / period)) + 1
        for k in 0..<(pts.count - 1) {
            let p0 = pts[k], p1 = pts[k + 1]
            let len = cum[k + 1] - cum[k]
            guard len > 0 else { continue }
            let u = CGPoint(x: (p1.x - p0.x) / len, y: (p1.y - p0.y) / len)
            let n = CGPoint(x: -u.y, y: u.x)
            func at(_ x: CGFloat, _ t: CGFloat) -> CGPoint {
                CGPoint(x: p0.x + u.x * x + n.x * t, y: p0.y + u.y * x + n.y * t)
            }
            ctx.saveGState()
            // 이음점 이등분선으로 이 세그먼트의 영역만 남긴다
            if let ns = StrawStripes.startNormal(pts, k) { StrawStripes.clipHalfPlane(ctx, at: pts[k], normal: ns) }
            if let ne = StrawStripes.endNormal(pts, k) { StrawStripes.clipHalfPlane(ctx, at: pts[k + 1], normal: ne) }
            let base0 = cum[k]
            for i in lo...hi {
                let a = CGFloat(i) * period
                let band = CGMutablePath()
                band.move(to: at(a + c * H - base0, -H))
                band.addLine(to: at(a + whiteW + c * H - base0, -H))
                band.addLine(to: at(a + whiteW - c * H - base0, H))
                band.addLine(to: at(a - c * H - base0, H))
                band.closeSubpath()
                ctx.addPath(band)
                ctx.fillPath()
            }
            ctx.restoreGState()
        }
        ctx.restoreGState()
    }
}

/// 빗살 빨대의 기하(순수 계산). 그리기 코드(`drawStraw`)가 쓴다.
/// 전제: 점은 2개 이상이고 연속으로 같은 점이 없다(`dedupe` 가 걸러 준다). 180° 되꺾임(u_{k-1} = −u_k)은 전제 밖이다.
/// 꺾인 점마다 이등분선으로 영역을 나눈다: 세그먼트 k 의 영역은 시작 이음점과 끝 이음점의 두 반평면의 교집합이다.
/// 한계: 빗살은 이음점(축 위, t = 0)에서만 이어진다. 이등분선 위에서는 두 팔의 빗살이 꺾임각 θ 와 무관하게
/// 2·|t|·tan(θ/2) 만큼 어긋난다(꺾임이 클수록 크다. 지금 빨대는 약 95° 라 가장자리에서 눈에 띈다).
/// 그 차이를 없애는 직선 경계는 빗살 각 55° 에서 꺾임이 70°(= 180° − 2·55°) 이상이면 두 팔을 같은 쪽에 두게 되어
/// 영역 분할과 양립하지 않는다. 지금 빨대(약 95°)가 이 경우라 이등분선 분할을 쓴다.
enum StrawStripes {
    /// 연속 중복 점을 걸러낸다(방어용).
    static func dedupe(_ p: [NSPoint]) -> [NSPoint] {
        var out: [NSPoint] = []
        for q in p where out.last.map({ abs($0.x - q.x) > 1e-9 || abs($0.y - q.y) > 1e-9 }) ?? true {
            out.append(q)
        }
        return out
    }

    /// 점 대 픽셀 배율이 기준 이상이면 빗살을 그린다(레티나 2배 이상, 1배 화면은 단색).
    static func enabled(in ctx: CGContext) -> Bool {
        ctx.userSpaceToDeviceSpaceTransform.a >= AlgamjaTuning.stripeMinPixelsPerPoint
    }

    /// 축과 빗살 사이 각도의 cot: 띠 좌표 q = s + c·t 가 일정한 곳이 한 줄이다.
    static var cot: CGFloat { CGFloat(1 / tan(Double(AlgamjaTuning.strawStripeAngle) * .pi / 180)) }

    static func cumulative(_ p: [CGPoint]) -> [CGFloat] {
        var cum: [CGFloat] = [0]
        for i in 1..<p.count {
            let dx = p[i].x - p[i - 1].x, dy = p[i].y - p[i - 1].y
            cum.append(cum[i - 1] + (dx * dx + dy * dy).squareRoot())
        }
        return cum
    }

    static func unit(_ p: [CGPoint], _ k: Int) -> CGPoint {
        let dx = p[k + 1].x - p[k].x, dy = p[k + 1].y - p[k].y
        let l = (dx * dx + dy * dy).squareRoot()
        return l > 0 ? CGPoint(x: dx / l, y: dy / l) : CGPoint(x: 1, y: 0)
    }

    private static func normalized(_ v: CGPoint) -> CGPoint? {
        let l = (v.x * v.x + v.y * v.y).squareRoot()
        return l > 1e-9 ? CGPoint(x: v.x / l, y: v.y / l) : nil
    }

    /// 시작 이음점(k>0)의 경계 법선: 영역은 (X − P_k)·n ≤ 0
    static func startNormal(_ p: [CGPoint], _ k: Int) -> CGPoint? {
        guard k > 0 else { return nil }
        let uPrev = unit(p, k - 1), uCur = unit(p, k)
        return normalized(CGPoint(x: -uPrev.x - uCur.x, y: -uPrev.y - uCur.y))
    }

    /// 끝 이음점(k < 마지막)의 경계 법선: 영역은 (X − P_{k+1})·n ≤ 0
    static func endNormal(_ p: [CGPoint], _ k: Int) -> CGPoint? {
        guard k < p.count - 2 else { return nil }
        let uCur = unit(p, k), uNext = unit(p, k + 1)
        return normalized(CGPoint(x: uCur.x + uNext.x, y: uCur.y + uNext.y))
    }

    /// 반평면 {X : (X − at)·normal ≤ 0} 으로 클립한다.
    static func clipHalfPlane(_ ctx: CGContext, at P: CGPoint, normal n: CGPoint) {
        let L: CGFloat = 1000
        let d = CGPoint(x: -n.y, y: n.x)
        let v = CGPoint(x: -n.x * L, y: -n.y * L)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: P.x - d.x * L, y: P.y - d.y * L))
        path.addLine(to: CGPoint(x: P.x + d.x * L, y: P.y + d.y * L))
        path.addLine(to: CGPoint(x: P.x + d.x * L + v.x, y: P.y + d.y * L + v.y))
        path.addLine(to: CGPoint(x: P.x - d.x * L + v.x, y: P.y - d.y * L + v.y))
        path.closeSubpath()
        ctx.addPath(path)
        ctx.clip()
    }

    /// 점 X 가 세그먼트 k 의 영역 안인가
    static func inRegion(_ X: CGPoint, _ k: Int, _ p: [CGPoint]) -> Bool {
        if let ns = startNormal(p, k), (X.x - p[k].x) * ns.x + (X.y - p[k].y) * ns.y > 1e-9 { return false }
        if let ne = endNormal(p, k), (X.x - p[k + 1].x) * ne.x + (X.y - p[k + 1].y) * ne.y > 1e-9 { return false }
        return true
    }

    /// 점 X 의 영역 k 와 축 좌표 (s: 누적 길이 위치, t: 축의 왼쪽 법선 방향 거리). 영역이 없으면 nil.
    static func locate(_ X: CGPoint, _ p: [CGPoint]) -> (k: Int, s: CGFloat, t: CGFloat)? {
        let cum = cumulative(p)
        for k in 0..<(p.count - 1) where inRegion(X, k, p) {
            let u = unit(p, k), n = CGPoint(x: -u.y, y: u.x)
            let dx = X.x - p[k].x, dy = X.y - p[k].y
            return (k, cum[k] + dx * u.x + dy * u.y, dx * n.x + dy * n.y)
        }
        return nil
    }

    /// 축 좌표 (s, t) 가 빗살 띠 안인가: (s + c·t) 를 간격으로 나눈 나머지가 흰 폭보다 작다(띠 좌표 q 의 식).
    static func isWhite(s: CGFloat, t: CGFloat) -> Bool {
        let period = AlgamjaTuning.strawStripePeriod
        let q = s + cot * t
        let r = q - floor(q / period) * period
        return r < AlgamjaTuning.strawStripeWhite
    }
}

extension PetView {
    /// 울퉁불퉁한 몸 윤곽. 타원을 3번·5번 파동으로 살짝 찌그러뜨린다(진폭 합 0.12 이내).
    func algamjaBodyPath(cx: CGFloat, bob: CGFloat) -> NSBezierPath {
        let T = AlgamjaTuning.self
        let path = NSBezierPath()
        let cy = T.bodyBottomY + bob + T.bodyHeight / 2
        let rx = T.bodyWidth / 2, ry = T.bodyHeight / 2
        let n = T.bumpSteps
        for i in 0...n {
            let th = CGFloat(i) / CGFloat(n) * 2 * .pi
            let k = 1 + T.bumpAmp3 * sin(3 * th + 0.6) + T.bumpAmp5 * sin(5 * th + 1.3)
            let p = NSPoint(x: cx + rx * k * cos(th), y: cy + ry * k * sin(th))
            if i == 0 { path.move(to: p) } else { path.line(to: p) }
        }
        path.close()
        return path
    }

    /// 머리 위 뿌리 한 가닥: 정수리에서 한 가닥이 솟아 한 번 말린다. 몸 뒤에서 그려 밑동은 몸에 가린다.
    func drawRootTail(cx: CGFloat, bob: CGFloat, sway: CGFloat) {
        let T = AlgamjaTuning.self
        func curl(_ c: NSPoint, _ r0: CGFloat, _ a0: CGFloat, turns: CGFloat) -> [NSPoint] {
            var pts: [NSPoint] = []
            let n = 24
            for i in 0...n {
                let u = CGFloat(i) / CGFloat(n)
                let a = a0 + u * turns * 2 * .pi
                let r = r0 * (1 - 0.5 * u)
                pts.append(NSPoint(x: c.x + r * cos(a), y: c.y + r * sin(a)))
            }
            return pts
        }
        let base = NSPoint(x: cx + 2 + sway * 0.5, y: 34.5 + bob)
        var pts: [NSPoint] = [base, NSPoint(x: base.x + 1.0, y: base.y + 3.0), NSPoint(x: base.x + 3.5 + sway, y: base.y + 5.5)]
        pts += curl(NSPoint(x: base.x + 5.0 + sway, y: base.y + 4.5), 2.6, .pi * 0.9, turns: 1.1)
        let path = NSBezierPath()
        path.move(to: pts[0])
        for q in pts.dropFirst() { path.line(to: q) }
        path.lineWidth = 1.5
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        T.rootColor.setStroke()
        path.stroke()
        T.rootKnotColor.setFill()
        NSBezierPath(ovalIn: NSRect(x: base.x - 1.0, y: base.y - 1.0, width: 2.0, height: 2.0)).fill()
    }
}
