#!/bin/sh
# Install a Plone 4.3 - 5.2 point release, online, from its own versions.cfg.
#
# Usage: build-plone-release.sh <version> <home> <template> <setuptools> <zc.buildout>
#   e.g. build-plone-release.sh 5.2.14 /app /usr/local/share/buildout-release.cfg \
#            65.7.0 3.0.1
#
# The last two are the bootstrap versions the Dockerfile installed. The template
# pins buildout's own tools to them, overriding the release's versions.cfg.
#
# Why not a UnifiedInstaller: new point releases do not publish one, and the
# official Dockerfiles that used one start from Debian releases that have left
# deb.debian.org. dist.plone.org/release/<version>/versions.cfg is the file
# every release publishes, so the buildout is written around it instead.
#
# The toolchain (pip, setuptools, zc.buildout, wheel) is installed by the
# Dockerfile before this runs, pinned as the official image pinned it. This
# script owns everything from the buildout.cfg onwards.
#
# HOTFIX (environment, from the Dockerfile's build argument) optionally names
# one hotfix add-on as <name>==<version>, e.g.
# Products.PloneHotfix20261215==1.0. It is added to the instance eggs and
# pinned, on top of the release's own versions.cfg. Empty means none.
#
# The eggs come from PyPI and dist.plone.org at build time, so the build stage
# needs network access. The interpreter has ssl (see the Dockerfile), so those
# connections are verified.
set -eu

VERSION="${1:?usage: build-plone-release.sh <version> <home> <template> <setuptools> <zc.buildout>}"
HOME_DIR="${2:?missing home directory}"
TEMPLATE="${3:?missing buildout template}"
SETUPTOOLS_PIN="${4:?missing setuptools version}"
ZC_BUILDOUT_PIN="${5:?missing zc.buildout version}"

# Both pins are interpolated into the buildout file: accept only dotted versions.
for pin in "${SETUPTOOLS_PIN}" "${ZC_BUILDOUT_PIN}"; do
    case "${pin}" in
        [0-9]*.[0-9]*) ;;
        *)
            echo "FATAL: not a version: ${pin}" >&2
            exit 1
            ;;
    esac
done

# The version is a build input, and it is interpolated into a URL and a
# buildout file. Accept only a dotted release number in the 4.3 - 5.2 range,
# so nothing else can reach either.
case "${VERSION}" in
    4.3.[0-9] | 4.3.[0-9][0-9] | 5.[0-2].[0-9] | 5.[0-2].[0-9][0-9]) ;;
    *)
        echo "FATAL: not a Plone 4.3 - 5.2 point release: ${VERSION}" >&2
        exit 1
        ;;
esac

# Refuse before buildout starts when there is no versions.cfg to build from:
# the error from buildout itself is a long traceback about an extends URL.
RELEASE_URL="https://dist.plone.org/release/${VERSION}"
if ! curl -fsSL --retry 3 --retry-delay 5 -o /dev/null "${RELEASE_URL}/versions.cfg"; then
    echo "FATAL: ${RELEASE_URL}/versions.cfg is not available" >&2
    exit 1
fi
echo "versions.cfg: ${RELEASE_URL}/versions.cfg"

# setup_requires is not constrained by buildout's [versions]. zope.security 4.1.1
# declares `setup_requires = ['zope.proxy >= 4.1.0']`, and easy_install then
# builds the newest zope.proxy, which does not compile on Python 2.7 (5.1 and
# 5.0). Installing the release's own pin into the interpreter first satisfies
# that requirement from the working set, so nothing newer is fetched.
PINNED_PROXY="$(curl -fsSL "${RELEASE_URL}/versions.cfg" |
    sed -n 's/^zope\.proxy[[:space:]]*=[[:space:]]*\([0-9.]*\)[[:space:]]*$/\1/p' | head -1)"
if [ -n "${PINNED_PROXY}" ]; then
    echo "pre-installing the pinned zope.proxy ${PINNED_PROXY} for setup_requires"
    pip install --no-cache-dir "zope.proxy==${PINNED_PROXY}"
fi

HOTFIX="${HOTFIX:-}"
if [ -n "${HOTFIX}" ]; then
    # Interpolated into the buildout file: accept only <name>==<version>.
    if ! printf '%s' "${HOTFIX}" |
        grep -qE '^[A-Za-z0-9_.-]+==[0-9][A-Za-z0-9.]*$'; then
        echo "FATAL: HOTFIX is not <name>==<version>: ${HOTFIX}" >&2
        exit 1
    fi
    HOTFIX_NAME="${HOTFIX%%==*}"
    HOTFIX_VERSION="${HOTFIX#*==}"
    echo "hotfix: ${HOTFIX_NAME} ${HOTFIX_VERSION}"
fi

INSTANCE="${HOME_DIR}/instance"
mkdir -p "${INSTANCE}" "${HOME_DIR}/buildout-cache/eggs" \
    "${HOME_DIR}/buildout-cache/downloads"

