# devops-intern-final

[![CI](https://github.com/madewa2000-art/devops-intern-final/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/madewa2000-art/devops-intern-final/actions/workflows/ci.yml)

**Oluwamadewa Wale-Fatade** · DevOps Intern Final Assessment

An end-to-end pipeline for a containerised NGINX site: source control → CI → container registry → Nomad → Grafana Loki.

Work in progress: Tasks 1 to 4 are documented below. Nomad, Loki and the full architecture overview follow.

## Repository layout

```
devops-intern-final/
├── README.md
├── .gitignore
├── .gitattributes        # forces LF line endings (scripts break with CRLF)
├── app/
│   ├── Dockerfile
│   ├── index.html
│   └── nginx.conf
├── .github/workflows/
│   └── ci.yml
├── scripts/
│   ├── sysinfo.sh
│   └── healthcheck.sh
└── docs/screenshots/
```

---

## Task 1: Source control

- Work happens on `feature/*` branches and reaches `main` through pull requests.
- Commit messages follow Conventional Commits (`feat:`, `fix:`, `docs:`, `ci:`, `chore:`), one logical change per commit.
- `.gitignore` excludes IDE metadata (`.idea/`, `.vscode/`), OS files, local secrets (`.env`, keys) and runtime data.
- `.gitattributes` forces LF line endings. This repo is developed on Windows, and a shell script checked out with CRLF fails inside Linux with `/usr/bin/env: 'bash\r': No such file or directory`.
- The final state will be tagged `v1.0.0`.

```sh
git log --oneline --graph
```

## Task 2: Linux scripting

Both scripts live in `scripts/`, start with a shebang and `set -euo pipefail`, and are marked executable in Git itself, not just on disk:

```sh
git update-index --chmod=+x scripts/sysinfo.sh scripts/healthcheck.sh
git ls-files -s scripts
# 100755 ... scripts/healthcheck.sh
# 100755 ... scripts/sysinfo.sh
```

The scripts use only POSIX shell syntax, but the shebang is `#!/usr/bin/env bash`. `set -o pipefail` is not guaranteed in every `/bin/sh` (older `dash` on Debian and Ubuntu lacks it), so running under bash makes the required `set -euo pipefail` behave the same everywhere.

### ShellCheck

```sh
docker run --rm -v "$PWD:/mnt" koalaman/shellcheck:v0.10.0 /mnt/scripts/sysinfo.sh /mnt/scripts/healthcheck.sh
# (no output, exit 0 = clean)
```

### sysinfo.sh

Reports the user and effective UID, hostname and kernel, ISO-8601 date, disk, memory and Docker daemon status. If `free` is missing (minimal images), it falls back to `/proc/meminfo`.

Sample output (run in a Linux container with the Docker socket mounted):

```
== User ==
User:          root
Effective UID: 0

== Host ==
Hostname:       3ce5dcf1739a
Kernel release: 6.18.58.1-microsoft-standard-WSL2

== Date (ISO-8601) ==
2026-12-13T12:57:32Z

== Disk usage ==
Filesystem                Size      Used Available Use% Mounted on
overlay                1006.9G      2.7G    953.0G   0% /

== Memory usage ==
               total        used        free      shared  buff/cache   available
Mem:           3.7Gi       732Mi       1.6Gi        26Mi       1.4Gi       2.9Gi
Swap:          1.0Gi          0B       1.0Gi

== Docker daemon ==
docker: running (server 29.10.1)
```

### healthcheck.sh

`scripts/healthcheck.sh [URL]` checks a URL (default `http://localhost:8080`) and exits with:

| Exit | Meaning |
|---|---|
| 0 | HTTP 200 |
| 1 | answered, but not 200 |
| 2 | no response (refused or timed out after 5 s) |
| 3 | `curl` not installed |

```
$ scripts/healthcheck.sh
OK: http://localhost:8080 returned HTTP 200

$ scripts/healthcheck.sh http://localhost:8080/missing; echo "exit=$?"
FAIL: http://localhost:8080/missing returned HTTP 404, expected 200
exit=1

$ scripts/healthcheck.sh http://localhost:9999; echo "exit=$?"
FAIL: no response from http://localhost:9999 (connection refused or timed out)
exit=2
```

## Task 3: Containerisation

| Requirement | How |
|---|---|
| Pinned base | `FROM nginx:1.27-alpine` |
| Port 8080 + `/healthz` | `app/nginx.conf` listens on 8080; `location = /healthz` returns `200 ok` |
| Non-root | `USER nginx` (uid 101, from the base image). The pid file and temp paths are moved to `/tmp`, since uid 101 can't write to `/var/run` or `/var/cache/nginx` |
| `EXPOSE` + `HEALTHCHECK` | `EXPOSE 8080`; `HEALTHCHECK` calls `/healthz` with busybox `wget`, so no extra packages are needed |
| `BUILD_SHA` | Build arg substituted into the page and into an `X-Build-SHA` response header |
| < 60 MB | 50.8 MB unpacked, 21 MB compressed (see below) |

Lint:

```sh
docker run --rm -i hadolint/hadolint:v2.12.0 < app/Dockerfile
# (no output, exit 0 = clean)
```

Build and run:

```sh
docker build \
  --build-arg BUILD_SHA=$(git rev-parse --short HEAD) \
  --build-arg ASSESSMENT_DATE=2026-12-13 \
  -t devops-intern-final:$(git rev-parse --short HEAD) app

docker run -d --name web -p 8080:8080 devops-intern-final:$(git rev-parse --short HEAD)
```

Evidence:

```
$ docker ps --filter name=web --format "{{.Status}}"
Up 12 seconds (healthy)

$ docker exec web id
uid=101(nginx) gid=101(nginx) groups=101(nginx)

$ curl -i localhost:8080/healthz
HTTP/1.1 200 OK
Server: nginx
Content-Type: text/plain
Content-Length: 3
X-Build-SHA: 0b79af7

ok

$ curl -I localhost:8080/
HTTP/1.1 200 OK
Server: nginx
Content-Type: text/html
Content-Length: 838
X-Build-SHA: 0b79af7

$ curl -s localhost:8080/ | grep "<dd>"
      <dt>Name</dt><dd>Oluwamadewa Wale-Fatade</dd>
      <dt>Assessment date</dt><dd>2026-12-13</dd>
      <dt>Build</dt><dd><code>0b79af7</code></dd>
```

### Image size

```
$ docker images devops-intern-final:0b79af7
devops-intern-final:0b79af7   73.7MB

$ docker exec web du -sxk /
50840   /                                   # 50.8 MB unpacked

$ docker save devops-intern-final:0b79af7 | wc -c
21000000 (approx.)                          # 21 MB compressed
```

Docker 29 with the containerd image store reports unpacked size plus compressed layers in `docker images`, so 73.7 MB double-counts. The image itself is 50.8 MB on disk, and our layers add under 100 kB to `nginx:1.27-alpine`.

## Task 4: Continuous integration

`.github/workflows/ci.yml` runs on every push and pull request to `main`. The four jobs run in a chain, each needing the one before:

```
lint ──▶ build ──▶ test ──▶ publish (push to main only)
```

| Job | What it does |
|---|---|
| `lint` | `shellcheck scripts/*.sh` (preinstalled on the runner) and `hadolint` on `app/Dockerfile` |
| `build` | Builds with Buildx, passing `BUILD_SHA=${{ github.sha }}`, and saves the image as a tarball artifact |
| `test` | Loads **that same image**, starts it, waits for Docker's `HEALTHCHECK` to report `healthy`, runs `scripts/healthcheck.sh` against `/` and `/healthz`, and checks the SHA appears in the page and the `X-Build-SHA` header. Any failure fails the job, so nothing untested reaches `publish` |
| `publish` | Only on `push` to `main`. Logs in to `ghcr.io` with `GITHUB_TOKEN` and pushes `ghcr.io/madewa2000-art/devops-intern-final:<sha>` and `:latest` |

### Security choices

- **Least privilege:** the workflow default is `permissions: contents: read`. Only `publish` gets `packages: write`, and only for itself.
- **No stored credentials:** registry login uses the per-run `GITHUB_TOKEN`, which expires when the run ends. There are no secrets in the repo.
- **Pinned actions:** every third-party action is pinned to a major version (`actions/checkout@v4`, `docker/build-push-action@v6`, `hadolint/hadolint-action@v3.1.0`, ...).
- **Build once, test, then ship:** the image is built a single time and passed between jobs as an artifact, so the published image is exactly the one that passed the tests.
- `concurrency` cancels an older run on the same branch when a newer commit arrives.

Validated locally before pushing:

```sh
docker run --rm -v "$PWD:/repo" -w /repo rhysd/actionlint:1.7.7 -no-color
# (no output, exit 0 = clean)
```
