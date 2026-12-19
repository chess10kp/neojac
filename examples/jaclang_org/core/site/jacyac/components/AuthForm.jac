"""JacYac's sign-in screen: what the platform is, a Sign in button, and any sign-in
error."""

import from "lucide-react" { AlertCircle }
def:pub AuthForm(
    error: str, loading: bool, onSignIn: Callable[[], Coroutine[any, any, None]]
) -> JsxElement;
