# syntax=docker/dockerfile:1
#
# Plone 5.2.x — buildout era (Zope 4 / Python 3.8)
#
# Strategy:
#   Stage 1 (build): the official python:3.8 image on bookworm, with the C
#                    headers the sdists need, then an ONLINE buildout that reads
#                    the release's own versions.cfg from dist.plone.org
#   Stage 2 (runtime): the same base, slim, non-root, /data volume, port 8080
#
# Python 3.8, as the official 5.2.14 image ran. It comes from the official
# python base image rather than a source build: 3.8 is a current, maintained
# interpreter, so there is no old toolchain to rebuild, and the base image
# already carries pip and the CA bundle. The 2.7 series build their own
# interpreter because nothing newer can run them.
#
# bookworm, the Debian release of the python:3.8-slim-bookworm tag (the official
# 5.2.14 image was built on bullseye, which is no longer the current release).
#
# PLONE_VERSION is a build input. The default is the last point release built
# here; a new release is built with --build-arg PLONE_VERSION=<full> (or
# `make plone-5.2 FULL_VERSION_5.2=<full>`), with no change to this file.
#
# Toolchain pins (pip, setuptools, zc.buildout, wheel) are the ones the official
# plone/plone.docker 5.2.14 image used.
#
# NOT FOR PRODUCTION. This stack has known, unpatched security issues.
# Intended for content extraction, migration, and archaeology only.

ARG PYTHON_BASE=python:3.8-slim-bookworm
ARG PLONE_VERSION=5.2.14
ARG PIP_VERSION=22.2.2
ARG SETUPTOOLS_VERSION=65.7.0
ARG ZC_BUILDOUT_VERSION=3.0.1
ARG WHEEL_VERSION=0.38.4

# ---------------------------------------------------------------------------
# Stage 1: build — toolchain, then the online buildout
# ---------------------------------------------------------------------------
FROM ${PYTHON_BASE} AS build
ARG PLONE_VERSION
# Optional hotfix add-on, <name>==<version>; see build-plone-release.sh.
ARG HOTFIX=""
ARG PIP_VERSION
ARG SETUPTOOLS_VERSION
ARG ZC_BUILDOUT_VERSION
ARG WHEEL_VERSION

# The headers are for the eggs that build from source: lxml (libxml2, libxslt)
# and Pillow (libjpeg, zlib). The rest is what wheels-less builds ask for.
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      curl gcc libc6-dev libffi-dev libjpeg62-turbo-dev libssl-dev \
      libxml2-dev libxslt1-dev zlib1g-dev \
 && rm -rf /var/lib/apt/lists/*

# The build tools, then the constraints for build isolation: any package that
# pip builds (its own build requirements are installed into a temporary
# environment) gets the same setuptools and wheel as the buildout. A newer
# wheel writes normalised dist-info names (plone_restapi rather than
# plone.restapi), and zc.buildout 3.0.1 then cannot find the dist it just
# built. The constraints are the official 5.2.14 image's versions.
RUN pip install --no-cache-dir \
      pip==${PIP_VERSION} setuptools==${SETUPTOOLS_VERSION} \
      zc.buildout==${ZC_BUILDOUT_VERSION} wheel==${WHEEL_VERSION} \
 && printf 'setuptools==%s\nwheel==%s\n' "${SETUPTOOLS_VERSION}" "${WHEEL_VERSION}" \
      > /usr/local/share/build-constraints.txt
ENV PIP_CONSTRAINT=/usr/local/share/build-constraints.txt

COPY shared/build-plone-release.sh /usr/local/bin/build-plone-release.sh
COPY shared/buildout-release.cfg /usr/local/share/buildout-release.cfg
# This series' buildout: the shared template without the `scripts = zopepy` line.
# On Python 3 that entry fails, because zopepy is not an egg entry point, and
# buildout then exits non-zero. The entrypoint needs bin/zopepy as an
# interpreter only, which `interpreter = zopepy` still generates.
RUN sed '/^scripts = zopepy$/d' /usr/local/share/buildout-release.cfg \
      > /usr/local/share/buildout-release-py3.cfg \
 && chmod +x /usr/local/bin/build-plone-release.sh \
 && build-plone-release.sh "${PLONE_VERSION}" /app /usr/local/share/buildout-release-py3.cfg \
      "${SETUPTOOLS_VERSION}" "${ZC_BUILDOUT_VERSION}"

# ---------------------------------------------------------------------------
# Stage 2: runtime
# ---------------------------------------------------------------------------
FROM ${PYTHON_BASE}
ARG PLONE_VERSION

LABEL org.opencontainers.image.title="Plone ${PLONE_VERSION} (legacy)" \
      org.opencontainers.image.description="Plone ${PLONE_VERSION} on Zope 4 / Python 3.8. Migration and content-extraction use only — NOT for production." \
      org.opencontainers.image.vendor="Simples Consultoria"

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      libffi8 libjpeg62-turbo libxml2 libxslt1.1 zlib1g \
 && rm -rf /var/lib/apt/lists/* \
 && useradd --system -m -d /app -U -u 500 plone \
 && mkdir -p /data \
 && chown -R plone:plone /data

COPY --from=build --chown=plone:plone /app /app
COPY --chown=plone:plone shared/docker-entrypoint-buildout.sh /docker-entrypoint.sh
RUN chmod +x /docker-entrypoint.sh
COPY --chown=plone:plone shared/upgrade-plone.py /app/upgrade-plone.py
COPY --chown=plone:plone shared/configure-zeo.sh /app/configure-zeo.sh
RUN chmod +x /app/configure-zeo.sh
# Zope 4 has no working zpasswd (see the entrypoint); this writes inituser.
COPY --chown=plone:plone shared/write-inituser.py /app/write-inituser.py

ENV INSTANCE_HOME=/app/instance \
    PYTHON=/usr/local/bin/python3.8 \
    ZOPE_HTTP_PORT=8080

VOLUME /data
EXPOSE 8080
WORKDIR /app/instance
USER plone

HEALTHCHECK --interval=10s --timeout=5s --start-period=180s --retries=6 \
  CMD ["/usr/local/bin/python3.8", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8080/')"]

ENTRYPOINT ["/docker-entrypoint.sh"]
CMD ["start"]
