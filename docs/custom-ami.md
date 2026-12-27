# Custom AMI Creation Guide

This guide explains how to create a reusable **Custom Amazon Machine Image (AMI)** from your configured source EC2 instance using the recommended **EC2 Create Image** workflow.

- **AMI Name:** `RHEL10-CloudForge-Custom-AMI`
- **Region:** `ap-south-1` (Mumbai)

---

## EBS Snapshot vs. Custom AMI

| Feature | EBS Snapshot | Amazon Machine Image (AMI) |
| --- | --- | --- |
| What it is | Raw point-in-time block-level backup of a single EBS volume | Complete, bootable EC2 launch template/image definition |
| Can launch an EC2 instance directly? | **No** (you must create a volume from it or register an AMI) | **Yes** (directly selectable in Launch Instance and Launch Templates) |
| Metadata included | Volume data blocks & tags only | Architecture, root device name, virtualization type (`HVM`), boot mode, block device mappings, and underlying snapshot reference(s) |
| Billing | Billed for compressed incremental snapshot storage in S3 | No separate AMI fee — you pay for the **underlying EBS snapshot(s)** associated with the AMI |
| Typical use case | Backups, disaster recovery, volume cloning | Golden images, Auto Scaling, EC2 Launch Templates, standardized fleet rollouts |

> **Note:** AWS's **Create Image** workflow automatically creates and associates an EBS snapshot for each attached volume of the source EC2 instance. That snapshot cannot be deleted until the AMI is deregistered.

---

## Pre-Image Checklist (Linux SSH Session)

Before creating the Custom AMI, confirm the source instance is completely ready:

```bash
# 1. Confirm full verification passes (0 FAIL)
bash ~/CloudForge-AWS-RHEL10-WebServer/scripts/verify-webserver.sh

# 2. Confirm Apache starts automatically on boot
systemctl is-enabled httpd

# 3. Flush pending disk writes
sudo sync
```

*(Optional best practice: Stop the instance briefly or keep **No reboot** unchecked so AWS flushes buffers cleanly during imaging. Unchecking "No reboot" triggers a short reboot to ensure filesystem integrity.)*

---

## Option A: AWS Console Actions (Create Image Workflow)

1. Navigate to **AWS Console → EC2 → Instances** (region: `ap-south-1`).
2. Select **`RHEL10-CloudForge-WebServer-01`**.
3. Click **Actions → Image and templates → Create image**.
4. Configure the image:
   - **Image name**: `RHEL10-CloudForge-Custom-AMI`
   - **Image description**: `RHEL 10 with Apache HTTP Server and CloudForge static website pre-installed`
   - **No reboot**:
     - Leave **unchecked** (recommended) for cleanest filesystem consistency — AWS stops the instance, snapshots the volume, creates the AMI, and starts it again.
     - Or check **Enable** only if you cannot allow a brief reboot (ensure `sudo sync` ran first).
   - **Instance volumes**: Confirm root volume is listed (`gp3`, `Delete on termination` as desired).
   - **Tags** (tag both image and snapshot):
     - Key: `Name` | Value: `RHEL10-CloudForge-Custom-AMI`
     - Key: `Project` | Value: `CLOUDFORGE`
     - Key: `OS` | Value: `RHEL-10`
5. Click **Create image**.

---

## Option B: AWS CLI Commands

```powershell
# 1. Create the Custom AMI from the source EC2 instance
$CUSTOM_AMI_ID = aws ec2 create-image `
  --region ap-south-1 `
  --instance-id "<SOURCE_INSTANCE_ID>" `
  --name "RHEL10-CloudForge-Custom-AMI" `
  --description "RHEL 10 with Apache HTTP Server and CloudForge static website pre-installed" `
  --tag-specifications "ResourceType=image,Tags=[{Key=Name,Value=RHEL10-CloudForge-Custom-AMI},{Key=Project,Value=CLOUDFORGE}]" "ResourceType=snapshot,Tags=[{Key=Name,Value=RHEL10-CloudForge-AMI-Snapshot},{Key=Project,Value=CLOUDFORGE}]" `
  --query "ImageId" `
  --output text
Write-Host "Custom AMI ID: $CUSTOM_AMI_ID"

# 2. Wait until the AMI becomes Available
aws ec2 wait image-available --region ap-south-1 --image-ids $CUSTOM_AMI_ID

# 3. Verify AMI status and associated EBS snapshot
aws ec2 describe-images `
  --region ap-south-1 `
  --image-ids $CUSTOM_AMI_ID `
  --query "Images[0].{ImageId:ImageId,Name:Name,State:State,RootDeviceName:RootDeviceName,SnapshotId:BlockDeviceMappings[0].Ebs.SnapshotId}" `
  --output table
```

---

## Verifying the Custom AMI & Snapshot Association

1. Go to **EC2 → Images → AMIs** (filter: **Owned by me**).
2. Select **`RHEL10-CloudForge-Custom-AMI`**.
3. Confirm **Status** is **`Available`**.
4. Click the **Storage** tab to confirm the associated **Snapshot ID** (`snap-...`) is listed.
5. Check **EC2 → Elastic Block Store → Snapshots** to confirm the AMI-backed snapshot is **`Completed`**.

---

## How to Verify Apache and Frontend Are Included

The definitive verification is launching **`RHEL10-CloudForge-WebServer-02`** via the **EC2 Launch Template** (see [launch-template.md](launch-template.md)) without running `setup-webserver.sh` again, then confirming:
- `systemctl is-active httpd` returns `active`.
- `/var/www/html/index.html`, `css/`, `js/`, and `assets/icons/` exist immediately on first boot.
- `http://<SECOND_PUBLIC_IP>/` serves the exact CloudForge website automatically.
