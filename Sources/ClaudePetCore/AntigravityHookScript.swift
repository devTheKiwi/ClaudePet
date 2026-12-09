import Foundation

/// Antigravity 연동 훅 스크립트 본문 앱(HookSetup)이 설치할 때 쓰고, 시험은 같은 상수를 임시 경로로 치환해 실행한다.
///
/// Antigravity 훅(공식 문서 antigravity.google/docs/hooks)은 표준입력 JSON 에 사건 이름을 넣지 않는다.
/// 그래서 사건 이름은 훅 명령의 첫 인자로 받는다(`AntigravityHookConfig` 가 사건마다 `<스크립트> <사건>` 으로 등록한다).
/// 대화 id 는 `conversationId`, 작업 폴더는 `workspacePaths` 의 첫 값이다. 대화 본문(`lastUserInput`)·기록 파일은 읽지 않는다.
public enum AntigravityHookScript {
    /// 버전 표식. 내용을 바꾸면 숫자를 올린다 → 앱이 켜질 때 옛 훅을 새로 쓴다.
    public static let versionMarker = "# claudepet-antigravity-hook v1"

    /// 상태 파일을 쓰는 경로 접두사. 시험이 임시 디렉터리로 치환한다.
    public static let outputPrefix = "/tmp/claudepet-"

    /// 훅 사건 → 상태 파일의 status 값(Claude 훅과 같은 이름을 써서 ClaudeMonitor 가 그대로 읽는다).
    /// PreInvocation 은 모델을 부를 때마다 오므로 일하는 동안 시각이 계속 새로 찍힌다.
    /// PostToolUse 는 도구 하나가 끝날 때마다 와서, 앱이 Claude 세션처럼 도구 말풍선을 띄운다.
    public static let statusOfEvent: [String: String] = [
        "SessionStart": "SessionStart",
        "PreInvocation": "UserPromptSubmit",
        "PostToolUse": "PostToolUse",
        "Stop": "Stop",
    ]

    /// Antigravity 도구 이름 → 앱의 도구 말풍선이 아는 이름(Claude 도구 이름). 없는 이름은 그대로 남긴다(말풍선은 "작업 중...").
    /// 이름은 공식 문서(antigravity.google/docs/hooks)의 예시에 나온 것과, 같은 계열로 보이는 이름이다. 실제로 오는 전체 목록은 미확인이다.
    public static let toolNames: [String: String] = [
        "run_command": "Bash",
        "view_file": "Read",
        "write_to_file": "Write",
        "replace_file_content": "Edit",
        "multi_replace_file_content": "Edit",
        "grep_search": "Grep",
        "find_by_name": "Glob",
        "list_dir": "Glob",
        "search_web": "WebSearch",
        "read_url_content": "WebFetch",
    ]

    /// Antigravity 훅 스크립트. 위 네 사건만 /tmp/claudepet-<대화>.json 에 `agent: "antigravity"` 로 남긴다.
    /// 어떤 경우에도 exit 0, 표준출력에는 빈 JSON `{}` 하나만 낸다(Antigravity 는 표준출력을 JSON 으로 읽는다.
    /// `{}` 는 결정을 내리지 않는다는 뜻이라 멈춤·계속에 끼어들지 않는다).
    public static let source = #"""
    #!/bin/bash
    # claudepet-antigravity-hook v1
    read -r -d '' PYCODE <<'PY'
    import json, os, re, subprocess, sys, time

    STATUS = {'SessionStart': 'SessionStart', 'PreInvocation': 'UserPromptSubmit', 'PostToolUse': 'PostToolUse', 'Stop': 'Stop'}
    TOOLS = {'run_command': 'Bash', 'view_file': 'Read', 'write_to_file': 'Write', 'replace_file_content': 'Edit',
             'multi_replace_file_content': 'Edit', 'grep_search': 'Grep', 'find_by_name': 'Glob', 'list_dir': 'Glob',
             'search_web': 'WebSearch', 'read_url_content': 'WebFetch'}
    event = sys.argv[1] if len(sys.argv) > 1 else ''
    if event not in STATUS:
        sys.exit(0)
    try:
        data = json.load(sys.stdin)
    except Exception:
        sys.exit(0)
    if not isinstance(data, dict):
        sys.exit(0)

