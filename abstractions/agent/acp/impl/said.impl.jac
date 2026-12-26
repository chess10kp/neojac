impl text_of(content: any) -> str {
    if isinstance(content, dict) {
        if content.get("type") == "text" {
            return str(content.get("text", ""));
        }
        if "content" in content {
            return text_of(content["content"]);
        }
        return "";
    }
    if isinstance(content, list) {
        return "".join([text_of(c) for c in content]);
    }
    return "";
}

impl tokens_of(result: dict[str, any]) -> list[int] {
    each = ((result.get("_meta") or {}).get("quota") or {}).get("model_usage");
    if isinstance(each, list) and len(each) > 0 {
        total = [0, 0, 0, 0];
        for m in each {
            c = (m.get("token_count") or {}) if isinstance(m, dict) else {};
            total[0] += int(c.get("inputTokens", 0) or 0);
            total[1] += int(c.get("outputTokens", 0) or 0);
            total[2] += int(c.get("cachedInputTokens", 0) or 0);
            total[3] += int(c.get("cachedWriteTokens", 0) or 0);
        }
        return total;
    }
    u = result.get("usage") or {};
    return [
        int(u.get("inputTokens", 0) or 0),
        int(u.get("outputTokens", 0) or 0),
        int(u.get("cachedReadTokens", 0) or 0),
        int(u.get("cachedWriteTokens", 0) or 0),
    ];
}

impl output_of(update: dict[str, any]) -> str {
    raw = update.get("rawOutput");
    if isinstance(raw, str) and raw != "" {
        return raw;
    }
    said = text_of(update.get("content") or []);
    if said != "" {
        return said;
    }
    changed = [
        "changed " + str(c.get("path", "a file"))
        for c in update.get("content") or []
        if isinstance(c, dict) and c.get("type") == "diff"
    ];
    if len(changed) > 0 {
        return "\n".join(changed);
    }
    return json.dumps(raw) if raw is not None else str(update.get("status", ""));
}

impl option_of(options: list[any], category: str) -> dict[str, any] {
    for o in options {
        if isinstance(o, dict) and category in [o.get("category"), o.get("id")] {
            return o;
        }
    }
    return {};
}

impl choices_of(option: dict[str, any]) -> list[tuple[str, str]] {
    out: list[tuple[str, str]] = [];
    for c in option.get("options") or [] {
        if not isinstance(c, dict) {
            continue;
        }
        if isinstance(c.get("options"), list) {
            out.extend(choices_of(c));
        } elif "value" in c {
            out.append((str(c["value"]), str(c.get("name", c["value"]))));
        }
    }
    return out;
}

impl way_in(methods: list[any], key: bool) -> str {
    for m in methods {
        if not isinstance(m, dict) or m.get("type", "agent") != "agent" {
            continue;
        }
        mid = str(m.get("id", ""));
        words = (mid + " " + str(m.get("name", ""))).lower();
        by_key = "api-key" in json.dumps(m.get("_meta", {}))
            or "api-key" in mid
            or "api_key" in mid;
        skips = ["key", "vertex", "gateway", "token", "cached"];
        other = any([w in words for w in skips]);
        if by_key == key and (key or not other) and mid != "" {
            return mid;
        }
    }
    return "";
}

impl blocks_of(parts: list[Part]) -> list[dict[str, any]] {
    out: list[dict[str, any]] = [];
    for p in parts {
        kind = p.ctype.split("/")[0];
        if p.kind != PartKind.MEDIA {
            out.append({"type": "text", "text": p.text});
        } elif kind in ["image", "audio"] {
            data = base64.b64encode(p.data).decode("ascii");
            out.append({"type": kind, "mimeType": p.ctype, "data": data});
        } else {
            held: dict[str, any] = {"uri": "program:///" + p.name, "mimeType": p.ctype};
            if kind == "text" or p.ctype == "application/json" {
                held["text"] = p.data.decode("utf-8", "replace");
            } else {
                held["blob"] = base64.b64encode(p.data).decode("ascii");
            }
            out.append({"type": "resource", "resource": held});
        }
    }
    return out;
}
