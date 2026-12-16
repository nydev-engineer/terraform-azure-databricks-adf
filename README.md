# Azure data pipeline with Terraform

Terraform code that provisions a small Azure data platform and runs a nightly transformation job.

```
Source files -> Data Factory -> Data Lake (bronze) -> Databricks -> Data Lake (gold) -> Reports
                                      Key Vault supplies secrets via managed identities
```

## What it creates

| Component | Terraform resources | Purpose |
|---|---|---|
| Resource group | `azurerm_resource_group` | Container for everything |
| Data lake | `azurerm_storage_account` (ADLS Gen2), `azurerm_storage_data_lake_gen2_filesystem` | `bronze`, `silver` and `gold` zones |
| Key Vault | `azurerm_key_vault`, `azurerm_key_vault_secret` | Stores the source API key |
| Databricks | `azurerm_databricks_workspace`, `azurerm_databricks_access_connector`, `databricks_cluster`, `databricks_notebook` | Runs the transform |
| Data Factory | `azurerm_data_factory`, linked service, pipeline, schedule trigger | Runs the notebook nightly at 02:00 |
| Access | `azurerm_role_assignment` | Lets Data Factory and Databricks reach the lake and workspace |

## Prerequisites

- An Azure subscription where you can create resources and role assignments
- [Terraform](https://developer.hashicorp.com/terraform/install) 1.6 or newer
- [Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli)

## Project layout

```
.
├── providers.tf       # versions, backend, providers
├── variables.tf       # inputs
├── main.tf            # resource group, naming, tags
├── storage.tf         # data lake and zones
├── keyvault.tf
├── databricks.tf
├── datafactory.tf
├── outputs.tf
├── notebooks/
│   └── transform_sales.py
├── env/
│   ├── dev.tfvars
│   └── prod.tfvars
└── .github/workflows/terraform.yml
```

## Setup

### 1. Create remote state storage (once, by hand)

Terraform can't store its state in a resource it hasn't created yet, so create this first:

```bash
az login
az group create -n rg-tfstate -l westeurope
az storage account create -n <unique-name> -g rg-tfstate --sku Standard_LRS --min-tls-version TLS1_2
az storage container create -n tfstate --account-name <unique-name> --auth-mode login
```

Then set `storage_account_name` in the `backend` block of `providers.tf` to `<unique-name>`.

### 2. Set your values

- In `env/dev.tfvars`, set `subscription_id` (`az account show --query id -o tsv`).
- Never put the API key in a file. Export it instead:

```bash
export TF_VAR_source_api_key="..."          # Mac / Linux
$env:TF_VAR_source_api_key = "..."          # Windows PowerShell
```

### 3. Deploy

```bash
terraform init
terraform fmt
terraform validate
terraform plan -var-file=env/dev.tfvars -out=tfplan
terraform apply tfplan
```

Read the plan before applying. A `-/+` next to a storage account means it will be destroyed and recreated, which deletes its data. The first apply takes several minutes, mostly for the Databricks workspace.

### 4. Point the notebook at your lake

```bash
terraform output lake_name
```

Put that name in the `acct` line of `notebooks/transform_sales.py`, then run `terraform apply -var-file=env/dev.tfvars` again.

### 5. Test the pipeline

In the Azure portal, open the data factory, then Data Factory Studio. Open `pl_daily_sales` and choose **Trigger now**. Follow the run under **Monitor**.

> **Note:** for the notebook to read `abfss://` paths, register the Databricks access connector as a Unity Catalog storage credential and external location. This repo doesn't do that yet (see Roadmap).

## Cleaning up

```bash
terraform destroy -var-file=env/dev.tfvars
```

The Databricks cluster auto-terminates after 20 idle minutes, but destroy the dev stack when you're done for the day to avoid charges.

## CI/CD

`.github/workflows/terraform.yml` runs `fmt`, `validate`, `plan` and `apply` on the whole project
using GitHub Actions. It authenticates to Azure with OIDC, so no Azure client secret is stored.

### The workflow is manual by default

The workflow starts with this trigger, so it runs only when you click **Run workflow** in the
**Actions** tab:

```yaml
on:
  workflow_dispatch:
```

It is manual on purpose. If it ran automatically on every push, it would start before Azure login
was set up and fail. Once the setup below is done, you can switch to automatic runs by replacing
the trigger with:

```yaml
on:
  pull_request:
  push:
    branches: [main]
```

### Why it can fail

The workflow runs Terraform against the whole project, including the Databricks resources. A run
fails if any of these are missing:

| Problem | Fix |
|---|---|
| Azure login settings not set | Add the repository variables and secret listed below |
| No Azure app registration for OIDC | Create one with a federated credential for this repo |
| Identity can't read or write state | Give it `Storage Blob Data Contributor` on the state storage account |
| Databricks provider can't reach a workspace | The workspace is created in the same run; make sure the earlier steps succeed first |

To find the cause of a failure, open the **Actions** tab, click the failed run, and open the red
step.

### Setup before enabling it

Set these in the GitHub repo (Settings -> Secrets and variables -> Actions):

| Type | Name |
|---|---|
| Variable | `AZURE_CLIENT_ID` |
| Variable | `AZURE_TENANT_ID` |
| Variable | `AZURE_SUBSCRIPTION_ID` |
| Secret | `SOURCE_API_KEY` |

You also need an Azure app registration with a federated credential for this repo, with rights on
the subscription and on the state storage account. See
[Microsoft's guide to GitHub OIDC with Azure](https://learn.microsoft.com/azure/developer/github/connect-from-azure-openid-connect).

### Safety notes

- The last step runs `terraform apply -auto-approve`. When the workflow is set to run on pushes
  to `main`, every merge deploys to Azure with no approval step. Keep the trigger manual, or add
  a required reviewer on a GitHub environment before `apply`.
- The workflow only uses `env/dev.tfvars`. It does not deploy prod. A prod job would need its own
  state key (`datapipe-prod.tfstate`) and its own Azure login settings.
- Get `terraform plan` working on your own computer before enabling the workflow.
## Security notes

- Terraform state can contain secrets, including the API key. Restrict access to the state container.
- `.gitignore` excludes state files and local variable files. Check `git status` before committing.
- Key Vault purge protection is off for dev. Turn it on for production.

## Roadmap

- [ ] Copy activity to ingest from a real source into `bronze`
- [ ] Unity Catalog storage credential and external location
- [ ] Turn the stack into a module and add `env/prod.tfvars`
- [ ] Private endpoints and VNet injection
- [ ] `tflint` and Checkov in the PR job

## Notes

Written for the `azurerm` 4.x and `databricks` 1.x providers. Provider arguments change between versions, so if `terraform validate` fails, check that resource's page in the Terraform Registry.

## Environments: dev and prod

Each environment has its own variables file in `env/`. The `env` value is added to resource
names, so dev creates `rg-datapipe-dev` and prod creates `rg-datapipe-prod`.

### Each environment needs its own state file

`providers.tf` sets the state file to `datapipe-dev.tfstate`. If you deploy prod with the same
state file, Terraform treats prod as a change to dev and may try to replace your dev resources.
Switch the state file when you initialise:

```bash
# Production
terraform init -reconfigure -backend-config="key=datapipe-prod.tfstate"
terraform plan  -var-file=env/prod.tfvars -out=tfplan
terraform apply tfplan

# Back to dev
terraform init -reconfigure -backend-config="key=datapipe-dev.tfstate"
```

Before applying to prod, check that the plan shows everything as new (`+`). If it shows
changes or destroys to existing resources, stop.

### What `prod.tfvars` changes today

At the moment `env = "prod"` only changes resource names. These settings are hardcoded in the
`.tf` files and are the same in every environment:

| Setting | File | Current value | Suggested for prod |
|---|---|---|---|
| `account_replication_type` | `storage.tf` | `LRS` | `ZRS` or `GRS` |
| `purge_protection_enabled` | `keyvault.tf` | `false` | `true` |
| `num_workers` | `databricks.tf` | `1` | Size for your workload |

Change these by hand before deploying to prod, or turn them into variables (see Roadmap).
