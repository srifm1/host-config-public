# devserver1 Configuration

Minimal placeholder configuration for future physical server deployment.

## Status

**PLACEHOLDER** - This is a minimal configuration template. Hardware configuration and network settings will be added when the physical server is deployed.

## Current Configuration

- **Role**: Server (physical server)
- **Desktop**: None (headless)
- **User**: andrew (main profile)
- **Networking**: Not configured (pending hardware deployment)

## Module Library Integration

This host uses the following modules from module-library:
- `headless` - Headless system configuration
- `hw-server` - Server hardware profile

## Deployment Steps

When deploying to actual hardware:

1. **Install NixOS** on the physical server
2. **Run nixos-generate-config** to generate actual hardware configuration
   ```bash
   nixos-generate-config --root /mnt
   ```
3. **Replace hardware-configuration.nix** with the generated file
4. **Configure networking** in default.nix:
   - Uncomment and configure either:
     - `iface-static-native` for static IP
     - `iface-dhcp-native` for DHCP
   - Update network settings (IP, gateway, DNS)
5. **Add required services** based on server purpose:
   - SSH server (included in hw-server profile)
   - Container runtime (Docker/Podman via oci module)
   - Development tools
   - Database servers
   - Web services
   - etc.
6. **Build and test** configuration:
   ```bash
   nixos-rebuild build --flake .#devserver1
   ```
7. **Deploy** to server:
   ```bash
   nixos-rebuild switch --flake .#devserver1
   ```

## Example Networking Configuration

### Static IP Example
```nix
# Import the module
inputs.module-library.nixosModules.iface-static-native

# Configure interface
net.iface.static-native.eth0 = {
  matchName = "eth0";
  address = "10.88.1.100/24";
  gateway = "10.88.1.1";
  dns = [ "10.88.1.1" "8.8.8.8" ];
  requiredForOnline = true;
};
```

### DHCP Example
```nix
# Import the module
inputs.module-library.nixosModules.iface-dhcp-native

# Configure interface
net.iface.dhcp-native.eth0 = {
  matchName = "eth0";
  requiredForOnline = true;
};
```

## Intended Use Cases

This server can be configured for various purposes:
- Development environment server
- CI/CD runner
- Container host
- Database server
- Web application server
- Build server
- Testing environment

## Hardware Configuration

Current hardware-configuration.nix is a placeholder with:
- Systemd-boot EFI configuration
- Generic disk labels (will be replaced with UUIDs)
- x86_64-linux platform

This will be completely replaced when nixos-generate-config runs on actual hardware.
