# Task 2 — Infrastructure as Code

## Implementation summary

Terraform is organized as reusable modules under infra/terraform/modules and two independent root modules under infra/terraform/environments/dev and prod.

Implemented components:
- Two-AZ VPC with public/private subnets, Internet Gateway, NAT, VPC Flow Logs (KMS-encrypted with 365-day retention), restricted default security group, and EKS subnet role tags. Public subnets do not auto-assign public IPv4 addresses.
- EKS is provisioned through the official `terraform-aws-modules/eks/aws` 21.30.2 module, pinned to its immutable Git commit, including managed control plane, managed node group, cluster IAM/security resources, core add-ons, and IRSA OIDC provider. Worker subnets and the API endpoint are private-only.
- Private encrypted PostgreSQL RDS with automated backups, deletion protection in both environments, Multi-AZ in prod, and ingress restricted to the EKS cluster security group. Customer-managed KMS encryption with an explicit account-root key policy, key rotation, enhanced monitoring, Performance Insights, IAM database authentication, PostgreSQL statement logging, and forced SSL/TLS connections are enabled.
- ECR with immutable tags, scan-on-push, customer-managed KMS encryption with an explicit account-root key policy and key rotation, and lifecycle policy.
- Generated database password stored in Secrets Manager. It is not declared in a tfvars file or exposed as an output.
- IRSA trust restricted to the shoplite/orders-api service account and a policy scoped to that environment's secret ARN.
- Consistent project, env, and owner tags where supported.
- S3 backend examples with native state locking, intentionally commented for local validation.

## Validation procedure (Ubuntu)

Install Terraform, TFLint, and Checkov first. From the repository root run:

~~~bash
bash scripts/validate-task2.sh
~~~

Or run the checks individually:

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

Checkov notes: the EKS module is pinned to an immutable release commit. KMS keys have explicit account-root policies, CloudWatch Flow Logs are KMS-encrypted and retained for 365 days, and PostgreSQL enforces SSL/TLS. The intentional suppressions cover standard KMS key-policy administration statements that generic IAM rules misinterpret, plus Secrets Manager rotation, which requires a VPC-connected Lambda and coordinated application credential refresh. The secret is KMS-encrypted and its read access is restricted through IRSA. The added KMS, Flow Logs, RDS monitoring, and Performance Insights resources are practice hardening and may incur charges if deployed.

Expected acceptance evidence:
- terraform fmt -check -recursive exits 0.
- Both environment roots report “Success! The configuration is valid.”
- TFLint exits 0 with no errors.
- Checkov reports no high-severity findings, or each remaining finding is documented with its reason and mitigation.

The first terraform init requires internet access to download the pinned providers. It uses -backend=false, so it does not require an S3 state bucket. No AWS credentials are required for formatting, initialization, or static validation.

A real terraform plan is not claimed: the candidate does not have an AWS account. A plan against an AWS sandbox would be an additional verification step, not an apply. Do not run terraform apply.

## Security and operational notes

- Terraform state contains the generated database password because Terraform must track the random resource and Secrets Manager version. Never commit state, plans, or local credentials. Before a real apply, configure the encrypted, access-controlled S3 backend with locking.
- The EKS API is private-only. Cluster administration requires network access through a VPC-connected VPN, bastion, or equivalent approved path.
- The dev environment uses one shared NAT gateway to reduce hourly NAT charges; prod uses one NAT gateway per AZ for availability.
- The EKS node role has the standard managed-node policies. The application pod does not inherit broad node permissions; its IRSA role can read only its own Secrets Manager secret.
- AWS provider 6.75.0 and Random provider 3.7.2 are exact-pinned in each environment root; the official EKS module is pinned to 21.30.2. EKS defaults to Kubernetes 1.36 (standard support as of December 2026). Terraform 1.10.0 or newer is required for the documented S3 native state-locking option. TFLint's AWS ruleset is pinned in .tflint.hcl.

## Current status

Implementation and local static validation are complete for the checks executed. On 2026-12-12, the candidate ran `checkov -d infra/terraform --framework terraform` on Ubuntu and received **161 passed, 0 failed, 18 skipped** across 44 scanned Terraform files. This meets the Checkov acceptance criterion of zero failed checks for the checked-in configuration; skipped checks remain documented exceptions and are not counted as passes.

Checkov warned that external modules were not downloaded because `--download-external-modules` was not supplied. Consequently, this scan does not assess the internals of those external modules. No AWS plan or apply has been performed, and no AWS resources have been created. Formatting, Terraform validation for both environments, and TFLint were previously reported as passing by the candidate; rerun `bash scripts/validate-task2.sh` to reproduce the complete validation suite.


KMS policy scanner exceptions: CKV_AWS_111, CKV_AWS_356, and CKV_AWS_109 are narrowly suppressed on the three KMS key policy documents. Their wildcard resource is scoped to the key to which each policy is attached, and account-root delegation is retained for safe account-level key administration. CloudWatch Logs key use remains restricted by the log-group encryption-context condition.
