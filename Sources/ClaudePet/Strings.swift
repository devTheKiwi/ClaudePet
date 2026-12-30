import Foundation
import ClaudePetCore

/// 시스템 언어 감지 기반 한/영 자동 전환
struct L10n {
    /// 사용자가 직접 고른 언어("ko"/"en"). 없으면 nil("system" 취급 → 자동 감지).
    static var languageOverride: String? {
        let v = UserDefaults.standard.string(forKey: "claudepet_language")
        return (v == "ko" || v == "en") ? v : nil
    }

    /// 사용자가 우클릭 메뉴/설치 시 언어를 골랐으면 그걸 따르고, 아니면 시스템 언어를 자동 감지한다.
    /// 접근할 때마다 다시 평가하므로(computed var) 로그인 직후 자동실행 시점에 영어로
    /// 오판된 값이 프로세스 내내 박제되던 문제도 함께 해결됨.
    static var isKorean: Bool {
        switch languageOverride {
        case "ko": return true
        case "en": return false
        default: return (Locale.preferredLanguages.first ?? "en").hasPrefix("ko")
        }
    }

    // MARK: - 인사

    static var greeting: String { isKorean ? "안녕! 나는 Claude Pet이야!" : "Hi! I'm Claude Pet!" }

    // MARK: - 상태 변경

    static var workStarted: String { isKorean ? "작업 시작!" : "Work started!" }
    static var workDone: String { isKorean ? "작업 완료!" : "Work done!" }
    static var permissionNeeded: String { isKorean ? "⚠️ 권한이 필요해! 확인해줘!" : "⚠️ Permission needed! Check terminal!" }
    static var sessionConnected: String { isKorean ? "연결됨!" : "Connected!" }
    static var desktopHello: String { isKorean ? "Claude Desktop 왔다! 반가워!" : "Claude Desktop is here! Hi!" }
    static let desktopBye: (String) -> String = { time in
        isKorean ? "\(time) 사용했어! 수고했어~" : "Used \(time)! Good work~"
    }
    static var bye: String { isKorean ? "바이바이~" : "Bye bye~" }

    // MARK: - 연말 선물과 새해 복주머니 (2026 → 2027)

    static var giftLabel: String { isKorean ? "눌러 봐!" : "Open me!" }
    static var yearEndGreeting: String { isKorean ? "올 한 해 수고 많았어!" : "Great work this year!" }
    static var yearEndWish: String { isKorean ? "내년에도 잘 부탁해!" : "Let's do it again next year!" }
    static var menuGiftReplay: String { isKorean ? "🎁 선물 다시 보기" : "🎁 Open the gift again" }
    static var newYearGreeting: String { isKorean ? "새해 복 많이 받아!" : "Happy New Year!" }
    static var newYearWish: String { isKorean ? "올해도 잘 부탁해!" : "Let's have a great year!" }
    static var menuSunriseReplay: String { isKorean ? "🌅 해돋이 다시 보기" : "🌅 Watch the sunrise again" }

    // MARK: - 도구별 알림

    static func toolMessage(for tool: String) -> String {
        switch tool.lowercased() {
        case "bash": return isKorean ? "명령어 실행 중..." : "Running command..."
        case "read": return isKorean ? "파일 읽는 중..." : "Reading file..."
        case "edit": return isKorean ? "코드 수정 중..." : "Editing code..."
        case "write": return isKorean ? "파일 작성 중..." : "Writing file..."
        case "grep": return isKorean ? "코드 검색 중..." : "Searching code..."
        case "glob": return isKorean ? "파일 찾는 중..." : "Finding files..."
        case "agent": return isKorean ? "에이전트 작업 중..." : "Agent working..."
        case "webcrawl", "webfetch", "websearch": return isKorean ? "웹 검색 중..." : "Searching web..."
        case "notebookedit": return isKorean ? "노트북 수정 중..." : "Editing notebook..."
        case let t where t.contains("task"): return isKorean ? "작업 관리 중..." : "Managing tasks..."
        case let t where t.contains("mcp"): return isKorean ? "플러그인 실행 중..." : "Running plugin..."
        default: return isKorean ? "작업 중..." : "Working..."
        }
    }

    // MARK: - 클릭 메시지

    static var clickWorking: [String] {
        isKorean
            ? ["지금 열심히 일하는 중!", "잠깐만, 거의 다 됐어!", "Claude가 코드 작성 중~"]
            : ["Working hard right now!", "Almost done, wait!", "Claude is coding~"]
    }

