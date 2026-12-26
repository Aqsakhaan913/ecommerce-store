# Deployment guide

This app is a static, client-only React bundle (no backend — see the README).
It's shipped as a multi-stage Docker image (Node build → nginx runtime) and
deployed through two GitHub Actions workflows.

## How it fits together

```
push/PR  ──▶ CI (.github/workflows/ci.yml)
               ├─ npm test (Vitest, 8 tests)
               ├─ npm run build
               ├─ hadolint on the Dockerfile
               └─ docker build (not pushed) — catches broken images early

push to main / tag v*.*.* ──▶ CD (.github/workflows/cd.yml)
               ├─ test                       (same as CI, belt & suspenders)
               ├─ build-and-push             → ghcr.io/<org>/<repo>
               ├─ scan (Trivy, fails on HIGH/CRITICAL CVEs)
               ├─ deploy-staging             (automatic)
               └─ deploy-production          (manual approval, tags only)
```

Every image is pushed once and then referenced everywhere else **by its
immutable digest** (`ghcr.io/org/repo@sha256:...`), so what was scanned is
byte-for-byte what gets deployed — no "it was a different build" gap between
staging and production.

## One-time setup

### 1. Container registry
Nothing to configure — the workflow logs in to GHCR with the automatic
`GITHUB_TOKEN`. Make sure the repository's package visibility (Settings →
Packages) is what you want (private by default).

### 2. Target host(s)
On each server that will run the container (staging and production can be
the same box with different folders, or separate boxes):

```bash
# Install Docker + the compose plugin (Debian/Ubuntu example)
curl -fsSL https://get.docker.com | sh

sudo mkdir -p /opt/shopeasy/scripts
# Copy these two files from this repo onto the server:
#   docker-compose.yml  -> /opt/shopeasy/docker-compose.yml
#   scripts/deploy.sh   -> /opt/shopeasy/scripts/deploy.sh
#   scripts/rollback.sh -> /opt/shopeasy/scripts/rollback.sh
chmod +x /opt/shopeasy/scripts/*.sh

# Let the deploy user pull from GHCR without a password prompt:
docker login ghcr.io -u <github-username>   # paste a PAT with read:packages
```

Create a deploy-only SSH key pair and add the **public** half to that
server's `~/.ssh/authorized_keys`.

### 3. GitHub repo secrets
Settings → Secrets and variables → Actions:

| Secret | Used by |
|---|---|
| `STAGING_SSH_HOST`, `STAGING_SSH_USER`, `STAGING_SSH_KEY` | `deploy-staging` |
| `PROD_SSH_HOST`, `PROD_SSH_USER`, `PROD_SSH_KEY` | `deploy-production` |

(`GITHUB_TOKEN` for GHCR push is automatic — nothing to add.)

### 4. GitHub Environments (the manual approval gate)
Settings → Environments → New environment:

- **staging** — no protection rules needed, deploys on every push to `main`.
- **production** — add yourself/your team under **Required reviewers**. The
  `deploy-production` job will pause and wait for an approval click before
  it touches the production host. Only runs for version tags (`v1.2.3`) or
  an explicit `workflow_dispatch` with "Also deploy to production" checked.

### 5. Update the placeholder URLs
`cd.yml` currently points smoke tests and environment URLs at
`https://staging.example.com` and `https://shop.example.com` — change these
two to your real domains (and point DNS / a reverse proxy at the host's
port `8080`, e.g. with Caddy, Traefik, or nginx + certbot in front).

## Releasing

- Push to `main` → staging redeploys automatically.
- Tag a commit (`git tag v1.0.0 && git push --tags`) → after staging
  succeeds, production waits for approval, then deploys the **exact same
  image** that staging just ran.
- A production deploy that fails its post-deploy smoke test triggers an
  automatic rollback to the previously running image.

## Local usage (no CI involved)

```bash
npm install
npm run dev              # http://localhost:5173, hot reload

docker compose build && docker compose up    # production image, http://localhost:8080
# or, for hot-reload inside a container instead of a local Node install:
docker compose -f docker-compose.dev.yml up
```
