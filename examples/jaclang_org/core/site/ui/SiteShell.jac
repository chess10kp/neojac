"""Every page's layout: the navbar, the routed page and, outside JacYac, the footer; it
applies the saved theme."""

import from "@jac/runtime" { Outlet, useLocation }

def init_theme;

def:pub SiteShell -> JsxElement;
