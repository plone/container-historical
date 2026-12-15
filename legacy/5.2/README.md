# Plone 5.2 legacy image

Plone 5.2.14 on Zope 4.8.10 / Python 3.8. Buildout era, built from the
release's own `versions.cfg`.

**Not for production.** This stack has known, unpatched vulnerabilities. The
image exists for content extraction, migration rehearsal, and historical
inspection.

## Usage

```sh
make plone-5.2                                   # plone-legacy:5.2.14 and :5.2
make plone-5.2 FULL_VERSION_5.2=5.2.15           # a point release, same Dockerfile
docker run -d -p 8080:8080 -e ADMIN_PASSWORD=secret \
    -v plone52-data:/data plone-legacy:5.2
```

| | |
|---|---|
| Port | 8080 (`ZOPE_HTTP_PORT` to change) |
| Volume | `/data` (`filestorage/Data.fs`, `log/`, `cache/`) |
| User | `plone` (uid 500) |
| Env | `ADMIN_USER`, `ADMIN_PASSWORD` (first run only) |

## How it is built

Python 3.8 comes from the official `python:3.8-slim-bookworm` base, not a source
build: 3.8 is maintained, and the base already carries pip and the CA bundle.
`shared/build-plone-release.sh` then runs against a buildout template derived
from `shared/buildout-release.cfg`, with two differences:

- `scripts = zopepy` is removed. On Python 3 that entry fails, because zopepy is
  not an egg entry point. `interpreter = zopepy` still generates `bin/zopepy`,
  which the entrypoint needs.
- The pins come from the official 5.2.14 image: pip 22.2.2, setuptools 65.7.0,
  zc.buildout 3.0.1, wheel 0.38.4. `PIP_CONSTRAINT` keeps build isolation on the
  same setuptools and wheel. A newer wheel writes normalised dist-info names
  (`plone_restapi`), and zc.buildout 3.0.1 then cannot find the dist it built.

## Validated facts / hypotheses

- **[V 2026-12-15]** The build completes with these pins. Before the constraints,
  zc.buildout 3.0.1 failed on the plone.restapi dist-info name.
- **[V 2026-12-15]** Zope 4 has no working `zpasswd`. The
  `Zope2/utilities/zpasswd.py` that the older entrypoint found is a deprecation
  stub: it exits 0 and writes no inituser, so the admin login fails. The image
  ships `shared/write-inituser.py` at `/app/write-inituser.py`, and the entrypoint
  prefers it when present. It writes the same `user:{SHA}base64(sha1(password))`
  line that Zope's `mkwsgiinstance.write_inituser` writes.
- **[V 2026-12-15]** The WSGI instance logs to the path in `parts/instance/etc/wsgi.ini`,
  not to `zope.conf`. The build's log-path check reads `wsgi.ini` when it exists.
- **[V 2026-12-15]** Chameleon needs a cache directory from the `cache`
  environment variable, which the WSGI instance sets to
  `/app/instance/var/cache`. The entrypoint creates `/data/cache` and the
  instance is pointed at it. Without that the start fails with a missing
  directory.
- **[V 2026-12-15]** The smoke gate with site creation passes: `/` answers,
  `/manage_main` authenticates as admin, the site is created, and the root page
  renders through `++theme++barceloneta`.
- **Not verified locally:** the `-demo` variant. It is checked in CI only, so
  treat `make test-demo-5.2` as pending until the CI run is green.

## Smoke tests (CI gates)

```sh
SMOKE_CREATE_SITE=1 make test-5.2
make test-demo-5.2      # pending: verified in CI only
```
