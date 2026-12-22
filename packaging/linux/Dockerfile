FROM docker.io/library/alpine:3.23@sha256:644c1ad8fc45cc581ab1b5ea7ec1bebc9b037fd4801ad697ca124deb3f9c9332 AS certs
FROM ubuntu:24.04@sha256:168a88cc61bdd95c8f871e3903d4e0a525e340c2b28a70dadd6d1503ecc7c391
SHELL ["/bin/bash", "-euo", "pipefail", "-c"]
COPY --from=certs /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/ca-certificates.crt
RUN sed -i 's|http://|https://|g' /etc/apt/sources.list.d/ubuntu.sources && \
    apt-get update --error-on=any && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    ca-certificates curl git unzip xz-utils zip tar file binutils patchelf \
    desktop-file-utils dpkg-dev squashfs-tools python3 python3-setuptools \
    build-essential clang lld cmake ninja-build pkg-config meson bison flex \
    perl ruby nasm gperf unifdef libstdc++-12-dev libgtk-3-dev libsecret-1-dev \
    libepoxy-dev libwayland-dev wayland-protocols libegl-dev libgles-dev \
    libicu-dev libharfbuzz-dev libjpeg-dev libgcrypt20-dev libsoup-3.0-dev \
    libtasn1-6-dev libxkbcommon-dev libxml2-dev libpng-dev libsqlite3-dev \
    libwebp-dev libxslt1-dev libwoff-dev liblcms2-dev libfontconfig1-dev \
    libfreetype-dev libdrm-dev libgbm-dev libavif-dev libhyphen-dev \
    libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev libgstreamer-plugins-bad1.0-dev \
    libsystemd-dev libseccomp-dev bubblewrap xdg-dbus-proxy libunwind-dev \
    libmanette-0.2-dev libenchant-2-dev libjxl-dev && rm -rf /var/lib/apt/lists/*

ARG WPE_JOBS=2
RUN cd /tmp && \
    curl -fSL --retry 3 https://wpewebkit.org/releases/libwpe-1.16.3.tar.xz -o wpe.tar.xz && \
    echo 'c880fa8d607b2aa6eadde7d6d6302b1396ebc38368fe2332fa20e193c7ee1420  wpe.tar.xz' | sha256sum -c - && \
    tar xf wpe.tar.xz && meson setup wpe libwpe-1.16.3 --prefix=/usr --buildtype=release && \
    ninja -C wpe install && rm -rf wpe.tar.xz libwpe-1.16.3 wpe
RUN cd /tmp && \
    curl -fSL --retry 3 https://wpewebkit.org/releases/wpewebkit-2.54.5.tar.xz -o webkit.tar.xz && \
    echo 'f9b8bad19d2873a5a433b2d69877319ad1d910cb10fce7d35e2ae8ac42f6f77c  webkit.tar.xz' | sha256sum -c - && \
    tar xf webkit.tar.xz && \
    cmake -S wpewebkit-2.54.5 -B webkit -G Ninja -DPORT=WPE -DUSE_LIBBACKTRACE=OFF -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_INSTALL_LIBDIR=lib/x86_64-linux-gnu \
      -DCMAKE_INSTALL_LIBEXECDIR=lib/x86_64-linux-gnu -DENABLE_WPE_PLATFORM_HEADLESS=ON \
      -DENABLE_WPE_PLATFORM_DRM=OFF -DENABLE_SPEECH_SYNTHESIS=OFF -DENABLE_WEBDRIVER=OFF \
      -DENABLE_DOCUMENTATION=OFF -DENABLE_INTROSPECTION=OFF -DENABLE_BUBBLEWRAP_SANDBOX=ON \
      -DBWRAP_EXECUTABLE=/usr/bin/bwrap -DDBUS_PROXY_EXECUTABLE=/usr/bin/xdg-dbus-proxy && \
    ninja -C webkit -j "$WPE_JOBS" install && ldconfig && \
    pkg-config --exists wpe-webkit-2.0 wpe-platform-2.0 wpe-platform-headless-2.0 wpe-1.0 && \
    test -x /usr/lib/x86_64-linux-gnu/wpe-webkit-2.0/WPEWebProcess && \
    rm -rf webkit.tar.xz wpewebkit-2.54.5 webkit
RUN cd /opt && \
    curl -fSL --retry 3 https://github.com/linuxdeploy/linuxdeploy/releases/download/1-alpha-20251107-1/linuxdeploy-x86_64.AppImage -o linuxdeploy && \
    curl -fSL --retry 3 https://github.com/AppImage/appimagetool/releases/download/1.9.1/appimagetool-x86_64.AppImage -o appimagetool && \
    curl -fSL --retry 3 https://github.com/AppImage/type2-runtime/releases/download/20251108/runtime-x86_64 -o runtime-x86_64 && \
    echo 'c20cd71e3a4e3b80c3483cef793cda3f4e990aca14014d23c544ca3ce1270b4d  linuxdeploy' | sha256sum -c - && \
    echo 'ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0  appimagetool' | sha256sum -c - && \
    echo '2fca8b443c92510f1483a883f60061ad09b46b978b2631c807cd873a47ec260d  runtime-x86_64' | sha256sum -c - && \
    chmod +x linuxdeploy appimagetool && ./linuxdeploy --appimage-extract >/dev/null && \
    mv squashfs-root deploy && ./appimagetool --appimage-extract >/dev/null && mv squashfs-root image
ENV RUSTUP_HOME=/opt/rustup
RUN cd /tmp && \
    curl -fSL --retry 3 https://static.rust-lang.org/rustup/archive/1.28.2/x86_64-unknown-linux-gnu/rustup-init -o rustup-init && \
    echo '20a06e644b0d9bd2fbdbfd52d42540bdde820ea7df86e92e533c073da0cdd43c  rustup-init' | sha256sum -c - && \
    chmod +x rustup-init && CARGO_HOME=/opt/cargo ./rustup-init -y --no-modify-path --profile minimal --default-toolchain 1.90.0 && \
    rm rustup-init
ENV PATH="/opt/cargo/bin:${PATH}"
ENV AXICHAT_LINUXDEPLOY_BIN=/opt/deploy/AppRun \
    AXICHAT_APPIMAGETOOL_BIN=/opt/image/AppRun \
    AXICHAT_APPIMAGE_RUNTIME_FILE=/opt/runtime-x86_64
