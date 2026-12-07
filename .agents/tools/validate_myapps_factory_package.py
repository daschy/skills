#!/usr/bin/env python3
"""Static instruction-package checks; no app/controller/helper execution."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import tempfile

DOC_FILES={
 'SKILL.md','references/package-guide.md','references/workflow-record.md',
 'references/cicd-artifacts.md','references/execution-playbook.md',
 'references/release-and-controls.md','references/dev-deployment.md',
}
SCRIPT_FILES={
 'scripts/accept.sh','scripts/caddy-routes.py','scripts/cleanup-dev.sh',
 'scripts/deploy.sh','scripts/dev-git.sh','scripts/develop.sh',
 'scripts/homarr-sync.sh','scripts/inspect-release.sh','scripts/json-helper.py',
 'scripts/logs.sh','scripts/myapp-lib.sh','scripts/preflight.sh',
 'scripts/promote-config.sh','scripts/redact-logs.py','scripts/restart.sh',
 'scripts/rollback.sh','scripts/status.sh','scripts/validate-app.sh',
 'scripts/verify-release.sh',
}
EVAL_FILES={'evals/evals.json','evals/files/.gitkeep'}
FILES=DOC_FILES|SCRIPT_FILES|EVAL_FILES
FORBIDDEN=re.compile(r'https?://|git@|api\.github\.com|\bmyapps?-cicd\b|daschy/|/opt/data|/mnt/|\bProject\s+\d+\b|\bmyapps-dark\b|\bMyApps\s+Dark\b',re.I)
LINK=re.compile(r'\[[^\]]+\]\(([^)]+)\)')
def slug(text):return re.sub(r'[^\w\s-]','',text.lower()).replace(' ','-')
def inspect(root):
 root=root.resolve();entries=list(root.rglob('*'))
 if any(p.is_symlink() for p in entries):raise ValueError('Package must not contain symlinks')
 actual={str(p.relative_to(root)) for p in entries if p.is_file()}
 if actual!=FILES:raise ValueError('Unexpected/missing package files: '+repr(sorted(actual^FILES)))
 linked=0;anchors=0
 for relative in sorted(DOC_FILES):
  path=root/relative;text=path.read_text(encoding='utf-8')
  if FORBIDDEN.search(text):raise ValueError('Fixed external reference or retired skill identity: '+relative)
  for target in LINK.findall(text):
   if re.match(r'^[A-Za-z][A-Za-z0-9+.-]*:',target) or target.startswith(('/', '\\')):raise ValueError('Nonlocal link: '+relative)
   name,_,anchor=target.partition('#');dest=(path.parent/name).resolve() if name else path
   if not dest.is_relative_to(root) or not dest.is_file():raise ValueError('Missing/outside package link: '+relative+' -> '+target)
   linked+=1
   if anchor:
    headings={slug(h.strip()) for h in re.findall(r'^#{1,6}\s+(.+)$',dest.read_text(),re.M)}
    if anchor not in headings:raise ValueError('Missing section: '+relative+' -> '+target)
    anchors+=1
 skill=(root/'SKILL.md').read_text()
 if not skill.startswith('---\n') or '\n---\n' not in skill[4:]:raise ValueError('Missing skill frontmatter')
 metadata=skill.split('---',2)[1]
 allowed={'name','description','license','compatibility','metadata','allowed-tools'}
 top_level=re.findall(r'^([A-Za-z0-9_-]+):',metadata,re.M)
 if set(top_level)-allowed:raise ValueError('Unsupported top-level skill metadata: '+repr(sorted(set(top_level)-allowed)))
 if not re.search(r'^name: myapps-factory$',metadata,re.M):raise ValueError('Wrong skill name')
 description=re.search(r'^description: (.+)$',metadata,re.M)
 if not description or not description.group(1).strip() or len(description.group(1))>1024:raise ValueError('Invalid Agent Skills description')
 compatibility=re.search(r'^compatibility: (.*)$',metadata,re.M)
 if compatibility and len(compatibility.group(1))>500:raise ValueError('Invalid Agent Skills compatibility length')
 metadata_block=re.search(r'^metadata:\s*\n((?:[ \t]+.*(?:\n|$))*)',metadata,re.M)
 if metadata_block:
  for line in metadata_block.group(1).splitlines():
   if line.strip() and not re.fullmatch(r'  [A-Za-z0-9_-]+: "[^"\n]*"',line):raise ValueError('Agent Skills metadata values must be flat strings')
 version=re.search(r'^  version: "([0-9]+\.[0-9]+\.[0-9]+)"$',metadata_block.group(1) if metadata_block else '',re.M)
 if not version:raise ValueError('Missing explicit version')
 if re.findall(r'^### (\d+)\. ',skill,re.M)!=[str(n) for n in range(1,12)] or skill.count('**Done when:**')!=11:raise ValueError('Incomplete ordered flow/completion criteria')
 return {'package_files':len(actual),'version':version.group(1),'local_links':linked,'section_links':anchors,'external_project_or_skill_references':0,'source_sha256':{name:hashlib.sha256((root/name).read_bytes()).hexdigest() for name in sorted(actual)}}
def main():
 parser=argparse.ArgumentParser();parser.add_argument('package',type=Path);parser.add_argument('--archive-manifest',type=Path);args=parser.parse_args()
 result=inspect(args.package)
 scratch=Path(os.environ.get('TMPDIR',Path.home()/'cache/scratch'));scratch.mkdir(parents=True,exist_ok=True)
 with tempfile.TemporaryDirectory(prefix='myapps-factory-package-',dir=scratch) as temporary:
  isolated=Path(temporary)/'package';shutil.copytree(args.package,isolated);copy=inspect(isolated)
  if copy!=result:raise ValueError('Standalone-copy package differs')
 result['standalone_copy_validated']=True
 if args.archive_manifest:
  manifest=json.loads(args.archive_manifest.read_text());archive=args.archive_manifest.parent
  for name,digest in manifest['moved_unchanged'].items():
   if hashlib.sha256((archive/name).read_bytes()).hexdigest()!=digest:raise ValueError('Historical archive changed: '+name)
  result['historical_files_preserved']=len(manifest['moved_unchanged'])
 result['validation_scope']='static documentation, script inventory and copyability only; no app tests or deployment helpers executed'
 print(json.dumps(result,indent=2))
if __name__=='__main__':main()
