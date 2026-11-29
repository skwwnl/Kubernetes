#!/usr/bin/env bash
# 로컬 환경에서 YAML 문법 및 Helm template 렌더링을 사전 검증하는 스크립트
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${ROOT_DIR}"

CERT_MANAGER_VERSION="${CERT_MANAGER_VERSION:-v1.16.2}"
KUBE_PROM_VERSION="${KUBE_PROM_VERSION:-66.2.1}"

echo "==> [1/2] Checking YAML syntax..."
if python3 -c "import yaml" >/dev/null 2>&1; then
  python3 -c '
import glob, yaml
files = (
    glob.glob("charts/**/*.yaml", recursive=True)
    + glob.glob("manifests/**/*.yaml", recursive=True)
    + glob.glob("pipelines/**/*.yml", recursive=True)
)
for f in sorted(files):
    with open(f, "r", encoding="utf-8") as fh:
        list(yaml.safe_load_all(fh))
    print(f"OK: {f}")
'
elif command -v ruby >/dev/null 2>&1; then
  ruby -ryaml -e '
Dir.glob("{charts,manifests,pipelines}/**/*.{yaml,yml}").sort.each do |f|
  YAML.load_stream(File.read(f))
  puts "OK: #{f}"
end
'
else
  echo "WARN: PyYAML 또는 ruby가 없어 YAML 정적 검증을 건너뛰었습니다."
fi

if command -v helm >/dev/null 2>&1; then
  echo "==> [2/2] Rendering Helm templates (dev & prod)..."
  helm repo add jetstack https://charts.jetstack.io --force-update >/dev/null
  helm repo add prometheus-community https://prometheus-community.github.io/helm-charts --force-update >/dev/null
  helm repo update >/dev/null

  for ENV in dev prod; do
    helm template cert-manager jetstack/cert-manager \
      --version "${CERT_MANAGER_VERSION}" \
      --namespace cert-manager \
      -f charts/cert-manager/values-common.yaml \
      -f "charts/cert-manager/values-${ENV}.yaml" >/dev/null
    echo "OK: cert-manager (${ENV})"

    helm template kube-prometheus-stack prometheus-community/kube-prometheus-stack \
      --version "${KUBE_PROM_VERSION}" \
      --namespace aks-foundation \
      -f charts/kube-prometheus-stack/values-common.yaml \
      -f "charts/kube-prometheus-stack/values-${ENV}.yaml" \
      --set grafana.adminPassword="local-validation-only" >/dev/null
    echo "OK: kube-prometheus-stack (${ENV})"
  done
else
  echo "WARN: helm CLI가 설치되어 있지 않아 Helm template 렌더링은 건너뛰었습니다."
fi

echo "==> Validation completed successfully."
