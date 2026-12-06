"""Tests for bin/bin/rex-organize's planning: tiers, order, collapse, tab labels and suggestions."""

from __future__ import annotations

import datetime as dt
import importlib.machinery
import importlib.util
import os
import pathlib
import sys
import tempfile
import unittest

SCRIPT = pathlib.Path(__file__).resolve().parents[2] / "bin" / "bin" / "rex-organize"


def load():
    loader = importlib.machinery.SourceFileLoader("rex_organize", str(SCRIPT))
    spec = importlib.util.spec_from_loader("rex_organize", loader)
    mod = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = mod        # dataclasses resolve annotations through sys.modules
    loader.exec_module(mod)
    return mod


ro = load()
NOW = dt.datetime(2026, 12, 6, 12, 0, tzinfo=dt.timezone.utc)
HOME = os.path.expanduser("~")


def ago(**kw) -> str:
    return (NOW - dt.timedelta(**kw)).isoformat()


def pane(session: str, block: str, cwd: str, *, state: str | None = None, app: str | None = None,
         updated: str | None = None, fg: str = "zsh", title: str = "", window: str | None = None,
         window_label: str = "shell") -> dict:
    status = {"state": state, "app": app, "updated_at": updated} if state else None
    return {"session_id": session, "block_id": block, "window_id": window or f"w-{block}",
            "window_label": window_label, "foreground": {"name": fg, "cwd": cwd}, "title": title, "status": status}


OWNERS = {
    "/w/outerface": ro.Owner("venice/outerface", "venice", "active"),
    "/w/ozempic": ro.Owner("housebets/ozempic", "housebets", "active"),
    "/h/fite": ro.Owner("fielding/fite", "fielding", "active"),
    "/h/old": ro.Owner("fielding/old", "fielding", "completed"),
    "/h/grab": ro.Owner("fielding/grabdeez", "fielding", "active"),
}


def resolve(cwd: str) -> "ro.Owner":
    return OWNERS.get(cwd, ro.Owner())


def plan(sessions, panes, activity=None, **config):
    snapshot = {"sessions": [{"session_id": s, "label": s} for s in sessions], "panes": panes,
                "activity": activity or {}}
    return ro.make_plan(snapshot, resolve, {**ro.DEFAULT_CONFIG, **config}, NOW)


class Tiers(unittest.TestCase):
    def test_attention_working_idle_stale(self):
        p = plan(["fite", "outer", "oz", "old"], [
            pane("fite", "b1", "/h/fite", state="idle", app="claude-code"),
            pane("outer", "b2", "/w/outerface", state="working", app="claude-code", updated=ago(minutes=1)),
            pane("oz", "b3", "/w/ozempic", state="done", app="claude-code", updated=ago(minutes=5)),
            pane("old", "b4", "/h/old", state="idle", app="claude-code"),
        ], activity={"b1": ago(hours=2), "b4": ago(hours=1)})
        self.assertEqual([(v.label, v.tier) for v in p.order],
                         [("oz", "attention"), ("outer", "working"), ("fite", "idle"), ("old", "stale")])

    def test_idle_timestamp_is_ignored_because_rex_resets_it_on_restart(self):
        p = plan(["fite"], [pane("fite", "b1", "/h/fite", state="idle", app="claude-code", updated=ago(minutes=1))])
        self.assertEqual(p.order[0].tier, "stale")
        self.assertIsNone(p.order[0].last_activity)

    def test_running_program_is_never_stale(self):
        p = plan(["grab"], [pane("grab", "b1", "/h/grab", fg="Python")])
        self.assertEqual(p.order[0].tier, "idle")
        self.assertTrue(p.order[0].running)

    def test_pinned_stays_on_top_and_is_left_expanded_or_collapsed_as_is(self):
        p = plan(["oz", "mine"], [
            pane("oz", "b1", "/w/ozempic", state="done", app="claude-code", updated=ago(minutes=5)),
            pane("mine", "b2", "/h/fite"),
        ], pinned=["mine"])
        self.assertEqual([v.label for v in p.order], ["mine", "oz"])
        self.assertNotIn("mine", p.collapse + p.expand)


class Order(unittest.TestCase):
    def test_idle_groups_by_domain_order_then_recency(self):
        p = plan(["fite", "oz", "outer", "fite2"], [
            pane("fite", "b1", "/h/fite"), pane("oz", "b2", "/w/ozempic"),
            pane("outer", "b3", "/w/outerface"), pane("fite2", "b4", "/h/fite"),
        ], activity={"b1": ago(hours=5), "b2": ago(hours=5), "b3": ago(hours=5), "b4": ago(hours=1)})
        self.assertEqual([v.label for v in p.order], ["outer", "oz", "fite2", "fite"])

    def test_attention_is_most_recent_first(self):
        p = plan(["a", "b"], [
            pane("a", "b1", "/h/fite", state="done", app="codex", updated=ago(hours=3)),
            pane("b", "b2", "/h/fite", state="done", app="codex", updated=ago(minutes=3)),
        ])
        self.assertEqual([v.label for v in p.order], ["b", "a"])


