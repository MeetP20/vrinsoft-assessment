# ShopLite AWS infrastructure (Task 2)

This directory contains reusable Terraform modules and separate environment roots.

## Architecture

- **Network:** VPC across two AZs, public and private subnets, Internet Gateway, NAT gateways, and subnet role tags for Kubernetes load balancers. Public subnets do not auto-assign public IPv4 addresses. The VPC default security group has no ingress or egress rules. VPC Flow Logs capture all traffic in a KMS-encrypted CloudWatch log group retained for 365 days.
- **NAT cost:** dev shares one NAT gateway across both private subnets; prod uses one NAT gateway per AZ to avoid a single-AZ NAT dependency.
- **EKS:** uses the pinned official `terraform-aws-modules/eks/aws` module (21.30.2) to create the managed control plane, managed node group, IAM roles, cluster security group, add-ons, and OIDC provider. Worker nodes and the Kubernetes API endpoint use private networking; administer the cluster from a connected VPC/VPN/bastion. IRSA is enabled by the module, while the separate workload IAM module grants access only to the ShopLite database secret.
- **RDS:** PostgreSQL in private subnets, non-public, encrypted storage, automated backups (1 day dev / 7 days prod), and ingress only from the EKS cluster security group. Both environments enable deletion protection; prod also enables Multi-AZ. A customer-managed KMS key with an explicit account-root key policy and key rotation encrypts the database and secret. PostgreSQL requires SSL/TLS connections through the `rds.force_ssl` parameter. Enhanced Monitoring, Performance Insights, IAM database authentication, and PostgreSQL statement logging are enabled.
- **ECR:** immutable image tags, scan-on-push, customer-managed KMS encryption with an explicit account-root key policy and key rotation, and lifecycle cleanup.
- **Database credentials:** generated with random_password, stored in Secrets Manager, and never exposed as Terraform outputs or input variables.
- **Pod access:** IRSA role trust is restricted to the shoplite:orders-api Kubernetes service account. Its policy grants GetSecretValue and DescribeSecret only on this environment's database secret.
- **Tags:** resources use project, env, and owner tags where the AWS resource supports tagging.

## Environments and sizing

| Setting | dev | prod |
| --- | --- | --- |
| VPC | 10.10.0.0/16 | 10.20.0.0/16 |
| NAT | 1 shared gateway | 1 per AZ |
| EKS nodes | t3.medium, 1–3 | t3.large, 2–6 |
| RDS | db.t3.micro, 20 GiB | db.t3.small, 50 GiB |
| RDS backups | 1 day | 7 days |
| RDS Multi-AZ | No | Yes |
| RDS deletion protection | Yes | Yes |

The EKS module is sourced from its immutable Git commit corresponding to release 21.30.2. The EKS Kubernetes version defaults to 1.36. The AWS provider is pinned to 6.75.0 and the EKS module is pinned to 21.30.2 and Terraform requires 1.10.0 or newer (for S3 native state locking). The defaults are assessment-sized examples and should be reviewed against the target AWS region's available Kubernetes and RDS engine versions before deployment.

## Security scanner notes

The EKS module source is pinned to the immutable Git commit for release 21.30.2. KMS keys have explicit account-root administration policies; CloudWatch Flow Logs are KMS-encrypted and retained for 365 days; PostgreSQL enforces SSL/TLS connections.

`CKV2_AWS_57` (automatic Secrets Manager rotation) is intentionally suppressed because safe rotation requires a VPC-connected rotation Lambda and coordinated application credential refresh. The KMS key-policy checks are also narrowly suppressed where Checkov's generic IAM policy rules flag standard KMS key-administration statements. These exceptions are documented below; do not treat a skipped check as a passed check.

The additional KMS keys, VPC Flow Logs, RDS Enhanced Monitoring, Performance Insights, and IAM database authentication are included as practice hardening examples. They may incur AWS charges if deployed.

## State and secrets

The S3 backend block is commented in each environment so local validation does not require a state bucket. Before any shared or real deployment, create a private S3 state bucket with versioning, encryption, and restricted access, then uncomment the backend block and set its bucket name. use_lockfile = true enables S3-native state locking; do not use a shared state file without locking.

**Important:** Terraform state contains sensitive values created by random_password, even though the password is not an output. Do not commit state or plan files. Use the encrypted remote backend before applying this configuration in a real account. Restrict state access to the deployment operators.

## Validate without AWS credentials

From the repository root:

~~~bash
bash scripts/validate-task2.sh
~~~

The script runs formatting, initializes each environment with backend disabled, validates both root modules, runs TFLint, and runs Checkov. Provider downloads require internet access. These checks do not deploy infrastructure and do not prove that AWS will accept a real plan.

Individual commands:

~~~bash
terraform fmt -check -recursive infra/terraform

for env in dev prod; do
  terraform -chdir="infra/terraform/environments/$env" init -backend=false -input=false
  terraform -chdir="infra/terraform/environments/$env" validate
done

tflint --init --config .tflint.hcl
tflint --recursive --config .tflint.hcl infra/terraform
checkov -d infra/terraform --framework terraform
~~~

A real terraform plan requires a reachable AWS account (or compatible sandbox) and credentials. No terraform apply is required or authorized for this assessment environment.

## Kubernetes integration

The IRSA module outputs the role ARN. Annotate the Kubernetes service account with:

~~~yaml
apiVersion: v1
kind: ServiceAccount
metadata:
  name: orders-api
  namespace: shoplite
  annotations:
    eks.amazonaws.com/role-arn: REPLACE_WITH_TERRAFORM_OUTPUT_ROLE_ARN
~~~

The application can use the AWS SDK default credential chain to retrieve its database secret from Secrets Manager. The Terraform module intentionally does not create Kubernetes resources; the Helm chart should own the ServiceAccount and reference the role ARN through environment values.

## Validation record

Validation run on the candidate's Ubuntu workstation on 2026-12-12:

- `checkov -d infra/terraform --framework terraform`: **161 passed, 0 failed, 18 skipped**.
- Checkov scanned 44 Terraform files. It emitted warnings that external Terraform modules were not downloaded because `--download-external-modules` was not supplied; therefore, the result covers the checked-in Terraform configuration and does not represent a scan of the internals of those external modules.
- The 18 skipped checks are explicit scanner suppressions, not passing checks. Their rationale is documented in the relevant Terraform files and the security notes below.

This confirms the Checkov acceptance criterion for the checked-in configuration: no failed checks. It does not replace `terraform plan` against an AWS account or validate external module internals.

KMS policy scanner exceptions: CKV_AWS_111, CKV_AWS_356, and CKV_AWS_109 are narrowly suppressed on the three customer-managed KMS key policy documents. KMS key policies use `Resource = "*"` because the policy is attached directly to a specific key, so the wildcard does not grant access to every KMS key. The account-root principal is retained as the standard account-level key administration delegation; removing it risks making key administration unrecoverable. The service-principal permissions for CloudWatch Logs remain constrained by the specific log-group encryption context.
