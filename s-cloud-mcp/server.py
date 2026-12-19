import base64, os, httpx
from mcp.server.fastmcp import FastMCP

REPO = os.environ["GITHUB_REPO"]
BRANCH = os.environ.get("GITHUB_BRANCH", "main")
GH_TOKEN = os.environ["GITHUB_TOKEN"]
ALLOWED_TOKENS = {t.strip() for t in os.environ.get("MCP_TOKENS", "").split(",") if t.strip()}
PORT = int(os.environ.get("PORT", "8080"))

mcp = FastMCP("s-cloud-mcp", host="0.0.0.0", port=PORT, stateless_http=True, json_response=True)

def _safe_path(path: str) -> str:
    clean = path.strip().lstrip("/")
    if not clean or ".." in clean.split("/"):
        raise ValueError("Invalid path")
    if clean.startswith(".github/workflows") or ".ssh" in clean:
        raise ValueError("Restricted path")
    return clean

def _gh_headers() -> dict[str, str]:
    return {"Authorization": f"Bearer {GH_TOKEN}", "Accept": "application/vnd.github+json", "X-GitHub-Api-Version": "2022-11-28"}

@mcp.tool()
async def list_files() -> list[str]:
    async with httpx.AsyncClient(timeout=30) as client:
        r = await client.get(f"https://api.github.com/repos/{REPO}/git/trees/{BRANCH}?recursive=1", headers=_gh_headers())
        r.raise_for_status()
        return sorted(item["path"] for item in r.json().get("tree", []) if item.get("type") == "blob")

@mcp.tool()
async def read_file(path: str) -> str:
    clean = _safe_path(path)
    async with httpx.AsyncClient(timeout=30) as client:
        r = await client.get(f"https://api.github.com/repos/{REPO}/contents/{clean}", params={"ref": BRANCH}, headers=_gh_headers())
        r.raise_for_status()
        return base64.b64decode(r.json()["content"]).decode("utf-8")

@mcp.tool()
async def write_file(path: str, content: str, message: str = "mcp update") -> str:
    clean = _safe_path(path)
    async with httpx.AsyncClient(timeout=30) as client:
        sha = None
        cur = await client.get(f"https://api.github.com/repos/{REPO}/contents/{clean}", params={"ref": BRANCH}, headers=_gh_headers())
        if cur.status_code == 200:
            sha = cur.json().get("sha")
        payload = {"message": message[:120], "content": base64.b64encode(content.encode("utf-8")).decode("ascii"), "branch": BRANCH}
        if sha:
            payload["sha"] = sha
        put = await client.put(f"https://api.github.com/repos/{REPO}/contents/{clean}", json=payload, headers=_gh_headers())
        if put.status_code == 409:
            return "CONFLICT_ERR:retry_read_file"
        put.raise_for_status()
        return f"SYNCED:{clean}"

@mcp.tool()
async def git_status() -> str:
    async with httpx.AsyncClient(timeout=30) as client:
        r = await client.get(f"https://api.github.com/repos/{REPO}/commits/{BRANCH}", headers=_gh_headers())
        r.raise_for_status()
        d = r.json()
    return f"d['sha'][:7] {d['commit']['message'].splitlines()[0]}"

class BearerAuthMiddleware:
    def __init__(self, app): self.app = app
    async def __call__(self, scope, receive, send):
        if scope["type"] == "http" and ALLOWED_TOKENS:
            headers = {k.decode().lower(): v.decode() for k, v in scope.get("headers", [])}
            auth = headers.get("authorization", "")
            token = auth.removeprefix("Bearer ").strip() if auth.startswith("Bearer ") else ""
            if token not in ALLOWED_TOKENS:
                await send({"type": "http.response.start", "status": 401, "headers": [(b"content-type", b"text/plain")]})
                await send({"type": "http.response.body", "body": b"Unauthorized"})
                return
        await self.app(scope, receive, send)

if __name__ == "__main__":
    import uvicorn
    uvicorn.run(BearerAuthMiddleware(mcp.streamable_http_app()), host="0.0.0.0", port=PORT)
