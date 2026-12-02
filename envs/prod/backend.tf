# ---------------------------------------------------------------------------
# State for the PROD environment.
# Default: a local state file in this folder (fine for a POC and for `tofu test`,
# which never touches state). For team use pick ONE remote backend below,
# create the bucket/container first, then run:  tofu init -migrate-state
# ---------------------------------------------------------------------------
terraform {
  backend "local" {
    path = "terraform.tfstate"
  }

  # --- AWS S3 (native S3 locking, no DynamoDB table needed) ------------------
  # backend "s3" {
  #   bucket       = "dojo-tofu-state"
  #   key          = "platform/prod/terraform.tfstate"
  #   region       = "ap-southeast-1"
  #   encrypt      = true
  #   use_lockfile = true
  # }

  # --- Tencent Cloud COS ------------------------------------------------------
  # backend "cos" {
  #   region = "ap-bangkok"
  #   bucket = "dojo-tofu-state-1250000000" # bucket name must end with your APPID
  #   prefix = "platform/prod"
  # }

  # --- Google Cloud Storage ---------------------------------------------------
  # backend "gcs" {
  #   bucket = "dojo-tofu-state"
  #   prefix = "platform/prod"
  # }

  # --- Azure Storage ----------------------------------------------------------
  # backend "azurerm" {
  #   resource_group_name  = "tfstate-rg"
  #   storage_account_name = "dojotofustate"
  #   container_name       = "tfstate"
  #   key                  = "platform/prod.tfstate"
  # }

  # --- OpenTofu native state encryption (recommended: state holds DB passwords)
  # Easiest: export TF_ENCRYPTION in your shell/CI instead of editing this file
  # (see README "State & secrets"). In-file equivalent:
  # encryption {
  #   key_provider "pbkdf2" "main" { passphrase = var.state_passphrase }
  #   method "aes_gcm" "main" { keys = key_provider.pbkdf2.main }
  #   state { method = method.aes_gcm.main }
  #   plan { method = method.aes_gcm.main }
  # }
}
