# syntax=docker/dockerfile:1
#
# Plone 5.0.x — buildout era (Zope 2.13 / Python 2.7.18)
#
# Strategy:
#   Stage 1 (fetch): modern userland downloads the interpreter source
#   Stage 2 (build): Python 2.7 with ssl, then an ONLINE buildout that reads the
#                    release's own versions.cfg from dist.plone.org
#   Stage 3 (runtime): slim image, non-root, /data volume, port 8080
#
# PLONE_VERSION is a build input. The default is the last point release built
# here; a new release is built with --build-arg PLONE_VERSION=<full> (or
# `make plone-5.0 FULL_VERSION_5.0=<full>`), with no change to this file.
#
# Toolchain pins (pip, setuptools, zc.buildout, wheel): zc.buildout 2.5.3 is the
# 5.0.8 pin. setuptools is 36.8.0, not the 26.1.1 that 5.0.8 pins, for two
# measured reasons (probed in the 4.3 image):
#   - setuptools 26.1.1 and 33.1.1 fetch dist.plone.org's find-links index
#     without SNI, so the server answers with its default certificate and the
#     hostname check fails;
#   - setuptools 40.8.0 and later return pkg_resources Version objects that
#     are not subscriptable, which plone.recipe.zope2instance 4.2.22 needs
#     (`parsed[0:2]`).
# 36.8.0 is the one that does both.
#
# NOT FOR PRODUCTION. This stack has known, unpatched security issues.
# Intended for content extraction, migration, and archaeology only.

ARG PYTHON_VERSION=2.7.18
ARG PLONE_VERSION=5.0.8
ARG PIP_VERSION=9.0.3
ARG SETUPTOOLS_VERSION=36.8.0
ARG ZC_BUILDOUT_VERSION=2.5.3
ARG WHEEL_VERSION=0.33.1

ARG PYTHON_URL=https://www.python.org/ftp/python/${PYTHON_VERSION}/Python-${PYTHON_VERSION}.tgz

# ---------------------------------------------------------------------------
# Stage 1: fetch — modern TLS, nothing else
# ---------------------------------------------------------------------------
FROM debian:bookworm-slim AS fetch
ARG PYTHON_URL
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /dist
RUN curl -fSL --retry 5 --retry-delay 5 "${PYTHON_URL}" -o python.tgz

# ---------------------------------------------------------------------------
# Stage 2a: pybuild — the interpreter only (gate G1)
# ---------------------------------------------------------------------------
FROM debian:bookworm AS pybuild
ARG PYTHON_VERSION

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      gcc make libc6-dev zlib1g-dev libbz2-dev libcrypt-dev libssl-dev \
 && rm -rf /var/lib/apt/lists/*

COPY --from=fetch /dist /dist
COPY shared/build-python2.sh /usr/local/bin/build-python2.sh

RUN PYTHON_REQUIRE_SSL=1 build-python2.sh /dist/python.tgz "${PYTHON_VERSION}" /opt/python2.7 \
 && /opt/python2.7/bin/python2.7 -c "import bz2, zlib, ssl; print 'stdlib ok'"

# ---------------------------------------------------------------------------
# Stage 2b: build — the online buildout against dist.plone.org/release/
# ---------------------------------------------------------------------------
FROM pybuild AS build
ARG PLONE_VERSION
# Optional hotfix add-on, <name>==<version>; see build-plone-release.sh.
ARG HOTFIX=""
ARG PIP_VERSION
ARG SETUPTOOLS_VERSION
ARG ZC_BUILDOUT_VERSION
ARG WHEEL_VERSION

# ca-certificates: the buildout fetches eggs over verified TLS. The C headers
# are for the eggs built from source (Pillow 3.3, lxml 4.2): libxml2 and
# libxslt for lxml, libjpeg and zlib for Pillow.
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      ca-certificates curl libjpeg62-turbo-dev libxml2-dev libxslt1-dev \
 && rm -rf /var/lib/apt/lists/*

# The interpreter is built without pip: bootstrap it from the bundled ensurepip
# wheel, then install the pinned toolchain.
RUN /opt/python2.7/bin/python2.7 -m ensurepip \
 && /opt/python2.7/bin/python2.7 -m pip install --no-cache-dir \
      pip==${PIP_VERSION} setuptools==${SETUPTOOLS_VERSION} \
      zc.buildout==${ZC_BUILDOUT_VERSION} wheel==${WHEEL_VERSION}

COPY shared/build-plone-release.sh /usr/local/bin/build-plone-release.sh
COPY shared/buildout-release.cfg /usr/local/share/buildout-release.cfg
RUN chmod +x /usr/local/bin/build-plone-release.sh \
 && PATH="/opt/python2.7/bin:${PATH}" \
    build-plone-release.sh "${PLONE_VERSION}" /app /usr/local/share/buildout-release.cfg \
      "${SETUPTOOLS_VERSION}" "${ZC_BUILDOUT_VERSION}"

# ---------------------------------------------------------------------------
# Stage 3: runtime
# ---------------------------------------------------------------------------
FROM debian:bookworm-slim
ARG PLONE_VERSION
ARG PYTHON_VERSION

LABEL org.opencontainers.image.title="Plone ${PLONE_VERSION} (legacy)" \
      org.opencontainers.image.description="Plone ${PLONE_VERSION} on Zope 2.13 / Python ${PYTHON_VERSION}. Migration and content-extraction use only — NOT for production." \
      org.opencontainers.image.vendor="Simples Consultoria"

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      zlib1g libcrypt1 libjpeg62-turbo libxml2 libxslt1.1 \
      libssl3 ca-certificates \
 && rm -rf /var/lib/apt/lists/* \
 && useradd --system -m -d /app -U -u 500 plone \
 && mkdir -p /data \
 && chown -R plone:plone /data

COPY --from=build --chown=plone:plone /opt/python2.7 /opt/python2.7
COPY --from=build --chown=plone:plone /app /app
RUN /opt/python2.7/bin/python2.7 -c "import ssl; ssl.create_default_context(); print 'runtime ssl ok: ' + ssl.OPENSSL_VERSION" \
 && test -s /etc/ssl/certs/ca-certificates.crt
COPY --chown=plone:plone shared/docker-entrypoint-buildout.sh /docker-entrypoint.sh
RUN chmod +x /docker-entrypoint.sh
COPY --chown=plone:plone shared/upgrade-plone.py /app/upgrade-plone.py
COPY --chown=plone:plone shared/configure-zeo.sh /app/configure-zeo.sh
RUN chmod +x /app/configure-zeo.sh

ENV INSTANCE_HOME=/app/instance \
    PYTHON=/opt/python2.7/bin/python2.7 \
    ZOPE_HTTP_PORT=8080

VOLUME /data
EXPOSE 8080
WORKDIR /app/instance
USER plone

HEALTHCHECK --interval=10s --timeout=5s --start-period=180s --retries=6 \
  CMD ["/opt/python2.7/bin/python2.7", "-c", "import urllib; urllib.urlopen('http://127.0.0.1:8080/')"]

ENTRYPOINT ["/docker-entrypoint.sh"]
CMD ["start"]
