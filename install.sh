#!/bin/bash
set -e

# ============================================
#  ClaudePet Installer
#  Dock 위를 돌아다니는 Claude 캐릭터!
# ============================================

BOLD='\033[1m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
NC='\033[0m'

APP_NAME="ClaudePet"
APP_DIR="$HOME/Applications"
APP_BUNDLE="$APP_DIR/$APP_NAME.app"
HOOK_DIR="$HOME/.claude/hooks"
SETTINGS_FILE="$HOME/.claude/settings.json"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

echo -e "${BOLD}"
echo '  ▐▛███▜▌    ClaudePet Installer'
echo ' ▝▜█████▛▘   Dock 위의 Claude 친구!'
echo '   ▘▘ ▝▝'
echo -e "${NC}"

# ---- 1. Prerequisites ----
echo -e "${BOLD}[1/5] 환경 확인...${NC}"

if ! command -v swift &> /dev/null; then
    echo -e "${RED}Swift가 설치되어 있지 않습니다.${NC}"
    echo "  Xcode Command Line Tools를 먼저 설치해주세요:"
    echo "  xcode-select --install"
    echo ""
    echo "  설치 후 다시 ./install.sh 를 실행해주세요."
    exit 1
fi

if ! command -v claude &> /dev/null; then
    echo -e "${YELLOW}경고: Claude Code CLI가 감지되지 않았습니다.${NC}"
    echo "  ClaudePet은 Claude Code 없이도 실행 가능하지만, 연동 기능이 제한됩니다."
fi

echo -e "${GREEN}  Swift $(swift --version 2>&1 | head -1 | grep -o 'version [0-9.]*')${NC}"

# ---- 2. Build ----
echo -e "${BOLD}[2/5] 빌드 중...${NC}"
cd "$SCRIPT_DIR"
BUILD_LOG=$(mktemp)
if ! swift build -c release > "$BUILD_LOG" 2>&1; then
    echo -e "${RED}  빌드 실패! 에러 내용:${NC}"
    cat "$BUILD_LOG"
    rm -f "$BUILD_LOG"
    echo ""
    echo -e "${YELLOW}  'You have not agreed to the Xcode license agreements' 가 보이면 아래를 먼저 실행하세요:${NC}"
    echo "    sudo xcodebuild -license accept"
    echo "  그 후 다시 ./install.sh 를 실행해주세요."
    exit 1
fi
rm -f "$BUILD_LOG"
echo -e "${GREEN}  빌드 완료!${NC}"

# ---- 3. Create .app bundle ----
echo -e "${BOLD}[3/5] .app 번들 생성...${NC}"

# Swift 버전에 따라 바이너리 경로가 다름 (Swift 6.4+ 는 .build/out/Products/Release)
# → SwiftPM 에게 직접 묻고, 없으면 대소문자 무시 find.
# 기존 앱을 지우기 전에 찾아야, 실패해도 쓰던 앱이 빈 껍데기로 남지 않는다.
BINARY="$(swift build -c release --show-bin-path 2>/dev/null | tail -1)/$APP_NAME"
[ -f "$BINARY" ] || BINARY=$(find .build -ipath "*/release/$APP_NAME" -not -path "*.dSYM*" -type f | head -1)
if [ -z "$BINARY" ] || [ ! -f "$BINARY" ]; then
    echo -e "${RED}  빌드 바이너리를 찾을 수 없습니다. (기존 앱은 그대로 둡니다)${NC}"
    exit 1
fi

mkdir -p "$APP_DIR"
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

# Binary 복사
cp "$BINARY" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"

# 아이콘 (앱 아이콘 + 메뉴바 아이콘). 없어도 설치는 계속한다
cp Resources/AppIcon.icns Resources/MenuBarIcon.png "Resources/MenuBarIcon@2x.png" "$APP_BUNDLE/Contents/Resources/" 2>/dev/null || true

# 버전: git 태그에서 자동 추출 (설치본 버전을 GitHub 최신 릴리스와 일치 → '업데이트' 무한알림 방지)
APP_VERSION=$(git tag -l 'v*' 2>/dev/null | sort -V | tail -1 | sed 's/^v//')
[ -z "$APP_VERSION" ] && APP_VERSION=$(git ls-remote --tags origin 2>/dev/null | sed -n 's#.*refs/tags/v\([0-9][0-9.]*\)$#\1#p' | sort -V | tail -1)
[ -z "$APP_VERSION" ] && APP_VERSION="2.0"

# Info.plist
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

echo -e "${GREEN}  $APP_BUNDLE 생성 완료!${NC}"

# ---- 4. Install Hook ----
echo -e "${BOLD}[4/5] Claude Code Hook 설정...${NC}"

mkdir -p "$HOOK_DIR"

# Hook 스크립트 설치
cat > "$HOOK_DIR/claudepet-hook.sh" << 'HOOKSCRIPT'
#!/bin/bash
# claudepet-hook v2
EVENT="$1"
cat | python3 -c "
import json, time, os, sys

event = '$EVENT'
ts = int(time.time())

try:
    data = json.load(sys.stdin)
except:
    data = {}

session_id = data.get('session_id', 'unknown')
cwd = data.get('cwd', '')
tool = data.get('tool_name', 'none')

