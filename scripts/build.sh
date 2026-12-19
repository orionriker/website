#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source $SCRIPT_DIR/helper.sh

TYPE_CHECK=false
DOCKER=false
LOCAL=false
SKIP_SIGN=false
TLOG=false
ATTEST=true
PRUNE=true
IMAGE_ARCH=
IMAGE_ARCH_OVERRIDE=
IMAGE_REGISTRY=

digest_from_metadata() {
  jq -r '."containerimage.digest" // ."containerimage.descriptor".digest // .digest // empty' "$1" 2>/dev/null || true
}

usage() {
  cat <<EOF
Usage: $0 [options]
  -c, --check        Enable type-checking
  -d, --docker       Build a docker image (remote, pushed to registry)
  -l, --local        Build docker image locally (--load), like bun docker:local
  -a, --arch <arch>  Which docker build arch to use (e.g. linux/amd64,linux/arm64)
  -s, --skip-sign    Skip cosign signing
      --tlog         Upload signatures to Rekor transparency log (slower)
      --no-attest    Disable SBOM and provenance attestations
      --no-prune     Skip pruning dangling local images
  -h, --help         Show this help message
Examples:
  $0 -c -d -a linux/arm64        Remote build + push + sign
  $0 -l -a linux/arm64           Local build (--load)
  $0 -d -l -a linux/arm64        Local build (same as -l)
EOF
}

# Normalize long options to short options so getopts handles grouping and values
normalized_args=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) normalized_args+=(-h) ;;
    -c|--check|--type-check) normalized_args+=(-c) ;;
    -d|--docker) normalized_args+=(-d) ;;
    -l|--local) normalized_args+=(-l) ;;
    -s|--skip-sign) normalized_args+=(-s) ;;
    --tlog) TLOG=true ;;
    --no-attest) ATTEST=false ;;
    --no-prune) PRUNE=false ;;
    -a|--arch)
      [[ $# -ge 2 ]] || { echo "Error: $1 requires an argument" >&2; exit 1; }
      normalized_args+=(-a "$2")
      shift
      ;;
    --arch=*) normalized_args+=(-a "${1#*=}") ;;
    --)
      normalized_args+=("$@")
      break
      ;;
    --*) echo "Error: invalid option $1" >&2; exit 1 ;;
    *) normalized_args+=("$1") ;;
  esac
  shift
done
set -- "${normalized_args[@]}"

while getopts ":cdla:hs" opt; do
  case $opt in
    c) TYPE_CHECK=true ;;
    d) DOCKER=true ;;
    l) LOCAL=true ;;
    a) IMAGE_ARCH_OVERRIDE=$OPTARG ;;
    s) SKIP_SIGN=true ;;
    h) usage; exit 0 ;;
    :) echo "Error: option -$OPTARG requires an argument" >&2; exit 1 ;;
    \?) echo "Error: invalid option -$OPTARG" >&2; exit 1 ;;
  esac
done
shift $((OPTIND - 1))

