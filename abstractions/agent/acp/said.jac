"""What an agent's messages hold: its text, tokens, a tool's output, its settings, and
the ways to sign in to it."""

import base64;
import json;
import from common.contract { Part, PartKind }

def text_of(content: any) -> str;
def tokens_of(result: dict[str, any]) -> list[int];
def output_of(update: dict[str, any]) -> str;
def option_of(options: list[any], category: str) -> dict[str, any];
def choices_of(option: dict[str, any]) -> list[tuple[str, str]];
def way_in(methods: list[any], key: bool) -> str;
def blocks_of(parts: list[Part]) -> list[dict[str, any]];
