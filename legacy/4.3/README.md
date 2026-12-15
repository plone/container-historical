# Plone 4.3 legacy image

Plone 4.3.19 on Zope 2.13.29 / Python 2.7.18. Buildout era, built from the
release's own `versions.cfg`.

**Not for production.** This stack has known, unpatched vulnerabilities. The
image exists for content extraction, migration rehearsal, and historical
inspection.

## Usage

```sh
make plone-4.3                                   # plone-legacy:4.3.19 and :4.3
make plone-4.3 FULL_VERSION_4.3=4.3.20           # a point release, same Dockerfile
docker run -d -p 8080:8080 -e ADMIN_PASSWORD=secret \
    -v plone43-data:/data plone-legacy:4.3
```

| | |
|---|---|
| Port | 8080 (`ZOPE_HTTP_PORT` to change) |
| Volume | `/data` (`filestorage/Data.fs`, `log/`) |
| User | `plone` (uid 500) |
| Env | `ADMIN_USER`, `ADMIN_PASSWORD` (first run only) |

## How it is built

`Dockerfile` takes `PLONE_VERSION` as a build input. Stage 2 builds Python
2.7.18 from source with `ssl`, installs the pinned toolchain, and runs
`shared/build-plone-release.sh` against `shared/buildout-release.cfg`, which
extends `https://dist.plone.org/release/<version>/versions.cfg`. The eggs come
from PyPI and dist.plone.org at build time. Stage 3 is the slim runtime.

The toolchain pins (pip 9.0.3, setuptools 40.8.0, zc.buildout 2.13.1, wheel
0.33.1) are the ones the official `plone/plone.docker` 4.3.19 image used.

## Validated facts / hypotheses

- **[V 2026-12-15]** The 4.3.19 build runs on Python 2.7.18 from the release's
  `versions.cfg`, with the pins listed in `shared/buildout-release.cfg` and no
  other pins.
- **[V 2026-12-15]** The 2.7 interpreter is built without pip, so the Dockerfile
  bootstraps it with `python -m ensurepip` before the pinned install.
- **[V 2026-12-15]** The pybuild stage needs `libbz2-dev`. Without it `_bz2` is
  missing, and setuptools cannot unpack the `.tar.bz2` eggs
  (`feedparser-5.0.1`). The stage asserts `import bz2, zlib, ssl`.
- **[V 2026-12-15]** The buildout generates no `bin/zopepy`. The entrypoint
  needs it to write the emergency user, so the template adds a `[zopepy]` part,
  and the build asserts it.
- Zope 2.13.29, the `Plone` egg 4.3.19. Zero product import errors.

## Smoke tests (CI gates)

```sh
SMOKE_CREATE_SITE=1 make test-4.3
make test-demo-4.3
```
