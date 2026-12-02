#!/bin/sh
# Builds the .debs (no recompile; run build-releases.sh first) and runs
# debian/tests/package-tests.sh in a debian:bookworm container per
# architecture: fresh install, preseeded install, upgrades over
# existing/symlinked/placeholder configs, purge, and an interactive run with
# typed answers. amd64 runs under emulation on Apple Silicon (slower).
# Needs podman (or CONTAINER_ENGINE=docker or container) and the 0.3.0
# baselines baseline/orbiq_system_monitor_0.3.0_<arch>.deb. Those are kept
# outside packages/ because package-deb.sh removes all but the 3 newest
# versions there.
# ARCHES="arm64" (or "amd64") limits the run to one architecture.
set -e

ENGINE="${CONTAINER_ENGINE:-podman}"
ARCHES="${ARCHES:-arm64 amd64}"

VERSION=$(grep '^version = ' Cargo.toml | head -1 | cut -d'"' -f2)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

for arch in $ARCHES; do
    case "$arch" in
        arm64) target=aarch64-unknown-linux-gnu ;;
        amd64) target=x86_64-unknown-linux-gnu ;;
        *) echo "test-package: unknown arch $arch" >&2; exit 1 ;;
    esac
    old_deb="baseline/orbiq_system_monitor_0.3.0_${arch}.deb"
    [ -f "$old_deb" ] || { echo "test-package: missing $old_deb" >&2; exit 1; }

    echo "== $arch"
    cargo deb --target "$target" --no-build >/dev/null
    dir="$work/$arch"
    mkdir -p "$dir"
    cp "target/$target/debian/orbiq-system-monitor_${VERSION}-1_${arch}.deb" "$dir/new.deb"
    cp "$old_deb" "$dir/old.deb"
    cp debian/tests/package-tests.sh "$dir/tests.sh"

    "$ENGINE" run --rm --platform "linux/$arch" -v "$dir:/t:ro" \
        docker.io/library/debian:bookworm sh /t/tests.sh | tee "$dir/result.txt"
    grep -q "RESULT: .* 0 failed" "$dir/result.txt"
done
