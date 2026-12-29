#!/usr/bin/env bash
# Verify that the ACK S3 controller can create, update and delete S3 buckets. Run after 01-setup.sh.
set -euo pipefail

BASE=$(cd "$(dirname "$0")/.." && pwd)
WORK=$BASE/work

step() { echo; echo "===== $* ($(date '+%H:%M:%S'))"; }
# 別のクラスターに適用しないよう、kindのクラスターに切り替えてから実行する
kubectl config use-context kind-ack-local
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
DEMO_BUCKET=ack-local-demo-${ACCOUNT_ID}
DENIED_BUCKET=ack-local-denied-${ACCOUNT_ID}

step "create Bucket (${DEMO_BUCKET})"
cat > "$WORK/bucket.yaml" <<YAML
apiVersion: s3.services.k8s.aws/v1alpha1
kind: Bucket
metadata:
  name: demo-bucket
spec:
  name: ${DEMO_BUCKET}
  tagging:
    tagSet:
      - key: Environment
        value: local
YAML
kubectl apply -f "$WORK/bucket.yaml"
kubectl wait bucket/demo-bucket --for=condition=ACK.ResourceSynced --timeout=180s
kubectl get bucket demo-bucket -o jsonpath='{.status}' | jq .
aws s3api get-bucket-tagging --bucket "${DEMO_BUCKET}"

step "update Bucket (enable versioning)"
kubectl patch bucket demo-bucket --type merge -p '{"spec":{"versioning":{"status":"Enabled"}}}'
for _ in $(seq 1 30); do
  status=$(aws s3api get-bucket-versioning --bucket "${DEMO_BUCKET}" --query Status --output text)
  echo "versioning: ${status}"
  [ "${status}" = "Enabled" ] && break
  sleep 5
done

step "bucket name outside the IAM policy (${DENIED_BUCKET})"
# IAMロールの権限はack-local-demo-*に絞っているので、このバケットは作成に失敗するのが正しい
cat > "$WORK/bucket-denied.yaml" <<YAML
apiVersion: s3.services.k8s.aws/v1alpha1
kind: Bucket
metadata:
  name: denied-bucket
spec:
  name: ${DENIED_BUCKET}
YAML
kubectl apply -f "$WORK/bucket-denied.yaml"
sleep 20
kubectl get bucket denied-bucket -o jsonpath='{.status.conditions}' | jq .

step "delete Buckets"
kubectl delete bucket demo-bucket --timeout=180s
kubectl delete bucket denied-bucket --timeout=180s
# 削除されていれば404になる
aws s3api head-bucket --bucket "${DEMO_BUCKET}" 2>&1 || true

step "done"
