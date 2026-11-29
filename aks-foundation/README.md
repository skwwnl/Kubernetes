# AKS Foundation Stack (Azure DevOps + GitHub)

AKS(Azure Kubernetes Service) 클러스터에 **Prometheus, Grafana, Alertmanager, Node Exporter(`kube-prometheus-stack`)** 및 **cert-manager**를 **Azure DevOps Pipelines**를 통해 `dev` / `prod` 멀티 스테이지로 배포하기 위한 GitHub 저장소 구성입니다.

## 아키텍처 및 배포 흐름

```mermaid
flowchart LR
    GH["GitHub Repository (main / PR)"] --> ADO["Azure DevOps Pipelines"]
    ADO --> S1["Stage 1: Validate (Helm Template & YAML Check)"]
    S1 --> S2["Stage 2: Deploy_Dev (AKS DEV)"]
    S2 --> Gate["Approval Gate (aks-prod Environment)"]
    Gate --> S3["Stage 3: Deploy_Prod (AKS PROD)"]
    S3 --> AKS["AKS Cluster"]
    subgraph AKS["AKS Cluster"]
        CM["cert-manager + ClusterIssuer"]
        PROM["kube-prometheus-stack (Prometheus / Grafana / Alertmanager)"]
    end
```

## 디렉토리 구조

```text
aks-foundation/
├── README.md
├── .gitignore
├── charts/
│   ├── cert-manager/
│   │   ├── values-common.yaml              # cert-manager 공통 설정 (CRDs, Prometheus 메트릭)
│   │   ├── values-dev.yaml                 # DEV 리소스 설정
│   │   └── values-prod.yaml                # PROD HA(2 replicas + PDB) 설정
│   └── kube-prometheus-stack/
│       ├── values-common.yaml              # AKS 최적화 공통 설정 (Control Plane 스크래핑 제외)
│       ├── values-dev.yaml                 # DEV 설정 (managed-csi, 7일 보관, staging issuer)
│       └── values-prod.yaml                # PROD 설정 (managed-csi-premium, 30일 보관, prod issuer)
├── manifests/
│   ├── namespaces/
│   │   └── namespaces.yaml                 # cert-manager, aks-foundation 네임스페이스
│   ├── cert-manager/
│   │   ├── cluster-issuer-staging.yaml     # Let's Encrypt Staging (DEV)
│   │   └── cluster-issuer-prod.yaml        # Let's Encrypt Production (PROD)
│   └── prometheus/
│       ├── prometheus-rules.yaml           # AKS 커스텀 Alert 룰
│       ├── cert-manager-servicemonitor.yaml# cert-manager 메트릭 수집용 ServiceMonitor
│       └── servicemonitor-example.yaml     # 워크로드 앱 메트릭 수집 예시
├── pipelines/
│   ├── azure-pipelines.yml                 # 메인 멀티 스테이지 파이프라인
│   ├── templates/
│   │   ├── helm-validate.yml               # PR/Push 정적 검증 템플릿
│   │   └── helm-deploy.yml                 # AKS 배포 템플릿
│   └── variables/
│       ├── common.yml                      # 차트 버전 고정 변수
│       ├── dev.yml                         # DEV 클러스터/서비스 커넥션 변수
│       └── prod.yml                        # PROD 클러스터/서비스 커넥션 변수
└── scripts/
    └── local-validate.sh                   # 로컬 YAML & Helm 렌더링 검증 스크립트
```

## 사전 요구사항

1. **AKS 클러스터 (`dev`, `prod`)**
   - Grafana Ingress 사용 시 `ingress-nginx` 등 Ingress Controller가 클러스터에 설치되어 있어야 합니다. (Ingress를 사용하지 않을 경우 `values-dev.yaml`, `values-prod.yaml`에서 `grafana.ingress.enabled: false`로 변경)
   - Azure Disk CSI 드라이버(`managed-csi`, `managed-csi-premium`) 활성화 (최신 AKS 기본 활성화)
2. **Azure DevOps 설정**
   - **GitHub Service Connection**: Azure DevOps 프로젝트와 이 GitHub 저장소 연결
   - **Azure Resource Manager Service Connection** (Workload Identity Federation 권장):
     - `sc-azure-aks-dev` (DEV AKS 클러스터 접근 권한: `Azure Kubernetes Service Cluster User Role` + RBAC 권한)
     - `sc-azure-aks-prod` (PROD AKS 클러스터 접근 권한)
   - **Variable Groups** (`Pipelines -> Library`):
     - `aks-foundation-dev-secrets`: `grafanaAdminPassword` (Secret 체크 필수)
     - `aks-foundation-prod-secrets`: `grafanaAdminPassword` (Secret 체크 필수, Azure Key Vault 연동 권장)
   - **Environments** (`Pipelines -> Environments`):
     - `aks-dev`
     - `aks-prod` (**Approvals and checks -> Approvals** 설정 권장)

## 배포 전 필수 수정 항목

| 파일 | 수정 항목 |
| --- | --- |
| `pipelines/variables/dev.yml` | `azureServiceConnection`, `aksResourceGroup`, `aksClusterName` |
| `pipelines/variables/prod.yml` | `azureServiceConnection`, `aksResourceGroup`, `aksClusterName` |
| `charts/kube-prometheus-stack/values-dev.yaml` | `grafana.ingress.hosts` (`grafana.dev.example.com`) |
| `charts/kube-prometheus-stack/values-prod.yaml` | `grafana.ingress.hosts` (`grafana.example.com`) |
| `manifests/cert-manager/cluster-issuer-staging.yaml` | `spec.acme.email` (`ops@example.com`) |
| `manifests/cert-manager/cluster-issuer-prod.yaml` | `spec.acme.email` (`ops@example.com`) |

## Azure DevOps 파이프라인 등록 방법

1. Azure DevOps에서 **Pipelines -> New pipeline** 선택
2. **GitHub** 선택 후 이 저장소(`skwwnl/Kubernetes`) 지정
3. **Existing Azure Pipelines YAML file** 선택
4. Path에 `/aks-foundation/pipelines/azure-pipelines.yml` 지정 후 저장 및 실행

## 로컬 검증

변경 사항을 커밋/푸시하기 전에 로컬에서 YAML 문법 및 Helm 템플릿 렌더링을 검증할 수 있습니다.

```bash
chmod +x aks-foundation/scripts/local-validate.sh
./aks-foundation/scripts/local-validate.sh
```
