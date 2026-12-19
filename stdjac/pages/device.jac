"""The page a waiting program is signed in from: the reader signs in, then allows or
refuses that program by its code."""

import from "@jac/runtime" {
    RemoteError,
    device_sign_in,
    forgot_password,
    sign_in,
    sign_in_asks,
    sign_in_with,
    sign_out,
    signed_in_account,
}

def:pub page -> JsxPage;
