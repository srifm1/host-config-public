#!/usr/bin/env bash
set -e

OVERRIDES="--override-input module-library git+file:///storage/data/gitea/repositories/flakes/module-library.git --override-input mdsway git+file:///storage/data/gitea/repositories/workflowmanagement/mdsway.git --override-input markdown-viewer git+file:///storage/data/gitea/repositories/apps/markdownviewer.git"

nix build .#router1-image $OVERRIDES -o result-router1
nix build .#services1-image $OVERRIDES -o result-services1
nix build .#devvm1-image $OVERRIDES -o result-devvm1

sudo cp result-router1/nixos.qcow2 /var/lib/vms/router1/disk.qcow2
sudo cp result-services1/nixos.qcow2 /var/lib/vms/services1/disk.qcow2
sudo cp result-devvm1/nixos.qcow2 /var/lib/vms/devvm1/disk.qcow2

echo "All done!"
