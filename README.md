# Orion C. Riker's Portfolio Website

This is my personal portfolio website built with Astro. It showcases my projects and skills through a clean & modern design crafted using Tailwind CSS.

> [!NOTE]
> **🚀 NEW: 65% Docker Image Size Reduction!**  
> The production Docker image shrank from **330 MB to 116 MB**. `scripts/build.sh` builds the portable Astro `dist/` on the host. The Dockerfile copies that output and only the `@napi-rs/image` native module into the runtime image, so full `node_modules` stays out. **`@napi-rs/image`** is the only external runtime dependency. It is a compiled Rust binary that handles on-the-fly image processing.  
> 💡 **Fun Fact:** Of that 116 MB, the hardened Alpine/Bun base image takes up ~95 MB, and the `@napi-rs/image` binary accounts for ~20 MB. The application payload (HTML, CSS, JS, and server logic) is **under 3 MB!**

## 🎨 Tech Stack

- **Bun** [https://bun.sh/](https://bun.sh/)  
  A fast, modern JavaScript runtime, package manager, bundler & test runner for Node.js.
- **Astro** [https://astro.build/](https://astro.build/)  
  A modern static site generator for building websites and apps.
- **Tailwind CSS** [https://tailwindcss.com/](https://tailwindcss.com/)  
  A utility-first CSS framework that provides utility classes for styling.
- **Preact** [https://preactjs.com/](https://preactjs.com/)  
  Fast 3kB alternative to React with the same modern API
- **Framer Motion** [https://motion.dev/](https://motion.dev/)  
  A production-grade animation library for the web.

## 🐋 Docker Image

### Security & Compliance

- **CIS Compliant**  
  The images are built on Docker Hardened Images (DHI), which are CIS Compliant. The final image is security-hardened and evaluated using CIS benchmarks.
- **Signed Images**  
  All tags are signed with **cosign** using the maintainer’s private key, this ensures image integrity and protection against tampering.
- **Docker Hardened Image base**  
  Uses Docker’s officially hardened base images.  
  [Read the announcement](https://www.docker.com/press-release/docker-makes-hardened-images-free-open-and-transparent-for-everyone/)

### Runtime Hardening

- **Runs as non-root user**
- **No shell**
- **No package manager**
- **No unnecessary utilities**  
  Tools such as `ping`, `curl`, `wget`, etc. are intentionally excluded to reduce the attack surface.

### Operability

- **Built-in healthcheck\***  
  \* Please note: the Astro website must provide an /health endpoint for this to work properly!

## 🏗️ Building

### Requirements

- Bun
- Docker with buildx
- jq
- cosign for signed remote pushes
- A `.env.build` file based on `.env.build.example`

Copy the example file and fill in your registry, architecture, base flavor, and cosign settings:

```bash
cp .env.build.example .env.build
```

`IMAGE_REGISTRY` and `IMAGE_ARCH` are required. With `BASE_FLAVOR=dhi`, the Dockerfile uses its default Docker Hardened Images. With `BASE_FLAVOR=custom`, also set `CUSTOM_BUILDER_IMAGE` and `CUSTOM_RUNTIME_IMAGE`. Remote builds sign with `COSIGN_PRIVATE` and `COSIGN_PASSWORD`.

### Commands

| Command | Action |
| :--- | :--- |
| `bun forge` | Builds the Astro site into `dist/` |
| `bun forge -c` | Type-checks and builds the Astro site |
| `bun forge -l` | Builds the Astro site and a local Docker image tagged `bunapp-<package-name>:latest` |
| `bun forge -d` | Builds the Astro site, pushes the image, updates manifests, and signs |
| `bun forge -d -a linux/arm64` | Same as `-d` with the architecture set on the command line |
| `bun site` | Runs the Astro build only |
| `bun verify` | Runs `astro sync` and the TypeScript check |
| `bun typecheck` | Runs the TypeScript check without `astro sync` |

`bun docker:amd64`, `bun docker:arm64`, and `bun docker:local` wrap the common build flags.

### Build options

| Option | Action |
| :--- | :--- |
| `-c`, `--check` | Enable type-checking |
| `-d`, `--docker` | Build and push a remote Docker image |
| `-l`, `--local` | Build a local Docker image with `--load` |
| `-a`, `--arch <arch>` | Override `IMAGE_ARCH`; accepts one architecture or a comma-separated list |
| `-s`, `--skip-sign` | Skip `cosign` signing |
| `--tlog` | Upload signatures to the Rekor transparency log; slower |
| `--no-attest` | Disable SBOM and provenance attestations |
| `--no-prune` | Skip `docker image prune` on local builds |
| `-h`, `--help` | Show help |

Remote builds push semantic version, minor, major, `latest`, and per-architecture tags. Signing and SBOM/provenance attestations run by default. Each signature attaches to an image digest, so every tag on that digest shares it. `cosign` skips the Rekor transparency log by default; pass `--tlog` to upload signatures to Rekor. Single-architecture builds push one tag and create the extra tags concurrently when no other architecture needs to be preserved. Multi-architecture builds keep existing entries for other architectures.

## 🚀 Deploying

### Requirements

- `ssh` and `rsync`
- `yq` when `USE_KUBERNETES=true`
- SSH access to the target host
- Remote `kubectl` for Kubernetes or `sudo docker compose` for Compose
- A `.env.deploy` file based on `.env.deploy.example`

```bash
cp .env.deploy.example .env.deploy
```

Set `USE_KUBERNETES`, `SSH_KEY`, `SSH_USER`, `SSH_HOST`, `SSH_PORT`, and `REMOTE_PATH`. The script takes the package name and version from `package.json`.

### Commands

| Command | Action |
| :--- | :--- |
| `bun ship` | Deploys the current release to the configured host |
| `bun ship --help` | Shows deploy options |
| `bun launch` | Type-checks, builds and pushes a remote image, then deploys |

### Deployment modes

`USE_KUBERNETES=true` syncs `k8s/` to `$REMOTE_PATH/<package>`, excludes `*.example` files, runs `kubectl apply -f k8s/`, and waits for the `bunapp-<package>` deployment rollout for up to 120 seconds. The namespace comes from the Kubernetes manifests and defaults to `default`.

`USE_KUBERNETES=false` syncs `compose.yaml` to `$REMOTE_PATH/<package>`, runs `sudo docker compose up -d --pull always`, and prunes unused Docker images.

Deployment uses one multiplexed SSH connection for the rsync and ssh steps.

## 🚧 TODO

### Website

- [x] Themes (Dark / Light)
- [x] Theme Switching
- [x] Layout
- [x] Hero
- [x] About me
- [x] Skills
- [x] Showcase projects
- [ ] Blog

## CI/CD

- [x] Script for building
- [x] Script for deploying
- [x] Auto-Sign images using cosign
- [ ] Auto-Scan images for vulnerabilities and display
- [x] Small Docker Image
- [x] Rolling Releases
- [x] Schemantic version handling
- [x] Kubernetes Support
- [x] Multi-Host Deployment

## 📜 License

Orion C. Riker's Portfolio Website is licensed under the GNU General Public v3 License. See [LICENSE](LICENSE) for details.

---

<div align="center">

Copyright © 2026 Orion C. Riker <orionriker@proton.me>  
Licensed under the GNU General Public v3 License.

</div>
