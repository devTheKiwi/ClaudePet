import Cocoa

// MARK: - 고구마 펫
//
// 감자와 몸이 다른 세로 방추형 고구마. "펫 모양" 메뉴에서 고른다.
// 좌표는 뷰 좌표(y 가 위로, 바닥 y=0), bounce 0 기준이고 모든 y 에 bounceY 를 더한다.
// 스킨 장식·파티클은 고구마에 그리지 않는다.

extension PetView {
    private static let gogumaStem = NSColor(calibratedRed: 0.26, green: 0.54, blue: 0.26, alpha: 1)
    private static let gogumaLeaf = NSColor(calibratedRed: 0.36, green: 0.68, blue: 0.33, alpha: 1)

    /// 높이 y 에서의 몸 반폭 (y0=13, y1=53, 폭 32, 반폭 = 16·sin(πt)^0.8)
    private func gogumaHalfWidth(_ y: CGFloat) -> CGFloat {
        let t = max(0, min(1, (y - 13) / 40))
        return 16 * CGFloat(pow(sin(Double.pi * Double(t)), 0.8))
    }

    private func gogumaBodyPath(cx: CGFloat) -> NSBezierPath {
        let path = NSBezierPath()
        var right: [NSPoint] = []
        for i in 0...40 {
            let t = CGFloat(i) / 40
            let y = 13 + 40 * t
            let hw = gogumaHalfWidth(y)
            let left = NSPoint(x: cx - hw, y: y)
            if i == 0 { path.move(to: left) } else { path.line(to: left) }
            right.append(NSPoint(x: cx + hw, y: y))
        }
        for p in right.reversed() { path.line(to: p) }
        path.close()
        return path
    }

    private func gogumaLine(_ pts: [NSPoint], width: CGFloat, color: NSColor) {
        let path = NSBezierPath()
        path.lineWidth = width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.move(to: pts[0])
        for p in pts.dropFirst() { path.line(to: p) }
        color.setStroke()
        path.stroke()
    }

