# Formlabs DevOps home assignment

This repository contains a home assignment code for DevOps applicants for Formlabs.

See all open jobs at https://careers.formlabs.com/

---

## Solution Overview

The solution containerizes `helloapp`, packages it as a minimal Helm chart (`Deployment`, `ClusterIP Service`, and a `helm test` smoke pod), and automates linting, unit testing, vulnerability scanning, ephemeral Kubernetes deployment, and GHCR publishing via GitHub Actions.

```text
git push / PR
  └── GitHub Actions (.github/workflows/ci.yml)
        ├── 1. helm lint --strict ./chart
        ├── 2. docker build --target test        (unit tests on exact runtime layers)
        ├── 3. docker build                      (hardened non-root runtime image)
        ├── 4. Trivy scan                        (report HIGH, gate on CRITICAL)
        ├── 5. kind cluster + kind load          (real ephemeral Kubernetes cluster)
        ├── 6. helm upgrade --install --atomic   (rollout + readiness verification)
        ├── 7. helm test --logs                  (HTTP 200 + payload via Service DNS)
        └── 8. [push to master / v* tag only]    (push exact verified image to GHCR)
```

---

## Technology Choices & Trade-offs

| Area | Choice | Alternatives Considered | Why This Choice |
| :--- | :--- | :--- | :--- |
| **Container build** | Multi-stage **Docker** (`python:3.14-slim`) | Buildah, `python:alpine`, distroless | Docker is universally available in CI and developer workstations (and works identically with Podman via OCI-standard `Dockerfile`). `slim` (glibc) avoids musl wheel compilation issues common on Alpine while staying compact. Multi-stage `base -> test -> runtime` runs tests against the exact runtime layers without shipping test artifacts. |
| **Kubernetes packaging** | Minimal **Helm** chart (`chart/`) | Raw YAML, Kustomize | Provides parameterized immutable image tags (enforced with `required` so `:latest` cannot slip in), built-in atomic rollbacks (`helm upgrade --atomic`), and first-class release verification via `helm test`. Kept intentionally minimal (Deployment + ClusterIP Service, no Ingress) per the assignment instructions. |
| **CI/CD platform** | **GitHub Actions** | Jenkins, GitLab CI, Ansible, Git hooks | Native to GitHub with zero extra server infrastructure to operate or secure, automatic PR status checks, and built-in `GITHUB_TOKEN` auth for GHCR. Git hooks alone are local-only and not enforced on clone or PRs. |
| **Test cluster** | Ephemeral **`kind`** in CI | Minikube, k3s, external cluster | `kind` boots quickly inside GitHub-hosted runners using Docker with no VM overhead and no long-lived cloud credentials. Every PR exercises the real Kubernetes manifests, probes, Pod Security Standards, and Service routing. |
| **Container registry** | **GHCR** (`ghcr.io`) | Docker Hub, ECR/GCR | Zero manual secret management (`GITHUB_TOKEN` with job-scoped `packages: write`), co-located with the source repository, and immutable SHA / semver (`v*`) tags. |
| **Security scanning** | **Trivy** | Grype, Snyk | Fast, self-contained CLI/action with no external SaaS account required. Reports fixable `HIGH` findings for visibility and fails the build on fixable `CRITICAL` vulnerabilities. |

---

## Security & Reliability Highlights

- **Patched dependencies:** Upgraded `requirements.txt` from the July 2021 pins (`Flask 2.0.1`, `Werkzeug 2.0.1`, `gunicorn 20.1.0`) to resolve known CVEs (including Gunicorn HTTP request smuggling) and restore compatibility with Python 3.12+/3.14.
- **Restricted Pod Security Standard:** All pods (including the `helm test` smoke pod) run with `runAsNonRoot: true`, numeric UID/GID `65532:65532`, `readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false`, `capabilities.drop: ["ALL"]`, `seccompProfile: RuntimeDefault`, and `automountServiceAccountToken: false`.
- **Read-only Gunicorn compatibility:** Gunicorn stores worker heartbeats in `/dev/shm` with `--no-control-socket` so it runs cleanly on a read-only root filesystem without needing an extra writable volume.
- **Test before publish:** The `build-and-verify` job side-loads the image into `kind`, runs `helm test` through the Service, and exports the exact verified image tarball to a separate `publish` job—so untested images never reach GHCR and PRs never receive `packages: write`.

---

## Running Locally

### 1. Build and test with Docker (or Podman)

```bash
# Run unit tests inside the container
docker build --target test .

# Build and run the hardened runtime image locally
docker build -t helloapp:local .
docker run --rm --read-only --cap-drop=ALL --security-opt=no-new-privileges \
  -p 8080:8080 helloapp:local

# Verify in another terminal
curl http://localhost:8080/
```

### 2. Deploy and smoke-test on a local `kind` cluster

```bash
kind create cluster --name helloapp
kind load docker-image helloapp:local --name helloapp

helm upgrade --install helloapp ./chart \
  --namespace helloapp --create-namespace \
  --set image.repository=helloapp \
  --set-string image.tag=local \
  --wait --atomic

# Verify HTTP 200 + payload through the in-cluster Service
helm test helloapp --namespace helloapp --logs

# Clean up
kind delete cluster --name helloapp
```

---

## What I Would Add for Production

To keep this assignment focused and verifiable without over-engineering, production-only concerns were intentionally omitted:

- **Pull-based GitOps (Argo CD or Flux):** With a persistent cluster, CI would stop at publishing the image (and an OCI Helm chart) to GHCR, while a GitOps controller reconciles environment-specific values (`dev`/`staging`/`prod`) from Git.
- **Dedicated health & observability endpoints:** Add `/healthz` and `/readyz` routes (decoupled from `/`), structured JSON logging, and Prometheus/OpenTelemetry instrumentation.
- **Traffic & resilience:** Ingress / Gateway API with TLS (`cert-manager`), `PodDisruptionBudget`, `HorizontalPodAutoscaler`, and `NetworkPolicy` once multi-service traffic exists.
- **Supply-chain attestations:** Sign published images with Cosign (keyless OIDC) and attach an SBOM.

---

## Original Task

0. Fork this repo.
1. Create a deployable docker image for the application.
    - Feel free to switch up technologies. For example you can use `buildah` instead of Docker.
2. Create a Kubernetes deployment and service for the application.
    - Just aim for the simplest setup, no ingress deployment is needed. Feel free to use Helm.
    - You can use [Minikube](https://minikube.sigs.k8s.io/docs/start/) or [k3s](https://k3s.io/) or any other Kubernetes distribution you are familiar with.
3. Create automation to build, test and deploy the application when a change happens in git.
    - Feel free to switch up technologies. For example you can use an Ansible playbook or a Jenkins pipeline.
4. Send us the fork where you did your work.

### Notes

- Explain as much as possible in the commit message(s) and/or comments if needed. See more on commit messages [here](https://chris.beams.io/posts/git-commit/).
- It would be great if you'd also write about why you choose a certain technology if there are alternatives to consider.
