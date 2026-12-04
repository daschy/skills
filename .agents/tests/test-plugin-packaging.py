#!/usr/bin/env python3
"""Verify that both marketplaces install the bundled checkout."""

import json
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def read_manifest(path):
    return json.loads((ROOT / path).read_text(encoding="utf-8"))


class PluginPackagingTests(unittest.TestCase):
    def test_codex_uses_the_marketplace_checkout(self):
        manifest = read_manifest("plugin.json")
        marketplace = read_manifest(".agents/plugins/marketplace.json")
        plugin = next(entry for entry in marketplace["plugins"] if entry["name"] == manifest["name"])
        self.assertEqual(marketplace["name"], "daschy-skills")
        self.assertEqual(plugin["source"]["source"], "local")
        self.assertEqual((ROOT / plugin["source"]["path"]).resolve(), ROOT)

    def test_claude_uses_the_same_package_and_skills(self):
        manifest = read_manifest("plugin.json")
        marketplace = read_manifest(".claude-plugin/marketplace.json")
        plugin = next(entry for entry in marketplace["plugins"] if entry["name"] == manifest["name"])
        self.assertEqual(marketplace["name"], "daschy-skills")
        self.assertEqual((ROOT / plugin["source"]).resolve(), ROOT)
        for skill in ("gh-flow", "myapps-factory", "myapp-cicd"):
            with self.subTest(skill=skill):
                self.assertTrue((ROOT / "skills" / skill / "SKILL.md").is_file())


if __name__ == "__main__":
    unittest.main()
