#!/usr/bin/env python3

"""
AI 코딩 도구 사용량 조회
- 한도: claude / codex / agy 의 사용률, 리셋까지 남은 시간
- 사용량: opencode / crush 의 최근 N일 메시지·토큰·비용 (한도·리셋은 provider 쪽 정보라 로컬에서 알 수 없다)
색상은 터미널 출력일 때만 쓴다. NO_COLOR 로 끄고, CLICOLOR_FORCE=1 로 강제한다(watch -c, less -R 등).

- claude: `claude -p /usage` 실시간 조회 (로컬 명령이라 모델 호출 없음). 구조화된 출력이 없어 텍스트를 파싱한다.
  MCP 서버와 settings(hooks 포함)를 끄고 세션도 저장하지 않는다. --bare 는 OAuth 를 읽지 않아 구독 사용량이 안 나온다.
  세션을 저장하지 않아도 cwd 별 ~/.claude/projects/<cwd> 디렉토리를 만들어서 홈에서 실행한다.
- codex: 최근 세션 로그(~/.codex/sessions)의 rate_limits 스냅샷. 마지막 codex 실행 시점 값이라 다른 기기·웹 사용분이 빠질 수 있다.
  리셋 시각이 지난 창은 0% 로 보고, limit_id "premium" 처럼 창 정보가 없는 스냅샷은 건너뛴다.
- agy: `agy -p /usage` 실시간 조회 (모델 호출 없음). agy 1.2.2+ 는 내장 language server 에 CSRF 토큰을 강제해서 직접 호출할 수 없다.
  아직 안 쓴 bucket(남은 100%)의 reset_time 은 호출할 때마다 "지금 + 창 길이"라 표시하지 않는다.
- opencode / crush: 로컬 SQLite 를 읽기 전용으로 집계한다. MSGS 는 assistant 메시지 수다.
  crush 세션의 prompt/completion_tokens 는 누적값이 아니라 마지막 턴 값이라 토큰은 표시하지 않는다.
  crush 비용은 세션 누적값을 updated_at 기준으로 거른다(서브에이전트 비용은 부모 세션에 합산돼 있다).
- plan: 로컬에 있는 인증/설정/모델 가격 캐시에서 유료/무료 힌트를 보여준다. codex JWT(plan type)/API key,
  claude oauthAccount(organizationType·rate limit tier)/API key, opencode 설정 모델 가격·auth,
  crush 설정 모델·provider 가격/인증 정보를 본다. agy 는 로컬 플랜 정보가 없어 unknown(-) 으로 표시한다.
- model: 설정 파일 또는 최근 세션 로그에서 현재/최근 사용 모델을 보여준다.
"""

import argparse
import base64
import json
import os
import re
import sqlite3
import subprocess
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime
from pathlib import Path

HOME = Path.home()
CONFIG_HOME = Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config")
DATA_HOME = Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local/share")
CACHE_HOME = Path(os.environ.get("XDG_CACHE_HOME") or HOME / ".cache")
NOW = time.time()
COLOR = os.environ.get("CLICOLOR_FORCE", "0") != "0" or (sys.stdout.isatty() and not os.environ.get("NO_COLOR"))
TOOL_COLOR = {"codex": "38;5;80", "claude": "38;5;209", "agy": "38;5;75", "opencode": "38;5;105", "crush": "38;5;211"}
PLAN_LABEL = {"paid": "32", "free": "36", "unknown": "2"}
CLAUDE_LINE = re.compile(r"^Current (?P<name>.+): (?P<used>[\d.]+)% used(?:.* · resets (?P<at>.+) \()?", re.M)
# "Oct 13 at 2pm", "Jan 2, 2027 at 2:30pm"(올해와 다를 때만 연도), "Oct 13, 2pm"(node 로 실행될 때)
CLAUDE_AT = re.compile(r"^(?P<md>[A-Z][a-z]+ \d+)(?:, (?P<y>\d{4}))?(?:,| at) (?P<h>\d+)(?::(?P<m>\d+))?(?P<p>[ap]m)$")


