#!/bin/sh
# Decide whether a Plone point release may be built and pushed by
# .github/workflows/legacy-release.yml.
#
# Usage: release-guard.sh <series> <full-version> <force: 0|1>
#   e.g. release-guard.sh 5.2 5.2.15 0
#
# Exit 0: the release may go ahead. Exit 1: refused, with the reason on stderr.
#
# Refusals, in order:
#   1. the series is not one of the four this workflow rebuilds, or the full
#      version is not a point release of that series (a typo would otherwise
#      reach the registry);
#   2. the full version is an OFFICIAL release: listed in mirror/official-tags.txt,
#      in OFFICIAL_RELEASES below, or with a directory of that name under 4.3/,
#      5.0/, 5.1/ or 5.2/ (every official point release has one). Those tags are
#      copies of the official images, and a rebuild must not replace them.
#      force=1 overrides this refusal and only this one;
#   3. no versions.cfg is published for the full version, so there is nothing to
#      build from.
#
# OFFICIAL_RELEASES holds the official 4.3 - 5.1 point releases. They are not in
# mirror/official-tags.txt, which lists the 5.2.14 tags only, so the file alone
# would not protect them.
#
# MIRROR_FILE may be set to read another list (the known-bad control in the PR
# uses the default).
set -eu

OFFICIAL_RELEASES="4.3.19 5.0.8 5.1.6"

SERIES="${1:?usage: release-guard.sh <series> <full-version> <force: 0|1>}"
FULL="${2:?missing full version}"
FORCE="${3:?missing force flag: 0 or 1}"
HERE="$(cd "$(dirname "$0")" && pwd)"
MIRROR_FILE="${MIRROR_FILE:-${HERE}/../../mirror/official-tags.txt}"

refuse() {
    echo "REFUSED: $1" >&2
    exit 1
}

case "${SERIES}" in
    4.3 | 5.0 | 5.1 | 5.2) ;;
    *) refuse "series ${SERIES} is not rebuilt by the release workflow (4.3, 5.0, 5.1, 5.2)" ;;
esac

REST="${FULL#"${SERIES}".}"
if [ "${REST}" = "${FULL}" ] || ! printf '%s' "${REST}" | grep -qE '^[0-9]+(\.[0-9]+)?$'; then
    refuse "${FULL} is not a point release of ${SERIES}"
fi

official=""
for v in ${OFFICIAL_RELEASES}; do
    if [ "${v}" = "${FULL}" ]; then
        official="OFFICIAL_RELEASES"
    fi
done
if grep -vE '^[[:space:]]*(#|$)' "${MIRROR_FILE}" |
    awk -v v="${FULL}" '$1 == v { found = 1 } END { exit !found }'; then
    official="mirror/official-tags.txt"
fi
# Every official point release has a directory in this repository (4.3/4.3.19,
# 5.2/5.2.14, ...), so a directory of that name is the simplest complete test:
# it also covers the official releases that are not in the mirror list.
for series_dir in 4.3 5.0 5.1 5.2; do
    if [ -d "${HERE}/../../${series_dir}/${FULL}" ]; then
        official="${series_dir}/${FULL}/ directory"
    fi
done

if [ -n "${official}" ]; then
    if [ "${FORCE}" != "1" ]; then
        refuse "${FULL} is an official release (listed in ${official}); a rebuild would overwrite its tags. Set force only if that is what you mean."
    fi
    echo "WARNING: ${FULL} is an official release (${official}); force=1 lets this through" >&2
fi

# A hotfix build (4.3.19.1) is built from its base release's versions.cfg.
BASE="$(printf '%s' "${FULL}" | cut -d. -f1-3)"
RELEASE_URL="https://dist.plone.org/release/${BASE}"
if ! curl -fsSL --retry 3 --retry-delay 5 -o /dev/null "${RELEASE_URL}/versions.cfg"; then
    refuse "no versions.cfg at ${RELEASE_URL}/versions.cfg"
fi

echo "OK: ${SERIES} ${FULL} may be released (versions.cfg published, official=${official:-no})"
