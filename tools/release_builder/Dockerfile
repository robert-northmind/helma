# Linux arm64 builder for flutter-pi release (AOT) bundles.
# The Mac can't build release bundles: flutterpi_tool only has an x86_64
# gen_snapshot for macOS. On Apple Silicon this image runs natively as
# linux/arm64 and uses the linux-arm64 gen_snapshot.
FROM debian:trixie-slim

ARG FLUTTER_VERSION=3.47.6
ARG FLUTTERPI_TOOL_REF=248d79914b84ce89b44435ad8f104e81a37e1ffc

RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl git unzip xz-utils \
 && rm -rf /var/lib/apt/lists/*

RUN useradd -m builder
USER builder
ENV PATH=/home/builder/flutter/bin:/home/builder/.pub-cache/bin:$PATH \
    FLUTTER_SUPPRESS_ANALYTICS=true

RUN git clone --depth 1 --branch "$FLUTTER_VERSION" https://github.com/flutter/flutter.git /home/builder/flutter \
 && flutter config --no-analytics --no-cli-animations \
 && flutter precache --no-android --no-ios --no-web --no-linux --no-macos --no-windows --no-fuchsia

RUN flutter pub global activate --source git https://github.com/ardera/flutterpi_tool.git --git-ref "$FLUTTERPI_TOOL_REF"

# Build a throwaway app once so the release engine and gen_snapshot are cached in the image.
RUN flutter create --empty /tmp/warmup \
 && cd /tmp/warmup && flutterpi_tool build --arch=arm64 --release \
 && rm -rf /tmp/warmup

WORKDIR /src
