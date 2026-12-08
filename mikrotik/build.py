"""Build the pinned ARMv7 client and its RouterOS container locally."""
from pathlib import Path
import hashlib
import os
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
OUT = HERE / "out"
SOURCE = "https://github.com/LiuTangLei/tailscale.git"
VERSION = "1.106.4"
REV = "0c9ba95148691c940c355a3c388daf5de9460432"
KEEP = set("""
    bakedroots dns health ipnbus nattraversal osrouter peerapiclient
    udptransport unixsocketidentity useexitnode useroutes tailnetlock portmapper
    advertiseroutes iptables taildrop peerapiserver c2n
""".split())


def tags(core):
    features = sorted(p.stem[len("feature_"):-len("_enabled")]
                      for p in (core / "feature/buildfeatures").glob("feature_*_enabled.go"))
    if not KEEP.issubset(features):
        raise SystemExit("Missing build features: " + str(KEEP.difference(features)))
    return ",".join(["ts_include_cli", "netgo", "osusergo"] +
                    ["ts_omit_" + f for f in features if f not in KEEP])


def block_digest(path):
    # RouterOS /file/read is bounded. Hash the concatenated raw block hashes.
    result = hashlib.sha512()
    with path.open("rb") as src:
        for chunk in iter(lambda: src.read(32768), b""):
            result.update(hashlib.sha512(chunk).digest())
    return result.hexdigest()


def build_client(core):
    """Build from a clean checkout of REV, including a local release clone."""
    OUT.mkdir(exist_ok=True)
    binary = OUT / "tailscaled"
    rev = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=core, text=True).strip()
    if rev != REV:
        raise SystemExit("Unexpected source revision: " + rev)
    if subprocess.check_output(["git", "status", "--porcelain"], cwd=core, text=True).strip():
        raise SystemExit("Build source must be clean")
    shutil.copyfile(core / "LICENSE", OUT / "LICENSE.tailscale")
    shutil.copyfile(core / "licenses/tailscale.md", OUT / "DEPENDENCIES.md")
    env = dict(os.environ, CGO_ENABLED="0", GOOS="linux", GOARCH="arm",
               GOARM="7", GOTOOLCHAIN="go1.27.4", GOWORK="off", GOFLAGS="",
               GOMAXPROCS="2", GOPROXY="https://proxy.golang.org",
               GOSUMDB="sum.golang.org", GOPRIVATE="", GONOSUMDB="")
    ld = ("-s -w -buildid= -X tailscale.com/version.shortStamp=" + VERSION +
          " -X tailscale.com/version.longStamp=" + VERSION + "-routeros" +
          " -X tailscale.com/version.gitCommitStamp=" + REV)
    subprocess.run(["go", "build", "-mod=readonly", "-p=2", "-trimpath",
                    "-buildvcs=false", "-tags", tags(core), "-ldflags", ld,
                    "-o", str(binary), "./cmd/tailscaled"], cwd=core, env=env, check=True)
    return binary


def build_image(binary):
    image = OUT / "boot.tar"
    sha = hashlib.sha256(binary.read_bytes()).hexdigest()
    subprocess.run(["docker", "buildx", "build", "--platform=linux/arm/v7",
                    "--provenance=false", "--build-arg", "BINARY_SHA256=" + sha,
                    "--output", "type=docker,dest=out/boot.tar",
                    "--tag", "tsawg-routeros:" + VERSION, "."], cwd=HERE, check=True)
    print("Client SHA256:", sha)
    print("Boot archive block digest:", block_digest(image))
    print("Local files:", image, binary)


def main():
    with tempfile.TemporaryDirectory() as tmp:
        core = Path(tmp) / "src"
        subprocess.run(["git", "clone", "-c", "core.autocrlf=false", "--depth=1",
                        "--branch", "v" + VERSION, SOURCE, str(core)], check=True)
        binary = build_client(core)
    build_image(binary)


if __name__ == "__main__":
    main()
