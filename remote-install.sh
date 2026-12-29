#!/bin/bash
set -e

BOLD='\033[1m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
NC='\033[0m'

REPO="https://github.com/devTheKiwi/ClaudePet.git"
TMP_DIR=$(mktemp -d)
APP_DIR="$HOME/Applications"
APP_BUNDLE="$APP_DIR/ClaudePet.app"

echo -e "${BOLD}"
echo '  ▐▛███▜▌    ClaudePet Installer'
echo ' ▝▜█████▛▘   Dock 위의 Claude 친구!'
echo '   ▘▘ ▝▝'
echo -e "${NC}"

# ---- 1. Prerequisites ----
echo -e "${BOLD}[1/4] 환경 확인...${NC}"

if ! xcode-select -p &> /dev/null; then
    echo -e "${YELLOW}  Xcode Command Line Tools 설치 중...${NC}"
    echo "  설치 팝업이 뜨면 '설치' 버튼을 눌러주세요!"
    xcode-select --install 2>/dev/null
    echo ""
    echo -e "${YELLOW}  설치가 완료될 때까지 기다리는 중...${NC}"
    until xcode-select -p &> /dev/null; do
        sleep 5
    done
    echo -e "${GREEN}  Xcode Command Line Tools 설치 완료!${NC}"
fi
echo -e "${GREEN}  Swift & Git OK${NC}"

# ---- 2. Clone & Build ----
echo -e "${BOLD}[2/5] 다운로드 중...${NC}"
git clone --depth 1 --quiet "$REPO" "$TMP_DIR/ClaudePet"
cd "$TMP_DIR/ClaudePet"
git fetch --tags --quiet 2>/dev/null
echo -e "${GREEN}  다운로드 완료!${NC}"

echo -e "${BOLD}[3/5] 빌드 중...${NC}"
BUILD_LOG=$(mktemp)
swift build -c release > "$BUILD_LOG" 2>&1 &
BUILD_PID=$!

# 프로그레스 표시
while kill -0 $BUILD_PID 2>/dev/null; do
    if [ -f "$BUILD_LOG" ]; then
        LAST=$(grep -o '\[[0-9]*/[0-9]*\]' "$BUILD_LOG" | tail -1)
        if [[ "$LAST" =~ \[([0-9]+)/([0-9]+)\] ]]; then
            current="${BASH_REMATCH[1]}"
            total="${BASH_REMATCH[2]}"
            pct=$((current * 100 / total))
            filled=$((pct / 5))
            empty=$((20 - filled))
            bar=$(printf '▓%.0s' $(seq 1 $filled 2>/dev/null))
            emp=$(printf '░%.0s' $(seq 1 $empty 2>/dev/null))
            printf "\r  ${bar}${emp} ${pct}%%"
        fi
    fi
    sleep 1
done

wait $BUILD_PID
BUILD_EXIT=$?

if [ $BUILD_EXIT -ne 0 ]; then
    printf "\n"
    echo -e "${RED}  빌드 실패! 에러:${NC}"
    cat "$BUILD_LOG"
    echo ""
    echo -e "${YELLOW}  'You have not agreed to the Xcode license agreements' 가 보이면 아래를 먼저 실행하세요:${NC}"
    echo "    sudo xcodebuild -license accept"
    rm -f "$BUILD_LOG"
    rm -rf "$TMP_DIR"
    exit 1
fi

printf "\r  ▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓ 100%%\n"
echo -e "${GREEN}  빌드 완료!${NC}"
rm -f "$BUILD_LOG"

# ---- 4. Create .app bundle ----
echo -e "${BOLD}[4/5] 앱 설치 중...${NC}"

# 버전: 원격 태그에서 직접 추출
# (--depth 1 shallow clone라 git describe가 실패 → 빈 버전이 박혀 '업데이트' 무한알림을 유발하던 버그)
APP_VERSION=$(git ls-remote --tags origin 2>/dev/null | sed -n 's#.*refs/tags/v\([0-9][0-9.]*\)$#\1#p' | sort -V | tail -1)
[ -z "$APP_VERSION" ] && APP_VERSION=$(git tag -l 'v*' 2>/dev/null | sort -V | tail -1 | sed 's/^v//')
[ -z "$APP_VERSION" ] && APP_VERSION="0.0.0"

# Swift 버전에 따라 바이너리 경로가 다름 (Swift 6.4+ 는 .build/out/Products/Release)
# → SwiftPM 에게 직접 묻고, 없으면 대소문자 무시 find.
# 기존 앱을 지우기 전에 찾아야, 실패해도 쓰던 앱이 빈 껍데기로 남지 않는다.
BINARY="$(swift build -c release --show-bin-path 2>/dev/null | tail -1)/ClaudePet"
[ -f "$BINARY" ] || BINARY=$(find .build -ipath "*/release/ClaudePet" -not -path "*.dSYM*" -type f | head -1)
if [ -z "$BINARY" ] || [ ! -f "$BINARY" ]; then
    echo -e "${RED}  빌드 바이너리를 찾을 수 없습니다. (기존 앱은 그대로 둡니다)${NC}"
    rm -rf "$TMP_DIR"
    exit 1
fi

mkdir -p "$APP_DIR"
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"
cp "$BINARY" "$APP_BUNDLE/Contents/MacOS/ClaudePet"

# 아이콘 (앱 아이콘 + 메뉴바 아이콘). 없어도 설치는 계속한다
cp Resources/AppIcon.icns Resources/MenuBarIcon.png "Resources/MenuBarIcon@2x.png" "$APP_BUNDLE/Contents/Resources/" 2>/dev/null || true

