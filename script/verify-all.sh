#!/usr/bin/env bash
# Verifies the deployed RolesAuthority and ImmutableAppPoolHelper on every chain via Etherscan V2.
# Init code (for constructor args) is looked up by address in broadcast/ and checked against the
# local build before anything is submitted.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${ROOT}"

usage() {
  cat <<'EOF'
Usage:
  ./script/verify-all.sh [--chain <id>] [--dry-run]

  --chain <id>   Only this chain ID (default: every chain in CHAINS)
  --dry-run      Build and check bytecode against broadcast initcode; submit nothing

Environment (.env): ETHERSCAN_API_KEY (one Etherscan V2 key covers all chains)
EOF
}

CHAIN_FILTER=""
DRY_RUN=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --chain) CHAIN_FILTER="$2"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage; exit 1 ;;
  esac
done

if [[ -f .env ]]; then
  set -a
  # shellcheck source=/dev/null
  source .env
  set +a
fi
if [[ "${DRY_RUN}" -eq 0 && -z "${ETHERSCAN_API_KEY:-}" ]]; then
  echo "ETHERSCAN_API_KEY is not set (.env)" >&2
  exit 1
fi
export RUST_LOG=off

CHAINS="1 56 137 143 999 4326 4663 8453 42161 43114"

DEPLOYMENTS="
RolesAuthority 0x032a22958ee9277ecce675e04e8302b85224a1b0
ImmutableAppPoolHelper 0xD993832465F58306EDa8F35D2d10A2B4bCF0C7FB
"

find_initcode() {
  local chain="$1" address file initcode
  address="$(tr '[:upper:]' '[:lower:]' <<< "$2")"
  for file in $(find broadcast -path "*/${chain}/run-[0-9]*.json" -not -path '*/dry-run/*'); do
    initcode="$(jq -r --arg a "${address}" '.transactions[]
      | select(.transactionType == "CREATE2" and (.contractAddress | ascii_downcase) == $a)
      | "0x" + .transaction.input[66:]' "${file}" | head -1)"
    if [[ -n "${initcode}" ]]; then
      echo "${initcode}"
      return 0
    fi
  done
  return 1
}

# Prints "<source path>:<name>\t<constructor args hex>" for the artifact whose creation code prefixes initcode.
match_artifact() {
  local name="$1" initcode="$2" artifact bytecode
  for artifact in $(find out -path "*/${name}.sol/${name}.json"); do
    bytecode="$(jq -r '.bytecode.object' "${artifact}")"
    if [[ "${initcode}" == "${bytecode}"* ]]; then
      printf '%s:%s\t%s\n' "$(jq -r '.metadata.settings.compilationTarget | keys[0]' "${artifact}")" "${name}" \
        "${initcode:${#bytecode}}"
      return 0
    fi
  done
  return 1
}

forge build --quiet < /dev/null

FAILED=()
while read -r name address; do
  [[ -z "${name}" ]] && continue
  for chain in ${CHAINS}; do
    [[ -n "${CHAIN_FILTER}" && "${chain}" != "${CHAIN_FILTER}" ]] && continue
    if ! initcode="$(find_initcode "${chain}" "${address}")"; then
      echo "!! ${chain} ${name} ${address}: not found in broadcast/"
      FAILED+=("${chain} ${name} ${address} (no broadcast)")
      continue
    fi
    if ! match="$(match_artifact "${name}" "${initcode}")"; then
      echo "!! ${chain} ${name} ${address}: no build artifact matches broadcast initcode"
      FAILED+=("${chain} ${name} ${address} (bytecode mismatch)")
      continue
    fi
    IFS=$'\t' read -r contract args <<< "${match}"

    echo "--> ${chain} ${name} ${address}"
    [[ "${DRY_RUN}" -eq 1 ]] && continue
    if ! forge verify-contract "${address}" "${contract}" \
      --chain "${chain}" --verifier etherscan --verifier-url "https://api.etherscan.io/v2/api?chainid=${chain}" \
      --verifier-api-key "${ETHERSCAN_API_KEY}" --watch ${args:+--constructor-args "${args}"} < /dev/null; then
      FAILED+=("${chain} ${name} ${address}")
    fi
  done
done <<< "${DEPLOYMENTS}"

if [[ ${#FAILED[@]} -gt 0 ]]; then
  echo "==> Failed:"
  printf '  %s\n' "${FAILED[@]}"
  exit 1
fi
echo "==> All done"
