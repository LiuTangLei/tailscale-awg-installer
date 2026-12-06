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
VERSION = "1.104.7"
REV = "a32d18362c987e5007eab9f76c69118947a7b047"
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


def main():
    OUT.mkdir(exist_ok=True)
    binary, image = OUT / "tailscaled", OUT / "boot.tar"
    with tempfile.TemporaryDirectory() as tmp:
        core = Path(tmp) / "src"
        subprocess.run(["git", "clone", "-c", "core.autocrlf=false", "--depth=1",
                        "--branch", "v" + VERSION, SOURCE, str(core)], check=True)
        rev = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=core, text=True).strip()
        if rev != REV:
            raise SystemExit("Unexpected source revision: " + rev)
        shutil.copyfile(core / "LICENSE", OUT / "LICENSE.tailscale")
        shutil.copyfile(core / "licenses/tailscale.md", OUT / "DEPENDENCIES.md")
        env = dict(os.environ, CGO_ENABLED="0", GOOS="linux", GOARCH="arm",
                   GOARM="7", GOTOOLCHAIN="go1.27.4", GOWORK="off", GOFLAGS="")
        ld = ("-s -w -buildid= -X tailscale.com/version.shortStamp=" + VERSION +
              " -X tailscale.com/version.longStamp=" + VERSION + "-routeros-test" +
              " -X tailscale.com/version.gitCommitStamp=" + REV)
        subprocess.run(["go", "build", "-mod=readonly", "-p=5", "-trimpath",
                        "-buildvcs=false", "-tags", tags(core), "-ldflags", ld,
                        "-o", str(binary), "./cmd/tailscaled"], cwd=core, env=env, check=True)
    sha = hashlib.sha256(binary.read_bytes()).hexdigest()
    subprocess.run(["docker", "buildx", "build", "--platform=linux/arm/v7",
                    "--provenance=false", "--build-arg", "BINARY_SHA256=" + sha,
                    "--output", "type=docker,dest=out/boot.tar",
                    "--tag", "tsawg-routeros:" + VERSION, "."], cwd=HERE, check=True)
    print("Client SHA256:", sha)
    print("Boot archive block digest:", block_digest(image))
    print("Local files:", image, binary)


if __name__ == "__main__":
    main()