# provider 출력 형식이 바뀌어도 나머지 행은 보여 주고, 에러는 spinner 를 지운 뒤 표 다음에 출력한다.
ERRORS = []


def safe(fn, *args):
    try:
        return fn(*args)
    except Exception as e:
        ERRORS.append(f"{fn.__name__}: {e!r}")
        return []


def run(cmd, cwd=None):
    """명령 stdout. 없는 명령이거나 60초를 넘기면 빈 문자열."""
    try:
        return subprocess.run(cmd, cwd=cwd, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=60).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""


def query(db, sql, *params):
    con = sqlite3.connect(Path(db).absolute().as_uri() + "?mode=ro", uri=True)
    try:
        return con.execute(sql, params).fetchone()
    finally:
        con.close()


def iso(s):
    # Python 3.9/3.10 fromisoformat 은 소수점 아래 3/6자리만 받아서 6자리로 맞춘다.
    s = re.sub(r"\.(\d+)", lambda m: "." + m[1][:6].ljust(6, "0"), s.replace("Z", "+00:00"))
    return datetime.fromisoformat(s).timestamp()


def jwt_payload(token):
    if not token or token.count(".") != 2:
        return {}
    try:
        return json.loads(base64.urlsafe_b64decode(token.split(".")[1] + "=" * 4))
    except Exception:
        return {}


def read_json(path):
    try:
        return json.loads(Path(path).read_text())
    except Exception:
        return {}


def tail_lines(path, max_bytes=65536):
    try:
        with Path(path).open("rb") as fp:
            fp.seek(0, os.SEEK_END)
            fp.seek(max(0, fp.tell() - max_bytes))
            return fp.read().decode("utf-8", errors="ignore").splitlines()
    except OSError:
        return []


def is_local_provider(prov_id, base_url=None):
    url = (base_url or "").lower()
    return prov_id in ("ollama", "mlx-local", "lmstudio") or "localhost" in url or "127.0.0.1" in url


def openai_oauth_plan(token):
    auth = jwt_payload(token).get("https://api.openai.com/auth") or {}
    return auth.get("chatgpt_plan_type")


def codex_plan():
    d = read_json(HOME / ".codex/auth.json")
    tok = (d.get("tokens") or {}).get("id_token") or (d.get("tokens") or {}).get("access_token")
    plan = openai_oauth_plan(tok)
    if plan:
        if plan in ("free", "guest"):
            return "free", plan
        return "paid", plan.replace("_", " ")
    if d.get("auth_mode") == "apikey" or d.get("OPENAI_API_KEY") or os.environ.get("OPENAI_API_KEY"):
        return "paid", "api key"
    return "unknown", "-"


def claude_plan():
    d = read_json(HOME / ".claude.json")
    oa = d.get("oauthAccount") or {}
    if not oa:
        return ("paid", "api key") if os.environ.get("ANTHROPIC_API_KEY") else ("unknown", "-")
    org = oa.get("organizationType") or ""
    tier = oa.get("userRateLimitTier") or ""
    if org in ("claude_team", "claude_enterprise"):
        org_label = org.removeprefix("claude_").replace("_", " ")
        # team/enterprise 계정도 userRateLimitTier 에 max_5x 등 배수가 붙을 수 있다.
        if "max_" in tier:
            return "paid", f"{org_label} max {tier.split('max_', 1)[1].replace('_', ' ')}"
        return "paid", org_label
    if "free" in tier.lower():
        return "free", "free"
    if tier:
        label = tier.removeprefix("default_").removeprefix("claude_").replace("_", " ")
        return "paid", label
    if oa.get("billingType"):
        return "paid", "paid"
    return "unknown", "-"


def agy_plan():
    # agy 는 로컬 설정/CLI 출력에서 플랜·티어 정보를 노출하지 않는다.
    return "unknown", "-"


def oauth_plan(p_auth):
    plan = openai_oauth_plan((p_auth or {}).get("access"))
    if plan in ("free", "guest"):
        return "free", f"oauth {plan}"
    if plan:
        return "paid", f"oauth {plan.replace('_', ' ')}"
    return "paid", "oauth"


