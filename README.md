# labinfrav02 - Falcon Cloud Security デモ用の脆弱インフラ

**注意: 意図的に脆弱な構成です。検証用の AWS アカウントでのみ使い、デモが終わったら必ず `terraform destroy` してください。**

## 構成

| モジュール | 主なリソース | 意図的な設定不備 |
|---|---|---|
| network | VPC / パブリックサブネット x2 | 既存のまま |
| ecs | Fargate + ALB + ECR | 既存のまま（過剰権限のタスクロール、ec2-admin プロファイル） |
| ec2 | EC2 x2（`nosensor` / `sensor`）t3.micro | 22/80 を全公開、IMDSv1、S3FullAccess、ECS と同じ `ecs-deploy-policy`（ssm:\*/ec2:\*/iam:PassRole 等）、user-data とディスクにアクセスキー、古い AMI、EBS 非暗号化。2台とも SSM 管理 |
| s3 | 公開バケット | Block Public Access 無効、匿名で読み取り可、ダミーの個人情報 |
| lambda | Lambda + 関数URL | 認証なし（NONE）、機微データ入り S3 を読める、環境変数に平文の値 |
| rds | MySQL db.t4g.micro | パブリックアクセス、3306 を全公開、非暗号化、バックアップなし、ユーザー名 admin |
| eks（任意） | EKS クラスタ + Fargate / EC2 ノード | 既定では作らない（`eks_mode`）。API エンドポイントを全公開、EC2 ノードにパブリック IP。センサーは入れない |

## 事前準備

- Terraform 1.6.6（`required_version` で固定）、AWS CLI v2、Docker、git
- root 以外のユーザーで実行する場合は、Docker を sudo なしで使えるようにしておきます（`apply` 中に ECR へイメージを push するため。未設定だと `docker.sock: permission denied` で失敗します）

  ```bash
  sudo systemctl enable --now docker
  sudo usermod -aG docker $USER
  newgrp docker   # または再ログイン
  docker ps       # permission denied が出なければ OK
  ```

  失敗後に設定した場合は、再度 `terraform apply` すると `module.ecs.null_resource.vulnweb01` だけが作り直されます（1 to add, 1 to destroy）
- AWS CLI のプロファイル（例: `aws configure --profile terraform` → `export AWS_PROFILE=terraform`）
  - Terraform 本体・S3 backend・ECR への push はすべてこのプロファイルの認証情報を使います
- tfstate 用の S3 バケット。名前は全アカウント共通で一意なので、アカウントIDを付けて作成し、`terraform init` 時に指定します（`backend.tf` には書きません）
- 同じ AWS アカウントで v01 を構築済みの場合は、先に v01 側で `terraform destroy` してください（リソース名が重複します）

tfstate 用バケットと `terraform.tfvars`（`.gitignore` 済み）を作る

```bash
export ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
export TFSTATE_BUCKET=terraform-labinfrav02-tfstate-${ACCOUNT_ID}

# tfstate 用バケット（初回のみ）
aws s3api create-bucket --bucket ${TFSTATE_BUCKET} --region ap-northeast-1 \
  --create-bucket-configuration LocationConstraint=ap-northeast-1

cp terraform.tfvars.example terraform.tfvars
sed -i "s/123456789012/${ACCOUNT_ID}/" terraform.tfvars
```

## デプロイ

```bash
terraform init -backend-config="bucket=${TFSTATE_BUCKET}"
terraform plan
terraform apply      # yes を入力。完了まで15〜20分程度（RDS を含む場合）
terraform output web_ec2_instances   # 各EC2のID / IP / SSM接続コマンド
```

## デモでセンサーを入れる（sensor 側の1台だけ）

2台とも SSM マネージドノードです（Fleet Manager に表示され、`aws ssm start-session` で接続できます）。
センサーは FCS の機能で `CS-Vuln-Web-EC2-Sensor`（タグ `FalconSensor=install-via-fcs`）にだけ導入してください。

## EKS シナリオ（任意）

`terraform.tfvars` で `eks_mode` を指定したときだけ作成します（既定 `none` = 作らない）。

| eks_mode | 作成されるもの |
|---|---|
| `fargate` | クラスタ、Fargate プロファイル（`vuln-fargate` / CoreDNS / `falcon-system` / `falcon-kac` / `falcon-image-analyzer`）、プライベートサブネット x2 + NAT Gateway |
| `ec2` | クラスタ、マネージドノードグループ（t3.medium x1、パブリックサブネット） |
| `hybrid` | 両方。Fargate プロファイルは `vuln-fargate` のみ（CoreDNS と Falcon は EC2 ノード） |

```bash
echo 'eks_mode = "fargate"' >> terraform.tfvars   # 既に行があれば書き換える
terraform apply
$(terraform output -raw eks_update_kubeconfig_command)
kubectl apply -f k8s/vuln-fargate.yaml            # ec2 は k8s/vuln-ec2.yaml、hybrid は両方
kubectl -n vuln-fargate port-forward svc/vuln-web 8080:80
```

- 料金の目安: クラスタ $0.10/時（約 $2.4/日）+ NAT（fargate / hybrid）+ ノード（ec2 / hybrid）。使い終わったら `eks_mode = "none"` にして `terraform apply` すると EKS だけ削除されます
- Service `type: LoadBalancer` は使いません（作られる ELB が Terraform 管理外になり destroy が止まるため）。アクセスは `kubectl port-forward`
- センサー（fargate: Container Sensor / ec2: Node Sensor / hybrid: 両方）は Terraform の外で Helm 等で導入します
- 詳細は構築手順書の付録 H を参照

## 削除

```bash
terraform destroy
```

Terraform の外に残るものは次のとおりです。

- Falcon コンソール上のホスト（sensor 側）: オフライン表示で残るので、Host management から非表示にしてください
- FCS 側で作成した設定（導入時に AWS 側へ作られたリソースがあればそれも）
- ローカルの `modules/lambda/build/app.zip`（AWS 上には残りません。`cs-vuln-ec2.pem` は destroy で削除されます）
