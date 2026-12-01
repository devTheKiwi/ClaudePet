import Cocoa

class SpeechBubbleWindow: NSWindow {
    private let label: NSTextField
    private let bubbleView: SpeechBubbleView
    private var dismissTimer: Timer?
    /// show() 할 때마다 1씩 증가 — 사라지는 애니메이션 도중 새 말이 시작됐는지 판별용
    private var showCount = 0

    /// 커서가 다가오면 펫과 함께 반투명 (AppDelegate.updateHoverFade). 클릭은 원래 통과한다.
    var hoverFaded = false {
        didSet {
            guard hoverFaded != oldValue, isVisible, alphaValue > 0.05 else { return }
            animator().alphaValue = hoverFaded ? PetWindow.fadedAlpha : 1.0
        }
    }

    init() {
        let size = NSSize(width: 240, height: 60)
        label = NSTextField(labelWithString: "")
        bubbleView = SpeechBubbleView(frame: NSRect(origin: .zero, size: size))

        super.init(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )

        self.isOpaque = false
        self.backgroundColor = .clear
        self.level = .floating
        self.hasShadow = false
        self.ignoresMouseEvents = true
        self.collectionBehavior = [.canJoinAllSpaces, .stationary]

        // 말풍선 뷰 설정
        self.contentView = bubbleView

        // 텍스트 레이블
        label.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        label.textColor = NSColor(red: 0.2, green: 0.2, blue: 0.2, alpha: 1.0)
        label.alignment = .center
        label.backgroundColor = .clear
        label.isBezeled = false
        label.isEditable = false
        label.maximumNumberOfLines = 2
        label.lineBreakMode = .byWordWrapping
        label.translatesAutoresizingMaskIntoConstraints = false

        bubbleView.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: bubbleView.leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: bubbleView.trailingAnchor, constant: -12),
            label.centerYAnchor.constraint(equalTo: bubbleView.centerYAnchor, constant: -4),
        ])
    }

    func show(text: String, at point: NSPoint, persistent: Bool = false, duration: TimeInterval = 4.0) {
        dismissTimer?.invalidate()
        showCount += 1

        // 현재 스킨 적용
        if let saved = UserDefaults.standard.string(forKey: "claudepet_skin"),
           let skinType = PetSkinType(rawValue: saved) {
            bubbleView.skin = skinType
        } else {
            bubbleView.skin = .basic
        }

        label.stringValue = text

        // 텍스트 크기에 맞게 윈도우 리사이즈
        let maxWidth: CGFloat = 260
        let textSize = (text as NSString).boundingRect(
            with: NSSize(width: maxWidth - 24, height: 100),
            options: [.usesLineFragmentOrigin],
            attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .medium)]
        )

        let bubbleWidth = max(textSize.width + 32, 80)
        let bubbleHeight = max(textSize.height + 28, 44)

        let windowSize = NSSize(width: bubbleWidth, height: bubbleHeight + 10) // +10 for tail
        let windowOrigin = NSPoint(x: point.x - windowSize.width / 2, y: point.y)

        // 화면 경계 체크 (펫이 지내는 화면 기준)
        var finalOrigin = windowOrigin
        if let screen = PetPlacement.screen {
            let visibleFrame = screen.visibleFrame
            if finalOrigin.x < visibleFrame.origin.x {
                finalOrigin.x = visibleFrame.origin.x
            }
            if finalOrigin.x + windowSize.width > visibleFrame.maxX {
                finalOrigin.x = visibleFrame.maxX - windowSize.width
            }
        }

        setFrame(NSRect(origin: finalOrigin, size: windowSize), display: true)
        bubbleView.frame = NSRect(origin: .zero, size: windowSize)
        bubbleView.needsDisplay = true

        // 페이드인
        self.alphaValue = 0
        self.orderFront(nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            self.animator().alphaValue = self.hoverFaded ? PetWindow.fadedAlpha : 1.0
        }

        // persistent가 아닌 경우만 자동 사라짐
        if !persistent {
            dismissTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { [weak self] _ in
                self?.dismiss()
            }
        }
    }

    func updatePosition(to point: NSPoint) {
        var origin = NSPoint(x: point.x - frame.width / 2, y: point.y)
        if let screen = PetPlacement.screen {
            let visibleFrame = screen.visibleFrame
            if origin.x < visibleFrame.origin.x { origin.x = visibleFrame.origin.x }
            if origin.x + frame.width > visibleFrame.maxX { origin.x = visibleFrame.maxX - frame.width }
        }
        setFrameOrigin(origin)
    }

    func forceDismiss() {
        dismissTimer?.invalidate()
        dismiss()
    }

    private func dismiss() {
        let shownAt = showCount
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.5
            self.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            // 사라지는 동안 새 말풍선이 떴으면 그건 숨기지 않는다 (예전엔 방금 띄운 말까지 같이 사라졌음)
            guard let self = self, self.showCount == shownAt else { return }
            self.orderOut(nil)
        })
    }
}

