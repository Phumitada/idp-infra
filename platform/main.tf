terraform {
  required_version = ">= 1.10"
  required_providers {
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.38"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 3.3"
    }
  }

  backend "azurerm" {
    resource_group_name  = "rg-tfstate"
    storage_account_name = "sthamtfstate"
    container_name       = "tfstate"
    key                  = "idp/platform.tfstate"
    use_azuread_auth     = true
  }
}

provider "kubernetes" {
  config_path = "~/.kube/azure-idp.yaml"
}

provider "kubernetes" {
  alias       = "vps"
  config_path = "~/.kube/config"
}

provider "helm" {
  kubernetes = {
    config_path = "~/.kube/azure-idp.yaml"
  }
}

locals {
  copied_secrets = {
    ghcr-default    = { name = "ghcr-secret",           namespace = "default" }
    ghcr-controller = { name = "ghcr-secret",           namespace = "idp-controller-system" }
    idp-api-env     = { name = "idp-api-env-secret",    namespace = "default" }
    buildkit-certs  = { name = "buildkit-daemon-certs", namespace = "default" }
  }
}

resource "kubernetes_namespace_v1" "idp_controller_system" {
  metadata {
    name = "idp-controller-system"
  }
  lifecycle {
    ignore_changes = [metadata[0].labels, metadata[0].annotations]
  }
}

data "kubernetes_secret_v1" "from_vps" {
  for_each = local.copied_secrets
  provider = kubernetes.vps

  metadata {
    name      = each.value.name
    namespace = each.value.namespace
  }
}

resource "kubernetes_secret_v1" "copied" {
  for_each = local.copied_secrets

  metadata {
    name      = each.value.name
    namespace = each.value.namespace
  }
  type = data.kubernetes_secret_v1.from_vps[each.key].type
  data = data.kubernetes_secret_v1.from_vps[each.key].data

  depends_on = [kubernetes_namespace_v1.idp_controller_system]
}

resource "helm_release" "argocd" {
  name             = "argocd"
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = "10.20.6"
  namespace        = "argocd"
  create_namespace = true

  values = [yamlencode({
    dex           = { enabled = false }
    notifications = { enabled = false }
  })]
}

resource "helm_release" "root_app" {
  name       = "root-app"
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argocd-apps"
  version    = "2.0.10"
  namespace  = "argocd"

  values = [yamlencode({
    applications = {
      root = {
        namespace = "argocd"
        project   = "default"
        source = {
          repoURL        = "https://github.com/Phumitada/idp-infra"
          targetRevision = "main"
          path           = "gitops/apps"
        }
        destination = {
          server    = "https://kubernetes.default.svc"
          namespace = "argocd"
        }
        syncPolicy = {
          automated = { prune = true, selfHeal = true }
        }
      }
    }
  })]

  depends_on = [helm_release.argocd, kubernetes_secret_v1.copied]
}