def opencode_plan():
    cfg = read_json(CONFIG_HOME / "opencode/opencode.json")
    auth = read_json(DATA_HOME / "opencode/auth.json")
    model = cfg.get("model") or ""
    prov_id, model_id = model.split("/", 1) if "/" in model else ("", model)
    base_url = (((cfg.get("providers") or {}).get(prov_id) or {}).get("settings") or {}).get("baseURL")
    if prov_id and is_local_provider(prov_id, base_url):
        return "free", "local"

    models_cache = read_json(CACHE_HOME / "opencode/models.json")
    cost = (((models_cache.get(prov_id) or {}).get("models") or {}).get(model_id) or {}).get("cost")
    if isinstance(cost, dict) and cost.get("input", 0) == 0 and cost.get("output", 0) == 0:
        return "free", "free model"
    if not isinstance(cost, dict) and ("-free" in model or ":free" in model):
        return "free", "free model"

    p_auth = auth.get(prov_id) or {}
    if p_auth.get("type") == "oauth":
        return oauth_plan(p_auth)
    if isinstance(cost, dict) or (prov_id and prov_id != "opencode" and p_auth.get("key")):
        return "paid", "api key"
    if any(isinstance(v, dict) and (v.get("key") or v.get("type") == "oauth") for v in auth.values()):
        return "unknown", "api key"
    return "unknown", "-"


def crush_plan():
    crush_dir = Path(os.environ.get("CRUSH_GLOBAL_DATA") or DATA_HOME / "crush")
    cfg = read_json(crush_dir / "crush.json")
    large = (cfg.get("models") or {}).get("large") or {}
    prov_id = large.get("provider") or ""
    model_id = large.get("model") or ""
    provs = cfg.get("providers") or {}
    prov_cfg = provs.get(prov_id) or {}
    if prov_id and is_local_provider(prov_id, prov_cfg.get("base_url") or prov_cfg.get("api_endpoint")):
        return "free", "local"

    prov_meta = read_json(crush_dir / f"{prov_id}.json") if prov_id else {}
    if not prov_meta and prov_id:
        all_provs = read_json(crush_dir / "providers.json")
        if isinstance(all_provs, list):
            prov_meta = next((p for p in all_provs if p.get("id") == prov_id), {})
    model_meta = next((m for m in (prov_meta.get("models") or []) if m.get("id") == model_id), None)
    if model_meta:
        if model_meta.get("cost_per_1m_in", 0) == 0 and model_meta.get("cost_per_1m_out", 0) == 0:
            return "free", "free model"
        return "paid", "hyper" if prov_id == "hyper" else "api key"

    if "hyper" in provs:
        return "paid", "hyper"
    if any(isinstance(v, dict) and (v.get("api_key") or v.get("oauth")) for v in provs.values()):
        return "paid", "api key"
    return "unknown", "-"


def plan_for(tool):
    return {
        "codex": codex_plan,
        "claude": claude_plan,
        "agy": agy_plan,
        "opencode": opencode_plan,
        "crush": crush_plan,
    }.get(tool, lambda: ("unknown", "-"))()


def codex_model():
    try:
        top = re.split(r"^\[", (HOME / ".codex/config.toml").read_text(), maxsplit=1, flags=re.M)[0]
        m = re.search(r"""^\s*model\s*=\s*["']([^"']+)["']""", top, re.M)
        if m:
            return m[1]
    except OSError:
        pass
    files = sorted((HOME / ".codex/sessions").glob("*/*/*/*.jsonl"), key=lambda p: p.stat().st_mtime, reverse=True)
    for f in files[:5]:
        for line in reversed(tail_lines(f)):
            if '"model"' not in line:
                continue
            try:
                m = (json.loads(line).get("payload") or {}).get("model")
                if m:
                    return m
            except Exception:
                pass
    return "-"


