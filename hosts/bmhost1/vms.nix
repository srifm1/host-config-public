# hosts/bmhost1/vms.nix
# NixVirt VM definitions for router1, services1, and devvm1
#
# WORKFLOW:
# 1. Build VM images: nix build .#images.router1 && nix build .#images.services1
# 2. Copy to storage: cp result/nixos.qcow2 /var/lib/vms/router1/disk.qcow2
# 3. Deploy bmhost1: nixos-rebuild switch --flake .#bmhost1
# 4. VMs auto-start based on their autostart setting
#
# After initial setup, update VMs via: nixos-rebuild switch --flake .#router1 --target-host root@router1

{ config, lib, pkgs, inputs, ... }:

let
  router1Specs = import ../router1/specs.nix;

  # Helper to create a VM domain definition with shared boilerplate.
  # All VMs share: KVM type, q35 machine, UEFI boot, host-passthrough CPU,
  # memfd backing, virtio disk/serial/console/channel/memballoon/rng.
  mkVmDomain = {
    name,
    uuid,
    memory,         # MiB
    vcpu,
    diskPath,
    interfaces,     # list of { mac, bridge }
    filesystem ? [], # list of { sourceDir, tag }
    vncPort,
  }: {
    definition = inputs.NixVirt.lib.domain.writeXML {
      type = "kvm";
      inherit name uuid;
      memory = { count = memory; unit = "MiB"; };
      vcpu = { count = vcpu; };

      os = {
        type = "hvm";
        arch = "x86_64";
        machine = "q35";
        loader = {
          readonly = true;
          type = "pflash";
          path = "${pkgs.OVMF.fd}/FV/OVMF_CODE.fd";
        };
        nvram = {
          template = "${pkgs.OVMF.fd}/FV/OVMF_VARS.fd";
          path = "/var/lib/vms/nvram/${name}_VARS.fd";
        };
        boot = [{ dev = "hd"; }];
      };

      features = {
        acpi = {};
        apic = {};
      };

      cpu.mode = "host-passthrough";

      memoryBacking = {
        source.type = "memfd";
        access.mode = "shared";
      };

      devices = {
        emulator = "${pkgs.qemu_kvm}/bin/qemu-system-x86_64";

        disk = [{
          type = "file";
          device = "disk";
          driver = { name = "qemu"; type = "qcow2"; cache = "none"; };
          source.file = diskPath;
          target = { dev = "vda"; bus = "virtio"; };
        }];

        interface = map (iface: {
          type = "bridge";
          mac.address = iface.mac;
          source.bridge = iface.bridge;
          model.type = "virtio";
        }) interfaces;

        filesystem = map (fs: {
          type = "mount"; accessmode = "passthrough";
          driver.type = "virtiofs";
          source.dir = fs.sourceDir;
          target.dir = fs.tag;
        }) filesystem;

        serial = [{ type = "pty"; target = { type = "isa-serial"; port = 0; }; }];
        console = [{ type = "pty"; target = { type = "serial"; port = 0; }; }];

        graphics = {
          type = "vnc";
          port = vncPort;
          listen = { type = "address"; address = "0.0.0.0"; };
        };

        channel = [{
          type = "unix";
          target = { type = "virtio"; name = "org.qemu.guest_agent.0"; };
        }];

        memballoon.model = "virtio";
        rng = { model = "virtio"; backend = { model = "random"; source = "/dev/urandom"; }; };
      };
    };
    active = true;
  };

  # Shared filesystem mounts for VMs with storage access
  storageMounts = [
    { sourceDir = "/storage/backups"; tag = "storage-backups"; }
    { sourceDir = "/storage/data"; tag = "storage-data"; }
    { sourceDir = "/storage/media"; tag = "storage-media"; }
  ];

  # Secrets filesystem mount (shared by all VMs)
  secretsMount = { sourceDir = "/var/lib/vms/secrets"; tag = "secrets-key"; };

in
{
  # Enable NixVirt
  virtualisation.libvirt.enable = true;

  # VM domain definitions
  virtualisation.libvirt.connections."qemu:///system".domains = [
    # router1 - network router VM
    (mkVmDomain {
      name = "router1";
      uuid = "a1b2c3d4-e5f6-7890-abcd-ef1234567890";
      memory = router1Specs.memory;
      vcpu = router1Specs.cores;
      diskPath = "/var/lib/vms/router1/disk.qcow2";
      interfaces = [
        { mac = router1Specs.interfaces.wan.mac; bridge = "br-wan"; }
        { mac = router1Specs.interfaces.trunk.mac; bridge = "br-lan"; }
      ];
      filesystem = [ secretsMount ];
      vncPort = 5900;
    })

    # services1 - media/services VM
    (mkVmDomain {
      name = "services1";
      uuid = "b2c3d4e5-f678-90ab-cdef-234567890abc";
      memory = 16384;
      vcpu = 8;
      diskPath = "/var/lib/vms/services1/disk.qcow2";
      interfaces = [
        { mac = "52:54:00:20:00:10"; bridge = "br20"; }
      ];
      filesystem = storageMounts ++ [ secretsMount ];
      vncPort = 5901;
    })

    # devvm1 - headless dev sandbox VM
    (mkVmDomain {
      name = "devvm1";
      uuid = "c3d4e5f6-7890-abcd-ef12-345678901234";
      memory = 8192;
      vcpu = 8;
      diskPath = "/var/lib/vms/devvm1/disk.qcow2";
      interfaces = [
        { mac = "52:54:00:20:00:50"; bridge = "br20"; }
      ];
      filesystem = storageMounts ++ [ secretsMount ];
      vncPort = 5902;
    })
  ];

  # Storage directories
  systemd.tmpfiles.rules = [
    "d /var/lib/vms 0755 root root -"
    "d /var/lib/vms/router1 0755 root root -"
    "d /var/lib/vms/services1 0755 root root -"
    "d /var/lib/vms/devvm1 0755 root root -"
    "d /var/lib/vms/nvram 0755 root root -"
    "d /var/lib/vms/secrets 0711 root root -"
  ];

  # Enable autostart for VMs (NixVirt doesn't expose this option yet)
  systemd.services.vm-autostart = {
    description = "Enable libvirt autostart for VMs";
    wantedBy = [ "multi-user.target" ];
    requires = [ "nixvirt.service" ];
    after = [ "nixvirt.service" ];
    serviceConfig.Type = "oneshot";
    script = ''
      ${pkgs.libvirt}/bin/virsh autostart router1 || true
      ${pkgs.libvirt}/bin/virsh autostart services1 || true
      ${pkgs.libvirt}/bin/virsh autostart devvm1 || true
    '';
  };
}
