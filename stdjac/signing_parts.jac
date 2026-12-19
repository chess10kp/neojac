"""What the signing pages share: a failure's reason in words, a line said to the reader,
the token a mailed link carries."""

import from "@jac/runtime" { RemoteDecodeError, RemoteUnavailable }

def reason(e: any) -> str;
def Said(text: str, told: bool = False) -> JsxElement;
def mailed_token -> str;
def again_on_new_link;
