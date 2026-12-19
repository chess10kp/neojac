"""The signed-in session as a hook: who is signed in, signing in and out, and the error
a sign-in gave."""

import from "@jac/runtime" {
    RemoteRejected,
    sign_in,
    sign_out,
    signed_in_name,
    __removeLocalStorage,
}

obj Session {
    has loggedIn: bool,
        checking: bool,
        username: str,
        error: str,
        busy: bool,
        login: Callable[[], Coroutine[any, any, None]],
        logout: Callable[[], Coroutine[any, any, None]];
}

def useSession -> Session;