sed -e "s|@PLONE_VERSION@|${VERSION}|g" \
    -e "s|@HOME@|${HOME_DIR}|g" \
    -e "s|@SETUPTOOLS@|${SETUPTOOLS_PIN}|g" \
    -e "s|@ZC_BUILDOUT@|${ZC_BUILDOUT_PIN}|g" \
    "${TEMPLATE}" >"${INSTANCE}/buildout.cfg"
if [ -n "${HOTFIX}" ]; then
    # PyPI now publishes files under the normalized project name
    # (products_plonehotfix20261215-1.0.tar.gz). The old setuptools of 4.3 -
    # 5.1 cannot match that to Products.PloneHotfix20261215 and reports
    # "Couldn't find a distribution". So fetch the sdist here and store it under
    # the canonical name, in a find-links directory buildout reads first.
    HOTFIX_DIST="${HOME_DIR}/buildout-cache/downloads/hotfix"
    mkdir -p "${HOTFIX_DIST}"
    HOTFIX_URL="$(curl -fsSL --retry 3 --retry-delay 5 \
        "https://pypi.org/pypi/${HOTFIX_NAME}/${HOTFIX_VERSION}/json" |
        python -c 'import json, sys; print([u["url"] for u in json.load(sys.stdin)["urls"] if u["packagetype"] == "sdist"][0])')"
    curl -fsSL --retry 3 --retry-delay 5 \
        -o "${HOTFIX_DIST}/${HOTFIX_NAME}-${HOTFIX_VERSION}.tar.gz" "${HOTFIX_URL}"
    echo "hotfix sdist: ${HOTFIX_URL}"
    sed -i -e "s|@HOTFIX_EGG@|${HOTFIX_NAME}|" \
        -e "s|@HOTFIX_PIN@|${HOTFIX_NAME} = ${HOTFIX_VERSION}|" \
        -e "s|@HOTFIX_LINKS@|${HOTFIX_DIST}|" \
        "${INSTANCE}/buildout.cfg"
else
    sed -i -e '/@HOTFIX_/d' "${INSTANCE}/buildout.cfg"
fi

# No placeholder may reach the generated buildout: buildout would read it as a
# literal value.
test "$(grep -c '@[A-Z_]*@' "${INSTANCE}/buildout.cfg")" = "0"

cd "${INSTANCE}"
buildout -N

# The interpreter-level zope.proxy must not stay. Its pkg_resources namespace
# (zope-*.pth) owns the `zope` package in site-packages, and at run time it hides
# the eggs' zope.event and friends: Zope fails with "No module named event". So
# take it back out, and run buildout once more: with the global copy gone,
# buildout installs zope.proxy as an egg of its own, which the instance needs.
if [ -n "${PINNED_PROXY}" ]; then
    pip uninstall -y zope.proxy zope.interface >/dev/null 2>&1 || true
    SITE="$(python -c 'import distutils.sysconfig as s; print(s.get_python_lib())')"
    rmdir "${SITE}/zope" 2>/dev/null || true
    buildout -N
fi

# A buildout that "succeeds" without a runnable instance has not done its job.
test -x bin/instance
test -x bin/zopepy
test -f parts/instance/etc/zope.conf
# The hotfix must be on the instance's path, or the image ships unpatched.
if [ -n "${HOTFIX}" ]; then
    grep -qF "${HOTFIX_NAME}-${HOTFIX_VERSION}" bin/instance || {
        echo "FATAL: ${HOTFIX} is not on the instance path" >&2
        exit 1
    }
fi

# --- point the instance's state at /data ------------------------------------
# The whole of var/ is the volume, as in build-plone-buildout.sh: the
# entrypoint recreates the layout under /data at start.
mkdir -p /data
rm -rf "${INSTANCE:?}/var"
ln -s /data "${INSTANCE}/var"

# Every storage location the generated zope.conf declares must resolve inside
# /data, or a container would quietly write state outside the volume.
CONF="${INSTANCE}/parts/instance/etc/zope.conf"
grep -q "${INSTANCE}/var/filestorage/Data.fs" "${CONF}"
# The log is declared in zope.conf on the zope.conf instances (2.13 - 4.x). The
# WSGI instances of Plone 5.2 write it to parts/instance/etc/wsgi.ini instead,
# and zope.conf has no var/log entry there. Check the file that exists.
LOG_CONF="${CONF}"
if [ -f parts/instance/etc/wsgi.ini ]; then
    LOG_CONF="parts/instance/etc/wsgi.ini"
fi
grep -q "${INSTANCE}/var/log/" "${LOG_CONF}"
sed -nE 's#^[[:space:]]*(path|blob-dir)[[:space:]]+([^[:space:]]+).*#\2#p' "${CONF}" |
    while read -r declared; do
        case "${declared}" in
            "${INSTANCE}"/var/* | /data/*) ;;
            *)
                echo "FATAL: zope.conf stores state outside the volume: ${declared}" >&2
                exit 1
                ;;
        esac
    done

# Downloads are only needed during the build. The eggs stay: the generated
# scripts reference them at runtime.
rm -rf "${HOME_DIR}/buildout-cache/downloads"
echo "built Plone ${VERSION} in ${INSTANCE}"