status_file = f'/tmp/claudepet-{session_id}.json'

if event == 'SessionEnd':
    try:
        os.remove(status_file)
    except:
        pass
else:
    env = os.environ
    status = {
        'status': event,
        'tool': tool,
        'cwd': cwd,
        'session_id': session_id,
        'ts': ts,
        'pid': int('$PPID' or 0),
        'app': env.get('__CFBundleIdentifier', ''),
        'term': env.get('TERM_PROGRAM', ''),
        'orca_terminal': env.get('ORCA_TERMINAL_HANDLE', '')
    }
    with open(status_file, 'w') as f:
        json.dump(status, f)
" 2>/dev/null
HOOKSCRIPT
chmod +x "$HOOK_DIR/claudepet-hook.sh"

# settings.json에 hook 추가
if [ -f "$SETTINGS_FILE" ]; then
    # 이미 claudepet-hook이 설정되어 있으면 스킵
    if grep -q "claudepet-hook.sh" "$SETTINGS_FILE"; then
        echo -e "${YELLOW}  Hook이 이미 설정되어 있습니다. 스킵!${NC}"
    else
        # Python으로 안전하게 JSON 수정
        python3 << 'PYEOF'
import json, sys, copy

settings_path = sys.argv[1] if len(sys.argv) > 1 else ""
import os
settings_path = os.path.expanduser("~/.claude/settings.json")

with open(settings_path, 'r') as f:
    settings = json.load(f)

hooks = settings.setdefault("hooks", {})

# 추가할 이벤트 목록
events_with_matcher = ["PreToolUse", "PostToolUse", "PermissionRequest"]
events_without_matcher = ["SessionStart", "SessionEnd", "Stop", "SubagentStop", "UserPromptSubmit"]

for event in events_with_matcher:
    hook_entry = {
        "type": "command",
        "command": f"~/.claude/hooks/claudepet-hook.sh {event}"
    }
    if event in hooks:
        for group in hooks[event]:
            if "hooks" in group:
                # 중복 확인
                existing = [h["command"] for h in group["hooks"] if "command" in h]
                if hook_entry["command"] not in existing:
                    group["hooks"].append(hook_entry)
            break
    else:
        hooks[event] = [{"matcher": "*", "hooks": [hook_entry]}]

for event in events_without_matcher:
    hook_entry = {
        "type": "command",
        "command": f"~/.claude/hooks/claudepet-hook.sh {event}"
    }
    if event in hooks:
        for group in hooks[event]:
            if "hooks" in group:
                existing = [h["command"] for h in group["hooks"] if "command" in h]
                if hook_entry["command"] not in existing:
                    group["hooks"].append(hook_entry)
            break
    else:
        hooks[event] = [{"hooks": [hook_entry]}]

with open(settings_path, 'w') as f:
    json.dump(settings, f, indent=2, ensure_ascii=False)

print("  Hook 설정 완료!")
PYEOF
    fi
else
    # settings.json이 없으면 새로 생성
    mkdir -p "$(dirname "$SETTINGS_FILE")"
    python3 << 'PYEOF'
import json, os

settings_path = os.path.expanduser("~/.claude/settings.json")
hooks = {}

events_with_matcher = ["PreToolUse", "PostToolUse", "PermissionRequest"]
events_without_matcher = ["SessionStart", "SessionEnd", "Stop", "SubagentStop", "UserPromptSubmit"]

for event in events_with_matcher:
    hooks[event] = [{"matcher": "*", "hooks": [{"type": "command", "command": f"~/.claude/hooks/claudepet-hook.sh {event}"}]}]

for event in events_without_matcher:
    hooks[event] = [{"hooks": [{"type": "command", "command": f"~/.claude/hooks/claudepet-hook.sh {event}"}]}]

settings = {"hooks": hooks}

with open(settings_path, 'w') as f:
    json.dump(settings, f, indent=2, ensure_ascii=False)

print("  새 settings.json 생성 완료!")
PYEOF
fi

echo -e "${GREEN}  Hook 설정 완료!${NC}"

# ---- 5. Done ----
echo -e "${BOLD}[5/5] 설치 완료!${NC}"
echo ""
echo -e "${GREEN}============================================${NC}"
echo -e "${GREEN}  ClaudePet이 설치되었습니다!${NC}"
echo -e "${GREEN}============================================${NC}"
echo ""
echo "  실행 방법:"
echo "    open $APP_BUNDLE"
echo ""
echo "  또는 터미널에서:"
echo "    $APP_BUNDLE/Contents/MacOS/ClaudePet"
echo ""
echo "  종료: 메뉴바의 펫 아이콘 > 종료"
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
    echo -e "${YELLOW}  기존 ClaudePet 종료 중...${NC}"
    osascript -e 'quit app "ClaudePet"' 2>/dev/null || true
    pkill -f "ClaudePet.app/Contents/MacOS/ClaudePet" 2>/dev/null || true
    sleep 1
fi

# 바로 실행할지 묻기
read -p "  지금 바로 실행할까요? (y/n) " -n 1 -r
echo
if [[ $REPLY =~ ^[Yy]$ ]]; then
    open "$APP_BUNDLE"
    echo -e "${GREEN}  ClaudePet이 시작되었습니다!${NC}"
fi
