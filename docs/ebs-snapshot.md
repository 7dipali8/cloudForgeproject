# EBS Root Volume Snapshot Guide

This guide documents how to create and verify a point-in-time backup snapshot of the configured **CLOUDFORGE** source EC2 root volume.

- **Snapshot Name:** `RHEL10-CloudForge-Snapshot`
- **Region:** `ap-south-1` (Mumbai)

---

## Snapshot Consistency & Cost Considerations

### Consistency
- EBS snapshots capture a **crash-consistent** point-in-time image of the underlying block storage volume immediately upon initiation (even while running).
- For a static web server like CLOUDFORGE (Apache serving static HTML/CSS/JS/SVG files), flushing filesystem buffers or stopping the instance briefly before snapshotting ensures full **filesystem-clean consistency** with no in-flight package or journal writes.
- Best practice for a clean golden backup:
  1. Ensure no `dnf` update is running.
  2. Run `sudo sync` on Linux (or briefly stop `httpd` / stop the EC2 instance if downtime is acceptable).

### Storage Charges
- EBS snapshots are stored in Amazon S3 (managed by AWS) and billed per **GB-month of changed blocks stored** (incremental snapshots).
- Initial snapshot stores only used blocks (not empty space in a 10 GiB volume), compressed.
- Ongoing charges apply as long as the snapshot exists — delete unneeded snapshots only after verifying you no longer need them or any AMI referencing them (see [cleanup.md](cleanup.md)).

---

## Option A: AWS Console Actions

### 1. Identify the Root EBS Volume
1. Go to **AWS Console → EC2 → Instances**.
2. Select **`RHEL10-CloudForge-WebServer-01`**.
3. Open the **Storage** tab at the bottom.
4. Under **Block devices**, locate the root device (commonly `/dev/sda1` or `/dev/xvda`).
5. Click the **Volume ID** (`vol-...`) to confirm it is `in-use` and matches the source instance.

### 2. Create the Snapshot
1. Navigate to **EC2 → Elastic Block Store → Snapshots → Create snapshot** (or select the volume → **Actions → Create snapshot**).
2. Configure:
   - **Resource type**: `Volume`
   - **Volume ID**: Select your identified root volume (`<ROOT_VOLUME_ID>`)
   - **Description**: `Point-in-time root volume backup for RHEL 10 CloudForge web server`
   - **Tags**:
     - Key: `Name` | Value: `RHEL10-CloudForge-Snapshot`
     - Key: `Project` | Value: `CLOUDFORGE`
     - Key: `Environment` | Value: `Portfolio-Demo`
3. Click **Create snapshot**.

### 3. Monitor Progress & Verify Completion
1. Navigate to **EC2 → Elastic Block Store → Snapshots**.
2. Filter by Name `RHEL10-CloudForge-Snapshot`.
3. Watch the **Progress** column increase to `100%`.
4. Confirm **Snapshot state** transitions from `Pending` to **`Completed`**.
5. Record the **Snapshot ID** (`<SNAPSHOT_ID>`) for documentation (do not commit sensitive account IDs in screenshots).

---

## Option B: AWS CLI Commands

```powershell
# 1. Identify the root volume ID of the source EC2 instance
$SOURCE_INSTANCE_ID = "<SOURCE_INSTANCE_ID>"
$ROOT_VOL_ID = aws ec2 describe-instances `
  --region ap-south-1 `
  --instance-ids $SOURCE_INSTANCE_ID `
  --query "Reservations[0].Instances[0].BlockDeviceMappings[0].Ebs.VolumeId" `
  --output text
Write-Host "Root Volume ID: $ROOT_VOL_ID"

# 2. Create the EBS Snapshot with the required Name tag
$SNAPSHOT_ID = aws ec2 create-snapshot `
  --region ap-south-1 `
  --volume-id $ROOT_VOL_ID `
  --description "Point-in-time root volume backup for RHEL 10 CloudForge web server" `
  --tag-specifications "ResourceType=snapshot,Tags=[{Key=Name,Value=RHEL10-CloudForge-Snapshot},{Key=Project,Value=CLOUDFORGE}]" `
  --query "SnapshotId" `
  --output text
Write-Host "Created Snapshot ID: $SNAPSHOT_ID"

# 3. Monitor progress until Completed
aws ec2 wait snapshot-completed --region ap-south-1 --snapshot-ids $SNAPSHOT_ID

# 4. Verify completion details
aws ec2 describe-snapshots `
  --region ap-south-1 `
  --snapshot-ids $SNAPSHOT_ID `
  --query "Snapshots[0].{SnapshotId:SnapshotId,State:State,Progress:Progress,VolumeSize:VolumeSize,StartTime:StartTime}" `
  --output table
```

---

## Recommended Naming Convention

```text
<OS>-<Project>-<Purpose>[-<YYYYMMDD>]
Example: RHEL10-CloudForge-Snapshot
```

Using a consistent `Name` tag makes auditing, cost attribution, and cleanup straightforward.
