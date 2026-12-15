# Plone 5.1 legacy image

Plone 5.1.6 on Zope 2.13.29 / Python 2.7.18. Buildout era, built from the
release's own `versions.cfg`.

**Not for production.** This stack has known, unpatched vulnerabilities. The
image exists for content extraction, migration rehearsal, and historical
inspection.

## Usage

```sh
make plone-5.1                                   # plone-legacy:5.1.6 and :5.1
make plone-5.1 FULL_VERSION_5.1=5.1.7            # a point release, same Dockerfile
docker run -d -p 8080:8080 -e ADMIN_PASSWORD=secret \
    -v plone51-data:/data plone-legacy:5.1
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

- **[V 2026-12-15]** The build runs with the bootstrap pins from the Dockerfile
  (setuptools 41.4.0, zc.buildout 2.13.2), which the template pins for buildout
  itself, overriding the release's `versions.cfg`.
- **[V 2026-12-15]** `zope.security` 4.1.1 declares `setup_requires =
  ['zope.proxy >= 4.1.0']`. easy_install would build the newest `zope.proxy`
  (5.3), which does not compile on Python 2.7. The build installs the release's
  own pin (`zope.proxy` 4.3.0) into the interpreter for that requirement, then
  removes it again and runs buildout once more. The interpreter copy must go:
  its `zope` namespace hides the eggs' `zope.event` at run time.
- **[V 2026-12-15]** Smoke gate with site creation passes (17048 bytes, renders
  through `++theme++barceloneta`).
- **[V 2026-12-15] The `-demo` seed renders the themed page once it is reached
  through `localhost`.** The first attempt seeded through `127.0.0.1` and the
  root page came back unthemed (16405 bytes instead of 17048). The cause is
  `plone.app.theming`: its `hostnameBlacklist` defaults to `127.0.0.1`, and a
  request to that host turns Diazo off. `seed-demo-site.sh` now uses
  `http://localhost:${PORT}`, with a comment saying why (be13363).
- **[V 2026-12-15]** The `-demo` gate passes locally after that change.

## Smoke tests (CI gates)

```sh
SMOKE_CREATE_SITE=1 make test-5.1
make test-demo-5.1
```
