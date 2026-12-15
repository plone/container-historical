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
- **[V 2026-12-15] BLOCKED: the `-demo` gate fails.** `seed-demo-site.sh` inside
  the image build creates the site and then finds the root page without
  `++theme++barceloneta` (16405 bytes). The same script run from the host
  against a base 5.1.6 container, with the same title and credentials, gives the
  themed page (17048 bytes). It fails identically on a re-run, and the cause is
  not yet isolated. `make demo-image-5.1` does not complete, so no
  `plone-legacy:5.1-demo` is produced. Not published, and not
  released until this is fixed.

## Smoke tests (CI gates)

```sh
SMOKE_CREATE_SITE=1 make test-5.1
make test-demo-5.1      # currently fails: see BLOCKED above
```