    static var clickPermission: [String] {
        isKorean
            ? ["권한 승인이 필요해! 터미널 확인해줘!", "나 좀 도와줘~ 권한이 필요해!"]
            : ["Permission needed! Check terminal!", "Help me~ I need permission!"]
    }

    static var clickIdle: [String] {
        isKorean
            ? ["뭐~ 심심해?", "나 건드리지 마~ 간지러워!", "놀아줄 거야?", "왜왜왜~ 뭐 필요해?"]
            : ["Bored?", "Don't poke me~ ticklish!", "Wanna play?", "What do you need?"]
    }

    static var clickNotRunning: [String] {
        isKorean
            ? ["Claude Code가 꺼져있어~", "나 혼자 심심해..."]
            : ["Claude Code is off~", "I'm lonely..."]
    }

    static var doubleClick: String { isKorean ? "우왕! 신난다~!" : "Woah! So fun~!" }

    // MARK: - 랜덤 말걸기

    static var idleMessages: [String] {
        isKorean
            ? ["오늘 코딩 많이 했어?", "잠깐 스트레칭 하는 건 어때?", "커피 한잔 어때요~",
               "버그 없는 하루 되길!", "git commit 했어?", "오늘도 화이팅!",
               "난 여기서 지켜보고 있을게~", "세미콜론 빼먹지 않았지?",
               "물 한 잔 마시고 와~ 💧", "눈도 잠깐 쉬어주자 👀", "오늘 목표 절반은 했어?",
               "막히면 잠깐 산책 어때?", "넌 충분히 잘하고 있어 :)", "테스트 돌려보는 거 잊지 마!",
               "어깨 쫙 펴고 자세 바르게~", "가끔은 쉬어도 괜찮아~"]
            : ["Done much coding today?", "How about a stretch?", "Coffee break?",
               "Bug-free day!", "Did you git commit?", "You got this!",
               "I'm watching over you~", "Didn't forget a semicolon?",
               "Go grab some water~ 💧", "Rest your eyes for a sec 👀", "Halfway to today's goal?",
               "Stuck? Take a short walk!", "You're doing great :)", "Don't forget to run tests!",
               "Sit up straight~ shoulders back!", "It's okay to take a break~"]
    }

    static var workingMessages: [String] {
        isKorean
            ? ["열심히 작업 중이야!", "잘 되고 있어!", "곧 끝날 거야!",
               "집중 모드 ON! 🔥", "타닥타닥... 코드 나간다~", "이번엔 한 번에 돼라~ 🙏",
               "버그야 비켜! 🐛", "조금만 더, 거의 다 왔어!"]
            : ["Working hard!", "Going well!", "Almost done!",
               "Focus mode ON! 🔥", "Tap tap... code incoming~", "Please work first try~ 🙏",
               "Move over, bugs! 🐛", "Just a bit more, almost there!"]
    }

    // MARK: - 에디션 멘트 (스킨별)

    static var summerMessages: [String] {
        isKorean
            ? ["물놀이 가고 싶다~ 🏖️", "오늘 완전 여름 날씨야! ☀️", "튜브 타고 둥둥~ 🛟",
               "아이스크림 먹고 싶어 🍦", "수박 한 입 어때? 🍉", "선크림 꼭 발라~ 🧴",
               "바다 보러 가고 싶다 🌊", "더우니까 물 많이 마셔! 💧"]
            : ["I wanna go swimming~ 🏖️", "Total summer weather! ☀️", "Floating on my tube~ 🛟",
               "I want ice cream 🍦", "Watermelon, anyone? 🍉", "Don't forget sunscreen~ 🧴",
               "I miss the beach 🌊", "Stay hydrated, it's hot! 💧"]
    }

    static var autumnMessages: [String] {
        isKorean
            ? ["머리에 단풍잎 앉았어~ 🍁", "낙엽 바스락바스락~ 🍂", "목도리 두르니까 포근해 🧣",
               "군고구마 먹고 싶다... 🍠", "하늘 높고... 나는 살찌고 🍽️", "어젯밤 보름달 봤어? 🌕",
               "찬바람 분다, 겉옷 챙겨! 🧥", "나 가을 타나 봐~ 🍂",
               "선선하니까 코딩 잘된다~ 💻", "낙엽 좀 봐! 우리 색깔 비슷해~ 🍂",
               "해가 빨리 지네... 벌써 깜깜해 🌇", "독서의 계절이래~ 근데 졸려 📖"]
            : ["A maple leaf landed on my head~ 🍁", "Crunch, crunch — leaf piles! 🍂", "This scarf is so cozy 🧣",
               "I could go for a roasted sweet potato... 🍠", "Sweater weather, snack weather 🍽️", "Did you see the full moon? 🌕",
               "Cold wind! Grab a jacket 🧥", "Autumn's making me sentimental~ 🍂",
               "Crisp air — great coding weather~ 💻", "Look at the leaves! Same color as me~ 🍂",
               "The sun sets so early now... 🌇", "They say it's reading season~ but I'm sleepy 📖"]
    }

