# Applied by an administrator, from the management account of the AWS
# organisation (README §6.2): it creates the roles CI runs as, so CI must not
# be able to apply it. Each account is reached through the role AWS
# Organizations created in it, and pinned by ID: a wrong role ARN cannot
# apply one account's baseline to another.
locals {
  default_tags = {
    managed-by = "terraform"
    stack      = "devops-enterprise"
    root       = "bootstrap"
  }
}

provider "aws" {
  alias               = "shared"
  region              = var.region
  allowed_account_ids = [var.accounts.shared]

  assume_role {
    role_arn     = "arn:aws:iam::${var.accounts.shared}:role/${var.admin_role_name}"
    session_name = "terraform-bootstrap"
  }

  default_tags {
    tags = merge(local.default_tags, { environment = "shared" })
  }
}

provider "aws" {
  alias               = "staging"
  region              = var.region
  allowed_account_ids = [var.accounts.staging]

  assume_role {
    role_arn     = "arn:aws:iam::${var.accounts.staging}:role/${var.admin_role_name}"
    session_name = "terraform-bootstrap"
  }

  default_tags {
    tags = merge(local.default_tags, { environment = "staging" })
  }
}

provider "aws" {
  alias               = "production"
  region              = var.region
  allowed_account_ids = [var.accounts.production]

  assume_role {
    role_arn     = "arn:aws:iam::${var.accounts.production}:role/${var.admin_role_name}"
    session_name = "terraform-bootstrap"
  }

  default_tags {
    tags = merge(local.default_tags, { environment = "production" })
  }
}

# The administrator's own token (GITHUB_TOKEN, e.g. `gh auth token`): the
# gates that protect the Terraform roles are not something those roles may
# change.
provider "github" {
  owner = var.infra_repository.owner
}