    /// 하트잎 한 장. 밑점 (x, y), 크기 s, 기울기 ang(라디안, 반시계). 하트 곡선(16sin³t, 13cos t − 5cos 2t − 2cos 3t − cos 4t)을 쓴다.
    private func drawGogumaHeart(x: CGFloat, y: CGFloat, s: CGFloat, ang: CGFloat, color: NSColor) {
        let k = s / 30
        let ca = cos(ang), sa = sin(ang)
        let path = NSBezierPath()
        for i in 0..<60 {
            let t = Double(i) / 60 * 2 * Double.pi
            let hx = CGFloat(16 * pow(sin(t), 3)) * k
            let hy = CGFloat(13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t) + 17) * k
            let p = NSPoint(x: x + hx * ca - hy * sa, y: y + hx * sa + hy * ca)
            if i == 0 { path.move(to: p) } else { path.line(to: p) }
        }
        path.close()
        color.setFill()
        path.fill()
    }

    func drawGoguma(context: CGContext, centerX cx: CGFloat, bounceY: CGFloat, footOffset: CGFloat) {
        let body = bodyColor
        let foot = footColor
        let black = NSColor.black

        context.saveGState()
        context.translateBy(x: 0, y: bounceY)

        // === 발 ===
        foot.setFill()
        NSBezierPath(roundedRect: NSRect(x: cx - 11 + footOffset, y: 4, width: 8, height: 10), xRadius: 3, yRadius: 3).fill()
        NSBezierPath(roundedRect: NSRect(x: cx + 3 - footOffset, y: 4, width: 8, height: 10), xRadius: 3, yRadius: 3).fill()

        // === 몸 ===
        body.setFill()
        gogumaBodyPath(cx: cx).fill()

        // === 눈 (크게 찍는 장면에서는 감기도 하고, 고개를 숙이면 얼굴이 내려간다 — 감자와 같다) ===
        let faceDy = -face.bow * 5
        let eyeY: CGFloat = 34 + faceDy
        let leftEyeX = cx - 8, rightEyeX = cx + 2
        eyeWhite.setFill()
        if face.left == 0 { NSBezierPath(ovalIn: NSRect(x: leftEyeX, y: eyeY, width: 7, height: 8)).fill() }
        if face.right == 0 { NSBezierPath(ovalIn: NSRect(x: rightEyeX, y: eyeY, width: 7, height: 8)).fill() }
        pupilColor.setFill()
        let pupilDx: CGFloat
        switch state {
        case .walkingLeft: pupilDx = -1.5
        case .walkingRight: pupilDx = 1.5
        default: pupilDx = sin(Double(animationFrame) * 0.1) * 1
        }
        if face.left == 0 { NSBezierPath(ovalIn: NSRect(x: leftEyeX + 2 + pupilDx, y: eyeY + 2.5, width: 3.5, height: 3.5)).fill() }
        if face.right == 0 { NSBezierPath(ovalIn: NSRect(x: rightEyeX + 2 + pupilDx, y: eyeY + 2.5, width: 3.5, height: 3.5)).fill() }

        // === 껍질 주름 ===
        // 눈 위 하나만 둔다. 눈 아래에 가로 선을 두면 입처럼 읽힌다.
        let wrinkle = body.blended(withFraction: 0.22, of: black) ?? body
        gogumaLine([NSPoint(x: cx - 10, y: 45 + faceDy), NSPoint(x: cx - 0.5, y: 43.9 + faceDy), NSPoint(x: cx + 9, y: 45 + faceDy)], width: 1.2, color: wrinkle)

        // === 잔뿌리 자국 3개 ===
        let mark = body.blended(withFraction: 0.34, of: black) ?? body
        for (x, y, dx, dy) in [(cx + 12, CGFloat(41), CGFloat(2.5), CGFloat(0.8)),
                               (cx - 14, 23, 2.5, -0.6),
                               (cx + 9, 19.5, 2.2, 0.8)] {
            gogumaLine([NSPoint(x: x, y: y), NSPoint(x: x + dx, y: y + dy)], width: 1.0, color: mark)
        }

        // === 순: 줄기 + 하트잎 두 장 (잎은 더 기울어지는 쪽으로만 흔들려 쉬는 자세 맨 위가 늘지 않는다) ===
        gogumaLine([NSPoint(x: cx, y: 51.5), NSPoint(x: cx, y: 53.5)], width: 1.5, color: PetView.gogumaStem)
        let tilt = (62 + 2 + 2 * sin(Double(animationFrame) * 0.09)) * Double.pi / 180
        drawGogumaHeart(x: cx, y: 53, s: 10, ang: CGFloat(-tilt), color: PetView.gogumaLeaf)
        drawGogumaHeart(x: cx, y: 53, s: 10, ang: CGFloat(tilt), color: PetView.gogumaLeaf)

        // === 메인 펫: 안경 ===
        if petMode == .desktop {
            drawGlasses(centerX: cx, leftEyeX: leftEyeX, rightEyeX: rightEyeX, eyeY: eyeY, goguma: true)
        }
        if face.left > 0 { drawShutEye(eyeX: leftEyeX, eyeY: eyeY, pupilDx: pupilDx, shut: face.left) }   // 안경알에 흐려지지 않게 안경 다음에
        if face.right > 0 { drawShutEye(eyeX: rightEyeX, eyeY: eyeY, pupilDx: pupilDx, shut: face.right) }

        // === 작업 중: 순 둘레를 도는 노란 점 3개 ===
        if claudeStatus == .working {
            NSColor(red: 1.0, green: 0.85, blue: 0.3, alpha: 0.8).setFill()
            let phase = Double(animationFrame) * 0.15
            for i in 0..<3 {
                let angle = phase + Double(i) * (2.0 * .pi / 3.0)
                let x = cx + cos(angle) * 13 - 1.5
                let y = 58 + sin(angle) * 5 - 1.5
                NSBezierPath(ovalIn: NSRect(x: x, y: y, width: 3, height: 3)).fill()
            }
        }

        context.restoreGState()

        // === 작업시간 뱃지 (감자와 같은 위치: bodyX = cx-20, headTopY = bodyY+34) ===
        if showTimer && workingSeconds > 0 {
            let bodyY = 4 + 10 + bounceY
            drawTimeBadge(bodyX: cx - 20, headTopY: bodyY + 34, bounceY: bounceY)
        }

        // === 메인 펫: 흰 머그컵 (맨 앞) ===
        if petMode == .desktop {
            context.saveGState()
            context.translateBy(x: 0, y: bounceY)
            drawGogumaMug(cx: cx + 14, cy: 22)
            context.restoreGState()
        }
    }

    /// 흰 머그컵: 옅은 회색 테두리·흰 몸·오른쪽 그림자·손잡이·안쪽 커피·김 두 줄
    private func drawGogumaMug(cx: CGFloat, cy: CGFloat) {
        let gray = NSColor(calibratedRed: 178 / 255, green: 178 / 255, blue: 182 / 255, alpha: 1)
        let white = NSColor(calibratedRed: 250 / 255, green: 250 / 255, blue: 250 / 255, alpha: 1)
        let shade = NSColor(calibratedRed: 226 / 255, green: 226 / 255, blue: 230 / 255, alpha: 1)
        let handle = [NSPoint(x: cx + 9, y: cy + 7), NSPoint(x: cx + 11.8, y: cy + 6.8),
                      NSPoint(x: cx + 11.8, y: cy + 3.2), NSPoint(x: cx + 9, y: cy + 3)]

        gray.setFill()
        NSBezierPath(roundedRect: NSRect(x: cx - 0.8, y: cy - 0.8, width: 10.6, height: 11.6), xRadius: 2.4, yRadius: 2.4).fill()
        gogumaLine(handle, width: 2.5, color: gray)
        white.setFill()
        NSBezierPath(roundedRect: NSRect(x: cx, y: cy, width: 9, height: 10), xRadius: 2, yRadius: 2).fill()
        shade.setFill()
        NSBezierPath(roundedRect: NSRect(x: cx + 6.2, y: cy + 0.2, width: 2.6, height: 9.6), xRadius: 1.4, yRadius: 1.4).fill()
        gogumaLine(handle, width: 1.2, color: white)
        NSColor(red: 0.35, green: 0.20, blue: 0.10, alpha: 1).setFill()
        NSBezierPath(roundedRect: NSRect(x: cx + 1.2, y: cy + 7, width: 6.6, height: 2.6), xRadius: 1.2, yRadius: 1.2).fill()

        // 김: 감자 drawCoffee 처럼 animationFrame 으로 흔들린다. 흰 선 밑에 회색 후광.
        // 회색 후광은 밝은 바탕에서도 김이 보이게 한다
        let halo = NSColor(calibratedRed: 90 / 255, green: 90 / 255, blue: 100 / 255, alpha: 0.75)
        let haloWidth: CGFloat = 2.2
        for i in 0..<2 {
            let sx = cx + 3 + CGFloat(i) * 4
            let sy = cy + 11
            let phase = Double(animationFrame) * 0.12 + Double(i) * 1.5
            let path = NSBezierPath()
            path.lineCapStyle = .round
            path.move(to: NSPoint(x: sx, y: sy))
            path.curve(to: NSPoint(x: sx + sin(phase) * 2, y: sy + 7),
                       controlPoint1: NSPoint(x: sx + sin(phase) * 3, y: sy + 2),
                       controlPoint2: NSPoint(x: sx - sin(phase) * 3, y: sy + 5))
            halo.setStroke()
            path.lineWidth = haloWidth
            path.stroke()
            NSColor(white: 1.0, alpha: 0.96).setStroke()
            path.lineWidth = 1.0
            path.stroke()
        }
    }
}

