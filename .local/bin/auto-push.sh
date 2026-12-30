#!/usr/bin/env bash
# Envia os dotfiles, seus submódulos e os repositórios do SSD WDC.
set -euo pipefail
export PATH="/usr/local/bin:/usr/bin:/bin:${PATH:-}"
export GIT_TERMINAL_PROMPT=0
export GIT_SSH_COMMAND="${GIT_SSH_COMMAND:-ssh -o BatchMode=yes -o ConnectTimeout=15}"
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles-auto-push"
mkdir -p "$state_dir"
exec 9>"$state_dir/run.lock"
flock -n 9 || exit 0
python3 - "$@" <<'PY'
import os
import re
import subprocess
import sys
from urllib.parse import urlsplit
from pathlib import Path

args = sys.argv[1:]
if args not in ([], ["--dry-run"]):
    raise SystemExit("Uso: auto-push.sh [--dry-run]")
dry = bool(args)
root = Path(os.environ.get("DOTFILES_ROOT", str(Path.home()))).resolve()
visited = set()
errors = []
excluded_submodules = {
    ".config/dunst",
    ".config/prelude-personal",
    ".config/zen-cal",
}

def git(repo, *args, check=True):
    result = subprocess.run(["git", "-C", str(repo), *args], capture_output=True, text=True)
    if check and result.returncode:
        raise RuntimeError(f"{repo}: git {args[0]} falhou: {result.stderr.strip()}")
    return result

def github_owner(url):
    if "://" in url:
        parsed = urlsplit(url)
        host, path = parsed.hostname, parsed.path
    else:
        match = re.match(r"(?:[^@/]+@)?([^:/]+):(.+)", url)
        if not match:
            return None
        host, path = match.groups()
    parts = path.strip("/").split("/")
    if host and host.lower() == "github.com" and len(parts) >= 2:
        return parts[0].lower()
    return None

def push_owners(repo, remote):
    urls = git(repo, "remote", "get-url", "--push", "--all", remote).stdout.splitlines()
    return [github_owner(url) for url in urls]

def is_repo(path):
    if not (path / ".git").exists():
        return False
    result = git(path, "rev-parse", "--show-toplevel", check=False)
    return result.returncode == 0 and Path(result.stdout.strip()).resolve() == path.resolve()

def submodules(repo):
    """Apenas gitlinks do índice que também estejam declarados e inicializados."""
    links = {}
    for entry in git(repo, "ls-files", "--stage", "-z").stdout.split("\0"):
        if entry.startswith("160000 ") and "\t" in entry:
            links[entry.split("\t", 1)[1]] = None
    modules = repo / ".gitmodules"
    if modules.is_file():
        result = git(repo, "config", "--null", "--file", str(modules),
                     "--get-regexp", r"^submodule\..*\.path$", check=False)
        if result.returncode not in (0, 1):
            raise RuntimeError(f"{repo}: .gitmodules inválido")
        for entry in result.stdout.split("\0"):
            if entry and "\n" in entry:
                key, path = entry.split("\n", 1)
                if path in links:
                    links[path] = key[:-5]  # submodule.<nome>, sem .path
    present, excluded = [], []
    for path, name in links.items():
        if path in excluded_submodules:
            excluded.append(path)
            print(f"[ignorado] push automático desativado para submódulo: {repo / path}", flush=True)
            continue
        child = (repo / path).resolve()
        if not child.is_relative_to(repo) or child == repo:
            raise RuntimeError(f"{repo}: caminho de submódulo inválido: {path}")
        if name and is_repo(child):
            present.append((child, name))
        else:
            excluded.append(path)
            print(f"[ignorado] submódulo ausente ou não inicializado: {repo / path}", flush=True)
    return present, excluded