    static var winterMessages: [String] {
        isKorean
            ? ["눈 온다~! ❄️", "루돌프 사슴 코는~ 🎵🦌", "목도리 꽁꽁 둘렀어 🧣",
               "손 시려~ 핫팩 있어? 🧤", "이불 밖은 위험해... 🛏️", "붕어빵 먹고 싶다... 🐟",
               "귤 까 먹으면서 코딩하자 🍊", "따끈한 코코아 한 잔 어때? ☕",
               "눈사람 만들러 갈래? ⛄", "길 미끄러우니까 조심해! 🧊",
               "호~ 입김이 하얗게 나와 💨", "감기 조심해! 따뜻하게 입어~ 🤧",
               "군고구마 냄새 난다~ 🍠", "호빵 반 나눠 먹을래? 🥟",
               "눈 위에 발자국 콕콕 👣", "크리스마스 트리 꾸미러 갈래? 🎄"]
            : ["It's snowing~! ❄️", "Rudolph the red-nosed reindeer~ 🎵🦌", "All bundled up in my scarf 🧣",
               "My hands are freezing~ got a hand warmer? 🧤", "Leaving the blanket is dangerous... 🛏️", "Craving warm fish-shaped bread... 🐟",
               "Tangerines + code = perfect winter 🍊", "How about a cup of hot cocoa? ☕",
               "Let's go make a snowman! ⛄", "Careful, it's icy out there! 🧊",
               "Hoo~ I can see my breath 💨", "Don't catch a cold! Bundle up~ 🤧",
               "I smell roasted sweet potatoes~ 🍠", "Want half of my steamed bun? 🥟",
               "Little footprints in the snow 👣", "Want to decorate the Christmas tree? 🎄"]
    }

    /// 겨울 에디션에서 펫 모습마다 따로 하는 말 — 데스크톱 펫은 루돌프, 세션 펫은 쓰고 있는 모자
    static func winterLookMessages(desktop: Bool, hat: WinterHat) -> [String] {
        if desktop {
            return isKorean
                ? ["내 코 반짝이는 거 봤어? ✨", "썰매 끌기 전에 커피 한 잔 ☕", "코가 빨간 건 추워서 그런 거야~"]
                : ["Did you see my nose glow? ✨", "Coffee first, then the sleigh ☕", "My nose is red because it's cold~"]
        }
        switch hat {
        case .santa:
            return isKorean
                ? ["산타 모자 잘 어울려? 🎅", "착한 코드 짜면 선물 받는대 🎁", "모자 방울이 자꾸 달랑달랑~"]
                : ["Does my Santa hat suit me? 🎅", "Write nice code and you get presents 🎁", "My hat's pom-pom keeps bobbing~"]
        case .earmuffs:
            return isKorean
                ? ["뭐라고? 귀도리 때문에 잘 안 들려~ 🙉", "이거 헤드폰 아니고 귀도리야! 🎧", "귀가 포근포근~ ☁️"]
                : ["What? Can't hear you with my earmuffs on~ 🙉", "These aren't headphones, they're earmuffs! 🎧", "My ears are so cozy~ ☁️"]
        }
    }

    static var springMessages: [String] {
        isKorean
            ? ["벚꽃이 예쁘다~ 🌸", "봄바람 살랑살랑~ 🍃", "꽃놀이 가고 싶다!",
               "새싹이 쏙 돋았어 🌱", "봄이라 그런가 나른해~", "꽃가루 조심해! 🤧"]
            : ["Cherry blossoms are pretty~ 🌸", "Spring breeze~ 🍃", "Let's go see the flowers!",
               "A little sprout popped up 🌱", "Spring makes me sleepy~", "Watch out for pollen! 🤧"]
    }

    // MARK: - 모델 멘트

    static func modelReactions(_ name: String) -> [String] {
        return isKorean
            ? ["난 \(name)이야, 최고지!", "난 \(name)! 멋지지?", "난 \(name), 잘 부탁해!",
               "\(name) 등장! 반가워~", "난 \(name)이야, 믿고 맡겨!"]
            : ["I'm \(name), the best!", "I'm \(name)! Cool right?", "I'm \(name), nice to meet you!",
               "\(name) is here!", "I'm \(name), trust me!"]
    }

