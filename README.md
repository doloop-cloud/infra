# infra

Azure(한국 중부 koreacentral, Active)와 AWS(서울 ap-northeast-2, DR Pilot Light) 인프라를 만드는 Terraform 저장소다.
`bootstrap` 만 팀장이 로컬에서 apply 하고(Git 에 올리지 않음), 나머지는 GitHub Actions 가 apply 한다(GitOps).

## 1. 구조

```text
infra/
├── .github/
│   ├── CODEOWNERS                 main PR 승인자(팀장)
│   ├── filters.yml                스택별 변경 감지 규칙
│   └── workflows/
│       ├── branch-guard.yml       main PR 은 dev 에서만
│       ├── infra.check.yml        feat/* · dev push: quality gate 만
│       ├── infra.plan.yml         PR(→dev, →main): quality gate → 바뀐 스택 plan + PR 코멘트 → plan-gate
│       ├── _quality-gate.yml      fmt · validate · tflint · trivy (재사용 워크플로, 자격 증명 없음)
│       ├── infra.deploy.yml       main 병합: 바뀐 스택을 순서대로 apply
│       └── _terraform.yml         스택 하나 plan/apply (재사용 워크플로)
├── bootstrap/                     ⓪ 팀장 로컬 전용, .gitignore: state 버킷 · OIDC provider · CI 가 쓸 OIDC 역할 · 관리 ID(apply)
├── global/                        ① OIDC: plan 용 · 이미지 push 용 역할/관리 ID
├── shared/                        ② ECR · ACR (+ ECR push 권한, ACR AcrPush 할당)
├── core/
│   ├── azure/                     ③ VNet · AKS Automatic · MySQL · Key Vault · Traffic Manager · DNS
│   │   └── modules/               core/azure 가 쓰는 모듈
│   └── aws/                       ③ VPC · EKS Auto Mode · RDS · NAT · Secrets Manager
│       └── modules/               core/aws 가 쓰는 모듈
├── bootstrap-argocd/
│   ├── azure/                     ④ AKS 에 Argo CD(Helm 차트) + root Application (site: azure)
│   └── aws/                       ④ EKS 에 Argo CD(Helm 차트) + root Application (site: aws)
├── tools/fmt.sh                   전체 terraform fmt
└── .tflint.hcl                    공용 TFLint 설정 (terraform · aws · azurerm)
```

## 2. 브랜치 흐름

```text
feat/<작업>  ──PR──▶  dev  ──PR──▶  main
   │                   │              │
   └ push: infra check ├ infra plan   ├ branch guard (dev 에서 온 PR 인지)
                       │  quality gate├ infra plan
                       │  → plan      │  quality gate → plan → plan-gate
                       │  → plan-gate └ 팀장 승인 → 병합 → infra deploy (apply)
                       └ plan-gate 성공 → 팀원 누구나 병합
```

gallery-eks 의 review 워크플로처럼 PR 마다 정적 검사(quality gate)가 먼저 돌고, 성공해야 plan 이 돈다. 마지막 `plan-gate` 가 둘 다 성공했는지 확인하며, ruleset 은 이 체크가 성공해야 병합을 허용한다.

| 이벤트 | 워크플로 | 자격 증명 | 하는 일 |
|---|---|---|---|
| `feat/**` · `dev` push | infra check | 없음 | fmt · validate · tflint · trivy |
| PR feat → dev, dev → main | infra plan | environment `plan` (읽기 전용) | quality gate → 바뀐 스택만 plan, PR 코멘트 갱신 → plan-gate |
| main push(병합) | infra deploy | environment `apply` (main 만) | 바뀐 스택을 의존 순서대로 plan → apply |
| 수동 | infra deploy | environment `apply` | 고른 스택 하나 또는 전체 apply |

apply 순서와 변경 감지(`.github/filters.yml`):

| 스택 | 이 경로가 바뀌면 | 먼저 끝나야 하는 것 |
|---|---|---|
| global | `global/**` | — |
| shared | `shared/**` | global |
| core/azure | `core/azure/**` (모듈 `core/azure/modules` 포함) | shared |
| core/aws | `core/aws/**` (모듈 `core/aws/modules` 포함) | shared |
| bootstrap-argocd/azure | `bootstrap-argocd/azure/**` | core/azure (AKS 가 없으면 건너뜀) |
| bootstrap-argocd/aws | `bootstrap-argocd/aws/**` | core/aws (EKS 가 없으면 건너뜀) |

