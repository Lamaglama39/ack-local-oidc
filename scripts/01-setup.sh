#!/usr/bin/env bash
# Set up the environment: AWS resources (Terraform), kind cluster, JWKS upload and the ACK S3 controller.
set -euo pipefail

BASE=$(cd "$(dirname "$0")/.." && pwd)
TF_DIR=$BASE/terraform
WORK=$BASE/work
mkdir -p "$WORK"

step() { echo; echo "===== $* ($(date '+%H:%M:%S'))"; }

step "terraform"
terraform -chdir="$TF_DIR" init
terraform -chdir="$TF_DIR" apply
ISSUER_URL=$(terraform -chdir="$TF_DIR" output -raw issuer_url)
JWKS_URI=$(terraform -chdir="$TF_DIR" output -raw jwks_uri)
OIDC_BUCKET=$(terraform -chdir="$TF_DIR" output -raw oidc_bucket)
ROLE_ARN=$(terraform -chdir="$TF_DIR" output -raw ack_role_arn)

step "kind cluster"
cat > "$WORK/kind-config.yaml" <<YAML
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
name: ack-local
nodes:
  - role: control-plane
    kubeadmConfigPatches:
      - |
        kind: ClusterConfiguration
        apiServer:
          extraArgs:
            service-account-issuer: ${ISSUER_URL}
            service-account-jwks-uri: ${JWKS_URI}
YAML
kind create cluster --config "$WORK/kind-config.yaml"

step "compare discovery document (kube-apiserver vs Terraform)"
# ディスカバリードキュメントはTerraformで置いている。kube-apiserverが返すものと同じかを確かめる
diff <(kubectl get --raw /.well-known/openid-configuration | jq -S .) \
  <(curl -fsS "${ISSUER_URL}/.well-known/openid-configuration" | jq -S .)
echo "discovery document matches"

step "upload JWKS to S3"
kubectl get --raw /openid/v1/jwks > "$WORK/jwks.json"
aws s3 cp "$WORK/jwks.json" "s3://${OIDC_BUCKET}/openid/v1/jwks" --content-type application/json
diff <(curl -fsS "${JWKS_URI}" | jq -S .) <(jq -S . "$WORK/jwks.json")
echo "JWKS matches"

step "install the ACK S3 controller"
cat > "$WORK/values.yaml" <<YAML
aws:
  region: ap-northeast-1

deployment:
  extraEnvVars:
    - name: AWS_ROLE_ARN
      value: ${ROLE_ARN}
    - name: AWS_WEB_IDENTITY_TOKEN_FILE
      value: /var/run/secrets/sts.amazonaws.com/serviceaccount/token
  extraVolumes:
    - name: aws-iam-token
      projected:
        sources:
          - serviceAccountToken:
              audience: sts.amazonaws.com
              expirationSeconds: 3600
              path: token
  extraVolumeMounts:
    - name: aws-iam-token
      mountPath: /var/run/secrets/sts.amazonaws.com/serviceaccount
      readOnly: true
YAML
helm install --create-namespace -n ack-system ack-s3-controller \
  oci://public.ecr.aws/aws-controllers-k8s/s3-chart --version 1.17.0 \
  -f "$WORK/values.yaml"
kubectl -n ack-system rollout status deployment/ack-s3-controller-s3-chart --timeout=180s

step "done"