def claude_model():
    m = read_json(HOME / ".claude/settings.json").get("model")
    if m:
        return m
    files = sorted((HOME / ".claude/projects").glob("*/*.jsonl"), key=lambda p: p.stat().st_mtime, reverse=True)
    for f in files[:10]:
        for line in reversed(tail_lines(f)):
            if '"model"' not in line:
                continue
            try:
                j = json.loads(line)
                m = (j.get("message") or {}).get("model") or j.get("model")
                if m and m != "<synthetic>":
                    return m
            except Exception:
                pass
    return "-"


def agy_model():
    return read_json(HOME / ".gemini/antigravity-cli/settings.json").get("model") or "-"


def opencode_model():
    m = read_json(CONFIG_HOME / "opencode/opencode.json").get("model")
    if m:
        return m
    db = Path(os.environ.get("OPENCODE_DB") or DATA_HOME / "opencode/opencode.db")
    if db.is_file():
        row = query(
            db,
            """SELECT json_extract(data, '$.providerID'), json_extract(data, '$.modelID')
            FROM message WHERE json_extract(data, '$.role') = 'assistant'
            ORDER BY time_created DESC LIMIT 1""",
        )
        if row and row[1]:
            return f"{row[0]}/{row[1]}" if row[0] else row[1]
    return "-"


def crush_model():
    crush_dir = Path(os.environ.get("CRUSH_GLOBAL_DATA") or DATA_HOME / "crush")
    cfg = read_json(crush_dir / "crush.json")
    large = (cfg.get("models") or {}).get("large") or (((cfg.get("recent_models") or {}).get("large") or [{}])[0])
    prov, mid = large.get("provider"), large.get("model")
    if mid:
        return f"{prov}/{mid}" if prov else mid
    return "-"


def model_for(tool):
    return {
        "codex": codex_model,
        "claude": claude_model,
        "agy": agy_model,
        "opencode": opencode_model,
        "crush": crush_model,
    }.get(tool, lambda: "-")()


def codex_snapshot(f):
    """창 정보가 있는 마지막 rate_limits 스냅샷"""
    with f.open() as fp:
        snaps = [json.loads(line) for line in fp if '"rate_limits":{' in line]
    return next(
        (s for s in reversed(snaps) if (s["payload"]["rate_limits"].get("primary") or {}).get("window_minutes")), None
    )


def codex_rows():
    files = sorted((HOME / ".codex/sessions").glob("*/*/*/*.jsonl"), key=lambda p: p.stat().st_mtime, reverse=True)
    snap = next(filter(None, map(codex_snapshot, files[:20])), None)
    if not snap:
        return []
    rows = []
    for w in (snap["payload"]["rate_limits"].get(k) for k in ("primary", "secondary")):
        if not w or not w.get("window_minutes"):
            continue
        m = w["window_minutes"]
        reset = w.get("resets_at")
        expired = reset is not None and reset < NOW  # 스냅샷 이후 창이 리셋됐다.
        rows.append(
            {
                "tool": "codex",
                "name": f"{m // 1440}d" if m >= 1440 else f"{m // 60}h",
                "used": 0 if expired else w["used_percent"],
                "reset": None if expired else reset,
                "asof": iso(snap["timestamp"]),
            }
        )
    return rows


def claude_reset(at):
    m = CLAUDE_AT.match(at)
    if not m:
        return None
    t = f"{m['y'] or datetime.now().year} {m['md']} {m['h']}:{m['m'] or '00'}{m['p']}"
    return datetime.strptime(t, "%Y %b %d %I:%M%p").timestamp()


# "Current week (all models): 76% used · day 1 of 7 · resets Oct 13 at 2pm (Asia/Seoul)"
# 경과 표시(" · day 1 of 7", " · 2h 29m of 5h")는 없을 수 있고, resets_at 이 없으면 " · resets ..." 가 빠진다.
def claude_rows(text):
    return [
        {
            "tool": "claude",
            "name": m["name"],
            "used": float(m["used"]),
            "reset": m["at"] and claude_reset(m["at"]),
            "asof": None,
        }
        for m in CLAUDE_LINE.finditer(text)
    ]