cat > "$APP_BUNDLE/Contents/Info.plist" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>ClaudePet</string>
    <key>CFBundleIdentifier</key>
    <string>com.claudepet.app</string>
    <key>CFBundleName</key>
    <string>ClaudePet</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleVersion</key>
    <string>${APP_VERSION}</string>
    <key>CFBundleShortVersionString</key>
    <string>${APP_VERSION}</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSAppleEventsUsageDescription</key>
    <string>펫을 더블클릭하면 그 세션이 열린 터미널 탭으로 이동해요. (Double-click a pet to jump to its session's terminal tab.)</string>
</dict>
</plist>
PLIST

echo -e "${GREEN}  $APP_BUNDLE 설치 완료!${NC}"

# ---- 5. 자동 시작 등록 ----
echo -e "${BOLD}[5/6] 자동 시작 등록...${NC}"

LAUNCH_AGENT_DIR="$HOME/Library/LaunchAgents"
LAUNCH_AGENT="$LAUNCH_AGENT_DIR/com.claudepet.app.plist"
mkdir -p "$LAUNCH_AGENT_DIR"

cat > "$LAUNCH_AGENT" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.claudepet.app</string>
    <key>ProgramArguments</key>
    <array>
        <string>open</string>
        <string>${APP_BUNDLE}</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
</dict>
</plist>
PLIST

echo -e "${GREEN}  PC 시작 시 자동 실행 등록 완료!${NC}"

# ---- 6. Cleanup & Launch ----
echo -e "${BOLD}[6/6] 정리 및 실행...${NC}"
rm -rf "$TMP_DIR"

echo ""
echo -e "${GREEN}============================================${NC}"
echo -e "${GREEN}  ClaudePet 설치 완료!${NC}"
echo -e "${GREEN}============================================${NC}"
echo ""
echo "  실행: open ~/Applications/ClaudePet.app"
echo "  종료: 메뉴바 펫 아이콘 > 종료"
echo "  PC 시작 시 자동 실행됩니다!"
echo ""

# ---- 언어 선택 ----
echo -e "${BOLD}언어를 선택하세요 / Choose language:${NC}"
echo "  1) 시스템 따름 (기본) / Follow system"
echo "  2) 한국어"
echo "  3) English"
LANG_CHOICE=""
printf "  선택 (1/2/3, 엔터=1): "
read -r LANG_CHOICE 2>/dev/null < /dev/tty || LANG_CHOICE=""
echo
case "$LANG_CHOICE" in
    2) defaults write com.claudepet.app claudepet_language -string "ko"; echo -e "${GREEN}  → 한국어${NC}" ;;
    3) defaults write com.claudepet.app claudepet_language -string "en"; echo -e "${GREEN}  → English${NC}" ;;
    *) defaults delete com.claudepet.app claudepet_language 2>/dev/null || true; echo -e "${GREEN}  → 시스템 언어 따름${NC}" ;;
esac
echo "  (나중에 펫 우클릭 → 언어 메뉴에서 바꿀 수 있어요)"

# ---- 글 쓰는 자리에서 투명해지기 (켜기/무시하기) ----
# 한 번 고르면 기억하고 다시 묻지 않는다. 권한 창은 앱이 켜질 때 띄운다 (CaretLocator.requestPermissionIfNeeded)
CARET_FADE=$(defaults read com.claudepet.app claudepet_caret_fade 2>/dev/null || true)
if [ -z "$CARET_FADE" ]; then
    echo ""
    echo -e "${BOLD}글 쓰는 줄을 펫이 가리면 투명해지게 할까요? / Fade pets that cover the line you're typing on?${NC}"
    echo "  손쉬운 사용 권한이 필요해요. 커서 위치만 보고, 쓴 글은 읽지 않아요."
    echo "  Needs the Accessibility permission. It only looks at where the caret is, never at your text."
    echo "  1) 켜기 / Turn on"
    echo "  2) 무시하기 (기본) / Ignore"
    printf "  선택 (1/2, 엔터=2): "
    if read -r CARET_CHOICE 2>/dev/null < /dev/tty; then
        if [ "$CARET_CHOICE" = "1" ]; then CARET_FADE=1; else CARET_FADE=0; fi
        defaults write com.claudepet.app claudepet_caret_fade -int "$CARET_FADE"
    fi
    echo
    if [ "$CARET_FADE" = "0" ]; then
        echo -e "${GREEN}  → 무시하기${NC} (나중에 펫 우클릭 → 펫 배치 메뉴에서 켤 수 있어요)"
    fi
fi
if [ "$CARET_FADE" = "1" ]; then
    echo -e "${GREEN}  → 글 쓰는 자리에서 투명해지기: 켜짐 / On${NC}"
    echo "  앱이 켜지고 권한 창이 뜨면 '시스템 설정 열기'를 누르고 ClaudePet을 켜 주세요. (업데이트할 때마다 다시 필요해요)"
    echo "  When the app asks, click \"Open System Settings\" and switch ClaudePet on. (Needed again after each update)"
fi

# 기존 실행 중인 ClaudePet 종료 (open은 이미 실행 중이면 새 빌드를 띄우지 않고
# 옛 프로세스만 활성화하므로, 재설치가 적용되려면 먼저 종료해야 함)
if pgrep -f "ClaudePet.app/Contents/MacOS/ClaudePet" > /dev/null 2>&1; then
    osascript -e 'quit app "ClaudePet"' 2>/dev/null || true
    pkill -f "ClaudePet.app/Contents/MacOS/ClaudePet" 2>/dev/null || true
    sleep 1
fi

open "$APP_BUNDLE"
echo -e "${GREEN}  ClaudePet이 시작되었습니다!${NC}"
echo "  첫 실행 시 Claude Code 연동 팝업이 뜹니다."