// MARK: - Speech Bubble View (말풍선 그리기)

class SpeechBubbleView: NSView {
    var skin: PetSkinType = .basic

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(bounds)

        let tailHeight: CGFloat = 8
        let bubbleRect = NSRect(
            x: 2,
            y: tailHeight + 2,
            width: bounds.width - 4,
            height: bounds.height - tailHeight - 4
        )

        // 스킨별 색상
        let bgColor: NSColor
        let borderColor: NSColor
        let tailColor: NSColor

        if skin == .spring {
            bgColor = NSColor(red: 1.0, green: 0.95, blue: 0.96, alpha: 1.0)     // 연한 핑크
            borderColor = NSColor(red: 0.95, green: 0.75, blue: 0.80, alpha: 1.0) // 핑크 테두리
            tailColor = bgColor
        } else if skin == .summer {
            bgColor = NSColor(red: 0.922, green: 0.973, blue: 1.0, alpha: 1.0)   // 연한 아쿠아
            borderColor = NSColor(red: 0.698, green: 0.878, blue: 0.969, alpha: 1.0)
            tailColor = bgColor
        } else if skin == .autumn {
            bgColor = NSColor(red: 1.0, green: 0.97, blue: 0.90, alpha: 1.0)      // 연한 앰버
            borderColor = NSColor(red: 0.91, green: 0.76, blue: 0.51, alpha: 1.0) // 앰버 테두리
            tailColor = bgColor
        } else if skin == .winter {
            bgColor = NSColor(red: 0.902, green: 0.929, blue: 1.0, alpha: 1.0)   // 눈빛 파스텔 블루 (여름 아쿠아보다 보랏빛 쪽)
            borderColor = NSColor(red: 0.706, green: 0.761, blue: 0.933, alpha: 1.0) // 얼음 테두리
            tailColor = bgColor
        } else {
            bgColor = NSColor.white
            borderColor = NSColor(white: 0.85, alpha: 1.0)
            tailColor = NSColor.white
        }

        // 말풍선 배경 (그림자)
        let shadowColor = NSColor(white: 0, alpha: 0.12)
        shadowColor.setFill()
        let shadowPath = NSBezierPath(
            roundedRect: bubbleRect.offsetBy(dx: 0, dy: -1),
            xRadius: 12, yRadius: 12
        )
        shadowPath.fill()

        // 말풍선 배경
        bgColor.setFill()
        let bubblePath = NSBezierPath(roundedRect: bubbleRect, xRadius: 12, yRadius: 12)
        bubblePath.fill()

        // 말풍선 테두리
        borderColor.setStroke()
        bubblePath.lineWidth = 1.0
        bubblePath.stroke()

        // 꼬리 (삼각형)
        let tailPath = NSBezierPath()
        let tailCenterX = bounds.midX
        tailPath.move(to: NSPoint(x: tailCenterX - 6, y: tailHeight + 2))
        tailPath.line(to: NSPoint(x: tailCenterX, y: 0))
        tailPath.line(to: NSPoint(x: tailCenterX + 6, y: tailHeight + 2))
        tailPath.close()

        tailColor.setFill()
        tailPath.fill()

        // 꼬리 테두리 (양쪽 선만)
        borderColor.setStroke()
        let tailStroke = NSBezierPath()
        tailStroke.move(to: NSPoint(x: tailCenterX - 6, y: tailHeight + 2))
        tailStroke.line(to: NSPoint(x: tailCenterX, y: 0))
        tailStroke.line(to: NSPoint(x: tailCenterX + 6, y: tailHeight + 2))
        tailStroke.lineWidth = 1.0
        tailStroke.stroke()
    }
}
