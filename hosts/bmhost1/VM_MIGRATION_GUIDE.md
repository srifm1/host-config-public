# VM Migration Guide: ZFS → NVMe (60G Disks)

Run from physical TTY on bmhost1. Network will be unavailable after router1 shutdown.

---

## BEFORE YOU START

Verify current state:
```bash
virsh list --all
ls -la /storage/data/vms/
```

Create target directories:
```bash
sudo mkdir -p /var/lib/vms/{router1,services1,devvm1,nvram}
```

---

## PHASE 1: COPY ALL IMAGES (VMs still running)

Copy while VMs are running - they're on ZFS so this is safe:

```bash
sudo cp /storage/data/vms/devvm1/disk.qcow2 /var/lib/vms/devvm1/disk.qcow2
sudo cp /storage/data/vms/services1/disk.qcow2 /var/lib/vms/services1/disk.qcow2
sudo cp /storage/data/vms/router1/disk.qcow2 /var/lib/vms/router1/disk.qcow2
sudo cp /storage/data/vms/nvram/*.fd /var/lib/vms/nvram/
```

---

## PHASE 2: RESIZE ALL IMAGES

```bash
sudo qemu-img resize /var/lib/vms/devvm1/disk.qcow2 60G
sudo qemu-img resize /var/lib/vms/services1/disk.qcow2 60G
sudo qemu-img resize /var/lib/vms/router1/disk.qcow2 60G
```

Verify:
```bash
qemu-img info /var/lib/vms/devvm1/disk.qcow2 | grep "virtual size"
qemu-img info /var/lib/vms/services1/disk.qcow2 | grep "virtual size"
qemu-img info /var/lib/vms/router1/disk.qcow2 | grep "virtual size"
```

---

## PHASE 3: SHUT DOWN ALL VMs

```bash
virsh shutdown devvm1
virsh shutdown services1
virsh shutdown router1
```

Wait ~30 seconds, verify all stopped:
```bash
virsh list --all
```
All should show "shut off". If any stuck:
```bash
virsh destroy <vmname>
```

**Network is now DOWN.**

---

## PHASE 4: APPLY CONFIG (switches libvirt to new paths)

```bash
cd /etc/nixos
# Or wherever your flake is - adjust path as needed
sudo nixos-rebuild switch --flake /path/to/host-config#bmhost1
```

This updates libvirt domain definitions to use `/var/lib/vms/` paths.

---

## PHASE 5: START ALL VMs

```bash
virsh start router1
```
Wait ~60 seconds for router to boot and establish routing.

```bash
virsh start services1
virsh start devvm1
```

Verify all running:
```bash
virsh list --all
```

**Network should be back once router1 is up.**

---

## PHASE 6: GROW FILESYSTEMS INSIDE VMs

For each VM, SSH in and expand the partition/filesystem.

### devvm1
```bash
ssh root@devvm1
```
Inside:
```bash
df -h /
parted /dev/vda resizepart 2 100%
resize2fs /dev/vda2
df -h /
```

### services1
```bash
ssh root@services1
```
Inside:
```bash
df -h /
parted /dev/vda resizepart 2 100%
resize2fs /dev/vda2
df -h /
```

### router1
```bash
ssh root@router1
```
Inside:
```bash
df -h /
parted /dev/vda resizepart 2 100%
resize2fs /dev/vda2
df -h /
```

---

## PHASE 7: VERIFY & CLEANUP

### Verify backup service
```bash
sudo systemctl start vm-image-backup
ls -la /storage/backups/vms/
systemctl list-timers | grep vm-image
```

### Clean up old location (ONLY after everything verified)
```bash
sudo rm -rf /storage/data/vms/router1
sudo rm -rf /storage/data/vms/services1
sudo rm -rf /storage/data/vms/devvm1
sudo rm -rf /storage/data/vms/nvram
```

---

## TROUBLESHOOTING

### VM won't start after config switch
Check logs:
```bash
journalctl -u libvirtd -n 50
virsh dominfo <vmname>
```

### parted asks for confirmation
Use `-s` flag for script mode:
```bash
parted -s /dev/vda resizepart 2 100%
```

### resize2fs fails
Run fsck first:
```bash
e2fsck -f /dev/vda2
resize2fs /dev/vda2
```

### Network doesn't come back
Connect to router1 via VNC:
```bash
virt-viewer router1
# Or VNC client to bmhost1:5900
```

---

## SUMMARY OF COMMANDS

```bash
# 1. Create dirs
sudo mkdir -p /var/lib/vms/{router1,services1,devvm1,nvram}

# 2. Copy images (VMs still running)
sudo cp /storage/data/vms/devvm1/disk.qcow2 /var/lib/vms/devvm1/
sudo cp /storage/data/vms/services1/disk.qcow2 /var/lib/vms/services1/
sudo cp /storage/data/vms/router1/disk.qcow2 /var/lib/vms/router1/
sudo cp /storage/data/vms/nvram/*.fd /var/lib/vms/nvram/

# 3. Resize
sudo qemu-img resize /var/lib/vms/devvm1/disk.qcow2 60G
sudo qemu-img resize /var/lib/vms/services1/disk.qcow2 60G
sudo qemu-img resize /var/lib/vms/router1/disk.qcow2 60G

# 4. Shutdown all
virsh shutdown devvm1 && virsh shutdown services1 && virsh shutdown router1
sleep 30
virsh list --all

# 5. Apply config
sudo nixos-rebuild switch --flake /path/to/flake#bmhost1

# 6. Start all (router first)
virsh start router1 && sleep 60 && virsh start services1 && virsh start devvm1

# 7. Grow filesystems (SSH into each VM)
# parted -s /dev/vda resizepart 2 100% && resize2fs /dev/vda2
```
