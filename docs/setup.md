# Setup and teardown

[Back to README](../README.md)

You need an AWS account, an AWS CLI profile, Terraform 1.10 or newer, and your own copy of this repository. The commands are for Windows PowerShell and use the Hyderabad region.

## Steps

**1. Create the bootstrap stack (once, never destroy it).**

```powershell
$env:AWS_PROFILE = "default"
cd bootstrap
Set-Content terraform.tfvars @'
state_bucket_name = "my-dockerized-app-tfstate-7k2q9x"
github_repo       = "your-github-user/your-repo-name"
'@
terraform init
terraform apply
terraform output -raw plan_role_arn
```

Pick your own globally unique bucket name. The trust policies in `terraform/oidc.tf` and `bootstrap/main.tf` also list GitHub's numeric-ID form of the subject claim. Replace those numbers with your own owner and repository IDs (see [troubleshooting entry 8](troubleshooting.md#8-stsassumerolewithwebidentity-not-authorized-despite-correct-settings)).

**2. Point the main stack at the bucket and apply it.** First edit `bucket` in `terraform/backend.tf` to the bucket name from step 1, then run:

```powershell
cd ..\terraform
$env:AWS_PROFILE = "default"
Set-Content terraform.tfvars @'
aws_profile = "default"
aws_region  = "ap-south-2"
alert_email = "you@example.com"
github_repo = "your-github-user/your-repo-name"
'@
terraform init
terraform plan
terraform apply
terraform output -raw github_deploy_role_arn
```

Set `aws_region` explicitly, because the variable's default is a different region. Read the plan before you apply: the stack has no NAT gateway, load balancer or database, so stop if you see one.

**3. Add two repository secrets** under Settings, Secrets and variables, Actions: `AWS_ROLE_ARN` (the deploy role ARN from step 2) and `AWS_PLAN_ROLE_ARN` (the plan role ARN from step 1).

**4. Confirm the alert email** that SNS sends, then wait about 5 minutes for the instance to appear in Systems Manager.

```powershell
aws ssm describe-instance-information --region ap-south-2 --query "InstanceInformationList[].[InstanceId,PingStatus]" --output text
```

**5. Deploy.** In GitHub, open Actions, then CI, then Run workflow, and choose `main`. (The ECR repository is empty after every apply, so the first deploy has to build and push the image.)

**6. Check it.**

```powershell
$ip = terraform output -raw public_ip
curl.exe "http://$ip/health"
curl.exe "http://$ip/"
```

**7. Tear it down when you finish.**

```powershell
terraform destroy
terraform state list
```

`terraform state list` should print nothing. Then look in the Hyderabad console for leftover instances, volumes and Elastic IPs. Never run `terraform destroy` in `bootstrap/`.

## Cost and teardown

- One small EC2 instance (t3.micro) is the only hourly cost. I destroy the main stack at the end of every session.
- The `bootstrap/` stack (one S3 bucket and a few IAM objects) stays up.
- I chose not to use a NAT gateway, load balancer or database, because they bill by the hour and the project does not need them.
- While the main stack is destroyed, a merge that triggers `deploy.yml` fails at the credentials step because the deploy role does not exist. Docs-only and Terraform-only merges are ignored by that workflow (`paths-ignore`), so they stay quiet. The red runs in the history are expected.

