"""Placeholders for a list: an empty state with an icon, a title and a hint, and
skeleton rows while it loads."""

import from "@jac/mobui" { View, Text }

def EmptyState(icon: str, title: str, hint: str) -> JsxElement;

def LoadingRows(count: int) -> JsxElement;
