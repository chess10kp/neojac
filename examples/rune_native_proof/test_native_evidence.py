"""Audit saved Linux integration traces against the current sources."""
import hashlib
import json
import re
import statistics
import unittest

from parity_report import REPO, ROOT, verify_sources
from stage_runtime import EXTENSIONS as LIVE_EXTENSIONS
from prepare_view_engine import REV
from verify_native_suite import EXTENSIONS, digest
from verify_window_config_live import validate_record as validate_live_window_config


def read(name):
    return json.loads((ROOT / f"{name}-evidence.json").read_text())


def sha(data):
    return hashlib.sha256(data).hexdigest()


class NativeEvidence(unittest.TestCase):
    def record(self, name, entry, *extensions):
        record = read(name)
        self.assertEqual(record["compiler"], read("component")["compiler"])
        self.assertEqual(record["revision"], REV)
        self.assertRegex(record["binary"], r"^[0-9a-f]{64}$")
        verifier = "events" if name == "event" else name.replace("-", "_")
        required = ["desktop/src/lib.rs", "desktop/Cargo.toml", "rune-view-outcomes.patch",
                    f"verify_{verifier}.py", entry, *extensions]
        verify_sources(record, ["examples/rune_native_proof/" + file for file in required])
        host = (ROOT / "desktop/src/lib.rs").read_bytes()
        for src in extensions:
            if src != "generated_exports/exports.rs":
                host += b"\n"
            host += (ROOT / src).read_bytes()
        staged = record["staged_sha256"]
        self.assertEqual(staged["desktop/src/lib.rs"], sha(host))
        if name != "async-host":
            self.assertEqual(staged[entry], digest(ROOT / entry))
        return record

    def test_package_examples(self):
        for name in ("gallery", "live"):
            record = read(name)
            self.assertEqual(record["compiler"], read("component")["compiler"])
            self.assertEqual(record["revision"], REV)
            for path, value in record["tools_sha256"].items():
                self.assertEqual(digest(ROOT / path), value)
            staged = record["staged_sha256"]
            for path in ("main.jac", "impl/main.impl.jac", "archwire.jac", "jac.toml"):
                relative = f"examples/rune_{name}/{path}"
                self.assertEqual(staged[relative], digest(REPO / relative))
            host = (ROOT / "desktop/src/lib.rs").read_bytes()
            host += (ROOT / "generated_exports/exports.rs").read_bytes()
            if name == "live":
                verify_sources({"sha256": record["runtime_sha256"]},
                               ["examples/rune_native_proof/stage_runtime.py"])
                host += b"".join(b"\n" + (ROOT / src).read_bytes() for src in LIVE_EXTENSIONS)
            else:
                self.assertEqual(record["stdout"], ["AccordionItem", "Divider", "ListItem"])
                self.assertEqual(record["verifier_sha256"], digest(ROOT / "verify_gallery.py"))
            self.assertEqual(staged["libraries/rune_api/native/src/lib.rs"], sha(host))

    def test_desktop_close(self):
        self.assertEqual(read("live")["async_demo"], ["[0, 1, 2]", "cancelled"])
        first = read("live")["window"]
        second = read("live-close")
        self.assertEqual(first["history"], [s+str(i) for i in range(5) for s in "+-"])
        self.assertEqual(first["binary"], second["binary"])
        self.assertEqual(first["caption_sha256"], second["caption_sha256"][:4])
        self.assertEqual((first["clicks"], second["clicks"]), (4, 6))
        self.assertEqual(len(set(second["caption_sha256"])), 7)
        self.assertEqual(len(second["caption_sha256"]), 7)
        self.assertEqual(len(second["click_to_caption"]), 6)
        self.assertEqual(second["verifier"], digest(ROOT / "verify_live_close.py"))
        self.assertEqual(second["close_script"], digest(ROOT / "x11_wm_close.py"))
        self.assertEqual((second["close"], second["exit"]), ("_NET_CLOSE_WINDOW", 0))
        self.assertGreater(second["launch_to_visible_ns"], 0)
        self.assertGreater(second["launch_to_caption_ns"], second["launch_to_visible_ns"])
        self.assertEqual(second["sampler"], digest(ROOT / "x11_caption.py"))
        samples = second["click_to_caption"]
        self.assertEqual([s["caption_sha256"] for s in samples], second["caption_sha256"][1:])
        for sample in samples:
            self.assertGreater(sample["elapsed_ns"], 0)
            self.assertGreater(sample["reads"], 0)

    def test_live_window_configuration(self):
        record = read("window-config-live")
        compiler = read("component")["compiler"]
        validate_live_window_config(record, compiler)
        live = record["live"]
        bad_geometry = dict(live["geometry"], position=[0, 0])
        for change in (dict(geometry=bad_geometry), dict(stdout=live["stdout"][:-1])):
            with self.assertRaisesRegex(ValueError, "trace"):
                validate_live_window_config(dict(record, live=dict(live, **change)), compiler)

    def test_host_controls(self):
        record = self.record("controls", "controls.jac", "runtime_controls.rs")
        self.assertEqual(record["stdout"], ["84 component host controls passed"])

    def test_scoped_context(self):
        record = self.record("context", "component_context.jac", "context_adapter.rs")
        self.assertEqual(record["stdout"], ["environment and scope checks passed"])

    def test_owned_events(self):
        record = self.record("event", "component_events.jac", "event_adapter.rs")
        self.assertEqual(record["stdout"], ["typed events passed", "event lifetime passed"])

    def test_headless_async(self):
        record = self.record("async-host", "component_async.jac", "generated_exports/exports.rs")
        self.assertEqual(record["runs"], 3)
        self.assertEqual(record["stdout"], ["[0, 20, 21]", "Rune async shutdown passed"])

    def test_desktop_async(self):
        record = self.record("async-window", "async_window.jac", "reactor.rs", "async_window.rs")
        self.assertEqual(len(record["runs"]), 2)
        for run in record["runs"]:
            self.assertEqual(run["stdout"], ["[0, 1, 2]", "['timer', 'reader']"])
            self.assertEqual(run["visible_windows"], 1)
            self.assertEqual(run["stderr"], "")
            self.assertIn(run["polls_while_waiting"], range(15))

    def test_combined_rust_suite(self):
        record = read("native-suite")
        paths = [ROOT / f for f in EXTENSIONS] + sorted((ROOT / "desktop/src").glob("*.rs"))
        smoke = ROOT / "native_window_smoke.rs"
        paths += [ROOT / "verify_native_suite.py", smoke]
        self.assertEqual(record["sha256"], {str(p.relative_to(ROOT)): digest(p) for p in paths})
        body = (ROOT / "desktop/src/lib.rs").read_bytes()
        body += b"".join(b"\n" + (ROOT / src).read_bytes() for src in EXTENSIONS)
        self.assertEqual(record["combined_sha256"], sha(body))
        expected = [name for p in paths if p.suffix == ".rs"
                    for name in re.findall(r"#\[test\]\s*fn (\w+)\(", p.read_text())]
        self.assertCountEqual([n.split("::")[-1] for n in record["passed"]], expected)
        window = record["window"]
        self.assertEqual(window["source"], sha(body + b"\n" + smoke.read_bytes()))
        self.assertEqual(len(window["runs"]), 3)
        for run in window["runs"]:
            self.assertEqual(run["commits"], 3)
            self.assertIn(run["polls"], range(4, 15))
            self.assertEqual(run["stderr"], "")

    def test_allocations(self):
        bench = self.record("bench", "bench_host.jac", "bench_host.rs")
        data = read("allocation")
        self.assertEqual(data["binary"], bench["binary"])
        self.assertEqual(data["benchmark"], digest(ROOT / "bench-evidence.json"))
        for name in ("allocation_probe.c", "verify_allocations.py", "verify_bench.py"):
            self.assertEqual(data["sha256"][name], digest(ROOT / name))
        self.assertEqual(len(data["cases"]), 4)
        for case in bench["cases"]:
            for mode in ("jac", "rust"):
                self.assertEqual(len(case[mode]), 4)
                row, = [r for r in data["cases"] if r["mode"] == mode and r["rows"] == case["rows"]]
                turns = case["turns"]
                samples = row["samples"]
                for group in samples.values():
                    self.assertEqual(len(group), 3)
                    for sample in group:
                        self.assertEqual(sample["requests"], sum(sample[k] for k in
                                         ("malloc", "calloc", "realloc", "posix_memalign")))
                for key in ("bytes", "requests"):
                    short, long = [statistics.median(s[key] for s in samples[str(n)])
                                   for n in (2, turns)]
                    self.assertEqual(row["estimated_per_update"][key], (long-short)/(turns-2))
