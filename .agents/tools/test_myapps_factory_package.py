#!/usr/bin/env python3
"""Repository-only package/operational-guardrail checks; no runtime activation."""
from __future__ import annotations

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

REPO = Path(__file__).resolve().parents[2]
import validate_myapps_factory_package as validator

PACKAGE = REPO / 'skills/myapps-factory'
class PackageRenameTests(unittest.TestCase):
    def setUp(self):
        scratch = Path(os.environ.get('TMPDIR', Path.home() / 'cache/scratch'))
        scratch.mkdir(parents=True, exist_ok=True)
        self.temp = tempfile.TemporaryDirectory(prefix='factory-package-test-', dir=scratch)
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.package = self.root / 'myapps-factory'
        shutil.copytree(PACKAGE, self.package)

    def change_entry(self, transform):
        path = self.package / 'SKILL.md'
        path.write_text(transform(path.read_text()), encoding='utf-8')

    def test_valid_complete_package(self):
        result = validator.inspect(self.package)
        self.assertEqual(result['package_files'], 28)
        self.assertEqual(result['version'], '0.6.6')
        self.assertEqual(result['local_links'], 40)
        self.assertEqual(result['section_links'], 18)

    def test_qa_handoff_has_scoped_authority_and_candidate_bound_report(self):
        record = ' '.join((self.package / 'references/workflow-record.md').read_text().split())
        for phrase in (
            '## QA handoff and report', 'delegation route',
            'production is read-only', 'Mismatched or stale evidence',
            'Engineer publishes', 'failed and skipped reports',
        ):
            self.assertIn(phrase, record)

    def test_qa_generates_and_runs_issue_derived_suites_in_same_pr(self):
        entry = ' '.join((self.package / 'SKILL.md').read_text().split())
        record = ' '.join((self.package / 'references/workflow-record.md').read_text().split())
        for phrase in (
            'Every app issue, plan or ticket must list regression, end-to-end and smoke test scenarios as acceptance criteria',
            'QA derives the regression, end-to-end and smoke tests from that description',
            'same PR',
            'QA runs the generated tests against the exact deployed dev head',
        ):
            self.assertIn(phrase, entry + ' ' + record)

    def test_merged_pr_requires_unique_exact_semver_tag(self):
        controls = ' '.join((self.package / 'references/release-and-controls.md').read_text().split())
        record = ' '.join((self.package / 'references/workflow-record.md').read_text().split())
        for phrase in (
            'new, unique SemVer', 'tag named exactly after that version',
            'without a prefix', 'on the merge commit', 'cannot waive the tag outcome',
        ):
            self.assertIn(phrase, controls)
        self.assertIn('exact SemVer tag on the merge commit', record)

    def test_human_overrides_keep_the_original_result_and_are_audited(self):
        entry = ' '.join((self.package / 'SKILL.md').read_text().split())
        record = ' '.join((self.package / 'references/workflow-record.md').read_text().split())
        self.assertIn('An authorized human may override any workflow step', entry)
        for phrase in ('actor, time, story, candidate, target, step, reason, decision',
                       'mark the stage **overridden**, never passed',
                       'does not grant source-host, runtime, credential',
                       'a tested backup/recovery plan remains required'):
            self.assertIn(phrase, record)

    def test_production_uses_postdeploy_smoke_without_predeploy_health_gate(self):
        controls = ' '.join((self.package / 'references/release-and-controls.md').read_text().split())
        entry = ' '.join((self.package / 'SKILL.md').read_text().split())
        self.assertIn('A live health or public-route smoke response is not a pre-deployment gate', controls)
        self.assertIn('QA runs the issue-derived smoke tests', controls)
        self.assertIn('do not automatically roll back', controls)
        self.assertIn('Do not gate deployment on a pre-deployment live health or public-route smoke check', entry)

    def test_production_qa_cannot_pass_skipped_required_checks(self):
        controls = ' '.join((self.package / 'references/release-and-controls.md').read_text().split())
        for phrase in (
            'read-only QA report', 'write-dependent checks',
            'Preserve a failed smoke report', 'recorded separately from the test result',
        ):
            self.assertIn(phrase, controls)

    def test_separate_dev_routes_and_existing_route_preservation(self):
        entry = (self.package / 'SKILL.md').read_text()
        handoff = (self.package / 'references/cicd-artifacts.md').read_text()
        self.assertIn('**Separate dev routing.**', entry)
        self.assertIn('not permission to overwrite it', entry)
        self.assertIn('separate dev/test route', handoff)
        self.assertIn('Do not silently overwrite the existing', handoff)
        self.assertIn('snapshot and compare them', handoff)
        self.assertIn('file edit alone is not activation', entry)

    def test_transport_configuration_discovery_and_no_new_trust(self):
        text = ' '.join((self.package / 'references/execution-playbook.md').read_text().split())
        self.assertIn('prior successful invocation/configuration', text)
        self.assertIn('not fresh independent console attestation', text)
        self.assertIn('preserve strict host checking', text)
        self.assertIn('Never derive replacement trust from the failing connection', text)
        self.assertIn('private material', text)

    def test_routing_is_conditional_not_required_for_every_app(self):
        entry = (self.package / 'SKILL.md').read_text()
        handoff = (self.package / 'references/cicd-artifacts.md').read_text()
        self.assertIn('When the selected dev/test method requires routing', entry)
        self.assertIn('Do not add routing to an app that does not need it', entry)
        self.assertIn('If the selected dev/test method requires routing', handoff)

    def test_shared_checkout_and_real_coordination_are_preserved(self):
        text = (self.package / 'references/execution-playbook.md').read_text()
        self.assertIn('Do not switch or overwrite a shared checkout', text)
        self.assertIn('not an unrelated new lock', text)
        self.assertIn('does not replace the durable story reservation', text)

    def test_failure_and_resource_probes_fail_closed(self):
        text = (self.package / 'references/execution-playbook.md').read_text()
        self.assertIn("underlying operation's failure status", text)
        self.assertIn('failed port/resource probe means unknown occupancy', text)
        self.assertIn('not an empty/free set', text)
        self.assertIn('fresh exact-target reads before retrying', text)

    def test_legacy_helpers_are_runner_only_and_keep_workflow_gates(self):
        text = ' '.join((self.package / 'references/execution-playbook.md').read_text().split())
        for phrase in ('**inspected**', '**copied**', '**fixture-tested**', '**executed on the target**', '**integration-verified**', '**blocked**'):
            self.assertIn(phrase, text)
        self.assertIn('These instructions do not install or activate a deployment workflow.', text)
        guide = ' '.join((self.package / 'references/package-guide.md').read_text().split())
        self.assertIn('local copy of the MyApp CI/CD runner', guide)
        self.assertIn('verify provenance and file integrity before use', guide)
        self.assertIn('Script presence is not authority or proof of completion', guide)
        self.assertIn('does not include a general database', guide)

    def test_deployment_has_one_execution_boundary(self):
        entry = ' '.join((self.package / 'SKILL.md').read_text().split())
        self.assertIn('GitHub Actions runs all Dev and Production deployment', entry)
        self.assertIn('An unavailable workflow blocks deployment', entry)
        for path in self.package.rglob('*.md'):
            text = path.read_text()
            for direct_call in ('`deploy.sh`', '`develop.sh', '`rollback.sh`',
                                'KOMODO_API_SECRET', 'KOMODO_API_KEY'):
                self.assertNotIn(direct_call, text, str(path))

    def test_old_repository_paths_are_absent(self):
        for relative in (
            'skills/myapps-dark',
            '.agents/tools/validate_myapps_dark_package.py',
            '.github/workflows/myapps-dark-package.yml',
            '.github/workflows/myapp-cicd.yml',
            '.github/workflows/myapps-factory-package.yml',
        ):
            path = REPO / relative
            self.assertFalse(path.exists() or path.is_symlink(), relative)

    def test_cli_validates_standalone_copy_from_unrelated_cwd(self):
        env = {'PATH': os.environ['PATH'], 'HOME': str(self.root), 'TMPDIR': str(self.root)}
        run = subprocess.run(
            [sys.executable, str(Path(validator.__file__)), str(self.package)],
            cwd=self.root, env=env, capture_output=True, text=True, timeout=30,
        )
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertTrue(json.loads(run.stdout)['standalone_copy_validated'])

    def test_cli_rejects_missing_package_argument(self):
        run = subprocess.run(
            [sys.executable, str(Path(validator.__file__))],
            cwd=self.root, capture_output=True, text=True, timeout=30,
        )
        self.assertEqual(run.returncode, 2)

    def test_rejects_retired_frontmatter_name(self):
        self.change_entry(lambda text: text.replace('name: myapps-factory', 'name: myapps-dark', 1))
        with self.assertRaises(ValueError):
            validator.inspect(self.package)

    def test_rejects_retired_display_identity_in_support_file(self):
        path = self.package / 'references/package-guide.md'
        path.write_text(path.read_text() + '\nMyApps Dark\n', encoding='utf-8')
        with self.assertRaises(ValueError):
            validator.inspect(self.package)

    def test_rejects_other_frontmatter_name(self):
        self.change_entry(lambda text: text.replace('name: myapps-factory', 'name: unrelated-skill', 1))
        with self.assertRaises(ValueError):
            validator.inspect(self.package)

    def test_rejects_missing_support_file(self):
        (self.package / 'references/package-guide.md').unlink()
        with self.assertRaises(ValueError):
            validator.inspect(self.package)

    def test_rejects_extra_package_asset(self):
        (self.package / 'extra.md').write_text('Unapproved asset\n', encoding='utf-8')
        with self.assertRaises(ValueError):
            validator.inspect(self.package)

    def test_rejects_symlink_asset(self):
        (self.package / 'outside-link').symlink_to(self.root / 'outside')
        with self.assertRaises(ValueError):
            validator.inspect(self.package)

    def test_rejects_external_dependency(self):
        self.change_entry(lambda text: text + '\n[External](https://example.invalid/dependency)\n')
        with self.assertRaises(ValueError):
            validator.inspect(self.package)

    def test_rejects_package_escape_link(self):
        (self.root / 'outside.md').write_text('Outside the package\n', encoding='utf-8')
        self.change_entry(lambda text: text + '\n[Outside](../outside.md)\n')
        with self.assertRaises(ValueError):
            validator.inspect(self.package)

    def test_rejects_missing_local_section(self):
        self.change_entry(lambda text: text + '\n[Missing](references/package-guide.md#missing-section)\n')
        with self.assertRaises(ValueError):
            validator.inspect(self.package)

    def test_rejects_missing_completion_gate(self):
        self.change_entry(lambda text: text.replace('**Done when:**', '**Gate omitted:**', 1))
        with self.assertRaises(ValueError):
            validator.inspect(self.package)

    def test_rejects_missing_explicit_version(self):
        self.change_entry(lambda text: text.replace('  version: "0.6.6"\n', '', 1))
        with self.assertRaises(ValueError):
            validator.inspect(self.package)


if __name__ == '__main__':
    unittest.main(verbosity=2)
