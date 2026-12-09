#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/../main"
IP=$(terraform output -raw k3s_public_ip)
KEY=~/.ssh/azure_idp
OUT=~/.kube/azure-idp.yaml

ssh-keygen -R "$IP" >/dev/null 2>&1 || true

until ssh -i "$KEY" -o StrictHostKeyChecking=accept-new -o ConnectTimeout=5 \
      azureuser@"$IP" "cloud-init status --wait >/dev/null && sudo test -f /etc/rancher/k3s/k3s.yaml"; do
  echo "waiting for VM / k3s ..."; sleep 10
done

ssh -i "$KEY" azureuser@"$IP" "sudo cat /etc/rancher/k3s/k3s.yaml" > "$OUT"
chmod 600 "$OUT"

echo "kubeconfig saved to $OUT (server = https://127.0.0.1:6443)"
echo "open the tunnel before using kubectl / platform/:"
echo "  ssh -i $KEY -N -L 6443:127.0.0.1:6443 azureuser@$IP"
