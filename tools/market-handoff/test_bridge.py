import copy
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

SPEC = importlib.util.spec_from_file_location("market_bridge", Path(__file__).with_name("bridge.py"))
bridge = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(bridge)


class BridgeTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.brief = self.root / "short.json"
        self.handoff = self.root / "handoff.json"
        self.brief.write_text(json.dumps({
            "version": 3, "id": "example-clip", "title": "Example",
            "audience": "English learners", "reaction": "知りたい",
            "promise": {"firstFrame": "Question", "payoff": "Answer"},
            "voice": {"engine": "none"}, "beats": [
                {"id": "a", "role": "hook", "why": "Question", "say": "Question",
                 "shots": [{"src": "local:example"}]},
                {"id": "b", "role": "payoff", "why": "Answer", "say": "Answer",
                 "shots": [{"src": "local:example"}]},
            ],
        }), encoding="utf-8")
        self.data = {
            "destination": "video",
            "model": {"id": "example-model", "version": "0.2", "revision": 2, "status": "active"},
            "cases": [{"id": "case-01", "sourceUrl": "https://example.org/source",
                       "checkedAt": "2026-12-16", "limit": "One reported case",
                       "evidenceLabel": "reported"}],
            "warnings": ["Not causal"],
        }
        self.write_handoff()

    def write_handoff(self):
        self.handoff.write_text(json.dumps({"handoff": self.data}), encoding="utf-8")

    def receipt(self):
        return bridge.make_receipt(self.brief, self.handoff, "Existing format",
                                   "Show the specific correction", "72h views and recall separately")

    def test_binding_and_idempotent_private_write(self):
        receipt = self.receipt()
        path = bridge.save_private(receipt, self.root)
        self.assertEqual(path, bridge.save_private(receipt, self.root))
        self.assertTrue(path.is_relative_to(self.root / ".private"))
        self.assertEqual(path.stat().st_mode & 0o077, 0)
        self.assertEqual(receipt["authorization"], "none")
        bridge.verify_receipt(self.brief, path, self.handoff)

    def test_reject_wrong_destination_and_missing_provenance(self):
        for change in ("destination", "revision", "url", "limit", "duplicate"):
            with self.subTest(change=change):
                self.data = copy.deepcopy(self.data)
                if change == "destination":
                    self.data["destination"] = "sites"
                elif change == "revision":
                    self.data["model"]["revision"] = None
                elif change == "url":
                    self.data["cases"][0]["sourceUrl"] = "https://user:pass@example.org/"
                elif change == "limit":
                    self.data["cases"][0]["limit"] = ""
                else:
                    self.data["cases"].append(self.data["cases"][0])
                self.write_handoff()
                with self.assertRaises(ValueError):
                    self.receipt()
                self.setUp_data()

    def setUp_data(self):
        self.data = {
            "destination": "video",
            "model": {"id": "example-model", "version": "0.2", "revision": 2, "status": "active"},
            "cases": [{"id": "case-01", "sourceUrl": "https://example.org/source",
                       "checkedAt": "2026-12-16", "limit": "One reported case",
                       "evidenceLabel": "reported"}],
            "warnings": ["Not causal"],
        }

    def test_changed_brief_or_source_requires_new_decision(self):
        path = bridge.save_private(self.receipt(), self.root)
        self.data["cases"][0]["limit"] = "Changed scope"
        self.write_handoff()
        with self.assertRaisesRegex(ValueError, "handoff changed"):
            bridge.verify_receipt(self.brief, path, self.handoff)
        self.brief.write_text(self.brief.read_text(encoding="utf-8") + "\n", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "brief changed"):
            bridge.verify_receipt(self.brief, path)

    def test_missing_decision_and_tampered_receipt_rejected(self):
        with self.assertRaises(ValueError):
            bridge.make_receipt(self.brief, self.handoff, "control", "", "metric")
        path = bridge.save_private(self.receipt(), self.root)
        data = json.loads(path.read_text(encoding="utf-8"))
        data["decision"] = "Altered"
        path.write_text(json.dumps(data), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "checksum"):
            bridge.verify_receipt(self.brief, path)

    def test_private_directory_cannot_redirect_outside_root(self):
        with tempfile.TemporaryDirectory() as elsewhere:
            (self.root / ".private").symlink_to(elsewhere, target_is_directory=True)
            with self.assertRaises(ValueError):
                bridge.save_private(self.receipt(), self.root)


if __name__ == "__main__":
    unittest.main()
