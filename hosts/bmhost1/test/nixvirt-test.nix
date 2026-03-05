# Test that NixVirt creates VM domains correctly
# Production defines 3 VMs: router1, services1, devvm1
# This test validates all three domain XMLs are generated correctly
{ inputs }:
{
  name = "bmhost1-nixvirt";

  nodes.bmhost1 = { config, pkgs, lib, ... }: {
    imports = [
      inputs.module-library.nixosModules.headless
      inputs.module-library.nixosModules.nixvirt-host  # includes NixVirt nixosModule
    ];

    # Minimal VM test config - just enough to test NixVirt
    virtualisation.libvirt.enable = true;

    # All three domain definitions from production vms.nix (minimal for test)
    virtualisation.libvirt.connections."qemu:///system".domains = [
      # router1 - network router VM
      {
        definition = inputs.NixVirt.lib.domain.writeXML {
          type = "kvm";
          name = "router1";
          uuid = "a1b2c3d4-e5f6-7890-abcd-ef1234567890";
          memory = { count = 1024; unit = "MiB"; };
          vcpu = { count = 1; };

          os = {
            type = "hvm";
            arch = "x86_64";
            machine = "q35";
            boot = [{ dev = "hd"; }];
          };

          cpu.mode = "host-passthrough";

          devices = {
            emulator = "${pkgs.qemu_kvm}/bin/qemu-system-x86_64";

            disk = [{
              type = "file";
              device = "disk";
              driver = { name = "qemu"; type = "qcow2"; };
              source.file = "/tmp/router1.qcow2";
              target = { dev = "vda"; bus = "virtio"; };
            }];

            interface = [
              {
                type = "bridge";
                mac.address = "52:54:00:00:01:01";
                source.bridge = "virbr0";
                model.type = "virtio";
              }
              {
                type = "bridge";
                mac.address = "52:54:00:00:01:02";
                source.bridge = "virbr0";
                model.type = "virtio";
              }
            ];
          };
        };
        active = false;
      }

      # services1 - media/services VM
      {
        definition = inputs.NixVirt.lib.domain.writeXML {
          type = "kvm";
          name = "services1";
          uuid = "b2c3d4e5-f678-90ab-cdef-234567890abc";
          memory = { count = 1024; unit = "MiB"; };
          vcpu = { count = 1; };

          os = {
            type = "hvm";
            arch = "x86_64";
            machine = "q35";
            boot = [{ dev = "hd"; }];
          };

          cpu.mode = "host-passthrough";

          devices = {
            emulator = "${pkgs.qemu_kvm}/bin/qemu-system-x86_64";

            disk = [{
              type = "file";
              device = "disk";
              driver = { name = "qemu"; type = "qcow2"; };
              source.file = "/tmp/services1.qcow2";
              target = { dev = "vda"; bus = "virtio"; };
            }];

            interface = [{
              type = "bridge";
              mac.address = "52:54:00:20:00:10";
              source.bridge = "virbr0";
              model.type = "virtio";
            }];
          };
        };
        active = false;
      }

      # devvm1 - headless dev sandbox VM
      {
        definition = inputs.NixVirt.lib.domain.writeXML {
          type = "kvm";
          name = "devvm1";
          uuid = "c3d4e5f6-7890-abcd-ef12-345678901234";
          memory = { count = 1024; unit = "MiB"; };
          vcpu = { count = 1; };

          os = {
            type = "hvm";
            arch = "x86_64";
            machine = "q35";
            boot = [{ dev = "hd"; }];
          };

          cpu.mode = "host-passthrough";

          devices = {
            emulator = "${pkgs.qemu_kvm}/bin/qemu-system-x86_64";

            disk = [{
              type = "file";
              device = "disk";
              driver = { name = "qemu"; type = "qcow2"; };
              source.file = "/tmp/devvm1.qcow2";
              target = { dev = "vda"; bus = "virtio"; };
            }];

            interface = [{
              type = "bridge";
              mac.address = "52:54:00:20:00:50";
              source.bridge = "virbr0";
              model.type = "virtio";
            }];
          };
        };
        active = false;
      }
    ];

    # Test VM needs more resources for nested virt
    virtualisation = {
      memorySize = 2048;
      cores = 2;
    };
  };

  testScript = ''
    bmhost1.start()
    bmhost1.wait_for_unit("libvirtd.service")

    # Wait for nixvirt.service to define all domains
    bmhost1.wait_until_succeeds("virsh dominfo router1", timeout=60)
    bmhost1.wait_until_succeeds("virsh dominfo services1", timeout=60)
    bmhost1.wait_until_succeeds("virsh dominfo devvm1", timeout=60)

    # Check all domains exist
    result = bmhost1.succeed("virsh list --all")
    print(f"virsh list --all:\n{result}")
    assert "router1" in result, "router1 domain not found"
    assert "services1" in result, "services1 domain not found"
    assert "devvm1" in result, "devvm1 domain not found"

    # Validate router1 XML
    router1_xml = bmhost1.succeed("virsh dumpxml router1")
    print(f"router1 XML:\n{router1_xml}")
    assert "52:54:00:00:01:01" in router1_xml, "router1 WAN MAC not in XML"
    assert "52:54:00:00:01:02" in router1_xml, "router1 trunk MAC not in XML"
    assert "a1b2c3d4-e5f6-7890-abcd-ef1234567890" in router1_xml, "router1 UUID not in XML"

    # Validate services1 XML
    services1_xml = bmhost1.succeed("virsh dumpxml services1")
    print(f"services1 XML:\n{services1_xml}")
    assert "52:54:00:20:00:10" in services1_xml, "services1 MAC not in XML"
    assert "b2c3d4e5-f678-90ab-cdef-234567890abc" in services1_xml, "services1 UUID not in XML"

    # Validate devvm1 XML
    devvm1_xml = bmhost1.succeed("virsh dumpxml devvm1")
    print(f"devvm1 XML:\n{devvm1_xml}")
    assert "52:54:00:20:00:50" in devvm1_xml, "devvm1 MAC not in XML"
    assert "c3d4e5f6-7890-abcd-ef12-345678901234" in devvm1_xml, "devvm1 UUID not in XML"

    print("NixVirt domain creation test passed for all 3 VMs!")
  '';
}