if [[ $# -gt 0 ]]; then
  echo "Error: unexpected argument $1" >&2
  exit 1
fi

# check required tools
command -v docker >/dev/null || { echo "Error: Docker is required"; build_failed; }
command -v jq >/dev/null || { echo "Error: jq package is required"; build_failed; }

# Load variables from .env.build
if [[ -f .env.build ]]; then
  # shellcheck disable=SC2046
  export $(grep -E '^(IMAGE_ARCH|IMAGE_REGISTRY|BASE_FLAVOR|CUSTOM_BUILDER_IMAGE|CUSTOM_RUNTIME_IMAGE|COSIGN_PASSWORD|COSIGN_PRIVATE)=' .env.build | xargs)
else
  echo "Error: .env.build not found" >&2
  build_failed
fi

# CLI arch override takes precedence over .env.build
if [[ -n "$IMAGE_ARCH_OVERRIDE" ]]; then
  IMAGE_ARCH="$IMAGE_ARCH_OVERRIDE"
fi

# Base image flavor: dhi (default) or custom (bun-base images)
BASE_FLAVOR="${BASE_FLAVOR:-dhi}"

# Expand leading $HOME or ~ in COSIGN_PRIVATE (no eval)
if [[ -n "${COSIGN_PRIVATE:-}" ]]; then
  # If COSIGN_PRIVATE literally starts with $HOME, replace it with real $HOME
  if [[ "${COSIGN_PRIVATE}" == \$HOME* ]]; then
    COSIGN_PRIVATE="${HOME}${COSIGN_PRIVATE#\$HOME}"
  fi

  # If it starts with ~, replace it with $HOME
  if [[ "${COSIGN_PRIVATE}" == ~* ]]; then
    COSIGN_PRIVATE="${HOME}${COSIGN_PRIVATE#~}"
  fi
fi

# -l implies -d (local docker build)
if [[ "$LOCAL" == "true" ]]; then
  DOCKER=true
fi

# required variables
[ -z "$PACKAGE_NAME" ] && echo "Error: package name cannot be empty\! Please set in your package.json" && build_failed
[ -z "$PACKAGE_VERSION" ] && echo "Error: package version cannot be empty\! Please set in your package.json" && build_failed
[ -z "$IMAGE_ARCH" ] && echo "Error: IMAGE_ARCH cannot be empty\! Please set in your .env.build or pass as an argument using -a <arch>" && build_failed
# Registry / signing only required for remote builds
if [[ "$LOCAL" != "true" && "$DOCKER" == "true" ]]; then
  [ -z "$IMAGE_REGISTRY" ] && echo "Error: IMAGE_REGISTRY cannot be empty\! Please set in your .env.build" && build_failed
  [ -z "$COSIGN_PASSWORD" ] && echo "Error: COSIGN_PASSWORD cannot be empty\! Please set in your .env.build" && build_failed
  [ -z "$COSIGN_PRIVATE" ] && echo "Error: COSIGN_PRIVATE cannot be empty\! Please set in your .env.build" && build_failed
fi

if [[ "$BASE_FLAVOR" == "custom" ]]; then
  [ -z "${CUSTOM_BUILDER_IMAGE:-}" ] && echo "Error: CUSTOM_BUILDER_IMAGE cannot be empty when BASE_FLAVOR=custom\! Please set in your .env.build" && build_failed
  [ -z "${CUSTOM_RUNTIME_IMAGE:-}" ] && echo "Error: CUSTOM_RUNTIME_IMAGE cannot be empty when BASE_FLAVOR=custom\! Please set in your .env.build" && build_failed
elif [[ "$BASE_FLAVOR" != "dhi" ]]; then
  echo "Error: BASE_FLAVOR must be 'dhi' or 'custom' (got '$BASE_FLAVOR')" >&2
  build_failed
fi

# Base image build args passed to the Dockerfile (defaults are DHI)
BASE_ARGS=()
if [[ "$BASE_FLAVOR" == "custom" ]]; then
  BASE_ARGS=(
    --build-arg "BUILDER_IMAGE=${CUSTOM_BUILDER_IMAGE}"
    --build-arg "RUNTIME_IMAGE=${CUSTOM_RUNTIME_IMAGE}"
  )
  echo -e "Base images: ${CYAN}custom${NC} (${CUSTOM_BUILDER_IMAGE} / ${CUSTOM_RUNTIME_IMAGE})"
else
  echo -e "Base images: ${CYAN}dhi${NC} (Dockerfile defaults)"
fi

IFS='.' read -r SEMVER_MAJOR SEMVER_MINOR SEMVER_PATCH <<< "$PACKAGE_VERSION"

if [[ -z "$SEMVER_MAJOR" || -z "$SEMVER_MINOR" || -z "$SEMVER_PATCH" ]]; then
  echo "Error: PACKAGE_VERSION must be semantic (MAJOR.MINOR.PATCH)"
  build_failed
fi

SEMVER_TAG="$SEMVER_MAJOR.$SEMVER_MINOR.$SEMVER_PATCH"
SEMVER_MINOR_TAG="$SEMVER_MAJOR.$SEMVER_MINOR"
SEMVER_MAJOR_TAG="$SEMVER_MAJOR"

# split on commas into array for IMAGE_ARCH
IFS=',' read -r -a IMAGE_ARCH_LIST <<< "$IMAGE_ARCH"

echo ""
echo -e "Package: ${CYAN}$PACKAGE_NAME@$PACKAGE_VERSION${NC}"
echo -e "Host Arch: ${CYAN}$(uname -m)${NC}"
echo ""

# Prepare remote tags and inspect existing manifests while Astro builds
inspect_pid=""
if [[ "$DOCKER" == "true" && "$LOCAL" != "true" ]]; then
  if [ -z "$IMAGE_REGISTRY" ]; then
    echo "Error: IMAGE_REGISTRY is empty in .env.build" >&2
    build_failed
  fi

  IMAGE=$IMAGE_REGISTRY/bunapp-$PACKAGE_NAME
  target_tags=(
    "${IMAGE}:${SEMVER_TAG}"
    "${IMAGE}:${SEMVER_MINOR_TAG}"
    "${IMAGE}:${SEMVER_MAJOR_TAG}"
    "${IMAGE}:latest"
  )
  inspect_dir=$(mktemp -d)
  inspect_manifests() {
    local out_dir=$1
    local index pid
    local pids=()
    for index in "${!target_tags[@]}"; do
      docker buildx imagetools inspect --format '{{json .Manifest}}' \
        "${target_tags[$index]}" > "$out_dir/$index.json" 2>/dev/null &
      pids+=("$!")
    done
    for pid in "${pids[@]}"; do
      wait "$pid" || true
    done
  }
  inspect_manifests "$inspect_dir" &
  inspect_pid=$!
fi

# Build Astro project once; the Dockerfile packages the portable dist/ output
run_step "Building Astro project" \
  bun run site || build_failed

# Wait for manifest inspection that ran alongside the Astro build
if [[ -n "$inspect_pid" ]]; then
  wait "$inspect_pid" || true
fi

# Type-check after Astro build writes .astro/types.d.ts
if [[ "$TYPE_CHECK" == "true" ]]; then
  run_step "Type-checking Astro project" \
    bun run typecheck || build_failed
else
  echo -e "${MAGENTA}✦${NC} Type-checking Astro project (skipped)"
fi

# Build docker image or local
if [[ "$LOCAL" == "true" ]]; then
  # Local docker build, mirrors bun docker:local in package.json
  # ponytail: --load is single-arch only; multi-arch comma list overwrites :latest each iteration
  IMAGE=bunapp-$PACKAGE_NAME

  for arch in "${IMAGE_ARCH_LIST[@]}"; do
    # Required labels (same as remote for consistency)
    LABEL_ARGS=(
      --label "org.opencontainers.image.title=bunapp-$PACKAGE_NAME"
      --label "org.opencontainers.image.created=$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
    )

    GIT_REVISION=$(git rev-parse --verify HEAD 2>/dev/null) || GIT_REVISION=""

    [ -n "$PACKAGE_DESCRIPTION" ] && LABEL_ARGS+=(--label "org.opencontainers.image.description=$PACKAGE_DESCRIPTION")
    [ -n "$PACKAGE_VERSION" ] && LABEL_ARGS+=(--label "org.opencontainers.image.version=$PACKAGE_VERSION")
    [ -n "$PACKAGE_AUTHOR" ] && LABEL_ARGS+=(--label "org.opencontainers.image.vendor=$PACKAGE_AUTHOR")
    [ -n "$PACKAGE_LICENSE" ] && LABEL_ARGS+=(--label "org.opencontainers.image.licenses=$PACKAGE_LICENSE")
    [ -n "$PACKAGE_REPO_URL" ] && LABEL_ARGS+=(--label "org.opencontainers.image.source=$PACKAGE_REPO_URL")
    [ -n "$GIT_REVISION" ] && LABEL_ARGS+=(--label "org.opencontainers.image.revision=$GIT_REVISION")

    local_tag="${IMAGE}:latest"

    run_step "Building local docker image for ${CYAN}$arch${NC}" \
      docker buildx build \
        . \
        --tag "$local_tag" \
        --platform "$arch" \
        "${LABEL_ARGS[@]}" \
        "${BASE_ARGS[@]}" \
        --file Dockerfile \
        --load \
        --progress=plain \
        --network host \
    || build_failed
  done

  if [[ "$PRUNE" == "true" ]]; then
    run_step "Pruning dangling images" \
      docker image prune -f \
      || build_failed
  else
    echo -e "${MAGENTA}✦${NC} Pruning dangling images (skipped)"
  fi
elif [[ "$DOCKER" == "true" ]]; then
  # Build docker image (remote, pushed)
  ATTEST_ARGS=(--sbom=false --provenance=false)
  if [[ "$ATTEST" == "true" ]]; then
    ATTEST_ARGS=(--sbom=true --provenance=true)
  fi

  if [[ "$TLOG" == "true" ]]; then
    sign_tlog_args="--tlog-upload=true --use-signing-config=true"
  else
    sign_tlog_args="--tlog-upload=false --use-signing-config=false"
  fi
  printf -v cosign_prefix \
    'COSIGN_OCI_EXPERIMENTAL=1 COSIGN_EXPERIMENTAL=1 cosign sign -y --key %q --registry-referrers-mode=oci-1-1 %s' \
    "$COSIGN_PRIVATE" "$sign_tlog_args"
  meta_dir=$(mktemp -d)

  LABEL_ARGS=(
    --label "org.opencontainers.image.title=bunapp-$PACKAGE_NAME"
    --label "org.opencontainers.image.created=$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
  )

  GIT_REVISION=$(git rev-parse --verify HEAD 2>/dev/null) || GIT_REVISION=""

  [ -n "$PACKAGE_DESCRIPTION" ] && LABEL_ARGS+=(--label "org.opencontainers.image.description=$PACKAGE_DESCRIPTION")
  [ -n "$PACKAGE_VERSION" ] && LABEL_ARGS+=(--label "org.opencontainers.image.version=$PACKAGE_VERSION")
  [ -n "$PACKAGE_AUTHOR" ] && LABEL_ARGS+=(--label "org.opencontainers.image.vendor=$PACKAGE_AUTHOR")
  [ -n "$PACKAGE_LICENSE" ] && LABEL_ARGS+=(--label "org.opencontainers.image.licenses=$PACKAGE_LICENSE")
  [ -n "$PACKAGE_REPO_URL" ] && LABEL_ARGS+=(--label "org.opencontainers.image.source=$PACKAGE_REPO_URL")
  [ -n "$GIT_REVISION" ] && LABEL_ARGS+=(--label "org.opencontainers.image.revision=$GIT_REVISION")

  # Find manifests that contain architectures not being rebuilt now
  preserve_needed=false
  for index in "${!target_tags[@]}"; do
    old_file="$inspect_dir/$index.old"
    : > "$old_file"
    [[ -s "$inspect_dir/$index.json" ]] || continue

    manifest_json=$(<"$inspect_dir/$index.json")
    media_type=$(printf '%s' "$manifest_json" | jq -r '.mediaType // empty' 2>/dev/null || true)

    if [[ -n "$media_type" ]] && \
       ([[ "$media_type" == "application/vnd.docker.distribution.manifest.list.v2+json" ]] || \
        [[ "$media_type" == "application/vnd.oci.image.index.v1+json" ]]); then
      while IFS= read -r manifest; do
        [[ -n "$manifest" ]] || continue
        plat_os=$(printf '%s' "$manifest" | jq -r '.platform.os // empty')
        plat_arch=$(printf '%s' "$manifest" | jq -r '.platform.architecture // empty')
        manifest_digest=$(printf '%s' "$manifest" | jq -r '.digest // empty')

        [[ -n "$plat_os" && "$plat_os" != "unknown" && -n "$manifest_digest" ]] || continue

        is_built_arch=false
        for arch in "${IMAGE_ARCH_LIST[@]}"; do
          if [[ "$plat_os/$plat_arch" == "$arch" ]]; then
            is_built_arch=true
            break
          fi
        done

        if [[ "$is_built_arch" == "false" ]]; then
          printf '%s\n' "${IMAGE}@${manifest_digest}" >> "$old_file"
          preserve_needed=true
        fi
      done < <(printf '%s' "$manifest_json" | jq -c '.manifests[]?' 2>/dev/null || true)
    fi

    if [[ -s "$old_file" ]]; then
      sort -u -o "$old_file" "$old_file"
    fi
  done

  arch_version_tags=()
  arch_sign_targets=()
  arch_digests=()
  arch_tag_latest_targets=()
  fast_single_arch=false
  if [[ ${#IMAGE_ARCH_LIST[@]} -eq 1 && "$preserve_needed" == "false" ]]; then
    fast_single_arch=true
  fi

  if [[ "$fast_single_arch" == "true" ]]; then
    arch="${IMAGE_ARCH_LIST[0]}"
    safe_arch=${arch//\//-}
    arch_tag_version="${IMAGE}:${SEMVER_TAG}-${safe_arch}"
    arch_tag_latest="${IMAGE}:latest-${safe_arch}"
    arch_version_tags+=("$arch_tag_version")
    build_meta="$meta_dir/build-${safe_arch}.json"

    # Single arch: pushing one tag then creating aliases concurrently avoids
    # buildx's sequential layer/manifest push for every tag.
    run_step "Building docker image for ${CYAN}$arch${NC}" \
      docker buildx build \
        . \
        --tag "$arch_tag_version" \
        --platform "$arch" \
        "${LABEL_ARGS[@]}" \
        "${BASE_ARGS[@]}" \
        --file Dockerfile \
        "${ATTEST_ARGS[@]}" \
        --metadata-file "$build_meta" \
        --progress=plain \
        --network host \
        --push \
    || build_failed
    sign_digest=$(digest_from_metadata "$build_meta")
    if [[ -z "$sign_digest" ]]; then
      echo "Error: build metadata missing digest for $arch" >&2
      build_failed
    fi
    rm -rf "$meta_dir" "$inspect_dir"
    arch_sign_targets+=("${IMAGE}@${sign_digest}")

    printf -v quoted_source '%q' "${IMAGE}@${sign_digest}"
    tag_update_cmds=()
    for tag in "$arch_tag_latest" "${target_tags[@]}"; do
      printf -v quoted_tag '%q' "$tag"
      tag_update_cmds+=("docker buildx imagetools create --prefer-index=false -t $quoted_tag $quoted_source")
    done

    if [[ "$SKIP_SIGN" == "true" ]]; then
      run_parallel_step "Updating image tags (${CYAN}${SEMVER_TAG}${NC})" \
        "${tag_update_cmds[@]}" || build_failed
      echo -e "${MAGENTA}✦${NC} Signing image (skipped)"
    else
      # Every tag points at the same digest, so one signature covers them all
      printf -v cosign_cmd '%s %q' "$cosign_prefix" "${arch_sign_targets[0]}"
      printf -v sign_task 'bash -lc %q' "$cosign_cmd"
      update_cmds=("${tag_update_cmds[@]}" "$sign_task")
      run_parallel_step "Updating image tags and signing image (${CYAN}${SEMVER_TAG}${NC})" \
        "${update_cmds[@]}" || build_failed
    fi
  else
    # Build every architecture before touching manifests so registry updates happen once
    for arch in "${IMAGE_ARCH_LIST[@]}"; do
      safe_arch=${arch//\//-} # e.g. linux/amd64 -> linux-amd64
      arch_tag_version="${IMAGE}:${SEMVER_TAG}-${safe_arch}"
      arch_tag_latest="${IMAGE}:latest-${safe_arch}"
      arch_version_tags+=("$arch_tag_version")
      build_meta="$meta_dir/build-${safe_arch}.json"

      run_step "Building docker image for ${CYAN}$arch${NC}" \
        docker buildx build \
          . \
          --tag "$arch_tag_version" \
          --platform "$arch" \
          "${LABEL_ARGS[@]}" \
          "${BASE_ARGS[@]}" \
          --file Dockerfile \
          "${ATTEST_ARGS[@]}" \
          --metadata-file "$build_meta" \
          --progress=plain \
          --network host \
          --push \
      || build_failed
      arch_digest=$(digest_from_metadata "$build_meta")
      if [[ -z "$arch_digest" ]]; then
        echo "Error: build metadata missing digest for $arch" >&2
        build_failed
      fi
      arch_digests+=("$arch_digest")
      arch_tag_latest_targets+=("$arch_tag_latest")
      arch_sign_targets+=("${IMAGE}@${arch_digest}")
    done

    update_cmds=()
    group_source_args=()
    group_tag_args=()
    group_meta_files=()
    declare -A manifest_groups=()

    for index in "${!target_tags[@]}"; do
      full_tag="${target_tags[$index]}"
      old_sources=()

      if [[ -s "$inspect_dir/$index.old" ]]; then
        mapfile -t old_sources < "$inspect_dir/$index.old"
      fi
      sources=("${old_sources[@]}" "${arch_version_tags[@]}")
      source_key="${sources[*]}"

      if [[ -z "${manifest_groups[$source_key]:-}" ]]; then
        gi=${#group_meta_files[@]}
        manifest_groups[$source_key]=$gi
        group_meta_files+=("$meta_dir/manifest-$gi.json")
        source_args=""
        for source in "${sources[@]}"; do
          printf -v quoted_source '%q' "$source"
          source_args+=" $quoted_source"
        done
        group_source_args+=("$source_args")
        group_tag_args+=("")
      else
        gi=${manifest_groups[$source_key]}
      fi

      printf -v quoted_tag '%q' "$full_tag"
      group_tag_args[$gi]+=" -t $quoted_tag"
    done

    for gi in "${!group_meta_files[@]}"; do
      printf -v quoted_meta '%q' "${group_meta_files[$gi]}"
      update_cmds+=("docker buildx imagetools create --metadata-file $quoted_meta${group_tag_args[$gi]}${group_source_args[$gi]}")
    done
    for index in "${!arch_tag_latest_targets[@]}"; do
      printf -v quoted_tag '%q' "${arch_tag_latest_targets[$index]}"
      printf -v quoted_source '%q' "${IMAGE}@${arch_digests[$index]}"
      update_cmds+=("docker buildx imagetools create --prefer-index=false -t $quoted_tag $quoted_source")
    done
    rm -rf "$inspect_dir"

    tag_label_list=""
    for tag in "${target_tags[@]}"; do
      tag_label_list+="${tag_label_list:+, }${tag##*:}"
    done

    if [[ "$SKIP_SIGN" == "true" ]]; then
      run_parallel_step "Updating registry manifests (${CYAN}${tag_label_list}${NC})" \
        "${update_cmds[@]}" || build_failed
      rm -rf "$meta_dir"
      echo -e "${MAGENTA}✦${NC} Signing images and manifests (skipped)"
    else
      arch_sign_cmds=()
      for target in "${arch_sign_targets[@]}"; do
        printf -v cosign_cmd '%s %q' "$cosign_prefix" "$target"
        printf -v sign_task 'bash -lc %q' "$cosign_cmd"
        arch_sign_cmds+=("$sign_task")
      done

      # Sign arch images while the release manifests update
      combined_cmds=("${update_cmds[@]}" "${arch_sign_cmds[@]}")
      run_parallel_step "Updating registry manifests and signing arch images (${CYAN}${tag_label_list}${NC})" \
        "${combined_cmds[@]}" || build_failed

      manifest_sign_targets=()
      declare -A seen_manifest_digests=()
      for gi in "${!group_meta_files[@]}"; do
        manifest_digest=$(digest_from_metadata "${group_meta_files[$gi]}")
        if [[ -z "$manifest_digest" ]]; then
          echo "Error: manifest metadata missing digest for group $gi" >&2
          build_failed
        fi
        if [[ -z "${seen_manifest_digests[$manifest_digest]:-}" ]]; then
          seen_manifest_digests[$manifest_digest]=1
          manifest_sign_targets+=("${IMAGE}@${manifest_digest}")
        fi
      done
      rm -rf "$meta_dir"

      manifest_sign_cmds=()
      for target in "${manifest_sign_targets[@]}"; do
        printf -v cosign_cmd '%s %q' "$cosign_prefix" "$target"
        printf -v sign_task 'bash -lc %q' "$cosign_cmd"
        manifest_sign_cmds+=("$sign_task")
      done
      run_parallel_step "Signing manifests" \
        "${manifest_sign_cmds[@]}" || build_failed
    fi
  fi
else
  echo -e "${MAGENTA}✦${NC} Building docker image (skipped)"
fi

echo ""
echo -e "${GREEN}${CHECK_MARK} Build completed successfully!${NC}"
exit 0
