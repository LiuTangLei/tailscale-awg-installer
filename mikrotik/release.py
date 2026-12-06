"""Bundle the RouterOS wizard and print its pinned terminal command. No upload."""
import argparse
import hashlib
import re

from build import HERE, OUT, block_digest


def build_release(repo, tag):
    if not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", repo):
        raise ValueError("Expected owner/repository")
    if not re.fullmatch(r"[A-Za-z0-9_.-]+", tag):
        raise ValueError("Expected a simple release tag")
    base = f"https://github.com/{repo}/releases/download/{tag}"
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


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("repo", help="GitHub release owner/repository")
    parser.add_argument("tag")
    args = parser.parse_args()
    print(build_release(args.repo, args.tag))
