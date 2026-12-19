"""Posting limits: a short burst and a daily cap per author, set by environment
variables, each refusal with its wait."""

import os;
import from stdjac { consume_limit }

def:prot posting_limit(actor: str) -> PostingDenied | None;
