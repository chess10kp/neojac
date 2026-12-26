"""A space's pages and files answered by path, from a directory or carried in the
program, and written out to one."""

import gzip;
import hashlib;
import json;
import os;
import threading;
import urllib.parse;
import from transport.contract { Response }

import from neojac {
    def __app_page(name: str) -> bytes | None;
    def __app_page_names -> list[str];
}

glob DEV_FILES: str = "JAC_DEV_FILES";

glob CONTENT_TYPES: dict[str, str] = {
    ".html": "text/html; charset=utf-8",
    ".js": "text/javascript; charset=utf-8",
    ".mjs": "text/javascript; charset=utf-8",
    ".css": "text/css; charset=utf-8",
    ".json": "application/json",
    ".svg": "image/svg+xml",
    ".png": "image/png",
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".gif": "image/gif",
    ".webp": "image/webp",
    ".ico": "image/x-icon",
    ".woff": "font/woff",
    ".woff2": "font/woff2",
    ".ttf": "font/ttf",
    ".txt": "text/plain; charset=utf-8",
    ".wasm": "application/wasm",
    ".map": "application/json",
    ".md": "text/markdown; charset=utf-8",
};

glob SQUEEZED: list[str] = [
    ".html",
    ".js",
    ".mjs",
    ".css",
    ".json",
    ".svg",
    ".ttf",
    ".txt",
    ".wasm",
    ".map",
    ".md",
];

glob SQUEEZED_FROM: int = 1024,
     SQUEEZED_KEPT: int = 16777216;

glob _squeezed: dict[str, bytes] = {},
     _squeezing: threading.Lock = threading.Lock();

def:pub static_file(
    top: str,
    path: str,
    headers: dict[str, str] = {},
    routes: list[str] = [],
    asked: dict[str, str] = {},
) -> Response;
def carried(name: str) -> bytes | None;
def carried_file(
    space: str,
    path: str,
    headers: dict[str, str] = {},
    routes: list[str] = [],
    asked: dict[str, str] = {},
) -> Response;
def:pub page_file(space: str, path: str = "/", asked: dict[str, str] = {}) -> Response;
def:pub write_pages(space: str, into: str) -> list[str];
def page_answer(
    rel: str,
    found: bytes | None,
    document: bytes | None,
    path: str,
    headers: dict[str, str],
    routes: list[str],
    asked: dict[str, str],
) -> Response;
def held_already(tag: str, asked: dict[str, str]) -> bool;
def takes_gzip(asked: dict[str, str]) -> bool;
def squeezed(tag: str, data: bytes) -> bytes;
def routed(path: str, routes: list[str]) -> bool;
