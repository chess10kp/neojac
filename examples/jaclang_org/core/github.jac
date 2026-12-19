"""GitHub's API reached with retries and the token in GITHUB_TOKEN, and a repository's
owner and name read from a URL."""

glob API_ROOT: str = "https://api.github.com/repos/";

def headers(agent: str, accept_json: bool = True) -> dict[str, str];

def fetch(url: str, agent: str, accept_json: bool = False, timeout: int = 10) -> bytes
    | None;

def:prot parse_repo_url(url: str) -> tuple[str, str] | None;
