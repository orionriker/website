#!/usr/bin/env bash
set -euo pipefail

# Braille characters for progress animation
BRAILLE=("⠋" "⠙" "⠹" "⠸" "⠼" "⠴" "⠦" "⠧" "⠇" "⠏")
CHECK_MARK="✓"
CROSS_MARK="✗"

# Color codes
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
MAGENTA='\033[0;35m'
CYAN='\033[0;36m'
WHITE='\033[0;37m'
GRAY='\033[0;90m'
NC='\033[0m' # No Color

# Function to show animated progress
show_progress() {
  local pid=$1
  local msg=$2
  local i=0
  
  while kill -0 $pid 2>/dev/null; do
    printf "\r${YELLOW}${BRAILLE[$i]}${NC} $msg"
    i=$(( (i + 1) % ${#BRAILLE[@]} ))
    sleep 0.05
  done
}

# Function to execute step with progress indicator
run_step() {
  local msg=$1
  shift
  local start_time=$SECONDS
  
  # Create temp file for command output
  local output_file=$(mktemp)
  
  # Run command in background, capturing output
  # check if single argument with shell operators then use bash -c
  if [ $# -eq 1 ] && [[ "$1" =~ (&&|\|\||;|\|) ]]; then
    # Single string with shell operators :: use bash -c
    bash -c "$1" > "$output_file" 2>&1 &
  else
    # Normal command with arguments :: execute directly
    "$@" > "$output_file" 2>&1 &
  fi
  local pid=$!
  
  # Show progress animation
  show_progress $pid "$msg"
  
  # Wait for completion and check status
  wait $pid
  local status=$?
  local elapsed=$((SECONDS - start_time))
  
  if [ $status -eq 0 ]; then
    printf "\r${GREEN}${CHECK_MARK}${NC} $msg in ${elapsed}s\n"
    rm -f "$output_file"
    return 0
  else
    printf "\r${RED}${CROSS_MARK}${NC} $msg in ${elapsed}s\n"
    echo ""
    echo -e "${RED}Error output:${NC}"
    echo -e "${GRAY}─────────────────────────────────────${NC}"
    cat "$output_file"
    echo -e "${GRAY}─────────────────────────────────────${NC}"
    rm -f "$output_file"
    return 1
  fi
}

# Function to execute multiple commands concurrently with one progress indicator
run_parallel_step() {
  local msg=$1
  shift
  local start_time=$SECONDS
  local -a pids=() output_files=()
  local cmd output_file

  for cmd in "$@"; do
    output_file=$(mktemp)
    output_files+=("$output_file")
    bash -c "$cmd" > "$output_file" 2>&1 &
    pids+=("$!")
  done

  local i=0 remaining=${#pids[@]} pid
  while [ "$remaining" -gt 0 ]; do
    printf "\r${YELLOW}${BRAILLE[$i]}${NC} $msg"
    i=$(( (i + 1) % ${#BRAILLE[@]} ))
    sleep 0.05
    remaining=0
    for pid in "${pids[@]}"; do
      if kill -0 "$pid" 2>/dev/null; then
        remaining=$((remaining + 1))
      fi
    done
  done

  local failed=0 status idx
  for idx in "${!pids[@]}"; do
    status=0
    wait "${pids[$idx]}" || status=$?
    if [ "$status" -ne 0 ]; then
      failed=1
    fi
  done
  local elapsed=$((SECONDS - start_time))

  if [ "$failed" -eq 0 ]; then
    printf "\r${GREEN}${CHECK_MARK}${NC} $msg in ${elapsed}s\n"
    rm -f "${output_files[@]}"
    return 0
  else
    printf "\r${RED}${CROSS_MARK}${NC} $msg in ${elapsed}s\n"
    echo ""
    echo -e "${RED}Error output:${NC}"
    for output_file in "${output_files[@]}"; do
      if [ -s "$output_file" ]; then
        echo -e "${GRAY}─────────────────────────────────────${NC}"
        cat "$output_file"
      fi
    done
    echo -e "${GRAY}─────────────────────────────────────${NC}"
    rm -f "${output_files[@]}"
    return 1
  fi
}

# Clean up SSH connection when deployment finishes or fails
clean_up() {
  if [[ -n "${SSH_CONTROL_PATH:-}" ]]; then
    ssh -O exit -p "${SSH_PORT:-22}" -o "ControlPath=$SSH_CONTROL_PATH" \
      "${SSH_USER:-}@${SSH_HOST:-}" > /dev/null 2>&1 || true
    SSH_CONTROL_PATH=""
  fi
  if [[ -n "${SSH_CONTROL_DIR:-}" ]]; then
    rm -rf "$SSH_CONTROL_DIR"
    SSH_CONTROL_DIR=""
  fi
}

# Footer to show message that build failed 
build_failed() {
  echo ""
  echo -e "${RED}${CROSS_MARK} Build failed!${NC}"
  exit 1
}

# Foot to show message that deployment failed 
deployment_failed() {
  clean_up

  echo ""
  echo -e "${RED}${CROSS_MARK} Deployment failed!${NC}"
  exit 1
}

# Load variables from package.json
if [[ -f package.json ]]; then
  PACKAGE_NAME="$(jq -r '.name // empty' package.json)"
  PACKAGE_DESCRIPTION="$(jq -r '.description // empty' package.json)"
  PACKAGE_VERSION="$(jq -r '.version // empty' package.json)"
  PACKAGE_AUTHOR="$(jq -r '.author.name // empty' package.json)"
  PACKAGE_LICENSE="$(jq -r '.license // empty' package.json)"
  PACKAGE_REPO_URL="$(jq -r '.repository.url // empty' package.json)"
else
  echo "Error: package.json not found" >&2
  exit 1
fi