# Applied by an administrator signed in to the organisation's management
# account. The security and log-archive accounts are reached through the
# role AWS Organizations created in every member account; nothing CI runs as
# can do any of this.
provider "aws" {
  region              = var.region
  allowed_account_ids = [var.accounts.management]

  default_tags {
    tags = local.default_tags
  }
}

provider "aws" {
  alias               = "security"
  region              = var.region
  allowed_account_ids = [var.accounts.security]

  assume_role {
    role_arn = "arn:aws:iam::${var.accounts.security}:role/${var.admin_role_name}"
  }

  default_tags {
    tags = local.default_tags
  }
}

provider "aws" {
  alias               = "log_archive"
  region              = var.region
  allowed_account_ids = [var.accounts.log_archive]

  assume_role {
    role_arn = "arn:aws:iam::${var.accounts.log_archive}:role/${var.admin_role_name}"
  }

  default_tags {
    tags = local.default_tags
  }
}

# The administrator's own token (GITHUB_TOKEN, e.g. `gh auth token`): the
# environments and the ruleset decide who gets an apply role, so CI must not
# be able to change them.
provider "github" {
  owner = var.security_repository.owner
}