앞 단계가 바뀌지 않았으면 건너뛰고 다음 단계를 진행한다. 앞 단계가 실패하면 뒤 단계는 실행하지 않는다.

## 3. state

모든 스택이 S3 버킷 하나(`bootstrap` 이 생성)를 쓴다. 스택의 `backend "s3"` 블록에는 `key` 만 적고,
`bucket` · `region` 은 CI 가 `-backend-config` 로 넘긴다(저장소 변수 `TFSTATE_BUCKET` · `TFSTATE_REGION`).

```hcl
terraform {
  backend "s3" {
    key          = "core/aws/terraform.tfstate"   # 스택 경로/terraform.tfstate
    encrypt      = true
    use_lockfile = true
  }
}
```

로컬에서 plan 할 때:

```bash
terraform init -backend-config="bucket=<TFSTATE_BUCKET>" -backend-config="region=ap-northeast-2"
```

| 스택 | key |
|---|---|
| bootstrap | (팀장 로컬 state 파일. 코드 · state 모두 Git 에 올리지 않음) |
| global | `global/terraform.tfstate` |
| shared | `shared/terraform.tfstate` |
| core/azure · core/aws | `core/azure/terraform.tfstate` · `core/aws/terraform.tfstate` |
| bootstrap-argocd/azure · aws | `bootstrap-argocd/azure/terraform.tfstate` · `bootstrap-argocd/aws/terraform.tfstate` |

Azure 스택도 state 는 S3 에 둔다. 그래서 모든 CI job 이 AWS 에 로그인하고, Azure 에는 azurerm provider 를 쓰는 스택(모듈 포함)만 로그인한다.
`core/aws` · `bootstrap-argocd/aws` 같은 AWS 전용 스택은 Azure 장애나 권한 문제와 상관없이 plan · apply 된다.

## 4. CI 자격 증명 (OIDC)

장기 키 없이 GitHub OIDC 토큰으로 로그인한다. 닭과 달걀 문제 때문에 **apply 용 자격 증명만 bootstrap(로컬)** 에서 만들고,
나머지는 그 자격 증명으로 CI 가 global 에서 만든다.

| 용도 | 만드는 곳 | AWS | Azure | GitHub environment |
|---|---|---|---|---|
| infra apply | **bootstrap** | IAM 역할 (Admin) | 관리 ID `kdt-github-action` (구독 Contributor + 조건부 RBAC Administrator) | infra `apply` |
| infra plan | global | IAM 역할 (ReadOnly + state 버킷 읽기) | 관리 ID (구독 Reader) | infra `plan` |
| 이미지 push | global (ECR 권한 · AcrPush 할당은 shared) | IAM 역할 (ECR push) | 관리 ID (ACR `AcrPush`) | app `release` |

신뢰 조건(subject). 2026-07-15 이후 만든 저장소라 불변 형식을 쓴다. Azure federated credential 은 와일드카드가 안 되므로 정확히 적는다.

| 용도 | subject |
|---|---|
| infra apply | `repo:doloop-cloud@363945043/infra@1497827117:environment:apply` |
| infra plan | `repo:doloop-cloud@363945043/infra@1497827117:environment:plan` |
| 이미지 push | `repo:doloop-cloud@363945043/app@1497820939:environment:release` |

> environment `apply` 에 배포 브랜치를 `main` 으로 제한하면, main 이 아닌 곳에서는 apply 역할을 받을 수 없다.

> Azure apply 관리 ID `kdt-github-action` 은 bootstrap 이 만들고 구독 **Contributor** 를 준다.
> 역할 할당(`roleAssignments/write`)에 필요한 구독 **Role Based Access Control Administrator** 는 구독 관리자가 이 ID 에 직접 할당했다(Terraform 밖, 2026-12-17).
> 조건이 붙어 있어 **AcrPull · AcrPush · Reader · Azure Kubernetes Service RBAC Cluster Admin** 4개 역할만, **서비스 주체(관리 ID 포함)** 에게만 할당 · 삭제할 수 있다.
> 다른 역할이 필요하면 관리자에게 조건에 추가해 달라고 요청한다.
> 그래서 이 관리 ID 를 지우거나 새로 만들면 안 된다(bootstrap 에 `prevent_destroy`). 새로 만들면 관리자에게 다시 요청해야 한다.