    // MARK: - 토큰 마일스톤

    static var tokenMilestones: [(Int, String)] {
        isKorean
            ? [(10, "오늘 10K 토큰 사용!"), (50, "오늘 50K 돌파!"),
               (100, "오늘 100K! 열심히 일하는 중!"), (200, "오늘 200K...많이 썼다!"),
               (500, "오늘 500K!! 대작업이었구나!"), (1000, "오늘 1M!!! 역대급이야!")]
            : [(10, "10K tokens today!"), (50, "50K reached!"),
               (100, "100K! Working hard!"), (200, "200K... that's a lot!"),
               (500, "500K!! Big project!"), (1000, "1M!!! That's legendary!")]
    }

    // MARK: - Desktop 시간 알림

    static func desktopTimeAlert(_ mins: Int) -> [String] {
        return isKorean
            ? ["\(mins)분 지났어!", "\(mins)분이야! 스트레칭 어때?", "벌써 \(mins)분! 물 한잔 마셔!"]
            : ["\(mins) min passed!", "\(mins) min! How about a stretch?", "\(mins) min already! Drink some water!"]
    }

    // MARK: - 스킨

    static var skinBasic: String { isKorean ? "기본" : "Basic" }
    static var skinSpring: String { isKorean ? "봄 에디션 🌸" : "Spring 🌸" }
    static var skinSummer: String { isKorean ? "여름 에디션 🍉" : "Summer 🍉" }
    static var skinAutumn: String { isKorean ? "가을 에디션 🍁" : "Autumn 🍁" }
    static var skinWinter: String { isKorean ? "겨울 에디션 ❄️" : "Winter ❄️" }
    static let skinChanged: (PetSkinType) -> String = { skin in
        switch skin {
        case .spring: return isKorean ? "봄이 왔어! 🌸" : "Spring is here! 🌸"
        case .summer: return isKorean ? "여름이다! 물놀이 가자~ 🍉" : "Summer time! Let's splash~ 🍉"
        case .autumn: return isKorean ? "가을이다! 단풍 보러 가자~ 🍁" : "Autumn is here! Let's see the leaves~ 🍁"
        case .winter: return isKorean ? "겨울이다! 눈사람 만들러 가자~ ❄️" : "Winter is here! Let's make a snowman~ ❄️"
        case .basic: return isKorean ? "기본 스킨으로 돌아왔어!" : "Back to default skin!"
        }
    }
    static var skinPotatoOnly: String { isKorean ? "계절 옷은 감자만 입어! 🥔" : "Only potatoes dress up for the season! 🥔" }

    // MARK: - 우클릭 메뉴

    static var menuWorking: String { isKorean ? "🔵 작업 중" : "🔵 Working" }
    static var menuPermission: String { isKorean ? "🟡 권한 대기" : "🟡 Permission" }
    static var menuIdle: String { isKorean ? "🟢 대기 중" : "🟢 Idle" }
    static var menuOff: String { isKorean ? "⚫ 꺼짐" : "⚫ Off" }
    static var menuWorkTime: String { isKorean ? "작업시간 표시" : "Show work time" }
    static var menuSkin: String { isKorean ? "스킨" : "Skins" }
    static var menuPetShape: String { isKorean ? "펫 모양" : "Pet shape" }
    static var menuAgents: String { isKorean ? "에이전트" : "Agents" }
    static var codexOn: String { isKorean ? "Codex 세션도 보여 줄게! (Codex 는 반대 모양이야)" : "I'll show Codex sessions too! (Codex gets the other shape)" }
    static var codexOff: String { isKorean ? "Codex 세션은 이제 안 보여 줄게!" : "Codex sessions are hidden now!" }
    static var petShapePotato: String { isKorean ? "🥔 감자" : "🥔 Potato" }
    static var petShapeGoguma: String { isKorean ? "🍠 고구마" : "🍠 Sweet potato" }
    static let petShapeChanged: (PetShape) -> String = { shape in
        switch shape {
        case .potato: return isKorean ? "감자로 돌아왔어! 🥔" : "Back to potato! 🥔"
        case .goguma: return isKorean ? "고구마가 됐어! 🍠" : "I'm a sweet potato now! 🍠"
        }
    }
    static var menuUpdate: String { isKorean ? "업데이트!" : "Update!" }
    static var menuQuit: String { isKorean ? "종료" : "Quit" }

