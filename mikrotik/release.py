"""Bundle the RouterOS wizard and print its pinned terminal command. No upload."""
import argparse
import hashlib
import re
import subprocess

from build import HERE, OUT, block_digest


def build_release(repo, tag):
    if not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", repo):
        raise ValueError("Expected owner/repository")
    if not re.fullmatch(r"[a-zA-Z0-9][A-Za-z0-9_.-]*", tag) or ".." in tag:
        raise ValueError("Expected a simple release tag")
    # RouterOS fetch rejects the large redirect headers of GitHub Releases.
    base = f"https://raw.githubusercontent.com/{repo}/refs/tags/{tag}-files"
    source = (HERE / "install.rsc").read_text(encoding="ascii")
    for name in ("lan-stage", "lan-rollback", "usb-watch", "webfig"):
        marker = f"# @include {name}"
        if source.count(marker) != 1:
            raise ValueError(f"Missing or repeated {marker}")
        source = source.replace(marker, (HERE / (name + ".rsc")).read_text(encoding="ascii"))
    source = source.replace("@BASE@", base)
    files = ["boot.tar", "tailscaled"]
    for name in files:
        path = OUT / name
        if not path.is_file() or path.is_symlink() or not 0 < path.stat().st_size < 30 << 20:
            raise ValueError("Build first and check " + name)
        source = source.replace(f"@{name}:digest@", block_digest(path))
        source = source.replace(f"@{name}:size@", str(path.stat().st_size))
    if len(source) >= 60000 or "@include" in source or re.search(r"@[^\s@]+@", source):
        raise ValueError("Unresolved placeholder or wizard too large for fetch")
    data = source.encode("ascii")
    (OUT / "install.rsc").write_bytes(data)
    files.extend(["install.rsc", "LICENSE.tailscale", "DEPENDENCIES.md"])
    checks = "".join(hashlib.sha256((OUT / name).read_bytes()).hexdigest() +
                     "  " + name + "\n" for name in files)
    (OUT / "SHA256SUMS").write_bytes(checks.encode("ascii"))
    digest = hashlib.sha512(data).hexdigest()
    return ('{ :if ([:len [/system/package/find where name="container" and disabled=no]]=0) '
            'do={:error "Install the matching container package first"}; '
            f':local s ([/tool/fetch url="{base}/install.rsc" check-certificate=yes '
            'output=user as-value]->"data"); '
            f':if ([:convert $s transform=sha512 to=hex]!="{digest}") '
            'do={:error "Installer checksum mismatch"}; [:parse $s] }')


def stage_files(tag):
    """Create an independent local distribution tag, leaving the index alone."""
    def git(*args, data=None):
        raw = data.encode("ascii") if data is not None else None
        return subprocess.check_output(["git", *args], cwd=HERE, input=raw).decode("ascii").strip()

    entries = []
    files = ("boot.tar", "tailscaled", "install.rsc", "LICENSE.tailscale",
             "DEPENDENCIES.md", "SHA256SUMS")
    for name in sorted(files):
        path = OUT / name
        if not path.is_file() or path.is_symlink():
            raise ValueError("Unexpected release file: " + name)
        oid = git("hash-object", "--no-filters", "-w", str(path))
        entries.append(f"100644 blob {oid}\t{name}\n")
    tree = git("mktree", data="".join(entries))
    commit = git("commit-tree", tree, "-m", f"RouterOS downloads for {tag}")
    git("tag", tag + "-files", commit)
    print("Review the local tag before publishing:", tag + "-files", commit)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("repo", help="GitHub release owner/repository")
    parser.add_argument("tag")
    parser.add_argument("--stage-files", action="store_true",
                        help="Create the local TAG-files tag with six release files")
    args = parser.parse_args()
    print(build_release(args.repo, args.tag))
    if args.stage_files:
        stage_files(args.tag)
