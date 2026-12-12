# 1) GitHub als vertrauenswürdigen Aussteller in AWS bekannt machen
resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

# 2) Trust Policy: WER darf die Rolle übernehmen?
data "aws_iam_policy_document" "github_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:Soerenneumann1985@284892330/AWS_grocery@1394914072:ref:refs/heads/version2"]
    }
  }
}

# 3) Die Rolle selbst
resource "aws_iam_role" "github_actions" {
  name               = "grocerymate-github-actions"
  assume_role_policy = data.aws_iam_policy_document.github_trust.json
}

# 4) ARN ausgeben, den braucht später GitHub
output "github_actions_role_arn" {
  value = aws_iam_role.github_actions.arn
}

# Vorhandenes ECR-Repo aus der Konsole einlesen
data "aws_ecr_repository" "app" {
  name = "grocerymate"
}


# 5) Permissions Policy: WAS darf die Rolle?
data "aws_iam_policy_document" "github_permissions" {
  # Login bei ECR: geht technisch nur mit Resource "*"
  statement {
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  # Image pushen: NUR in dein eines ECR-Repo
  statement {
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:InitiateLayerUpload",
      "ecr:UploadLayerPart",
      "ecr:CompleteLayerUpload",
      "ecr:PutImage",
    ]
    resources = [data.aws_ecr_repository.app.arn] # ARN deines ECR-Repos
  }
}

resource "aws_iam_role_policy" "github_permissions" {
  name   = "grocerymate-github-ecr-push"
  role   = aws_iam_role.github_actions.name                     # Name der Rolle aus Block 3 (.name)
  policy = data.aws_iam_policy_document.github_permissions.json # JSON aus dem Dokument oben
}

# ===== Plan-Rolle: nur lesen, nur für Pull Requests aus grocerymate-ssm =====

data "aws_iam_policy_document" "plan_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn] # Provider wiederverwenden, nicht neu anlegen
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      # Gleiches Format wie bei AWS_grocery, aber anderes Repo + ":pull_request" statt Branch
      values = ["repo:Soerenneumann1985@284892330/grocerymate-ssm@1448312398:pull_request"]
    }
  }
}

resource "aws_iam_role" "terraform_plan" {
  name               = "grocerymate-terraform-plan"
  assume_role_policy = data.aws_iam_policy_document.plan_trust.json
}

# Lesezugriff auf AWS-Ressourcen (fertige AWS-Policy)
resource "aws_iam_role_policy_attachment" "plan_readonly" {
  role       = aws_iam_role.terraform_plan.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

# State-Bucket: State lesen + Lockfile setzen/entfernen
data "aws_iam_policy_document" "plan_state" {
  statement {
    actions   = ["s3:ListBucket"]
    resources = ["arn:aws:s3:::grocerymate-tfstate-soeren"]
  }
  statement {
    actions   = ["s3:GetObject"]
    resources = ["arn:aws:s3:::grocerymate-tfstate-soeren/grocerymate/terraform.tfstate"]
  }
  statement {
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["arn:aws:s3:::grocerymate-tfstate-soeren/grocerymate/terraform.tfstate.tflock"]
  }
  # Beim Plan liest Terraform die Secret-Version (Refresh) -> nur dieses eine Secret
  statement {
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [aws_secretsmanager_secret.db_credentials.arn]
  }
}

resource "aws_iam_role_policy" "plan_state" {
  name   = "grocerymate-terraform-plan-state"
  role   = aws_iam_role.terraform_plan.name             # Name der Rolle aus Block 3 (.name)
  policy = data.aws_iam_policy_document.plan_state.json # JSON aus dem Dokument oben
}

output "Plan_role_arn" {
  value = aws_iam_role.terraform_plan.arn
}
