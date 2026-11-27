#!/usr/bin/env bash
# Pipeline CI lokal: lint -> test -> build -> smoke
# stage_* dipanggil tidak langsung lewat "stage_${nama}"
# shellcheck disable=SC2317,SC2329
set -euo pipefail
cd "$(dirname "$0")"

PORT_UJI="${PORT_UJI:-18080}"
TAG="$(git rev-parse --short HEAD)"
IMAGE="sentra:${TAG}"
CONTAINER="sentra-ci-smoke"
STAGES=(lint test build smoke)

declare -A HASIL
declare -A DURASI

stage_lint() {
  local files
  mapfile -t files < <(find . -name '*.sh' -not -path './.venv/*' -not -path './.git/*')
  if [ -d hooks ]; then files+=(hooks/*); fi
  shellcheck "${files[@]}" || return 1
  python3 -m py_compile src/app.py || return 1
}

stage_test() {
  [ -d .venv ] || python3 -m venv .venv || return 1
  .venv/bin/pip install -q -r requirements.txt -r requirements-dev.txt || return 1
  .venv/bin/python -m pytest -q tests || return 1
}

stage_build() {
  docker build -q -t "$IMAGE" . >/dev/null || return 1
}

stage_smoke() {
  local ok=1
  docker rm -f "$CONTAINER" >/dev/null 2>&1 || true
  docker run -d --rm --name "$CONTAINER" -p "${PORT_UJI}:5000" "$IMAGE" >/dev/null || return 1
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    if curl -fs "http://localhost:${PORT_UJI}/health" | grep -q '"status":"ok"'; then
      ok=0
      break
    fi
    sleep 1
  done
  docker rm -f "$CONTAINER" >/dev/null 2>&1 || true
  return "$ok"
}

jalankan() {
  local nama="$1" mulai
  echo "==> stage: ${nama}"
  mulai=$(date +%s)
  if "stage_${nama}"; then
    HASIL[$nama]="LULUS"
  else
    HASIL[$nama]="GAGAL"
  fi
  DURASI[$nama]=$(( $(date +%s) - mulai ))
  [ "${HASIL[$nama]}" = "LULUS" ]
}

if [ "$#" -eq 0 ]; then
  set -- "${STAGES[@]}"
fi

for s in "$@"; do
  if ! declare -F "stage_${s}" >/dev/null; then
    echo "Stage tidak dikenal: ${s}" >&2
    exit 64
  fi
done

status=0
for s in "$@"; do
  if ! jalankan "$s"; then
    status=1
    break
  fi
done

echo "========== RINGKASAN =========="
for s in "$@"; do
  printf '%-8s %-10s %ss\n' "$s" "${HASIL[$s]:-dilewati}" "${DURASI[$s]:--}"
done
exit "$status"
