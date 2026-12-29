#!/bin/bash
set -e

BOLD='\033[1m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m'

APP_BUNDLE="$HOME/Applications/ClaudePet.app"
HOOK_FILE="$HOME/.claude/hooks/claudepet-hook.sh"
SETTINGS_FILE="$HOME/.claude/settings.json"

echo -e "${BOLD}ClaudePet 제거 중...${NC}"

# 실행 중인 프로세스 종료
pkill -f "ClaudePet" 2>/dev/null && echo "  프로세스 종료" || true

# 손쉬운 사용 권한 항목 삭제 (앱이 있어야 찾을 수 있어 번들보다 먼저)
tccutil reset Accessibility com.claudepet.app > /dev/null 2>&1 || true

# .app 번들 삭제
if [ -d "$APP_BUNDLE" ]; then
    rm -rf "$APP_BUNDLE"
    echo "  $APP_BUNDLE 삭제"
fi

# Hook 스크립트 삭제
if [ -f "$HOOK_FILE" ]; then
    rm -f "$HOOK_FILE"
    echo "  Hook 스크립트 삭제"
fi

# settings.json에서 hook 제거
if [ -f "$SETTINGS_FILE" ] && grep -q "claudepet-hook.sh" "$SETTINGS_FILE"; then
    python3 << 'PYEOF'
import json, os

settings_path = os.path.expanduser("~/.claude/settings.json")

with open(settings_path, 'r') as f:
    settings = json.load(f)

hooks = settings.get("hooks", {})
for event in list(hooks.keys()):
    for group in hooks[event]:
        if "hooks" in group:
            group["hooks"] = [h for h in group["hooks"] if "claudepet-hook.sh" not in h.get("command", "")]
            if not group["hooks"]:
                hooks[event] = [g for g in hooks[event] if g != group]
    if not hooks[event]:
        del hooks[event]

with open(settings_path, 'w') as f:
    json.dump(settings, f, indent=2, ensure_ascii=False)

print("  settings.json에서 hook 제거")
PYEOF
fi

# LaunchAgent 제거
LAUNCH_AGENT="$HOME/Library/LaunchAgents/com.claudepet.app.plist"
if [ -f "$LAUNCH_AGENT" ]; then
    launchctl unload "$LAUNCH_AGENT" 2>/dev/null
    rm -f "$LAUNCH_AGENT"
    echo "  자동 시작 해제"
fi

# 상태 파일 정리
rm -f /tmp/claudepet-*.json 2>/dev/null && echo "  상태 파일 정리" || true

# 내보낸 상태 파일 삭제 (폴더는 다른 프로그램이 쓸 수 있으니 비어 있을 때만 지움)
STATE_DIR="$HOME/.claudepet"
if [ -e "$STATE_DIR/state.json" ] || [ -e "$STATE_DIR/state.json.tmp" ]; then
    rm -f "$STATE_DIR/state.json" "$STATE_DIR/state.json.tmp"
    echo "  $STATE_DIR/state.json 삭제"
fi
rmdir "$STATE_DIR" 2>/dev/null || true

echo -e "${GREEN}ClaudePet이 완전히 제거되었습니다!${NC}"
