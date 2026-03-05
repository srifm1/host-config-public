# ZFS SLOG Configuration for bmhost1

This document describes the ZFS Separate Log (SLOG) configuration for the "storage" pool.

## Purpose

A SLOG device accelerates synchronous writes by allowing ZFS to acknowledge writes as soon as they hit the fast log device, rather than waiting for the main pool. This benefits:

- **NFS**: NFSv3/v4 sync exports see significant latency reduction
- **Databases**: PostgreSQL, MySQL with fsync enabled
- **VMs**: Virtual machines with `cache=none` or `cache=writethrough`
- **iSCSI**: Block storage exports

The SLOG does NOT help asynchronous writes (most local file operations).

## Hardware

| Component | Value |
|-----------|-------|
| Device | Crucial P3 Plus 1TB NVMe |
| Model | CT1000P3PSSD8 |
| Serial | 2410479965AC |
| Partition | Part 3 (64GB) |
| Stable Path | `/dev/disk/by-id/nvme-CT1000P3PSSD8_2410479965AC-part3` |

**Note**: The Crucial P3 Plus is a consumer NVMe without power-loss protection (PLP). In a power failure during a ZFS transaction group (TXG) commit, data in the SLOG could be lost. However, ZFS handles this gracefully - it simply replays from the main pool. The risk is minimal for home/small office use.

## Setup Instructions

### Step 1: Create the Partition

The NVMe is the boot drive with existing partitions:
- Part 1: 1GB EFI boot
- Part 2: ~930GB root (ext4)

If unallocated space exists at the end of the disk:

```bash
# Create 64GB partition with ZFS type
sudo sgdisk -n 3:0:+64G -t 3:bf01 /dev/nvme0n1

# Verify
lsblk /dev/nvme0n1
```

If the root partition uses all space, you must boot from a NixOS live USB and shrink it first:

```bash
# From live USB:
e2fsck -f /dev/nvme0n1p2
resize2fs /dev/nvme0n1p2 866G  # Shrink to ~866GB, leaving 64GB free
# Then use gdisk/parted to shrink the partition boundary
# Then create the new partition as above
```

### Step 2: Add SLOG to Pool

```bash
# Add the SLOG (uses stable by-id path)
sudo zpool add storage log /dev/disk/by-id/nvme-CT1000P3PSSD8_2410479965AC-part3
```

### Step 3: Verify

```bash
zpool status storage
```

Expected output includes:

```
  logs
    nvme-CT1000P3PSSD8_2410479965AC-part3  ONLINE  0  0  0
```

## Monitoring

### Check SLOG Health

```bash
# Pool status shows SLOG state
zpool status storage

# I/O statistics (look for "log" in output)
zpool iostat -v storage 5

# Check for errors
zpool status -x storage
```

### Performance Metrics

```bash
# Watch ZIL (ZFS Intent Log) activity
# High values in "ZIL commit count" indicate sync write activity
zpool iostat -v storage 1
```

## Failure and Recovery

### If SLOG Fails

ZFS automatically falls back to using the main pool for the intent log. Performance degrades to pre-SLOG levels but no data is lost.

To remove a failed SLOG:

```bash
# If the device is still visible but failed
sudo zpool remove storage /dev/disk/by-id/nvme-CT1000P3PSSD8_2410479965AC-part3

# If the device is completely gone, use the GUID from zpool status
sudo zpool remove storage <guid>
```

### Replacing a SLOG

```bash
# Remove old SLOG
sudo zpool remove storage /dev/disk/by-id/nvme-CT1000P3PSSD8_2410479965AC-part3

# Add new SLOG
sudo zpool add storage log /dev/disk/by-id/<new-device-part>
```

## Design Notes

- **No mirroring**: A single SLOG is acceptable - if it fails, ZFS falls back to the main pool. Mirroring is only needed if you require SLOG redundancy.
- **Size**: 64GB is more than sufficient. SLOG only holds in-flight transactions (typically <1GB needed), but extra space provides wear leveling.
- **Not in NixOS config**: ZFS pool topology (log/cache devices) is managed imperatively via `zpool`, not declaratively. The NixOS config only imports the pool.
