#!/usr/bin/env bash
# Chuẩn bị AWS cho cuối kỳ trên máy qlsv-server tạo tay (chạy trong AWS CloudShell, region Sydney).
# Làm: xóa cụm Kubernetes giữa kỳ; cho máy nhận lệnh SSM; tạo role OIDC cho GitHub Actions;
#      tạo bucket S3 sao lưu + quyền cho máy; log group /qlsv/deploy; budget theo dõi 10 USD/tháng.
# Chạy lại được nhiều lần (bước nào đã có thì bỏ qua).
set -uo pipefail
export AWS_DEFAULT_REGION=ap-southeast-2
ACC=$(aws sts get-caller-identity --query Account --output text)
REPO=TrungBui206/QLSV-CloudComputing
BUCKET=qlsv-backup-$ACC
ok() { echo ">> $*"; }

# 1. Xóa cụm Kubernetes giữa kỳ
K8S=$(aws ec2 describe-instances \
  --filters "Name=tag:Name,Values=k8s-cp,k8s-worker1,k8s-worker2" "Name=instance-state-name,Values=pending,running,stopping,stopped" \
  --query 'Reservations[].Instances[].InstanceId' --output text)
if [ -n "$K8S" ]; then
  aws ec2 terminate-instances --instance-ids $K8S --query 'TerminatingInstances[].[InstanceId,CurrentState.Name]' --output text
  aws ec2 wait instance-terminated --instance-ids $K8S && ok "Da xoa may K8s: $K8S"
fi
aws ec2 delete-security-group --group-name k8s-midterm-sg 2>/dev/null && ok "Da xoa SG k8s-midterm-sg"

# 2. Máy qlsv-server nhận lệnh SSM (GitHub Actions triển khai qua SSM)
SERVER=$(aws ec2 describe-instances --filters "Name=tag:Name,Values=qlsv-server" \
  --query 'Reservations[0].Instances[0].InstanceId' --output text)
aws iam attach-role-policy --role-name qlsv-ec2-logs \
  --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore && ok "SSM cho role qlsv-ec2-logs"
aws logs create-log-group --log-group-name /qlsv/deploy 2>/dev/null
aws logs put-retention-policy --log-group-name /qlsv/deploy --retention-in-days 7 && ok "Log group /qlsv/deploy"

# 3. OIDC provider + role cho GitHub Actions (chỉ nhánh cloud của repo, chỉ gửi lệnh tới qlsv-server)
OIDC=arn:aws:iam::$ACC:oidc-provider/token.actions.githubusercontent.com
aws iam get-open-id-connect-provider --open-id-connect-provider-arn $OIDC >/dev/null 2>&1 || \
  aws iam create-open-id-connect-provider --url https://token.actions.githubusercontent.com \
    --client-id-list sts.amazonaws.com --thumbprint-list 6938fd4d98bab03faadb97b34396831e3780aea1 >/dev/null
ok "OIDC provider: $OIDC"
cat > /tmp/trust.json <<EOF
{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Federated":"$OIDC"},
 "Action":"sts:AssumeRoleWithWebIdentity","Condition":{
  "StringEquals":{"token.actions.githubusercontent.com:aud":"sts.amazonaws.com"},
  "StringLike":{"token.actions.githubusercontent.com:sub":["repo:$REPO:ref:refs/heads/cloud",
     "repo:${REPO%%/*}@*/${REPO#*/}@*:ref:refs/heads/cloud"]}}}]}
EOF
cat > /tmp/deploy.json <<EOF
{"Version":"2012-10-17","Statement":[
 {"Sid":"DescribeInstances","Effect":"Allow","Action":"ec2:DescribeInstances","Resource":"*"},
 {"Sid":"SendDeployCommand","Effect":"Allow","Action":"ssm:SendCommand","Resource":[
   "arn:aws:ec2:ap-southeast-2:$ACC:instance/$SERVER",
   "arn:aws:ssm:ap-southeast-2::document/AWS-RunShellScript"]},
 {"Sid":"ReadCommandResult","Effect":"Allow","Action":["ssm:GetCommandInvocation","ssm:ListCommandInvocations"],"Resource":"*"}]}
EOF
aws iam create-role --role-name qlsv-github-deploy --assume-role-policy-document file:///tmp/trust.json >/dev/null 2>&1 || \
  aws iam update-assume-role-policy --role-name qlsv-github-deploy --policy-document file:///tmp/trust.json
aws iam put-role-policy --role-name qlsv-github-deploy --policy-name qlsv-github-deploy --policy-document file:///tmp/deploy.json
ok "Role GitHub: arn:aws:iam::$ACC:role/qlsv-github-deploy"

# 4. Bucket S3 sao lưu (docs/backup-s3.md mục 2)
aws s3api head-bucket --bucket $BUCKET 2>/dev/null || \
  aws s3api create-bucket --bucket $BUCKET --create-bucket-configuration LocationConstraint=ap-southeast-2 >/dev/null
aws s3api put-public-access-block --bucket $BUCKET --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
aws s3api put-bucket-encryption --bucket $BUCKET --server-side-encryption-configuration \
  '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
aws s3api put-bucket-lifecycle-configuration --bucket $BUCKET --lifecycle-configuration \
  '{"Rules":[{"ID":"expire-30d","Status":"Enabled","Filter":{"Prefix":"qlsv/"},"Expiration":{"Days":30}}]}'
aws iam put-role-policy --role-name qlsv-ec2-logs --policy-name qlsv-backup-s3 --policy-document "{
 \"Version\":\"2012-10-17\",\"Statement\":[
  {\"Effect\":\"Allow\",\"Action\":[\"s3:PutObject\",\"s3:GetObject\"],\"Resource\":\"arn:aws:s3:::$BUCKET/qlsv/*\"},
  {\"Effect\":\"Allow\",\"Action\":\"s3:ListBucket\",\"Resource\":\"arn:aws:s3:::$BUCKET\",\"Condition\":{\"StringLike\":{\"s3:prefix\":\"qlsv/*\"}}}]}"
ok "Bucket sao luu: $BUCKET"

# 5. Budget theo dõi chi phí 10 USD/tháng (không gửi email; xem trên Billing → Budgets)
aws budgets create-budget --account-id $ACC --budget \
  '{"BudgetName":"qlsv-monthly","BudgetLimit":{"Amount":"10","Unit":"USD"},"TimeUnit":"MONTHLY","BudgetType":"COST"}' \
  2>/dev/null && ok "Budget qlsv-monthly 10 USD" || ok "Budget qlsv-monthly da co"

echo "==== KET QUA ===="
echo "EC2_INSTANCE_ID=$SERVER"
echo "AWS_DEPLOY_ROLE_ARN=arn:aws:iam::$ACC:role/qlsv-github-deploy"
echo "BACKUP_S3_BUCKET=$BUCKET"
