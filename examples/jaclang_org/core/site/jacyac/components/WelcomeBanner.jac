"""The banner a new JacYac user sees: three tips for getting started, and a button that
dismisses it."""

import from "lucide-react" { Sparkles, X }

def:pub WelcomeBanner(onDismiss: Callable[[], None]) -> JsxElement;
