resource "github_repository" "this" {
  name         = var.name
  description  = var.description
  visibility   = var.visibility
  homepage_url = var.general.homepage_url
  topics       = var.general.topics
  is_template  = var.general.is_template

  has_issues      = var.general.has_issues
  has_discussions = var.general.has_discussions
  has_projects    = var.general.has_projects
  has_wiki        = var.general.has_wiki

  allow_merge_commit  = var.general.allow_merge_commit
  allow_rebase_merge  = var.general.allow_rebase_merge
  allow_squash_merge  = var.general.allow_squash_merge
  allow_auto_merge    = var.general.allow_auto_merge
  allow_update_branch = var.general.allow_update_branch

  archive_on_destroy     = true
  auto_init              = var.general.auto_init
  delete_branch_on_merge = var.general.delete_branch_on_merge

  lifecycle {
    # GitHub returns the original template for repositories created from one.
    ignore_changes = [template]
  }
}

resource "github_repository_vulnerability_alerts" "this" {
  repository = github_repository.this.name
  enabled    = var.general.vulnerability_alerts
}

resource "github_branch_default" "this" {
  repository = github_repository.this.name
  branch     = var.general.default_branch
}

data "github_team" "maintainers" {
  for_each = var.maintainers
  slug     = each.value
}

resource "github_team_repository" "maintainers" {
  for_each   = data.github_team.maintainers
  team_id    = each.value.id
  repository = github_repository.this.name
  permission = "maintain"
}

data "github_team" "writers" {
  for_each = var.writers
  slug     = each.value
}

resource "github_team_repository" "writers" {
  for_each   = data.github_team.writers
  team_id    = each.value.id
  repository = github_repository.this.name
  permission = "push"
}

resource "github_repository_environment" "this" {
  for_each    = var.environments
  repository  = github_repository.this.name
  environment = each.value
}

resource "github_actions_repository_permissions" "this" {
  count = var.actions_permissions == null ? 0 : 1

  repository           = github_repository.this.name
  enabled              = var.actions_permissions.enabled
  allowed_actions      = var.actions_permissions.enabled ? var.actions_permissions.allowed_actions : null
  sha_pinning_required = var.actions_permissions.enabled ? true : null
}

resource "github_repository_ruleset" "default_branch" {
  count = var.default_branch_ruleset == null ? 0 : 1

  name        = "default branch"
  repository  = github_repository.this.name
  target      = "branch"
  enforcement = "active"

  conditions {
    ref_name {
      include = ["~DEFAULT_BRANCH"]
      exclude = []
    }
  }

  dynamic "bypass_actors" {
    for_each = var.default_branch_ruleset.admin_bypass ? [1] : []

    content {
      actor_type  = "RepositoryRole"
      actor_id    = 5 # admin
      bypass_mode = "always"
    }
  }

  rules {
    deletion         = true
    non_fast_forward = true

    dynamic "required_status_checks" {
      for_each = length(var.default_branch_ruleset.required_status_checks) == 0 ? [] : [var.default_branch_ruleset.required_status_checks]

      content {
        strict_required_status_checks_policy = var.default_branch_ruleset.require_up_to_date_branch

        dynamic "required_check" {
          for_each = required_status_checks.value

          content {
            context        = required_check.value
            integration_id = 15368 # GitHub Actions
          }
        }
      }
    }

    pull_request {
      required_approving_review_count = var.default_branch_ruleset.required_approvals
      require_code_owner_review       = var.default_branch_ruleset.require_code_owner_review
    }
  }
}
