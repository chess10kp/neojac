"""The page a sign-in through a service returns to, which finishes it or says why it did
not work."""

import from "@jac/runtime" { RemoteError, finish_sign_in }

def:pub page(way: str) -> JsxPage;
