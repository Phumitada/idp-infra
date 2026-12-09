SHELL := /bin/bash
export ARM_SUBSCRIPTION_ID := $(shell az account show --query id -o tsv)

KEY  := $(HOME)/.ssh/azure_idp
VARS  = -var="admin_ip=$$(curl -4 -s ifconfig.me)/32"
IP    = $$(terraform -chdir=main output -raw k3s_public_ip)

.PHONY: up down infra kubeconfig tunnel tunnel-stop platform platform-destroy infra-destroy

up: infra kubeconfig tunnel platform
	@echo "IDP is coming up. Watch: kubectl get applications.argoproj.io -n argocd -w"

down: tunnel platform-destroy tunnel-stop infra-destroy

infra:
	terraform -chdir=main apply $(VARS)

kubeconfig:
	./scripts/fetch-kubeconfig.sh

tunnel: tunnel-stop
	ssh -i $(KEY) -f -N -o ExitOnForwardFailure=yes \
	  -o ServerAliveInterval=30 -o ServerAliveCountMax=3 \
	  -L 6443:127.0.0.1:6443 azureuser@$(IP)

tunnel-stop:
	-@pkill -f "6443:127.0.0.1:6443"

platform:
	terraform -chdir=platform apply

platform-destroy:
	terraform -chdir=platform destroy

infra-destroy:
	terraform -chdir=main destroy $(VARS)