    // MARK: - 언어 선택

    static var menuLanguage: String { isKorean ? "언어" : "Language" }
    static var langSystem: String { isKorean ? "시스템 따름" : "Follow System" }
    static let langKorean: String = "한국어"
    static let langEnglish: String = "English"
    static var languageChanged: String { isKorean ? "한국어로 바꿨어! 🇰🇷" : "Switched to English! 🇺🇸" }
    static let menuTodayWork: (String) -> String = { time in
        isKorean ? "📊 오늘 총 작업: \(time)" : "📊 Today: \(time)"
    }

    // MARK: - 펫 배치

    static var menuPlacement: String { isKorean ? "펫 배치" : "Pet placement" }
    static var menuPetScreen: String { isKorean ? "펫이 지낼 화면" : "Pet screen" }
    static var screenDock: String { isKorean ? "Dock 있는 화면 (자동)" : "Screen with the Dock (auto)" }
    static var screenFollow: String { isKorean ? "지금 작업 중인 화면 따라가기" : "Follow the active screen" }
    static var menuHoverFade: String { isKorean ? "가까이 가면 투명해지기 (⌥ 누르고 클릭)" : "Fade when the cursor is near (⌥-click)" }
    static var menuCaretFade: String { isKorean ? "글 쓰는 자리에서 투명해지기 (손쉬운 사용 권한 필요)" : "Fade over the text being typed (needs Accessibility)" }
    static var menuGather: String { isKorean ? "세션 많으면 구석에 모여 있기 (3마리 이상)" : "Gather in a corner (3+ pets)" }

    // MARK: - 쉬는 펫 숨기기

    static var menuIdleHide: String { isKorean ? "쉬는 펫 숨기기" : "Hide idle pets" }
    /// 15 → "15분", 60 → "1시간", 기본값엔 "(기본)"
    static func idleHideOption(_ minutes: Int, isDefault: Bool) -> String {
        let text: String
        if minutes % 60 == 0 {
            let hours = minutes / 60
            text = isKorean ? "\(hours)시간" : "\(hours) hour\(hours == 1 ? "" : "s")"
        } else {
            text = isKorean ? "\(minutes)분" : "\(minutes) min"
        }
        guard isDefault else { return text }
        return isKorean ? "\(text) (기본)" : "\(text) (default)"
    }

    // MARK: - 세션 창으로 가기 (더블클릭)

    static var menuJump: String { isKorean ? "이 세션 창으로 가기 (더블클릭)" : "Go to this session (double-click)" }
    static var menuOpenCodex: String { isKorean ? "Codex 열기 (더블클릭)" : "Open Codex (double-click)" }
    static var menuOpenDesktop: String { isKorean ? "Claude Desktop 열기 (더블클릭)" : "Open Claude Desktop (double-click)" }
    static var jumpAppOnly: String { isKorean ? "앱은 열었는데 탭까지는 못 찾았어!" : "Opened the app, but couldn't find the tab!" }
    static var jumpNeedsPermission: String {
        isKorean ? "터미널 제어를 허용해줘!\n설정 → 개인정보 보호 및 보안 → 자동화" : "Allow terminal control!\nSettings → Privacy & Security → Automation"
    }
    static var jumpClosed: String { isKorean ? "이 세션 창은 닫혔나 봐!" : "This session's window seems closed!" }
    static var jumpOldHook: String {
        isKorean ? "업데이트 전에 켠 세션이라 아직 몰라!\n한 번 말 걸어주면 기억할게 🥰" : "This session started before the update.\nTalk to it once and I'll remember! 🥰"
    }
    static var jumpNotFound: String { isKorean ? "어디서 켠 세션인지 모르겠어 🥲" : "Not sure where this session runs 🥲" }

    // MARK: - 업데이트

    static let updateAvailable: (String) -> String = { ver in
        isKorean ? "새 버전 v\(ver) 나왔어! 우클릭→업데이트!" : "New v\(ver) available! Right-click→Update!"
    }
    static let updateLatest: (String) -> String = { ver in
        isKorean ? "최신 버전이에요! (v\(ver))" : "You're up to date! (v\(ver))"
    }
    static let whatsNew: (String) -> String = { ver in
        isKorean ? "v\(ver) 새 소식! 🎉" : "What's new in v\(ver)! 🎉"
    }
    static var updateStarted: String { isKorean ? "업데이트 시작! 터미널을 확인해줘!" : "Updating! Check terminal!" }
    static var updateChecking: String { isKorean ? "업데이트 확인 중..." : "Checking updates..." }
}
