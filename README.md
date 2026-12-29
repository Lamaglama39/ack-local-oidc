# ローカルのkindでACKをアクセスキーなしで動かす検証環境

ローカルのkindでAWS Controllers for Kubernetes(ACK)のS3コントローラーを動かし、アクセスキーを使わずにOIDC(`AssumeRoleWithWebIdentity`)でS3バケットを管理するための検証環境です。

## 構成

![構成図](docs/ack-local-oidc-architecture.drawio.png)

1. kube-apiserverから取得した公開鍵の一覧(JWKS)を、S3にアップロードする
2. ACKのコントローラーが、ServiceAccountトークンを使ってAWS STSの`AssumeRoleWithWebIdentity`を呼び出す
3. STSがCloudFront経由で公開鍵を取得し、トークンの署名を検証して、一時認証情報を返す
4. ACKのコントローラーが、一時認証情報を使ってS3バケットを操作する

## ディレクトリ

- `terraform/`: S3バケット、CloudFront、IAM OIDCプロバイダー、IAMロール
- `scripts/01-setup.sh`: Terraformの実行、kindクラスターの作成、JWKSのアップロード、ACKのインストール
- `scripts/02-verify.sh`: バケットの作成、更新、削除と、権限外のバケットが拒否されることの確認
- `docs/`: 構成図(`.drawio`はdraw.ioで編集できる元ファイル)

kindの設定ファイルやHelmのvaluesなどは、スクリプトが`work/`に生成します(Gitの管理対象外)。
kubeconfigには`kind-ack-local`というコンテキストが追加され、使用中のコンテキストもこれに切り替わります。

## 前提

- Docker(検証ではcolimaを使用)、kind、kubectl、Helm、jq、curl
- Terraform 1.10以上、AWS CLI
- S3、CloudFront、IAMのリソースを作成、削除できるAWSの認証情報

リージョンはap-northeast-1を前提にしています。

## 手順

```bash
# colimaを使う場合。ほかのDocker環境なら不要
colima start --cpu 2 --memory 4

bash scripts/01-setup.sh
bash scripts/02-verify.sh
```

`01-setup.sh`は、途中で`terraform apply`の確認を求めます。

kindのクラスターは、作り直すたびに署名鍵が変わります。作り直したらJWKSもアップロードし直してください。

## 後片付け

先にACKのリソースを消します。クラスターを先に消すと、AWS側のバケットが残ります。

```bash
kubectl --context kind-ack-local delete bucket --all
kind delete cluster --name ack-local
terraform -chdir=terraform destroy
```