def agy_rows(text):
    if not text:
        return []
    rows = []
    for g in json.loads(text)["command"]["data"]["groups"]:
        for b in g.get("buckets") or []:
            r = b.get("remaining_fraction", 0)  # 0 이면 필드가 빠진다(omitempty).
            reset = iso(b["reset_time"]) if r < 1 else None
            rows.append(
                {
                    "tool": "agy",
                    "name": f"{g['name']} {b.get('window', '')}",
                    "used": (1 - r) * 100,
                    "reset": reset,
                    "asof": None,
                }
            )
    return rows


def opencode_row(since):
    db = Path(os.environ.get("OPENCODE_DB") or DATA_HOME / "opencode/opencode.db")
    if not db.is_file():
        return []
    msgs, inp, out, cost, last = query(
        db,
        """SELECT COUNT(*),
            COALESCE(SUM(json_extract(data, '$.tokens.input')), 0),
            COALESCE(SUM(json_extract(data, '$.tokens.output')), 0),
            COALESCE(SUM(json_extract(data, '$.cost')), 0),
            (SELECT MAX(time_created) FROM message) / 1000
        FROM message WHERE time_created >= ? AND json_extract(data, '$.role') = 'assistant'""",
        since * 1000,
    )
    return [{"tool": "opencode", "msgs": msgs, "input": inp, "output": out, "cost": cost, "last": last}]


def crush_row(since):
    reg = Path(os.environ.get("CRUSH_GLOBAL_DATA") or DATA_HOME / "crush") / "projects.json"
    if not reg.is_file():
        return []
    msgs, cost, last = 0, 0.0, None
    for p in json.loads(reg.read_text())["projects"]:
        db = Path(p["path"]) / (p.get("data_dir") or ".crush") / "crush.db"  # data_dir 가 절대경로면 그대로 쓰인다.
        if not db.is_file():
            continue
        # 깨진 DB 하나 때문에 나머지 프로젝트 집계까지 버리지 않는다.
        try:
            m, c, t = query(
                db,
                """SELECT (SELECT COUNT(*) FROM messages WHERE role = 'assistant' AND created_at >= ?),
                    (SELECT TOTAL(cost) FROM sessions WHERE parent_session_id IS NULL AND updated_at >= ?),
                    (SELECT MAX(updated_at) FROM sessions)""",
                since,
                since,
            )
        except sqlite3.Error as e:
            ERRORS.append(f"crush_row: {db}: {e!r}")
            continue
        msgs, cost = msgs + m, cost + c
        if t:
            last = max(last or 0, t)
    return [{"tool": "crush", "msgs": msgs, "input": None, "output": None, "cost": cost, "last": last}]


def paint(code, s):
    return f"\033[{code}m{s}\033[0m" if COLOR else s


def dim(s):
    return paint("2", s)


def level(u):
    """statusline-command.sh 의 make_bar 와 같은 기준"""
    return "38;5;203" if u >= 80 else "38;5;221" if u >= 50 else "38;5;114"


def dur(sec):
    sec = int(sec)
    if sec <= 0:
        return "now"
    if sec < 3600:
        return f"{sec // 60}m"
    if sec < 86400:
        return f"{sec // 3600}h{sec % 3600 // 60}m"
    return f"{sec // 86400}d{sec % 86400 // 3600}h"


def human(n):
    if n is None:
        return "-"
    if n >= 1e6:
        return f"{n / 1e6:.1f}M"
    if n >= 1e3:
        return f"{n / 1e3:.0f}k"
    return str(n)


def local(ts, fmt="%m-%d %H:%M"):
    return datetime.fromtimestamp(ts).strftime(fmt)


