# 베타 의견 중계 서버 (로그인 없이 GitHub에 접수)

게임의 **의견 보내기 → 보내기**를 누르면 이 서버로 내용이 가고, 서버가 GitHub 저장소에 issue(라벨 `beta-feedback`)로 올립니다.
GitHub 토큰은 서버에만 두므로 게임 파일에서 빼낼 수 없습니다. 플레이어는 로그인이 필요 없습니다.

## 한 번만 하면 되는 설정 (무료, 약 10분)

1. **GitHub 토큰 만들기**: GitHub → Settings → Developer settings → Personal access tokens → **Fine-grained tokens** → Generate new token
   - Repository access: *Only select repositories* → `Line1`
   - Permissions → Repository permissions → **Issues: Read and write** (다른 권한은 주지 않습니다)
   - 만든 토큰(github_pat_…)을 복사해 둡니다.
2. **Cloudflare Workers에 올리기**: https://dash.cloudflare.com 가입 → Workers & Pages → Create → *Hello World* Worker 만들기 →
   **Edit code**에서 `worker.js` 내용을 통째로 붙여 넣고 Deploy.
3. **비밀값 넣기**: 그 Worker → Settings → Variables and Secrets →
   - `GITHUB_TOKEN` (Secret): 1번의 토큰
   - `SHARED_KEY` (Secret, 선택): 아무 긴 문자열. 넣었다면 게임의 `data/feedback.json`의 `key`에도 같은 값을 넣습니다.
4. **게임에 주소 넣기**: Worker 주소(예: `https://line1-feedback.사용자이름.workers.dev`)를 `data/feedback.json`의 `relay_url`에 넣고 새 버전을 배포합니다.

주소가 비어 있으면 게임은 예전처럼 브라우저로 GitHub 글쓰기 창을 엽니다.

## 동작
- 같은 IP는 1분에 3건까지, 제목 120자·본문 8000자까지 받습니다.
- 실패하면 게임이 "내용 복사"를 안내합니다.