def sync(repo, module_name=None, parent=None, parent_branch=""):
    repo = repo.resolve()
    if repo in visited:
        return True
    visited.add(repo)
    try:
        if not is_repo(repo):
            raise RuntimeError(f"Não é a raiz de um repositório: {repo}")
        branch = git(repo, "symbolic-ref", "--quiet", "--short", "HEAD", check=False).stdout.strip()
        remotes = git(repo, "remote").stdout.splitlines()
        remote = next((r for r in ("personal", "origin") if r in remotes), None)
        if not remote and len(remotes) == 1:
            remote = remotes[0]
        if not remote:
            raise RuntimeError(f"{repo}: remoto não definido de forma inequívoca")
        if remote != "personal" and root_owner and any(
            owner and owner != root_owner for owner in push_owners(repo, remote)
        ):
            print(f"[ignorado] {repo}: origin aponta para outro proprietário; configure um remoto personal para enviar ao seu fork.", flush=True)
            return True
        if not branch and module_name and parent:
            configured = git(parent, "config", "--file", ".gitmodules",
                             "--get", module_name + ".branch", check=False).stdout.strip()
            branch = parent_branch if configured == "." else configured
        if not branch:
            default = git(repo, "symbolic-ref", "--quiet", f"refs/remotes/{remote}/HEAD", check=False).stdout.strip()
            prefix = f"refs/remotes/{remote}/"
            if default.startswith(prefix):
                branch = default[len(prefix):]
        if not branch and not dry:
            result = git(repo, "ls-remote", "--symref", remote, "HEAD", check=False)
            for line in result.stdout.splitlines():
                if line.startswith("ref: refs/heads/") and line.endswith("\tHEAD"):
                    branch = line[len("ref: refs/heads/"):-len("\tHEAD")]
                    break
        if not branch or git(repo, "check-ref-format", "refs/heads/" + branch, check=False).returncode:
            raise RuntimeError(f"{repo}: não foi possível determinar o ramo de destino")
        children, excluded = submodules(repo)
        ok = True
        for child, name in children:
            if not sync(child, name, repo, branch):
                ok = False
        if not ok:
            raise RuntimeError(f"{repo}: envio adiado por falha em submódulo")
        if git(repo, "ls-files", "--unmerged").stdout:
            raise RuntimeError(f"{repo}: conflitos não resolvidos")
        if dry:
            print(f"[simulação] {repo} -> {remote}/{branch}", flush=True)
            return True
        if repo == root and ssd.is_relative_to(root):
            path = ssd.relative_to(root).as_posix()
            # O SSD nunca deve ser incorporado ao repositório de dotfiles.
            if git(repo, "check-ignore", "--quiet", "--", path, check=False).returncode != 0:
                excluded.append(path)
        paths = ["."] + [":(top,exclude,literal)" + path for path in excluded]
        ref = "refs/heads/" + branch
        exists = git(repo, "ls-remote", "--exit-code", "--heads", remote, ref, check=False)
        if exists.returncode == 0:
            git(repo, "fetch", "--no-tags", remote, ref)
            if git(repo, "merge-base", "--is-ancestor", "FETCH_HEAD", "HEAD", check=False).returncode:
                clean = not git(repo, "status", "--porcelain=v1", "--untracked-files=normal", "--", *paths).stdout
                if clean and git(repo, "merge-base", "--is-ancestor", "HEAD", "FETCH_HEAD", check=False).returncode == 0:
                    print(f"[ignorado] {repo}: cópia limpa já coberta pelo remoto", flush=True)
                    return True
                raise RuntimeError(f"{repo}: integre {remote}/{branch} antes do envio")
        elif exists.returncode != 2:
            raise RuntimeError(f"{repo}: não foi possível consultar {remote}: {exists.stderr.strip()}")
        # Não remove gitlinks ausentes nem incorpora repositórios independentes.
        git(repo, "add", "--all", "--", *paths)
        diff = git(repo, "diff", "--cached", "--quiet", check=False)
        if diff.returncode == 1:
            git(repo, "commit", "-m", "chore: automatic configuration update")
        elif diff.returncode != 0:
            raise RuntimeError(f"{repo}: falha ao verificar alterações")
        result = git(repo, "push", "--recurse-submodules=check", remote, "HEAD:" + ref)
        print(f"[enviado] {repo} -> {remote}/{branch}", flush=True)
        return True
    except Exception as exc:
        errors.append(str(exc))
        print(f"ERRO: {exc}", file=sys.stderr, flush=True)
        return False

if not is_repo(root):
    raise SystemExit(f"Repositório raiz inválido: {root}")
root_remotes = git(root, "remote").stdout.splitlines()
root_remote = next((r for r in ("personal", "origin") if r in root_remotes), None)
owners = push_owners(root, root_remote) if root_remote else []
root_owner = owners[0] if owners else None
root_children, _ = submodules(root)
root_child_paths = {p for p, _ in root_children}
ssd = Path(os.environ.get("WDC_SSD_MOUNT", str(Path.home() / "Personal-SSD"))).resolve()
ssd_uuid = os.environ.get("WDC_SSD_UUID", "c3895269-8849-4534-b451-a034917f0b39")
independent = []
mount = subprocess.run(["findmnt", "-n", "-o", "UUID", "--mountpoint", str(ssd)],
                       capture_output=True, text=True)
if mount.returncode != 0 or mount.stdout.strip().lower() != ssd_uuid.lower():
    print(f"[ignorado] SSD WDC não está montado em {ssd} com o UUID esperado.", flush=True)
else:
    device = ssd.stat().st_dev
    for directory, dirs, _ in os.walk(ssd, followlinks=False):
        current = Path(directory)
        dirs[:] = [name for name in dirs if name != ".git" and not (current / name).is_symlink()
                   and (current / name).stat().st_dev == device]
        if is_repo(current):
            if current not in root_child_paths:
                independent.append(current)
            dirs.clear()  # Submódulos são tratados por sync().
    independent.sort(key=str)
sync(root)
for repo in independent:
    sync(repo)
sys.exit(1 if errors else 0)
PY
