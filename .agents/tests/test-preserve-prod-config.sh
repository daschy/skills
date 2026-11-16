#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
python3 - "$ROOT" <<'PY'
from pathlib import Path
import subprocess, sys
root = Path(sys.argv[1])
text = (root / 'skills/myapp-cicd/scripts/deploy.sh').read_text()
assert '--preserve-prod-config)' in text, 'Missing preserve-production-config option'
assert '.preserve_prod_config' in text, 'Preservation choice must survive resume'
block = text[text.index('if [[ \"$preserve_prod_config\" == 0 ]]; then\n  dev_config_sha='):text.index('temporary_dir=$(mktemp -d)')]
common = '''set -euo pipefail
name=portfolio
SCRIPT_DIR=/unused
accepted_config_sha=devhash
previous='{"config_sha256":"prodhash"}'
release_json='{}'
myapp_json() { jq -r "$2"; }
myapp_ssh() { case "$1" in dev) [[ "${TEST_NO_DEV:-0}" == 0 ]] || return 92; printf devhash;; prod) printf "${TEST_PROD_HASH:-prodhash}";; *) return 91;; esac; }
rollback_on_error() { exit "$1"; }
bash() { printf '%s' "${TEST_PROMOTED_HASH:-promotedhash}"; }
'''
for mode, expected in [('1', 'prodhash'), ('0', 'promotedhash')]:
    setup = common + f'preserve_prod_config={mode}\n'
    if mode == '0': setup += 'accepted_config_sha=devhash\n'
    script = setup + block + '\nprintf "RESULT=%s\\n" "$config_sha"\n'
    # The normal branch must still reject an unaccepted promoted checksum.
    result = subprocess.run(['bash', '-c', script], text=True, capture_output=True)
    if mode == '1':
        assert result.returncode == 0 and 'RESULT=prodhash' in result.stdout, result
    else:
        assert result.returncode != 0, 'Promoted dev checksum mismatch was accepted'
result = subprocess.run(['bash', '-c', common + 'preserve_prod_config=1\nTEST_NO_DEV=1\n' + block], text=True, capture_output=True)
assert result.returncode == 0, 'Image-only release must not inspect Dev configuration'
result = subprocess.run(['bash', '-c', common + 'preserve_prod_config=1\nTEST_PROD_HASH=drifted\n' + block], text=True, capture_output=True)
assert result.returncode != 0, 'Production config baseline drift must block release'
assert 'restore_config=' in text, 'Recovery config restoration must be independently scoped'
assert 'if [[ "$preserve_prod_config" == 0 ]]' in text, 'Image-only recovery must preserve production database'
result = subprocess.run(['bash', '-c', common + 'preserve_prod_config=0\nTEST_PROMOTED_HASH=devhash\n' + block + '\nprintf "RESULT=%s" "$config_sha"'], text=True, capture_output=True)
assert result.returncode == 0 and 'RESULT=devhash' in result.stdout, result
recovery = text[text.index('rollback_on_error() {'):text.index('trap rollback_on_error ERR')]
for mode in ('0', '1'):
    setup = f'''set -euo pipefail
preserve_prod_config={mode}
mutation_started=1
public_verification_started=0
name=portfolio
backup_dir=/safe-fixture
previous_version=0.4.29
pending_file=/nonexistent-fixture-pending
myapp_with_lock() {{ printf '%s\\n' "$*"; }}
'''
    result = subprocess.run(['bash', '-c', setup + recovery + '\nrollback_on_error 1'], text=True, capture_output=True)
    assert result.returncode == 1, result
    deletes = 'find /mnt/apps-my/portfolio/config' in result.stdout
    assert deletes == (mode == '0'), result
    if mode == '1': assert 'cp -a /safe-fixture/config/' not in result.stdout, result
print('PASS preserve-prod-config: config selection, drift rejection, normal promotion and both real recovery command paths')
PY