def print_limits(rows, plans, models):
    w = max([len(r["name"]) for r in rows] + [5]) + 2
    mw = max([len(models.get(r["tool"], "-")) for r in rows] + [5]) + 2
    print(dim(f"{'TOOL':<8}{'PLAN':<14}{'MODEL':<{mw}}{'LIMIT':<{w}}{'USED':<17}RESETS IN"))
    for r in rows:
        u = round(r["used"])
        f = min(max(u // 10, 0), 10)
        kind, label = plans.get(r["tool"], ("unknown", "-"))
        model = models.get(r["tool"], "-")
        line = (
            paint(TOOL_COLOR[r["tool"]] + ";1", f"{r['tool']:<8}")
            + paint(PLAN_LABEL[kind], f"{label:<14}")
            + (dim(f"{model:<{mw}}") if model == "-" else f"{model:<{mw}}")
            + f"{r['name']:<{w}}"
        )
        line += paint(level(u), "█" * f) + dim("░" * (10 - f)) + paint(level(u), f"{u}%".rjust(5)) + "  "
        line += (f"{dur(r['reset'] - NOW):<7}" + dim(local(r["reset"]))) if r["reset"] else dim("-")
        if r["asof"]:
            line += "  " + dim(f"({dur(NOW - r['asof'])} ago)")
        print(line)


def print_usage(rows, days, plans, models):
    mw = max([len(models.get(r["tool"], "-")) for r in rows] + [5]) + 2
    print(
        dim(
            f"{'TOOL':<10}{'PLAN':<14}{'MODEL':<{mw}}{'MSGS':>7}{'IN':>8}{'OUT':>8}{'COST':>9}   LAST USED   (last {days}d)"
        )
    )
    for r in rows:
        cost = f"${r['cost']:.2f}"
        nums = f"{r['msgs']:>7}{human(r['input']):>8}{human(r['output']):>8}{cost:>9}"
        last = local(r["last"], "%Y-%m-%d") if r["last"] else "-"
        kind, label = plans.get(r["tool"], ("unknown", "-"))
        model = models.get(r["tool"], "-")
        print(
            paint(TOOL_COLOR[r["tool"]] + ";1", f"{r['tool']:<10}")
            + paint(PLAN_LABEL[kind], f"{label:<14}")
            + (dim(f"{model:<{mw}}") if model == "-" else f"{model:<{mw}}")
            + (nums if r["msgs"] else dim(nums))
            + "   "
            + dim(last)
        )


def spin(stop):
    """결과를 모으는 동안 stderr 에 spinner 를 보여 준다. (zellij codex 훅과 같은 프레임)"""
    frames = "⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏"
    i = 0
    while not stop.wait(0.1):
        print(f"\r{frames[i % len(frames)]} loading...", end="", file=sys.stderr, flush=True)
        i += 1
    print("\r\033[K", end="", file=sys.stderr, flush=True)


def main():
    parser = argparse.ArgumentParser(description="claude / codex / agy 한도와 opencode / crush 사용량 조회")
    parser.add_argument("days", nargs="?", type=int, default=7, help="opencode / crush 집계 기간(일), 기본 7")
    days = parser.parse_args().days
    if days < 0:
        parser.error("days must be >= 0")
    since = int(NOW) - days * 86400

    stop = threading.Event()
    spinner = threading.Thread(target=spin, args=(stop,), daemon=True)
    if sys.stderr.isatty():
        spinner.start()
    try:
        # claude / agy 는 각각 수 초 걸려서 먼저 띄워 두고 나머지를 처리한다.
        with ThreadPoolExecutor() as ex:
            claude = ex.submit(
                run,
                ["claude", "-p", "/usage", "--no-session-persistence", "--strict-mcp-config", "--setting-sources", ""],
                HOME,
            )
            agy = ex.submit(run, ["agy", "-p", "/usage", "--output-format", "json", "--print-timeout", "60s"])
            usage = safe(opencode_row, since) + safe(crush_row, since)
            limits = safe(claude_rows, claude.result()) + safe(codex_rows) + safe(agy_rows, agy.result())
    finally:
        stop.set()
        if spinner.is_alive():
            spinner.join()

    tools = ("codex", "claude", "agy", "opencode", "crush")
    plans = {t: plan_for(t) for t in tools}
    models = {t: model_for(t) for t in tools}
    print_limits(limits, plans, models)
    print()
    print_usage(usage, days, plans, models)
    sys.stdout.flush()  # 파이프로 받을 때(2>&1 | less) 에러가 표보다 먼저 나오지 않게 한다.
    for e in ERRORS:
        print(e, file=sys.stderr)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        sys.exit(130)