## 5. GitHub 설정

### Variables (저장소)

| 이름 | 예 |
|---|---|
| `AWS_REGION` | `ap-northeast-2` |
| `TFSTATE_BUCKET` | bootstrap 이 만든 버킷 이름 (`doloop-dr-tfstate-kr`) |
| `TFSTATE_REGION` | `ap-northeast-2` |
| `AZURE_TENANT_ID` · `AZURE_SUBSCRIPTION_ID` | |
| `EKS_CLUSTER_NAME` | core/aws 가 만드는 클러스터 이름 (`doloop-dr-eks-main`). bootstrap-argocd/aws 의 locals 이름 규칙과 같아야 한다 |
| `AKS_CLUSTER_NAME` · `AKS_RESOURCE_GROUP` | core/azure 가 만드는 클러스터 · 리소스 그룹 (`doloop-dr-aks-main` · `doloop-dr-rg-core`). bootstrap-argocd/azure 의 locals 이름 규칙과 같아야 한다 |

### Environments

| environment | 배포 브랜치 | secrets |
|---|---|---|
| `plan` | 제한 없음 | `AWS_ROLE_ARN`(plan 역할), `AZURE_CLIENT_ID`(plan 관리 ID) |
| `apply` | `main` 만 | `AWS_ROLE_ARN`(apply 역할), `AZURE_CLIENT_ID`(apply 관리 ID) |

### Ruleset

| 브랜치 | 규칙 |
|---|---|
| `main` | PR 필수 · 승인 1 · Code Owner 리뷰 필수 · 필수 체크(`dev-only`, `plan-gate`) · force push · 삭제 금지 |
| `dev` | PR 필수 · 승인 없음(팀원 누구나 병합) · 필수 체크(`plan-gate`) · force push · 삭제 금지 |

> dev 에 바로 push 할 수 없다. feat 브랜치를 push 하고 dev 로 PR 을 연다.
> GitHub 에서는 자기 PR 을 승인할 수 없다. dev → main PR 은 팀원이 열고 팀장이 승인한다.
> 팀장이 직접 연 PR 은 ruleset bypass(조직 관리자, PR 에서만)로 병합한다.

## 6. 스택 작성 규칙 (팀원용)

### 파일 구성

모든 스택에 아래 두 파일이 미리 있다. backend · provider 는 여기서만 정의하고, 리소스는 새 파일에 쓴다.

| 파일 | 내용 | 고쳐도 되나 |
|---|---|---|
| `providers.tf` | Terraform · provider 버전, `backend "s3"`(key 만), provider 설정 | ❌ 팀장과 상의 |
| `locals.tf` | `namespace`, 리전, 공통 태그 | 값 추가는 ⭕, 기존 값 변경은 ❌ |
| `.terraform.lock.hcl` | provider 버전 고정 (linux · windows · mac) | ❌ 직접 편집 금지 |
| `main-<주제>.tf` | 리소스 (예: `main-vnet.tf`, `main-aks.tf`) | ⭕ |
| `variables.tf` · `outputs.tf` · `datasources.tf` | 필요할 때 만든다 | ⭕ |

### 이름 · 태그

- 리소스 이름: `${local.namespace}-<종류>-<이름>` → `doloop-dr-vnet-main`, `doloop-dr-eks-main`
- 하이픈을 못 쓰는 리소스(ACR, Storage Account)는 하이픈을 뺀다 → `doloopdracr`
- AWS 는 provider `default_tags` 로 공통 태그가 자동으로 붙는다. Azure 리소스에는 `tags = local.tags` 를 직접 넣는다
- `locals.tf` 의 `# tflint-ignore: terraform_unused_declarations` 는 아직 안 쓰는 값이라 붙여 둔 것이다. 그 값을 쓰기 시작하면 주석을 지운다

### 모듈

- 위치: 쓰는 스택 아래 `core/<cloud>/modules/<이름>/` (`main.tf`, `variables.tf`, `outputs.tf`, `versions.tf`)
- 호출: `source = "./modules/<이름>"`
- 모듈에는 `provider` · `backend` 블록을 두지 않는다 (`versions.tf` 에 `required_providers` 만)

### 검증과 plan

