# Plone 5.0 legacy image

Plone 5.0.8 on Zope 2.13.26 / Python 2.7.18. Buildout era, built from the
release's own `versions.cfg`.

**Not for production.** This stack has known, unpatched vulnerabilities. The
image exists for content extraction, migration rehearsal, and historical
inspection.

## Usage

```sh
make plone-5.0                                   # plone-legacy:5.0.8 and :5.0
make plone-5.0 FULL_VERSION_5.0=5.0.9            # a point release, same Dockerfile
docker run -d -p 8080:8080 -e ADMIN_PASSWORD=secret \
    -v plone50-data:/data plone-legacy:5.0
```

| | |
|---|---|
| Port | 8080 (`ZOPE_HTTP_PORT` to change) |
| Volume | `/data` (`filestorage/Data.fs`, `log/`) |
| User | `plone` (uid 500) |
| Env | `ADMIN_USER`, `ADMIN_PASSWORD` (first run only) |

## How it is built

Same shape as 4.3 (see [`../4.3/README.md`](../4.3/README.md)): Python 2.7.18
from source with `ssl`, then `shared/build-plone-release.sh` against
`shared/buildout-release.cfg`, which extends the release's `versions.cfg`.

## Validated facts / hypotheses

- **[V 2026-12-15]** The toolchain bootstrap is **not** the 5.0.8 pin. The
  release pins `setuptools = 26.1.1` and `zc.buildout = 2.5.3`. The Dockerfile
  installs setuptools **36.8.0** and zc.buildout 2.5.3, and the template pins
  both for buildout itself. Measured in the 4.3 image:
  - setuptools 26.1.1 and 33.1.1 fetch the `dist.plone.org/release/` index
    without SNI. dist.plone.org answers with its default certificate, and the
    hostname check fails (`doesn't match ... training.plone.org`).
  - setuptools 40.8.0 and later return `pkg_resources` Version objects that
    are not subscriptable. `plone.recipe.zope2instance` 4.2.22 indexes them
    (`parsed[0:2]`), so the instance install fails.
  - 36.8.0 does both: it fetches the index and keeps `parse_version` indexable.
- **[V 2026-12-15]** The buildout template names `index = https://pypi.org/simple/`.
  zc.buildout 2.5 otherwise defaults to `pypi.python.org`, and `Plone==5.0.8`
  (a PyPI meta-package, not in the release directory) is not found there.
- **[V 2026-12-15]** Zope 2.13.26. Zero product import errors. Smoke gate with
  site creation passes (24161 bytes, `++theme++barceloneta` rendered); the
  `-demo` gate passes (24136 bytes, build-time password no longer works).

## Smoke tests (CI gates)

```sh
SMOKE_CREATE_SITE=1 make test-5.0
make test-demo-5.0
```
