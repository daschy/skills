#!/usr/bin/env python3
"""Isolated real release verifier; no SSH, registry or production writes."""
import copy
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
COMMIT = 'b' * 40
TREE = 'c' * 40
DIGEST = 'sha256:' + 'd' * 64

class Eligibility(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.prod = dict(name='portfolio', version='0.4.30', digest='sha256:'+'a'*64,
            config_sha256='e'*64, dev_port=19031, prod_port=18031,
            public_health_marker='HEALTH_OK', public_root_marker='Portfolio', public_root_path='/')
        self.accepted = dict(self.prod, accepted_commit='a'*40, app_tree='a'*40)
        self.pr = dict(number=82, url='https://github.com/daschy/server-myapps/pull/82',
            state='MERGED', baseRefName='main', mergeCommit={'oid': COMMIT},
            changedFiles=1, files=[{'path':'app-portfolio/VERSION'}])
        self.images = {p: {'config': {'Labels': {
            'org.opencontainers.image.revision': COMMIT,
            'org.opencontainers.image.version': '0.4.31',
            'io.ertola.myapp.app-tree': TREE, 'io.ertola.myapp.name': 'portfolio',
            'org.opencontainers.image.source': 'https://github.com/daschy/server-myapps'}}}
            for p in ('linux/amd64', 'linux/arm64')}
        self.env = dict(os.environ, MYAPP_DEPLOY_APPROVED='1', MYAPP_RELEASE_COMMIT=COMMIT,
            MYAPP_RELEASE_TREE=TREE, MYAPP_VERSION_DIGEST=DIGEST, MYAPP_LATEST_DIGEST=DIGEST,
            MYAPP_VERSION_PLATFORMS='linux/amd64,linux/arm64', MYAPP_LATEST_PLATFORMS='linux/amd64,linux/arm64',
            MYAPP_LATEST_VERSION='0.4.31')
    def run_verifier(self, package='myapp-cicd', version='0.4.31', preserve=True):
        directory=Path(self.tmp.name)
        for key, value in [('PRODUCTION',self.prod), ('ACCEPTANCE',self.accepted)]:
            path=directory/(key+'.json'); path.write_text(json.dumps(value))
            self.env['MYAPP_'+key+'_FILE']=str(path)
        self.env['MYAPP_RELEASE_PR_JSON']=json.dumps(self.pr)
        self.env['MYAPP_IMAGE_PROVENANCE']=json.dumps(self.images)
        args=['bash', str(ROOT/'skills'/package/'scripts/verify-release.sh'), 'portfolio', version]
        if preserve: args += ['--preserve-prod-config']
        return subprocess.run(args, env=self.env, text=True, capture_output=True)
    def test_approved_newer_merged_image_ignores_stale_acceptance(self):
        for package in ('myapp-cicd','myapps-factory'):
            with self.subTest(package=package):
                old=copy.deepcopy(self.accepted)
                result=self.run_verifier(package)
                self.assertEqual(result.returncode,0,result.stderr)
                release=json.loads(result.stdout)
                self.assertEqual(release['version'],'0.4.31')
                self.assertEqual(release['app_tree'],TREE)
                self.assertIsNone(release['accepted_commit'])
                self.assertEqual(release['config_sha256'],self.prod['config_sha256'])
                self.assertEqual(release['release_provenance']['policy'],'merged-approved-image-only')
                self.assertEqual(json.loads(Path(self.env['MYAPP_ACCEPTANCE_FILE']).read_text()),old)


    def test_guards_fail_closed_one_variable_at_a_time(self):
        cases = [
            ('approval', lambda: self.env.update(MYAPP_DEPLOY_APPROVED='0')),
            ('same version', lambda: self.prod.update(version='0.4.31')),
            ('downgrade', lambda: self.prod.update(version='0.4.32')),
            ('unmerged', lambda: self.pr.update(state='OPEN')),
            ('wrong base', lambda: self.pr.update(baseRefName='dev')),
            ('wrong merge', lambda: self.pr.update(mergeCommit={'oid':'a'*40})),
            ('wrong app', lambda: self.pr.update(files=[{'path':'app-other/VERSION'}])),
            ('latest drift', lambda: self.env.update(MYAPP_LATEST_DIGEST='sha256:'+'f'*64)),
            ('missing platform', lambda: self.env.update(MYAPP_VERSION_PLATFORMS='linux/amd64')),
            ('invalid digest', lambda: self.env.update(MYAPP_VERSION_DIGEST='sha256:x',MYAPP_LATEST_DIGEST='sha256:x')),
            ('invalid version', lambda: self.env.update(MYAPP_LATEST_VERSION='01.2.3')),
            ('missing baseline', lambda: self.prod.pop('config_sha256')),
        ]
        for label, change in cases:
            with self.subTest(label=label):
                self.setUp(); change()
                result=self.run_verifier(version='' if label=='invalid version' else '0.4.31')
                self.assertNotEqual(result.returncode,0,result.stdout)
        for platform in ('linux/amd64','linux/arm64'):
            for label in ('org.opencontainers.image.revision','org.opencontainers.image.version',
                          'org.opencontainers.image.source','io.ertola.myapp.app-tree','io.ertola.myapp.name'):
                with self.subTest(platform=platform,label=label):
                    self.setUp(); self.images[platform]['config']['Labels'][label]='wrong'
                    self.assertNotEqual(self.run_verifier().returncode,0)
    def test_stale_or_missing_dev_acceptance_is_not_release_authority(self):
        self.accepted={}
        result=self.run_verifier()
        self.assertEqual(result.returncode,0,result.stderr)
    def test_ordinary_promotion_still_requires_exact_acceptance(self):
        result=self.run_verifier(preserve=False)
        self.assertNotEqual(result.returncode,0)
        self.assertIn('not the accepted version',result.stderr)


    def test_inspection_reads_immutable_merged_image_without_dev_acceptance(self):
        # Exercise real inspector/parser with isolated transport boundaries.
        for package in ('myapp-cicd', 'myapps-factory'):
            with self.subTest(package=package):
                directory=Path(self.tmp.name)/package
                directory.mkdir()
                source=ROOT/'skills'/package/'scripts'
                for name in ('inspect-release.sh', 'json-helper.py'):
                    (directory/name).write_bytes((source/name).read_bytes())
                (directory/'myapp-lib.sh').write_text(r'''#!/usr/bin/env bash
set -euo pipefail
myapp_validate_name() { [[ "$1" == portfolio ]]; }
myapp_login_registry() { :; }
myapp_json() { python3 "$SCRIPT_DIR/json-helper.py" "$@"; }
myapp_ssh() {
  printf '%s\n' "$*" >> "$TEST_CALLS"
  case "$*" in
    *acceptance.json*) return 91;;
    *'--raw'*) printf '%s' '{"manifests":[{"platform":{"os":"linux","architecture":"amd64"}},{"platform":{"os":"linux","architecture":"arm64"}}]}';;
    *'{{.Manifest.Digest}}'*) printf '%s' "$MYAPP_VERSION_DIGEST";;
    *'{{json .Image}}'*) printf '%s' "$MYAPP_IMAGE_PROVENANCE";;
    *'merge-base --is-ancestor'*) [[ "${TEST_NOT_ANCESTOR:-0}" == 0 ]];;
    *VERSION*) printf '%s' "${TEST_SOURCE_VERSION:-0.4.31}";;
    *rev-parse*app-portfolio*) printf '%s' "$MYAPP_RELEASE_TREE";;
    *rev-parse*) printf '%s' "$MYAPP_RELEASE_COMMIT";;
    *) return 92;;
  esac
}
''')
                (directory/'dev-git.sh').write_text('#!/usr/bin/env bash\nexit 0\n')
                (directory/'gh').write_text(r'''#!/usr/bin/env bash
set -euo pipefail
if [[ "$1" == api ]]; then
  printf '[{"number":82,"merged_at":"2026-11-14T00:00:00Z","base":{"ref":"main"},"merge_commit_sha":"%s"}]' "$MYAPP_RELEASE_COMMIT"
else
  printf '%s' "$MYAPP_RELEASE_PR_JSON"
fi
''')
                (directory/'gh').chmod(0o755)
                self.env.update(MYAPP_IMAGE_PROVENANCE=json.dumps(self.images), MYAPP_RELEASE_PR_JSON=json.dumps(self.pr),
                                PATH=str(directory)+os.pathsep+os.environ['PATH'], TEST_CALLS=str(directory/'calls'))
                command=['bash',str(directory/'inspect-release.sh'),'portfolio','0.4.31','--preserve-prod-config']
                result=subprocess.run(command,env=self.env,text=True,capture_output=True)
                self.assertEqual(result.returncode,0,result.stderr)
                inspection=json.loads(result.stdout)
                self.assertEqual(inspection['release_pr'],self.pr)
                self.assertEqual(inspection['image_provenance'],self.images)
                calls=(directory/'calls').read_text()
                self.assertNotIn('acceptance.json',calls)
                self.assertIn('ghcr.io/daschy/portfolio@'+DIGEST,calls)
                self.assertIn('merge-base --is-ancestor',calls)
                for key,value in [('TEST_NOT_ANCESTOR','1'),('TEST_SOURCE_VERSION','0.4.29')]:
                    with self.subTest(rejection=key):
                        result=subprocess.run(command,env=dict(self.env,**{key:value}),text=True,capture_output=True)
                        self.assertNotEqual(result.returncode,0)

    def test_runtime_recovery_baseline_is_checked_before_backup(self):
        for package in ('myapp-cicd','myapps-factory'):
            text=(ROOT/'skills'/package/'scripts/deploy.sh').read_text()
            start=text.index('if [[ "$preserve_prod_config" == 1 && "$pending_state_matches" == 0 ]]; then')
            end=text.index('if [[ "$pending_at_start" != 1 ]]; then\n  myapp_with_all_locks',start)
            block=text[start:end]
            setup=r'''set -euo pipefail
preserve_prod_config=1
pending_state_matches=0
pending_at_start=0
name=portfolio
digest=sha256:candidate
previous_digest=sha256:fixture
release_json='{"release_provenance":{"baseline_digest":"sha256:fixture"}}'
myapp_running_digest() { printf '%s' "${TEST_RUNNING_DIGEST:-ghcr.io/daschy/portfolio@sha256:fixture}"; }
myapp_wait_health() { [[ "${TEST_UNHEALTHY:-0}" == 0 ]]; }
'''
            result=subprocess.run(['bash','-c',setup+block],text=True,capture_output=True)
            self.assertEqual(result.returncode,0,result.stderr)
            for change in ['previous_digest=sha256:drifted\n','TEST_RUNNING_DIGEST=sha256:drifted\n','TEST_UNHEALTHY=1\n']:
                result=subprocess.run(['bash','-c',setup+change+block],text=True,capture_output=True)
                if change == 'TEST_UNHEALTHY=1\n' and package == 'myapps-factory':
                    self.assertEqual(result.returncode,0,result.stderr)
                else:
                    self.assertNotEqual(result.returncode,0,result.stdout)

if __name__=='__main__': unittest.main()