- 커밋 전: `tools/fmt.sh -c` 그리고 스택 디렉터리에서 `terraform init -backend=false && terraform validate`
- plan 은 로컬이 아니라 **PR(→dev, →main)의 infra plan 코멘트**로 확인한다 (팀원은 state · 클라우드 자격 증명이 없다)
- provider 버전을 올릴 때만 lock 을 다시 만든다:
  `terraform providers lock -platform=linux_amd64 -platform=windows_amd64 -platform=darwin_amd64 -platform=darwin_arm64`

### Azure 역할 할당

- 역할 할당(`azurerm_role_assignment`)은 **그 역할이 필요한 리소스를 만드는 스택에 같이 넣는다** (예: AKS kubelet 의 AcrPull 은 core/azure)
- 범위는 필요한 만큼만 좁게 잡는다(구독보다 리소스 그룹 · 리소스). `principal_type = "ServicePrincipal"` 은 **반드시** 적는다: 생성 직후 할당 실패를 피하고, apply ID 권한의 조건이 요청의 주체 유형을 검사한다
- 할당할 수 있는 역할은 AcrPull · AcrPush · Reader · Azure Kubernetes Service RBAC Cluster Admin 4개뿐이다(4절). 다른 역할은 apply 가 `AuthorizationFailed` 로 실패하므로 먼저 팀장에게 요청한다
- **Owner · User Access Administrator · Role Based Access Control Administrator 는 할당하지 않는다** (권한 상승. 필요하면 팀장에게 요청)
- `azurerm_management_lock` · Azure Policy 할당은 apply ID 권한(Contributor + RBAC Administrator)으로 만들 수 없다. 필요하면 팀장과 상의한다

### 작업 흐름

1. `dev` 에서 `feat/<스택>-<작업>` 브랜치를 만든다 (예: `feat/core-azure-vnet`)
2. push 하면 infra check(fmt · validate · tflint · trivy)가 돈다
3. `feat → dev` PR 을 연다 → quality gate · plan 이 돌고 plan 이 PR 코멘트로 달린다 → `plan-gate` 성공하면 본인이 병합
4. `dev → main` PR 을 연다(이미 열려 있으면 커밋이 자동으로 붙는다) → 같은 검사 · plan
5. 팀장 승인 후 병합하면 infra deploy 가 의존 순서대로 apply 한다

### PR 올리는 방법

처음 한 번:

```bash
git clone https://github.com/doloop-cloud/infra.git
cd infra
```

작업할 때마다:

```bash
# 1. 최신 dev 에서 작업 브랜치 만들기
git fetch origin
git switch -c feat/core-azure-vnet origin/dev

# 2. 작업 후 커밋 (push 전에 fmt)
terraform fmt -recursive
git add .
git commit -m "feat: core/azure VNet 추가"

# 3. 작업 브랜치를 push (dev 에 바로 push 하지 않는다)
git push -u origin feat/core-azure-vnet
```

4. GitHub 에서 **base: `dev` ← compare: `feat/core-azure-vnet`** 로 PR 을 연다 (`gh pr create --base dev` 도 된다)
5. `plan-gate` 체크가 초록색이 되면 PR 의 plan 코멘트(add · change · destroy 개수)를 확인하고 **Merge** 를 누른다
6. 병합 후 작업 브랜치는 지운다 (PR 화면의 Delete branch, 로컬은 `git branch -d feat/core-azure-vnet`)

- `plan-gate` 가 빨간색이면 실패한 단계(quality-gate 또는 plan)의 로그를 보고 고친 뒤 같은 브랜치에 다시 push 한다. PR 에 자동으로 반영된다. fmt 실패는 `terraform fmt -recursive` 로 고친다
- dev 가 그 사이 바뀌어 충돌하면: `git fetch origin && git rebase origin/dev` 후 `git push --force-with-lease` (자기 feat 브랜치만. dev · main 은 force push 가 막혀 있다)
- `git push origin dev` · `git push origin HEAD:dev` 처럼 dev 에 바로 push 하면 ruleset 에 막힌다
- dev → main PR 은 `feat/*` 에서 열 수 없다(`dev-only` 체크 실패). main 에 병합되면 바뀐 스택이 바로 apply 된다
- `bootstrap/` 은 팀장 로컬 전용이라 팀원 저장소에는 없다. 만들지 않는다
