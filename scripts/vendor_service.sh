#!/bin/sh
# Fetch the device service's telemetry libraries (OpenTelemetry SDK and
# OTLP/HTTP exporter) into service/vendor/ for the Pi: Python 3.13,
# aarch64. Debian trixie has no apt packages for them (and its protobuf is
# too old). Run on the Mac before scripts/deploy.sh, again after changing
# the versions below. Needs uv (and fetches Python 3.13 if missing).
#
# The service adds service/vendor to the end of sys.path only when
# telemetry is configured (gpi_service/telemetry.py), so apt's packages
# (requests, urllib3, ...) still win where both have one.
set -eu
repo=$(cd "$(dirname "$0")/.." && pwd)
out=$repo/service/vendor
otel=1.45.2

rm -rf "$out"
uv pip install --quiet --target "$out" \
  --python-version 3.13 --python-platform aarch64-manylinux_2_28 --only-binary :all: \
  "opentelemetry-sdk==$otel" "opentelemetry-exporter-otlp-proto-http==$otel"
rm -rf "$out/bin"
# Bytecode for the Pi's Python: the service's user can't write it there,
# and compiling all of it at every start takes seconds on the Pi Zero.
uv run --quiet --no-project --python 3.13 python -m compileall -q -j 0 \
  --invalidation-mode unchecked-hash "$out"
echo "service/vendor: $(du -sh "$out" | cut -f1)"