// MARK: - 고구마 팔레트

extension PetColor {
    private static func goguma(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> PetColor {
        PetColor(
            body: NSColor(red: r, green: g, blue: b, alpha: 1.0),
            bodyDark: NSColor(red: r * 0.85, green: g * 0.85, blue: b * 0.85, alpha: 1.0),
            foot: NSColor(red: r * 0.76, green: g * 0.76, blue: b * 0.76, alpha: 1.0)
        )
    }

    /// 고구마 색 6종. 0번(자주)은 메인 펫이 쓰고, 세션 펫은 1번부터 고른다(감자 팔레트와 같은 규칙).
    static let gogumaPalette: [PetColor] = [
        goguma(0.60, 0.30, 0.52),  // 자주
        goguma(0.74, 0.30, 0.40),  // 붉은자주
        goguma(0.45, 0.30, 0.62),  // 진보라
        goguma(0.82, 0.46, 0.62),  // 분홍자주
        goguma(0.66, 0.36, 0.30),  // 적갈
        goguma(0.66, 0.50, 0.78),  // 연보라
    ]

    /// 펫 종류에 맞는 팔레트. 감자는 지금의 `palette` 그대로다.
    static func palette(for kind: PetKind) -> [PetColor] {
        switch kind {
        case .potato: return palette
        case .goguma: return gogumaPalette
        }
    }
}
