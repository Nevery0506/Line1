// 출근길 살아남기 — 베타 의견 중계 서버 (Cloudflare Workers)
// 게임이 보낸 의견을 받아 GitHub 저장소에 issue로 올린다. GitHub 토큰은 이 서버의 비밀값(secret)에만 있고
// 게임 파일에는 들어가지 않는다. 플레이어는 로그인할 필요가 없다.
//
// 필요한 설정 (wrangler secret / 대시보드의 Variables):
//   GITHUB_TOKEN  : Fine-grained 토큰 (저장소 Nevery0506/Line1, 권한 Issues: Read and write 만)
//   REPO          : "Nevery0506/Line1" (선택, 기본값)
//   SHARED_KEY    : 게임과 같은 문자열 (선택. 아무나 이 주소로 글을 올리는 것을 조금 막는다)

const MAX_TITLE = 120;
const MAX_BODY = 8000;
const RATE_WINDOW_MS = 60_000;   // 같은 IP는 1분에
const RATE_MAX = 3;              // 3건까지
const recent = new Map();        // 인스턴스 메모리 (완벽하진 않지만 연타 정도는 막는다)

function json(obj, status = 200) {
  return new Response(JSON.stringify(obj), {
    status,
    headers: { "content-type": "application/json; charset=utf-8" },
  });
}

export default {
  async fetch(request, env) {
    if (request.method !== "POST") return json({ ok: false, error: "POST only" }, 405);
    if (env.SHARED_KEY && request.headers.get("x-feedback-key") !== env.SHARED_KEY) {
      return json({ ok: false, error: "forbidden" }, 403);
    }
    const ip = request.headers.get("cf-connecting-ip") || "?";
    const now = Date.now();
    const hits = (recent.get(ip) || []).filter((t) => now - t < RATE_WINDOW_MS);
    if (hits.length >= RATE_MAX) return json({ ok: false, error: "too many" }, 429);
    hits.push(now);
    recent.set(ip, hits);

    let data;
    try {
      data = await request.json();
    } catch {
      return json({ ok: false, error: "bad json" }, 400);
    }
    const title = String(data.title || "").trim().slice(0, MAX_TITLE);
    const body = String(data.body || "").trim().slice(0, MAX_BODY);
    if (!title || !body) return json({ ok: false, error: "empty" }, 400);

    const repo = env.REPO || "Nevery0506/Line1";
    const res = await fetch(`https://api.github.com/repos/${repo}/issues`, {
      method: "POST",
      headers: {
        authorization: `Bearer ${env.GITHUB_TOKEN}`,
        accept: "application/vnd.github+json",
        "user-agent": "line1-feedback-relay",
        "content-type": "application/json",
      },
      body: JSON.stringify({
        title,
        body: body + "\n\n---\n_게임 안 '의견 보내기'로 접수됨_",
        labels: ["beta-feedback"],
      }),
    });
    if (!res.ok) return json({ ok: false, error: "github " + res.status }, 502);
    const issue = await res.json();
    return json({ ok: true, number: issue.number });
  },
};
