"""The /packages route: the catalog or one package's detail fetched from the server,
shown as the index or its page."""

import from "@jac/runtime" { useLocation }

def:pub PackagesShell -> JsxElement;
