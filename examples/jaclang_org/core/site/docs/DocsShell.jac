"""The /docs route: the versions, tree and page fetched from the server, a wait while it
ingests the docs, three columns."""

import from "@jac/runtime" { Navigate, useLocation, useNavigate }

glob NOT_READY_POLL_MS: int = 4000;

def:pub DocsShell -> JsxElement;