    # 파일 이름에 들어가므로 문자를 엄격히 제한한다 (경로 주입 방지)
    sid = data.get('conversationId')
    if not isinstance(sid, str) or len(sid) > 128 or not re.fullmatch(r'[A-Za-z0-9_-]+', sid):
        sys.exit(0)

    # 도구 이름만 쓴다(인자·결과는 읽지 않는다). 이름도 짧은 영문·숫자·밑줄만 남긴다
    tool = 'none'
    call = data.get('toolCall')
    name = call.get('name') if isinstance(call, dict) else None
    if event == 'PostToolUse' and isinstance(name, str) and re.fullmatch(r'[A-Za-z0-9_.-]{1,64}', name):
        tool = TOOLS.get(name, name)

    paths = data.get('workspacePaths')
    cwd = paths[0] if isinstance(paths, list) and paths and isinstance(paths[0], str) else ''

    # 훅을 부른 Antigravity 프로세스와 앱. 앱(.app) 경로로 Antigravity.app 과 Antigravity IDE.app 을 가른다.
    APPS = (('/Antigravity IDE.app/', 'com.google.antigravity-ide'), ('/Antigravity.app/', 'com.google.antigravity'))
    def owner():
        parent = os.getppid()
        try:
            out = subprocess.check_output(['/bin/ps', '-axo', 'pid=,ppid=,comm='], text=True, timeout=1)
        except Exception:
            return parent, ''
        table = {}
        for line in out.splitlines():
            parts = line.strip().split(None, 2)
            if len(parts) == 3 and parts[0].isdigit() and parts[1].isdigit():
                table[int(parts[0])] = (int(parts[1]), parts[2])
        pid = parent
        seen = set()
        for _ in range(12):
            if pid in seen or pid not in table:
                break
            seen.add(pid)
            ppid, comm = table[pid]
            for marker, bundle in APPS:
                if marker in comm:
                    return pid, bundle
            if ppid <= 1 or ppid == pid:
                break
            pid = ppid
        return parent, ''

    env = os.environ
    pid, bundle = owner()
    # Antigravity 프로세스를 실제로 찾았을 때만 남긴다. 못 찾으면 pid 는 곧 끝나는 bash 라 '앱 종료' 판정에 쓰면 안 된다(0 = 모름)
    agent_pid = pid if bundle else 0
    status = {
        'status': STATUS[event],
        'tool': tool,
        'cwd': cwd,
        'session_id': sid,
        'ts': int(time.time()),
        'pid': pid,
        'agent_pid': agent_pid,
        'app': bundle or env.get('__CFBundleIdentifier', ''),
        'term': env.get('TERM_PROGRAM', ''),
        'agent': 'antigravity',
    }
    final = '/tmp/claudepet-%s.json' % sid
    # 도구 사건(PostToolUse) 바로 뒤 1초 안에 다음 모델 호출(PreInvocation)이 와서 도구 이름을 덮는다.
    # 앱은 2초마다 읽으므로 그대로면 도구 말풍선을 놓친다. 그래서 모델 호출 기록은 직전 도구 이름을 이어 남긴다.
    if event == 'PreInvocation':
        try:
            with open(final, 'r') as f:
                prev = json.load(f)
            # 직전 기록이 같은 세션·같은 에이전트이고 막 쓰인 것(10초 안)일 때만 잇는다(Stop 없이 끊긴 지난 턴의 도구는 잇지 않는다)
            fresh = isinstance(prev, dict) and isinstance(prev.get('ts'), int) and 0 <= status['ts'] - prev['ts'] <= 10
            if fresh and prev.get('session_id') == sid and prev.get('agent') == 'antigravity':
                kept = prev.get('tool')
                if isinstance(kept, str) and re.fullmatch(r'[A-Za-z0-9_.-]{1,64}', kept):
                    status['tool'] = kept
        except Exception:
            pass
    tmp = '%s.%d.tmp' % (final, os.getpid())
    try:
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(fd, 'w') as f:
            json.dump(status, f)
        os.replace(tmp, final)
    except Exception:
        try:
            os.remove(tmp)
        except Exception:
            pass
    PY
    /usr/bin/python3 -I -c "$PYCODE" "$1" >/dev/null 2>&1
    printf '{}\n'
    exit 0
    """#
}