class Collapse(unittest.TestCase):
    def test_expands_attention_and_working_and_collapses_the_rest(self):
        p = plan(["oz", "fite"], [
            pane("oz", "b1", "/w/ozempic", state="done", app="claude-code", updated=ago(minutes=5)),
            pane("fite", "b2", "/h/fite"),
        ], activity={"b2": ago(hours=1)})
        self.assertEqual(p.expand, ["oz"])
        self.assertEqual(p.collapse, ["fite"])


class TabLabels(unittest.TestCase):
    def test_generic_labels_take_the_pane_title(self):
        p = plan(["s"], [pane("s", "b1", "/h/fite", title="✳ Port fite to Workers", window_label="claude")])
        self.assertEqual(p.tab_labels, [{"session_id": "s", "window_id": "w-b1", "old": "claude",
                                         "new": "Port fite to Workers"}])

    def test_user_labels_and_path_titles_are_left_alone(self):
        p = plan(["s"], [
            pane("s", "b1", "/h/fite", title="Port fite", window_label="deploy"),
            pane("s", "b2", "/h/fite", title="~/src/hack/fite", window_label="Window 0123abcd"),
        ])
        self.assertEqual(p.tab_labels, [])

    def test_long_titles_are_cut(self):
        p = plan(["s"], [pane("s", "b1", "/h/fite", title="x" * 80, window_label="claude")], tab_label_max=10)
        self.assertEqual(p.tab_labels[0]["new"], "x" * 10)


class Suggestions(unittest.TestCase):
    def test_close_only_with_evidence(self):
        p = plan(["empty", "quiet", "agent", "bot"], [
            pane("quiet", "b1", "/h/fite"),
            pane("agent", "b2", "/h/fite", state="idle", app="codex"),
            pane("bot", "b3", "/h/grab", fg="node"),
        ], activity={"b1": ago(days=10)})
        closes = {s["session"]: s["why"] for s in p.suggestions if s["kind"] == "close"}
        self.assertEqual(closes, {"empty": "no panes", "quiet": "idle 10d"})

    def test_running_program_in_a_completed_project_is_parked_but_never_closed(self):
        p = plan(["old"], [pane("old", "b1", "/h/old", fg="node")], activity={"b1": ago(days=30)})
        self.assertEqual(p.order[0].tier, "stale")
        self.assertEqual([s for s in p.suggestions if s["kind"] == "close"], [])

    def test_merge_when_sessions_share_a_project(self):
        p = plan(["a", "b"], [pane("a", "b1", "/h/fite"), pane("b", "b2", "/h/fite")],
                 activity={"b1": ago(hours=1), "b2": ago(hours=2)})
        self.assertIn({"kind": "merge", "sessions": ["a", "b"], "project": "fielding/fite"}, p.suggestions)

    def test_unknown_directories_are_listed_once(self):
        p = plan(["a", "b"], [pane("a", "b1", "/x/new"), pane("b", "b2", "/x/new"), pane("b", "b3", HOME)])
        self.assertEqual([s for s in p.suggestions if s["kind"] == "unresolved"],
                         [{"kind": "unresolved", "dirs": ["/x/new"]}])


class Owners(unittest.TestCase):
    def test_majority_project_wins(self):
        owner = ro.session_owner(["/h/fite", "/h/fite", "/w/outerface"], resolve)
        self.assertEqual(owner.project, "fielding/fite")

    def test_domain_paths(self):
        with tempfile.TemporaryDirectory() as root:
            for d in ("work/venice/outerface", "hack/fite", "work/acme"):
                os.makedirs(os.path.join(root, d))
            paths = {f"{root}/work/{{domain}}": "{domain}", f"{root}/hack": "fielding"}
            domains = {"venice", "fielding"}
            self.assertEqual(ro.domain_from_path(f"{root}/work/venice/outerface", paths, domains), "venice")
            self.assertEqual(ro.domain_from_path(f"{root}/hack/fite", paths, domains), "fielding")
            self.assertIsNone(ro.domain_from_path(f"{root}/work/acme", paths, domains))
            self.assertIsNone(ro.domain_from_path(root, paths, domains))


if __name__ == "__main__":
    unittest.main()
