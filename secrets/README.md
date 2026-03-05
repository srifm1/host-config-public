# VM Secrets

This directory contains encrypted secrets for VMs managed by sops-nix.

## Setup Instructions

### 1. Generate age key on bmhost1

```bash
# On bmhost1
sudo mkdir -p /var/lib/vms/secrets
sudo age-keygen -o /var/lib/vms/secrets/age.key
sudo chmod 600 /var/lib/vms/secrets/age.key

# Get the public key
sudo age-keygen -y /var/lib/vms/secrets/age.key
```

### 2. Update .sops.yaml

Copy the public key (starts with `age1...`) and update `../.sops.yaml`:

```yaml
keys:
  - &vms age1YOUR_PUBLIC_KEY_HERE
```

### 3. Create common.yaml

```bash
# Generate hashed passwords
mkpasswd -m sha-512
# Enter your password when prompted, copy the output

# Create the secrets file
sops secrets/common.yaml
```

### 4. Expected structure of common.yaml

When sops opens your editor, create this structure:

```yaml
users:
  root:
    hashedPassword: "$6$rounds=..."  # Output from mkpasswd
  andrew:
    hashedPassword: "$6$rounds=..."  # Output from mkpasswd
ssh:
  id_ed25519: |
    -----BEGIN OPENSSH PRIVATE KEY-----
    ...your private key...
    -----END OPENSSH PRIVATE KEY-----
  id_ed25519.pub: "ssh-ed25519 AAAA... comment"
  authorized_keys: |
    ssh-ed25519 AAAA... key1
    ssh-ed25519 AAAA... key2
```

Save and exit - sops will encrypt the file automatically.

### 5. Verify encryption

```bash
# Should show encrypted YAML
cat secrets/common.yaml

# Should show decrypted content
sops -d secrets/common.yaml
```

## Notes

- Never commit the age private key (`/var/lib/vms/secrets/age.key`)
- The encrypted `common.yaml` is safe to commit
- VMs get the decryption key via virtiofs mount from bmhost1
