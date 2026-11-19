#!/usr/bin/env python3
"""Real CLI regressions with all host/network mutations replaced by fixtures."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
PACKAGES = ('myapp-cicd', 'myapps-factory')
OLD = 'sha256:' + 'a' * 64
NEW = 'sha256:' + 'b' * 64


class ReviewBlockers(unittest.TestCase):
    def test_each_tracked_shell_script_parses(self):
        # bash -n file1 file2 only parses file1: invoke once per tracked script.
        paths = subprocess.check_output(['git', 'ls-files', '-z', '*.sh'], cwd=ROOT).split(b'\0')
        self.assertTrue(paths[0])
        for relative in filter(None, paths):
            with self.subTest(path=os.fsdecode(relative)):
                result = subprocess.run(['bash', '-n', str(ROOT / os.fsdecode(relative))], capture_output=True, text=True)
                self.assertEqual(result.returncode, 0, result.stderr)

    def test_rollback_record_explicitly_marks_unsaved_prior_provenance_unavailable(self):
        for package in PACKAGES:
            for accepted in (None, 'a' * 40):
                with self.subTest(package=package, accepted=accepted):
                    record = dict(name='portfolio', version='0.4.31', digest=NEW,
                                  accepted_commit=accepted, release_commit='e'*40, app_tree='f'*40,
                                  release_provenance={'policy':'merged-approved-image-only', 'pr':'new-pr'},
                                  previous_version='0.4.30', previous_digest=OLD,
                                  public_health_marker='NEW_HEALTH', public_root_marker='New', public_root_path='/',
                                  previous_public_health_marker='OLD_HEALTH', previous_public_root_marker='Old',
                                  previous_public_root_path='/', dev_port=19031, prod_port=18031,
                                  caddy_original='', backup_dir='/fixture', config_sha256='a'*64,
                                  platforms=['linux/amd64', 'linux/arm64'])
                    helper = ROOT / 'skills' / package / 'scripts/json-helper.py'
                    result = subprocess.run(['python3', str(helper), 'rollback-record', '0.4.30', OLD],
                                            input=json.dumps(record), text=True, capture_output=True)
                    self.assertEqual(result.returncode, 0, result.stderr)
                    restored = json.loads(result.stdout)
                    self.assertEqual(restored['version'], '0.4.30')
                    self.assertEqual(restored['digest'], OLD)
                    for field in ('accepted_commit', 'release_commit', 'app_tree', 'release_provenance'):
                        self.assertIsNone(restored.get(field), field)
                    self.assertEqual(restored['provenance_status'], 'unavailable')
                    validation = subprocess.run(['python3', str(helper), 'validate', 'rollback', 'portfolio'],
                                                input=result.stdout, text=True, capture_output=True)
                    self.assertEqual(validation.returncode, 0, validation.stderr)
                    self.assertEqual(restored['config_sha256'], record['config_sha256'])
                    self.assertEqual(restored['previous_digest'], NEW)

    def test_running_digest_verifies_registry_identity_not_image_config(self):
        for package in PACKAGES:
            for mode in ('ok', 'missing', 'error'):
                with self.subTest(package=package, mode=mode):
                    library = ROOT / 'skills' / package / 'scripts/myapp-lib.sh'
                    script = r'''source "$1"
myapp_running_id() { printf fixture-container; }
myapp_ssh() {
  shift
  case "$*" in
    'docker inspect --format {{.Image}} fixture-container') printf sha256:config-id;;
    'docker image inspect --format {{index .RepoDigests 0}} sha256:config-id')
      case "$MODE" in
        error) return 73;;
        missing) printf '<no value>';;
        ok) printf '%s' "$EXPECTED_DIGEST";;
      esac;;
    *) return 74;;
  esac
}
myapp_running_digest prod portfolio
'''
                    result = subprocess.run(['bash', '-c', script, 'test', str(library)], text=True, capture_output=True,
                                            env=dict(os.environ, MODE=mode, EXPECTED_DIGEST=OLD))
                    if mode == 'ok':
                        self.assertEqual(result.returncode, 0, result.stderr)
                        self.assertEqual(result.stdout, OLD + '\n')
                    else:
                        self.assertNotEqual(result.returncode, 0)
                        self.assertNotIn('config-id', result.stdout)

    def test_factory_health_wait_is_postdeploy_and_public_smoke_failure_stays_pending(self):
        deploy = (ROOT / 'skills/myapps-factory/scripts/deploy.sh').read_text()
        lines = deploy.splitlines()
        health_lines = [number for number, line in enumerate(lines, 1)
                        if line == 'myapp_wait_health prod "$name"']
        up_line = next(number for number, line in enumerate(lines, 1)
                       if 'myapp_compose_locked prod "$name" up -d --no-build --pull never' in line)
        public_line = next(number for number, line in enumerate(lines, 1)
                           if line == 'myapp_verify_public "$name" prod "$health_marker" "$root_marker" "$root_path"')
        self.assertEqual(len(health_lines), 1)
        self.assertLess(up_line, health_lines[0])
        self.assertLess(health_lines[0], public_line)
        self.assertIn('post_deploy_verification_started=1', '\n'.join(lines[:public_line]))
        self.assertIn('keep the deployment pending for human review', deploy)
        self.assertIn('release_provenance.baseline_digest', deploy)

    def test_deploy_preserves_config_and_truthful_state_through_resume(self):
        for package in PACKAGES:
            failures = ('none', 'health', 'config-drift', 'public')
            if package == 'myapps-factory':
                failures += ('public-no-route-change',)
            for failure in failures:
                with self.subTest(package=package, failure=failure):
                    self.run_deploy(package, failure)

    def run_deploy(self, package, failure):
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            scripts = directory / 'scripts'
            shutil.copytree(ROOT / 'skills' / package / 'scripts', scripts)
            # Redirect controller-local files only, retaining complete executable control flow.
            deploy = scripts / 'deploy.sh'
            deploy.write_text(deploy.read_text().replace('/opt/data/', temporary + '/').replace('/tmp/myapp-', temporary + '/myapp-'))
            prior = dict(schema=1, name='portfolio', version='0.4.30', digest=OLD,
                         accepted_commit='a'*40, release_commit='c'*40, app_tree='d'*40,
                         config_sha256='prodhash', dev_port=19031, prod_port=18031,
                         public_health_marker='OLD_HEALTH', public_root_marker='Old', public_root_path='/', homarr_sync='complete')
            release = dict(prior, version='0.4.31', digest=NEW, accepted_commit=None,
                           release_commit='e'*40, app_tree='f'*40,
                           public_health_marker='NEW_HEALTH', public_root_marker='New',
                           platforms=['linux/amd64', 'linux/arm64'], caddy_original='',
                           release_provenance={'policy':'merged-approved-image-only', 'baseline_digest': OLD})
            (directory / 'prior.json').write_text(json.dumps(prior))
            (directory / 'state.json').write_text(json.dumps(prior))
            (directory / 'release.json').write_text(json.dumps(release))
            inspection = dict(version='0.4.31', release_commit='e'*40, release_tree='f'*40,
                              version_digest=NEW, latest_digest=NEW,
                              version_platforms='linux/amd64,linux/arm64', latest_platforms='linux/amd64,linux/arm64')
            (directory / 'inspection.json').write_text(json.dumps(inspection))
            (directory / 'Caddyfile').write_text('fixture')
            (scripts / 'myapp-lib.sh').write_text(r'''set -Eeuo pipefail
myapp_json() { python3 "$SCRIPT_DIR/json-helper.py" "$@"; }
myapp_validate_name() { [[ "$1" == portfolio ]]; }
myapp_validate_root_path() { [[ "$1" == / ]]; }
myapp_validate_pending_paths() { :; }
flock() { :; }
# macOS Bash 3.2 lacks mapfile; this fixture only reads app_services.
mapfile() {
  local line
  app_services=()
  while IFS= read -r line; do app_services+=("$line"); done
}
myapp_take_local_lock() { exec 9>"$FIXTURE/app.lock"; flock -n 9; }
myapp_take_shared_lock() { exec 8>"$FIXTURE/shared.lock"; flock -n 8; }
myapp_host() { printf 192.0.2.1; }
myapp_ssh() {
  printf 'SSH %s\n' "$*" >> "$FIXTURE/commands"
  case "$*" in
    'prod cat /mnt/apps-my/portfolio/state/deployment.json') cat "$FIXTURE/state.json";;
    *'/state/deployment.json'*) [[ -f "$FIXTURE/prior.json" ]] || return 1
      if [[ "$2" == cat ]]; then cat "$FIXTURE/prior.json"; fi;;
    *'tar -C'*) [[ "$1" == prod ]] || return 92
      if [[ "$FAILURE" == config-drift ]]; then printf drifted; else printf prodhash; fi;;
    *'git '*"compose.template.yml'"*) printf 'services:\n  portfolio:\n    image: __IMAGE__\n';;
    *'git '*"app.yaml'"*) printf 'container_port: 8080\n';;
    *) printf 'Unexpected SSH: %s\n' "$*" >&2; return 93;;
  esac
}
myapp_with_lock() {
  printf 'LOCK %s\n' "$*" >> "$FIXTURE/commands"
  if [[ "$*" == *'state_tmp='* ]]; then
    local command=${*: -1}
    command=${command//\/mnt\/apps-my\/portfolio\/state/$FIXTURE/runtime-state}
    bash -c "$command"
    cp "$FIXTURE/runtime-state/deployment.json" "$FIXTURE/state.json"
  fi
}
myapp_with_all_locks() { myapp_with_lock "$@"; }
myapp_running_digest() {
  if [[ "${ROLLING_BACK:-0}" == 1 ]]; then printf '%s' "$OLD_DIGEST"
  elif [[ -f "$FIXTURE/started" ]]; then printf '%s' "$NEW_DIGEST"; else printf '%s' "$OLD_DIGEST"; fi
}
myapp_wait_health() {
  [[ "$FAILURE" != health || ! -f "$FIXTURE/started" ]]
}
myapp_services() { printf 'portfolio\n'; }
myapp_login_registry() { :; }
myapp_compose_locked() { touch "$FIXTURE/started"; }
myapp_validate_caddy() { :; }
myapp_verify_public() {
  printf 'PUBLIC\n' >> "$FIXTURE/commands"
  [[ "$FAILURE" != public && "$FAILURE" != public-no-route-change ]]
}
scp() { printf 'SCP\n' >> "$FIXTURE/commands"; }
getent() { printf '192.0.2.1 STREAM\n'; }
''')
            (scripts / 'inspect-release.sh').write_text('[[ "${3:-}" == --preserve-prod-config ]] || exit 94\ncat "$FIXTURE/inspection.json"\n')
            (scripts / 'verify-release.sh').write_text('[[ "${3:-}" == --preserve-prod-config ]] || exit 95\ncat "$FIXTURE/release.json"\n')
            (scripts / 'promote-config.sh').write_text('printf PROMOTED >> "$FIXTURE/commands"; exit 96\n')
            (scripts / 'cleanup-dev.sh').write_text('printf CLEANUP >> "$FIXTURE/commands"\n')
            (scripts / 'caddy-routes.py').write_text('import os\nprint(\'{"changed": \' + (\'false\' if os.path.exists(os.environ["FIXTURE"] + "/resumed") else \'true\') + \'}\')\n')
            environment = dict(os.environ, FIXTURE=temporary, FAILURE=failure, OLD_DIGEST=OLD, NEW_DIGEST=NEW,
                               MYAPP_DEPLOY_APPROVED='1', MYAPP_CADDYFILE=str(directory / 'Caddyfile'),
                               MYAPP_CADDY_HOST='192.0.2.1', MYAPP_SSH_KEY='unused', MYAPP_KNOWN_HOSTS='unused', MYAPP_SSH_USER='unused')
            arguments = ['bash', str(deploy), 'portfolio', '0.4.31', '--preserve-prod-config']
            if failure == 'public-no-route-change':
                (directory / 'resumed').touch()
            first = subprocess.run(arguments, env=environment, text=True, capture_output=True)
            commands = (directory / 'commands').read_text() if (directory / 'commands').exists() else ''
            self.assertNotIn('PROMOTED', commands)
            self.assertNotIn('SSH dev bash -lc tar', commands)
            self.assertNotIn('find /mnt/apps-my/portfolio/config', commands)
            if failure in ('health', 'config-drift'):
                self.assertNotEqual(first.returncode, 0, first.stdout)
                self.assertIn('restore previous production state', first.stderr)
                self.assertIn('/state/deployment.json', commands)
                return
            if failure == 'public-no-route-change':
                self.assertNotEqual(first.returncode, 0, first.stdout)
                self.assertIn('keep the deployment pending for human review', first.stderr)
                self.assertNotIn('restore previous production state', first.stderr)
                self.assertIn('PUBLIC', commands)
                pending = directory / 'myapp-deploy-pending-portfolio.json'
                self.assertTrue(pending.exists())
                self.assertEqual(json.loads(pending.read_text())['version'], '0.4.31')
                environment['FAILURE'] = 'none'
                resumed = subprocess.run(arguments, env=environment, text=True, capture_output=True)
                self.assertEqual(resumed.returncode, 0, resumed.stdout + resumed.stderr)
                self.assertEqual(json.loads((directory / 'state.json').read_text())['version'], '0.4.31')
                self.assertFalse(pending.exists())
                return
            self.assertEqual(first.returncode, 75, first.stdout + first.stderr)
            state = json.loads((directory / 'state.json').read_text())
            self.assertEqual(state['release_commit'], 'e'*40)
            self.assertIsNone(state['accepted_commit'])
            self.assertEqual(state['release_provenance']['baseline_digest'], OLD)
            self.assertEqual(state['previous_digest'], OLD)
            self.assertTrue(state['caddy_reload_pending'])
            (directory / 'resumed').touch()
            second = subprocess.run(arguments + ['--confirm-caddy-reload'], env=environment, text=True, capture_output=True)
            state = json.loads((directory / 'state.json').read_text())
            if failure == 'public':
                self.assertNotEqual(second.returncode, 0)
                self.assertIn('keep the deployment pending', second.stderr)
                self.assertTrue(state['caddy_reload_pending'])
                self.assertTrue((directory / 'myapp-deploy-pending-portfolio.json').exists())
            else:
                self.assertEqual(second.returncode, 0, second.stdout + second.stderr)
                self.assertFalse(state['caddy_reload_pending'])
                self.assertEqual(state['previous_digest'], OLD)
                self.assertFalse((directory / 'myapp-deploy-pending-portfolio.json').exists())
                self.assertIn('Production: deployed portfolio 0.4.31', second.stdout)
                # Complete the real rollback CLI with the same isolated transport.
                rollback = scripts / 'rollback.sh'
                rollback.write_text(rollback.read_text().replace('/opt/data/', temporary + '/').replace('/tmp/myapp-', temporary + '/myapp-'))
                environment.update(MYAPP_ROLLBACK_APPROVED='1', ROLLING_BACK='wrong-digest')
                wrong = subprocess.run(['bash', str(rollback), 'portfolio'], env=environment, text=True, capture_output=True)
                self.assertNotEqual(wrong.returncode, 0)
                self.assertIn('Rollback digest mismatch', wrong.stderr)
                self.assertEqual(json.loads((directory / 'state.json').read_text()), state)
                environment['ROLLING_BACK'] = '1'
                rolled = subprocess.run(['bash', str(rollback), 'portfolio'], env=environment, text=True, capture_output=True)
                self.assertEqual(rolled.returncode, 0, rolled.stdout + rolled.stderr)
                restored = json.loads((directory / 'state.json').read_text())
                self.assertEqual(restored['version'], '0.4.30')
                self.assertEqual(restored['digest'], OLD)
                self.assertEqual(restored['provenance_status'], 'unavailable')
                for field in ('accepted_commit', 'release_commit', 'app_tree', 'release_provenance'):
                    self.assertIsNone(restored[field], field)
                self.assertIn('Rollback healthy: portfolio 0.4.30', rolled.stdout)


if __name__ == '__main__':
    unittest.main(verbosity=2)
